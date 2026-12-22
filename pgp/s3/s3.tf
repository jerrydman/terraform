## Create S3 Bucket
resource "aws_s3_bucket" "sftp_bucket" {
  bucket = var.bucket_name
}

resource "aws_s3_bucket_server_side_encryption_configuration" "sftp_bucket_sse" {
  bucket = aws_s3_bucket.sftp_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.kms_key_arn
      sse_algorithm     = "aws:kms"
    }
  }
}

resource "aws_s3_bucket_versioning" "versioning_example" {
  bucket = aws_s3_bucket.sftp_bucket.id
  versioning_configuration {
    status = "Enabled"
  }
}

# This bucket holds both the PGP-encrypted uploads and the decrypted
# output, so it should never be reachable directly from the internet --
# access goes through the SFTP server (and its IAM roles) only.
resource "aws_s3_bucket_public_access_block" "sftp_bucket" {
  bucket = aws_s3_bucket.sftp_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
