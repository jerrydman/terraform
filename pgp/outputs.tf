output "sftp_endpoint" {
  description = "Hostname to point your SFTP client at"
  value       = module.sftp.server_endpoint
}

output "bucket_name" {
  description = "Bucket holding inbound/, store/, outbound/, and requests/"
  value       = module.s3.bucket_id
}

output "public_key_secret_name" {
  description = "Secrets Manager secret to populate with your PGP public key before testing an upload"
  value       = module.sftp.public_key_secret_name
}

output "lambda_role_arn" {
  description = "Give this ARN to whoever configures Vault's AWS auth method -- see README.md"
  value       = module.sftp.lambda_role_arn
}
