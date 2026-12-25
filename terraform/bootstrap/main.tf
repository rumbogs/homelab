resource "aws_s3_bucket" "state" {
  bucket = var.state_bucket

  # LEARN [TF]: while this block is here, any plan that would delete the
  # bucket fails. It guards against Terraform only, not the AWS console.
  lifecycle {
    prevent_destroy = true
  }
}

# LEARN [SEC]: state holds secrets in plain text. S3 encrypts new objects
# by default (SSE-S3), but anyone allowed to read the object gets it
# decrypted. Access control is what protects it.
resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Every state write keeps the previous version, so a bad one can be undone.
resource "aws_s3_bucket_versioning" "state" {
  # TODO(you) [TF]: the bucket this applies to. There are two ways to get
  # its name here:
  #   var.state_bucket         the string you typed in terraform.tfvars
  #   aws_s3_bucket.state.id   the name, read from the resource above
  # The blocks around this one use the second. Say why before you copy it:
  # Terraform creates unrelated resources in parallel, and it learns what
  # is related from references. What could the first one break, and when?
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket     = aws_s3_bucket.state.id
  depends_on = [aws_s3_bucket_versioning.state]

  rule {
    id     = "expire-old-versions"
    status = "Enabled"
    filter {}

    noncurrent_version_expiration {
      # TODO(you) [TF]: how many days to keep a replaced state version.
      # No right answer, only a trade-off: a state file is a few hundred
      # KB, so storage is nearly free, but old versions hold old secrets.
      # How long could a broken state go unnoticed here?
      noncurrent_days = 30
    }
  }
}
