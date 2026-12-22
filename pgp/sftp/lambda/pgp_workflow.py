"""
Single CUSTOM workflow step Lambda for the PGP storage pipeline.

Routes based on the prefix of the uploaded object:

  inbound/<name>   -> PGP-encrypt with the public key (Secrets Manager),
                       write to store/<name>.pgp, delete the plaintext
                       original. Nothing unencrypted is left behind.

  requests/<name>  -> treat <name> as a request to retrieve
                       store/<name>.pgp. Fetch the PGP private key from
                       Vault (via Vault's AWS auth method, using this
                       function's own execution role -- no static Vault
                       credential lives in AWS at all), decrypt, write
                       plaintext to outbound/<name>, delete the request
                       marker. The requester then downloads it over the
                       same SFTP connection, from /outbound.

  anything else    -> no-op, reported SUCCESS. This matters because
                       Transfer Family's workflow_details fires on every
                       upload to the server, including the files this
                       Lambda itself just wrote -- we don't want those
                       re-triggering anything.

Every custom step MUST call SendWorkflowStepState -- if it doesn't, the
step just times out instead of failing cleanly, and you find out from a
support ticket instead of a CloudWatch log.
"""
import json
import os

import boto3
import hvac
from pgpy import PGPKey, PGPMessage

transfer = boto3.client("transfer")
s3 = boto3.client("s3")
secretsmanager = boto3.client("secretsmanager")

PUBLIC_KEY_SECRET_ARN = os.environ["PUBLIC_KEY_SECRET_ARN"]

VAULT_ADDR = os.environ["VAULT_ADDR"]
VAULT_AWS_AUTH_MOUNT = os.environ.get("VAULT_AWS_AUTH_MOUNT", "aws")
VAULT_AWS_AUTH_ROLE = os.environ["VAULT_AWS_AUTH_ROLE"]
VAULT_KV_MOUNT = os.environ.get("VAULT_KV_MOUNT", "secret")
VAULT_KEY_PATH = os.environ["VAULT_PGP_KEY_PATH"]

_public_key = None


def _load_public_key():
    global _public_key
    if _public_key is None:
        armored = secretsmanager.get_secret_value(SecretId=PUBLIC_KEY_SECRET_ARN)["SecretString"]
        _public_key, _ = PGPKey.from_blob(armored)
    return _public_key


def _vault_client():
    # Authenticate to Vault as THIS Lambda's own execution role via Vault's
    # AWS auth method. Vault must already have an auth/<mount>/role
    # configured with bound_iam_principal_arns set to this function's role
    # ARN -- see pgp/README.md. Nothing static (token, AppRole secret_id)
    # is stored anywhere in AWS for this to work.
    session = boto3.Session()
    creds = session.get_credentials().get_frozen_credentials()
    client = hvac.Client(url=VAULT_ADDR)
    client.auth.aws.iam_login(
        creds.access_key,
        creds.secret_key,
        creds.token,
        role=VAULT_AWS_AUTH_ROLE,
        mount_point=VAULT_AWS_AUTH_MOUNT,
    )
    return client


def _load_private_key():
    client = _vault_client()
    secret = client.secrets.kv.v2.read_secret_version(
        path=VAULT_KEY_PATH, mount_point=VAULT_KV_MOUNT
    )
    data = secret["data"]["data"]
    key, _ = PGPKey.from_blob(data["private_key"])
    return key, data.get("passphrase") or None


def _encrypt_inbound(bucket, key):
    basename = key.rsplit("/", 1)[-1]
    body = s3.get_object(Bucket=bucket, Key=key)["Body"].read()

    message = PGPMessage.new(body)
    encrypted = _load_public_key().encrypt(message)

    dest_key = f"store/{basename}.pgp"
    s3.put_object(Bucket=bucket, Key=dest_key, Body=bytes(encrypted))
    s3.delete_object(Bucket=bucket, Key=key)
    print(f"encrypted {key} -> {dest_key}")


def _decrypt_on_request(bucket, key):
    basename = key.rsplit("/", 1)[-1]
    store_key = f"store/{basename}.pgp"

    body = s3.get_object(Bucket=bucket, Key=store_key)["Body"].read()
    message = PGPMessage.from_blob(body)

    privkey, passphrase = _load_private_key()
    if passphrase:
        with privkey.unlock(passphrase):
            plaintext = privkey.decrypt(message).message
    else:
        plaintext = privkey.decrypt(message).message

    if isinstance(plaintext, str):
        plaintext = plaintext.encode("utf-8")

    dest_key = f"outbound/{basename}"
    s3.put_object(Bucket=bucket, Key=dest_key, Body=plaintext)
    s3.delete_object(Bucket=bucket, Key=key)
    print(f"decrypted {store_key} -> {dest_key}")


def lambda_handler(event, context):
    print(json.dumps(event))

    workflow_id = event["serviceMetadata"]["executionDetails"]["workflowId"]
    execution_id = event["serviceMetadata"]["executionDetails"]["executionId"]
    token = event["token"]

    status = "SUCCESS"
    try:
        location = event["fileLocation"]
        bucket = location["bucket"]
        key = location["key"]

        if key.startswith("inbound/"):
            _encrypt_inbound(bucket, key)
        elif key.startswith("requests/"):
            _decrypt_on_request(bucket, key)
        else:
            print(f"{key} matches no routed prefix, leaving as-is")
    except Exception as e:  # noqa: BLE001 -- must still report FAILURE below
        print(f"step failed: {e}")
        status = "FAILURE"

    response = transfer.send_workflow_step_state(
        WorkflowId=workflow_id,
        ExecutionId=execution_id,
        Token=token,
        Status=status,
    )
    print(json.dumps(response))

    return {"statusCode": 200, "body": json.dumps(response)}
