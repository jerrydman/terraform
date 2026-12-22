# pgp

Reusable Terraform module: a single AWS Transfer Family (SFTP) server
backed by one S3 bucket, where files are PGP-encrypted at rest and
decrypted on request -- all through plain SFTP folders.

## How it works

A partner connects over SFTP and sees three folders:

- **`/inbound`** -- drop a plaintext file here. It's immediately
  PGP-encrypted (with your public key) and moved into storage as
  `store/<name>.pgp`; the plaintext original is deleted.
- **`/requests`** -- drop an empty file here named after a file you want
  back, e.g. touch a file called `report.csv`. The matching
  `store/report.csv.pgp` is decrypted and written to `/outbound/report.csv`;
  the request marker is deleted.
- **`/outbound`** -- download the decrypted file from here, over the same
  SFTP connection.

Everything is driven by one Lambda (`sftp/lambda/pgp_workflow.py`) invoked
as a Transfer Family workflow `CUSTOM` step on every upload -- Transfer
Family has no native "encrypt" step and no download-time trigger at all,
so both directions are hand-rolled rather than using its built-in
PGP-decrypt step.

The PGP **private** key (and passphrase) is never stored in AWS. The
Lambda fetches it at runtime from HashiCorp Vault, authenticating with
Vault's AWS auth method using its own IAM role -- no Vault token or
AppRole secret lives anywhere in this account. The PGP **public** key
(not sensitive) lives in Secrets Manager so it's easy to rotate.

Because Vault has no public endpoint, the Lambda runs inside a VPC you
provide.

## Using this module

```hcl
module "pgp_pipeline" {
  source = "github.com/your-org/terraform//pgp"

  bucket_name = "your-company-pgp-pipeline"

  vpc_id            = "vpc-..."
  lambda_subnet_ids = ["subnet-...", "subnet-..."]

  vault_addr          = "https://vault.internal.example.com:8200"
  vault_aws_auth_role = "pgp-pipeline-lambda"
  vault_pgp_key_path  = "pgp-pipeline/decrypt-key"
}
```

See `examples/basic` for a complete, runnable configuration (it's the
thing that actually sets a `provider "aws" {}` block -- this directory is
a module and intentionally doesn't configure one itself, so it can be
called from any root with any region/credentials).

### Inputs

| Name | Description | Default |
|---|---|---|
| `bucket_name` | Bucket for inbound/store/outbound/requests | *(required)* |
| `tag_map` | Tags applied to every resource | `{}` |
| `sftp_username` | SFTP username | `pgp-user` |
| `sftp_user_ssh_public_key` | SSH public key for that user | `""` (add one before anyone logs in) |
| `vpc_id` | VPC for the workflow Lambda's ENIs | *(required)* |
| `lambda_subnet_ids` | Subnets in that VPC -- must already route to Vault *and* to S3/Secrets Manager/STS/Transfer/CloudWatch Logs (NAT gateway or VPC endpoints); this module doesn't create that routing | *(required)* |
| `vault_addr` | Vault address reachable from those subnets | *(required)* |
| `vault_aws_auth_mount` | Vault AWS auth mount path | `aws` |
| `vault_aws_auth_role` | Vault role bound to the Lambda's IAM role ARN | *(required)* |
| `vault_kv_mount` | Vault KV v2 mount holding the PGP key | `secret` |
| `vault_pgp_key_path` | Path (in that mount) to the PGP private key secret | *(required)* |

### Outputs

`sftp_endpoint`, `bucket_name`, `public_key_secret_name`, `lambda_role_arn`.

## Deploying

1. `cd pgp/sftp && ./build_lambda.sh` -- vendors `pgpy` and `hvac` (plus
   their own dependencies, including `cryptography`'s compiled extension)
   into `sftp/lambda/` as Lambda-compatible wheels, so the module's
   `archive_file` has something to zip. Re-run this whenever
   `sftp/lambda/requirements.txt` changes; it isn't run automatically by
   `terraform apply`.
2. `terraform apply` (from your own root, or from `examples/basic`).
3. **Vault-side setup (not managed by this module -- talk to whoever owns
   your Vault, if that isn't you):**
   - Enable the AWS auth method, if it isn't already: `vault auth enable aws`
   - Create a role bound to the Lambda's execution role ARN (the
     `lambda_role_arn` output):
     ```
     vault write auth/aws/role/pgp-pipeline-lambda \
       auth_type=iam \
       bound_iam_principal_arns=<lambda_role_arn output> \
       policies=pgp-pipeline-read
     ```
   - Write a policy granting read on the KV path, and the key material
     itself:
     ```
     vault policy write pgp-pipeline-read - <<EOF
     path "secret/data/pgp-pipeline/decrypt-key" {
       capabilities = ["read"]
     }
     EOF

     vault kv put secret/pgp-pipeline/decrypt-key \
       private_key=@private-key.asc \
       passphrase="..."
     ```
4. Populate the PGP **public** key in Secrets Manager (the
   `public_key_secret_name` output) -- it starts as the placeholder
   `REPLACE_ME`:
   ```
   aws secretsmanager put-secret-value \
     --secret-id <public_key_secret_name output> \
     --secret-string file://public-key.asc
   ```
5. Test: `sftp` to the endpoint, `put` a file under `inbound/`, confirm it
   shows up PGP-encrypted under `store/`, then create an empty file with
   the same name under `requests/` and confirm the decrypted file shows
   up under `outbound/`.

## Known limitations / things to double check

- The SFTP server itself stays on a `PUBLIC` endpoint -- only the Lambda
  needs VPC placement to reach Vault. Change this if your security
  posture requires the server itself to be internal too.
- `lambda_subnet_ids`' routing to AWS service endpoints (S3, Secrets
  Manager, STS, Transfer, CloudWatch Logs) is assumed to already exist
  (NAT gateway or VPC endpoints) -- this module doesn't provision it,
  since most organizations' landing-zone VPCs already have one or the
  other and provisioning a redundant NAT gateway here would be expensive,
  silent scope creep.
- `aws_transfer_user` currently has one fixed user (`sftp_username`) with
  fixed folder mappings; it doesn't yet parameterize multiple users or
  per-user `${transfer:UserName}` home directories.
