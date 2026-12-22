output "bucket_id" {
  description = "Name (ID) of the SFTP/PGP pipeline bucket"
  value       = aws_s3_bucket.sftp_bucket.id
}

output "bucket_arn" {
  description = "ARN of the SFTP/PGP pipeline bucket"
  value       = aws_s3_bucket.sftp_bucket.arn
}
