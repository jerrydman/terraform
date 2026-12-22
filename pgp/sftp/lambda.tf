## The routing Lambda itself (see lambda/pgp_workflow.py for the logic).
## Run sftp/build_lambda.sh before `terraform apply` to vendor pgpy/hvac
## into lambda/ -- archive_file just zips whatever's sitting there.

data "archive_file" "pgp_workflow" {
  type        = "zip"
  source_dir  = "${path.module}/lambda"
  output_path = "${path.module}/build/pgp_workflow.zip"
  excludes    = ["requirements.txt", ".gitignore"]
}

## Lambda needs to reach Vault, which has no public endpoint -- so it runs
## inside your VPC. No ingress is needed (Transfer Family invokes it over
## the Lambda API, not by connecting to the ENI directly), just egress to
## Vault and to the AWS service endpoints below.
resource "aws_security_group" "pgp_workflow_lambda" {
  name        = "transfer-pgp-workflow-lambda"
  description = "Egress-only SG for the pgp-route Lambda (needs to reach Vault + AWS service endpoints)"
  vpc_id      = var.vpc_id

  egress {
    description = "All outbound -- Vault's address/port varies by environment"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = var.tag_map
}

resource "aws_iam_role" "pgp_workflow_lambda" {
  name = "transfer-pgp-workflow-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Action = "sts:AssumeRole",
      Effect = "Allow",
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
}

# Required for any VPC-attached Lambda to create/manage the ENIs it runs
# on -- unrelated to what the function itself does.
resource "aws_iam_role_policy_attachment" "pgp_workflow_lambda_vpc" {
  role       = aws_iam_role.pgp_workflow_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_iam_role_policy" "pgp_workflow_lambda" {
  name = "transfer-pgp-workflow-lambda-policy"
  role = aws_iam_role.pgp_workflow_lambda.id

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect   = "Allow",
        Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"],
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        # get on inbound/store/requests, put on store/outbound, delete on
        # inbound/requests after processing -- every verb is needed
        # somewhere, so this is scoped to the whole bucket rather than
        # trying to split it per-prefix.
        Effect   = "Allow",
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
        Resource = ["${var.s3_bucket_arn}/*"]
      },
      {
        Effect   = "Allow",
        Action   = ["secretsmanager:GetSecretValue"],
        Resource = [aws_secretsmanager_secret.pgp_public_key.arn]
      },
      {
        Effect   = "Allow",
        Action   = ["kms:Decrypt"],
        Resource = [var.kms_key_arn]
      },
      {
        # Required for the function to report step SUCCESS/FAILURE back
        # to Transfer Family -- without this the step just times out.
        Effect   = "Allow",
        Action   = ["transfer:SendWorkflowStepState"],
        Resource = [aws_transfer_workflow.pgp_workflow.arn]
      }
      # No Secrets Manager / Vault *credential* permission is needed for
      # the private key: Vault auth happens via sts:GetCallerIdentity,
      # which every principal can call regardless of its own IAM policy.
      # Vault itself is what decides whether this role is allowed in.
    ]
  })
}

resource "aws_lambda_function" "pgp_workflow" {
  function_name = "transfer-pgp-workflow"
  role          = aws_iam_role.pgp_workflow_lambda.arn
  handler       = "pgp_workflow.lambda_handler"
  runtime       = "python3.12"
  architectures = ["x86_64"]
  timeout       = 30

  filename         = data.archive_file.pgp_workflow.output_path
  source_code_hash = data.archive_file.pgp_workflow.output_base64sha256

  vpc_config {
    subnet_ids         = var.lambda_subnet_ids
    security_group_ids = [aws_security_group.pgp_workflow_lambda.id]
  }

  environment {
    variables = {
      PUBLIC_KEY_SECRET_ARN = aws_secretsmanager_secret.pgp_public_key.arn
      VAULT_ADDR             = var.vault_addr
      VAULT_AWS_AUTH_MOUNT   = var.vault_aws_auth_mount
      VAULT_AWS_AUTH_ROLE    = var.vault_aws_auth_role
      VAULT_KV_MOUNT         = var.vault_kv_mount
      VAULT_PGP_KEY_PATH     = var.vault_pgp_key_path
    }
  }

  tags = var.tag_map
}

resource "aws_cloudwatch_log_group" "pgp_workflow" {
  name              = "/aws/lambda/${aws_lambda_function.pgp_workflow.function_name}"
  retention_in_days = 30
  tags              = var.tag_map
}
