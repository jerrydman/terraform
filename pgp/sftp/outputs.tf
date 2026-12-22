output "server_id" {
  description = "Transfer Family server ID"
  value       = aws_transfer_server.transfer_server.id
}

output "server_endpoint" {
  description = "Hostname to point an SFTP client at"
  value       = aws_transfer_server.transfer_server.endpoint
}

output "public_key_secret_name" {
  description = "Secrets Manager secret to populate with your PGP public key before testing an upload"
  value       = aws_secretsmanager_secret.pgp_public_key.name
}

output "lambda_role_arn" {
  description = "Give this ARN to whoever configures Vault's AWS auth method -- it's what vault_aws_auth_role must trust (bound_iam_principal_arns)"
  value       = aws_iam_role.pgp_workflow_lambda.arn
}
