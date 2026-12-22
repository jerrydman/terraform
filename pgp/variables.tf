variable "bucket_name" {
  description = "Globally-unique S3 bucket name for the pipeline (inbound/store/outbound/requests)"
  type        = string
}

variable "tag_map" {
  description = "Tags applied to every resource"
  type        = map(string)
  default     = {}
}

variable "sftp_username" {
  description = "Transfer Family (SFTP) username allowed to use the pipeline"
  type        = string
  default     = "pgp-user"
}

variable "sftp_user_ssh_public_key" {
  description = "SSH public key for sftp_username. Leave blank to create the user without one -- you'll need to add a key before anyone can log in."
  type        = string
  default     = ""
}

variable "vpc_id" {
  description = "VPC the workflow Lambda's ENIs are placed in -- it needs network access to Vault, which has no public endpoint"
  type        = string
}

variable "lambda_subnet_ids" {
  description = "Subnet IDs (in vpc_id) for the workflow Lambda. These subnets must already route to both Vault and the AWS service endpoints the Lambda calls (S3, Secrets Manager, STS, Transfer, CloudWatch Logs) -- via NAT gateway or VPC endpoints. This module does not create that routing."
  type        = list(string)
}

variable "vault_addr" {
  description = "Vault address reachable from lambda_subnet_ids, e.g. https://vault.internal.example.com:8200"
  type        = string
}

variable "vault_aws_auth_mount" {
  description = "Mount path of Vault's AWS auth method"
  type        = string
  default     = "aws"
}

variable "vault_aws_auth_role" {
  description = "Name of the Vault role (under the AWS auth mount) bound to the workflow Lambda's IAM role ARN -- see README.md for the Vault-side setup this depends on"
  type        = string
}

variable "vault_kv_mount" {
  description = "Mount path of the Vault KV v2 secrets engine holding the PGP private key"
  type        = string
  default     = "secret"
}

variable "vault_pgp_key_path" {
  description = "Path (within vault_kv_mount) to the secret holding the PGP private key -- expected fields: private_key (ASCII-armored), passphrase (optional)"
  type        = string
}
