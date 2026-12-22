variable "tag_map" {
  description = "Tags"
}

variable "s3_bucket_id" {
  description = "Name (ID) of the S3 bucket for inbound/store/outbound/requests"
}

variable "s3_bucket_arn" {
  description = "ARN of the S3 bucket for inbound/store/outbound/requests"
}

variable "kms_key_arn" {
  description = "ARN of the KMS key protecting the bucket -- the workflow Lambda needs kms:Decrypt on it to read bucket contents and Secrets Manager values encrypted with it"
}

variable "sftp_username" {
  description = "Transfer Family (SFTP) username allowed to use the pipeline"
  default     = "pgp-user"
}

variable "sftp_user_ssh_public_key" {
  description = "SSH public key for sftp_username. Leave blank to create the user without one -- you'll need to add a key before anyone can log in."
  default     = ""
}

variable "vpc_id" {
  description = "VPC the workflow Lambda's ENIs are placed in -- it needs network access to Vault, which doesn't have a public endpoint"
}

variable "lambda_subnet_ids" {
  description = "Subnet IDs (in vpc_id) for the workflow Lambda. These subnets must already have a route to both Vault and the AWS service endpoints this Lambda calls (S3, Secrets Manager, STS, Transfer, CloudWatch Logs) -- via NAT gateway or VPC interface/gateway endpoints. This module does not create that routing."
  type        = list(string)
}

variable "vault_addr" {
  description = "Vault address reachable from lambda_subnet_ids, e.g. https://vault.internal.example.com:8200"
}

variable "vault_aws_auth_mount" {
  description = "Mount path of Vault's AWS auth method"
  default     = "aws"
}

variable "vault_aws_auth_role" {
  description = "Name of the Vault role (under the AWS auth mount) bound to this Lambda's IAM role ARN -- see pgp/README.md for the Vault-side setup. Vault must already trust this function's role ARN before it can authenticate."
}

variable "vault_kv_mount" {
  description = "Mount path of the Vault KV v2 secrets engine holding the PGP private key"
  default     = "secret"
}

variable "vault_pgp_key_path" {
  description = "Path (within vault_kv_mount) to the secret holding the PGP private key -- expected fields: private_key (ASCII-armored), passphrase (optional)"
}
