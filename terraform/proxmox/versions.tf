terraform {
  required_version = ">= 1.15"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # LEARN [TF]: before 1.0, a minor version may break things, so this
      # allows only 0.127.x patches.
      version = "~> 0.127.0"
    }
  }
}

# LEARN [SEC]: the token comes from PROXMOX_VE_API_TOKEN, so it's never in a
# file. `insecure` skips the certificate check, because Proxmox signs its own.
# The traffic is still encrypted, but a machine on the LAN could pretend to
# be the server and read the token. That's one more reason to limit it.
provider "proxmox" {
  endpoint = var.proxmox_endpoint
  insecure = true
}
