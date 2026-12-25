output "state_bucket" {
  description = "Goes in ../backend.local.hcl."
  value       = aws_s3_bucket.state.id
}
