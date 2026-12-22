variable "aws_region" {
  description = "Region to deploy into"
  type        = string
  default     = "us-east-2"
}

variable "bucket_name" {
  type = string
}

variable "tag_map" {
  type    = map(string)
  default = {}
}

variable "sftp_username" {
  type    = string
  default = "pgp-user"
}

variable "sftp_user_ssh_public_key" {
  type    = string
  default = ""
}

variable "vpc_id" {
  type = string
}

variable "lambda_subnet_ids" {
  type = list(string)
}

variable "vault_addr" {
  type = string
}

variable "vault_aws_auth_role" {
  type = string
}

variable "vault_pgp_key_path" {
  type = string
}
