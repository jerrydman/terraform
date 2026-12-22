variable "bucket_name" {
  description = "Bucket to store data for SFTP Server"
}

variable "kms_key_arn" {
  description = "ARN of the KMS key used to encrypt bucket contents at rest"
}
