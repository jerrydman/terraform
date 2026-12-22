terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

module "pgp_pipeline" {
  source = "../.."

  bucket_name              = var.bucket_name
  tag_map                  = var.tag_map
  sftp_username            = var.sftp_username
  sftp_user_ssh_public_key = var.sftp_user_ssh_public_key

  vpc_id            = var.vpc_id
  lambda_subnet_ids = var.lambda_subnet_ids

  vault_addr           = var.vault_addr
  vault_aws_auth_role  = var.vault_aws_auth_role
  vault_pgp_key_path   = var.vault_pgp_key_path
}
