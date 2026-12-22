output "key_arn" {
  description = "ARN of the KMS key used to encrypt the PGP pipeline bucket"
  value       = aws_kms_key.key.arn
}

output "key_id" {
  description = "ID of the KMS key used to encrypt the PGP pipeline bucket"
  value       = aws_kms_key.key.key_id
}
