terraform {
  # 1.15 is the first version whose S3 backend reads `aws login` sessions.
  required_version = ">= 1.15"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # TODO(you) [TF]: which provider releases may this stack use? Major
      # versions rename and remove arguments, minor ones add features.
      # 6.23 is the first one that reads `aws login` sessions. Pick one of
      # these and be ready to defend it:
      #   ">= 6.23"    6.23 or anything later, including 7.x
      #   "~> 6.23"    6.23 or any later 6.x, never 7.0
      #   "~> 6.23.0"  only 6.23.x patches
      #   "6.75.0"     exactly this one
      # LEARN [TF]: `terraform init` records the exact version it picked in
      # .terraform.lock.hcl. Commit that file, like package-lock.json.
      version = ">= 6.23"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      project = "homelab"
      stack   = "bootstrap"
    }
  }
}
