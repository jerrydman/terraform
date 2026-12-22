## IAM role Transfer Family assumes on behalf of the SFTP user while
## they're connected, scoped to this bucket only.
resource "aws_iam_role" "user_role" {
  name = "transfer-pgp-user-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Action = "sts:AssumeRole",
      Effect = "Allow",
      Principal = {
        Service = "transfer.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_policy" "user_policy" {
  name        = "transfer-pgp-user-policy"
  description = "Lets the SFTP user list/read/write/delete inside the pipeline bucket"

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect   = "Allow",
        Action   = ["s3:ListBucket"],
        Resource = [var.s3_bucket_arn]
      },
      {
        Effect   = "Allow",
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
        Resource = ["${var.s3_bucket_arn}/*"]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "user_policy_attach" {
  role       = aws_iam_role.user_role.name
  policy_arn = aws_iam_policy.user_policy.arn
}

## IAM role AWS Transfer Family assumes to run the workflow step (i.e. to
## invoke the routing Lambda below).
resource "aws_iam_role" "workflow_execution" {
  name = "transfer-pgp-workflow-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Action = "sts:AssumeRole",
      Effect = "Allow",
      Principal = {
        Service = "transfer.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_policy" "workflow_execution_policy" {
  name        = "transfer-pgp-workflow-policy"
  description = "Lets Transfer Family invoke the pgp-route Lambda for every upload"

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect   = "Allow",
        Action   = ["lambda:InvokeFunction"],
        Resource = [aws_lambda_function.pgp_workflow.arn]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "workflow_execution_attach" {
  role       = aws_iam_role.workflow_execution.name
  policy_arn = aws_iam_policy.workflow_execution_policy.arn
}

## Create SFTP server
resource "aws_transfer_server" "transfer_server" {
  identity_provider_type = "SERVICE_MANAGED"
  protocols              = ["SFTP"]

  endpoint_type = "PUBLIC"
  domain        = "S3"

  # Run the pgp-route workflow on every file dropped by SFTP, whichever
  # folder it lands in -- the Lambda itself decides what to do based on
  # the key prefix (see lambda/pgp_workflow.py).
  workflow_details {
    on_upload {
      execution_role = aws_iam_role.workflow_execution.arn
      workflow_id    = aws_transfer_workflow.pgp_workflow.id
    }
  }

  tags = var.tag_map
}

## One user, three folders:
##   /inbound   -- drop a plaintext file here to have it PGP-encrypted
##                 and moved into storage.
##   /requests  -- drop an empty file here named like a stored file
##                 (e.g. "report.csv") to request it decrypted.
##   /outbound  -- the decrypted file shows up here a moment later;
##                 download it from here over the same SFTP connection.
resource "aws_transfer_user" "pgp_user" {
  server_id = aws_transfer_server.transfer_server.id
  user_name = var.sftp_username
  role      = aws_iam_role.user_role.arn

  home_directory_type = "LOGICAL"

  home_directory_mappings {
    entry  = "/inbound"
    target = "/${var.s3_bucket_id}/inbound"
  }
  home_directory_mappings {
    entry  = "/requests"
    target = "/${var.s3_bucket_id}/requests"
  }
  home_directory_mappings {
    entry  = "/outbound"
    target = "/${var.s3_bucket_id}/outbound"
  }

  tags = var.tag_map
}

resource "aws_transfer_ssh_key" "pgp_user_key" {
  count     = var.sftp_user_ssh_public_key != "" ? 1 : 0
  server_id = aws_transfer_server.transfer_server.id
  user_name = aws_transfer_user.pgp_user.user_name
  body      = var.sftp_user_ssh_public_key
}

## The PGP *public* key, used only to encrypt inbound submissions. Public
## keys aren't sensitive, so this lives in Secrets Manager (for easy
## rotation) rather than Vault -- the private key is the one that matters,
## and that one never touches AWS at all; see lambda/pgp_workflow.py and
## the Vault setup in pgp/README.md.
resource "aws_secretsmanager_secret" "pgp_public_key" {
  name        = "pgp-pipeline/public-key"
  description = "ASCII-armored PGP public key used to encrypt inbound submissions. Populate manually -- see README."
  kms_key_id  = var.kms_key_arn
}

resource "aws_secretsmanager_secret_version" "pgp_public_key_placeholder" {
  secret_id     = aws_secretsmanager_secret.pgp_public_key.id
  secret_string = "REPLACE_ME"

  lifecycle {
    ignore_changes = [secret_string]
  }
}

## Workflow: a single CUSTOM step that hands every upload to
## pgp_workflow.lambda_handler, which routes on the object's key prefix
## (inbound/ -> encrypt, requests/ -> decrypt, anything else -> no-op).
## There's no DECRYPT or ENCRYPT predefined step type in Transfer Family
## workflows (only COPY/CUSTOM/TAG/DELETE/DECRYPT exist, and DECRYPT only
## runs PGP in the opposite direction from what this pipeline needs), so
## both directions are hand-rolled here.
resource "aws_transfer_workflow" "pgp_workflow" {
  description = "Route SFTP uploads: encrypt inbound submissions for storage, decrypt stored files on request"

  steps {
    type = "CUSTOM"
    custom_step_details {
      name                 = "pgp-route"
      target               = aws_lambda_function.pgp_workflow.arn
      source_file_location = "$${original.file}"
      timeout_seconds      = 60
    }
  }

  tags = var.tag_map
}
