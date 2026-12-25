# LEARN [TF]: mock_provider fakes every AWS call, so this needs no account
# and creates nothing. Computed values like `id` are random strings, which
# shows whether a value came from the resource or from the variable.
mock_provider "aws" {}

variables {
  state_bucket = "homelab-tfstate-test"
}

run "versioning_follows_the_bucket" {
  assert {
    condition = (
      aws_s3_bucket_versioning.state.bucket == aws_s3_bucket.state.id
    )
    error_message = "Versioning must reference the bucket resource."
  }
}
