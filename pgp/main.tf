terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

# No `provider "aws" {}` block here -- this directory is a reusable module,
# and modules should take the provider configuration (region, assumed
# role, aliases, ...) from whatever calls them rather than hardcoding
# their own. See examples/basic for a runnable configuration that does
# configure one.

module "kms" {
  source  = "./kms"
  tag_map = var.tag_map
}

module "s3" {
  source      = "./s3"
  bucket_name = var.bucket_name
  kms_key_arn = module.kms.key_arn
}

module "sftp" {
  source                   = "./sftp"
  tag_map                  = var.tag_map
  s3_bucket_id             = module.s3.bucket_id
  s3_bucket_arn            = module.s3.bucket_arn
  kms_key_arn              = module.kms.key_arn
  sftp_username            = var.sftp_username
  sftp_user_ssh_public_key = var.sftp_user_ssh_public_key
  vpc_id                   = var.vpc_id
  lambda_subnet_ids        = var.lambda_subnet_ids
  vault_addr               = var.vault_addr
  vault_aws_auth_mount     = var.vault_aws_auth_mount
  vault_aws_auth_role      = var.vault_aws_auth_role
  vault_kv_mount           = var.vault_kv_mount
  vault_pgp_key_path       = var.vault_pgp_key_path
}
