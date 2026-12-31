# Copy to terraform.tfvars (gitignored).
proxmox_endpoint = "https://192.0.2.10:8006/"
# node_name      = "pve"   # set it if create-token.sh printed another name
vm_address     = "192.0.2.20/24"
gateway        = "192.0.2.1"
dns_servers    = ["192.0.2.1"]
ssh_public_key = "ssh-ed25519 AAAA... you@mac"

# Phase 18: two existing LXCs imported read-only to observe drift.
# Match each container's real `pct config <id>` values in your gitignored
# terraform.tfvars (never commit real IDs, hostnames, or LAN IPs).
legacy_containers = {
  example_a = {
    vm_id        = 201
    hostname     = "example-a"
    cores        = 1
    memory_mb    = 512
    disk_size_gb = 4
    ipv4_address = "192.0.2.31/24"
    ipv4_gateway = "192.0.2.1"
    features = {
      nesting = true
    }
  }
  example_b = {
    vm_id        = 202
    hostname     = "example-b"
    cores        = 2
    memory_mb    = 1024
    disk_size_gb = 8
    ipv4_address = "dhcp"
  }
}
