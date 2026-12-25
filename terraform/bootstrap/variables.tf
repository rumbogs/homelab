variable "region" {
  description = "AWS region of the state bucket."
  type        = string
  default     = "eu-north-1"
}

variable "state_bucket" {
  description = "Bucket name. Unique across all AWS accounts."
  type        = string
}
