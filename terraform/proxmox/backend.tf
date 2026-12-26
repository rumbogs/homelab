# The bucket and region come from ../backend.local.hcl at init time.
terraform {
  backend "s3" {
    key          = "terraform/proxmox.tfstate"
    use_lockfile = true
    encrypt      = true
  }
}
