# LEARN [TF]: this stack creates the bucket that stores its own state, so
# the first apply uses a local state file, which then moves to the bucket.
# The steps are in docs/phases/07-s3-state-bucket.md.
#
# LEARN [TF]: a backend block can't use variables. The bucket name comes
# from backend.local.hcl at init time ("partial configuration").
terraform {
  backend "s3" {
    # TODO(you) [TF]: the path of this stack's state inside the bucket.
    # terraform/proxmox will use the same bucket in phase 08, and two
    # stacks with the same path would share one state. Choose a string
    # with a pattern the next stack can follow.
    key = "terraform/bootstrap.tfstate"

    # LEARN [TF]: while a command holds the state, a <key>.tflock object
    # exists. S3 refuses to create it twice, so a second run stops.
    use_lockfile = true
    encrypt      = true
  }
}
