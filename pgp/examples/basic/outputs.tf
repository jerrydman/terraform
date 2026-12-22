output "sftp_endpoint" {
  value = module.pgp_pipeline.sftp_endpoint
}

output "bucket_name" {
  value = module.pgp_pipeline.bucket_name
}

output "public_key_secret_name" {
  value = module.pgp_pipeline.public_key_secret_name
}

output "lambda_role_arn" {
  description = "Give this to whoever configures Vault's AWS auth method"
  value       = module.pgp_pipeline.lambda_role_arn
}
