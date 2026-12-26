# Copy to terraform.tfvars (gitignored).
proxmox_endpoint = "https://192.0.2.10:8006/"
# node_name      = "pve"   # set it if create-token.sh printed another name
vm_address     = "192.0.2.20/24"
gateway        = "192.0.2.1"
dns_servers    = ["192.0.2.1"]
ssh_public_key = "ssh-ed25519 AAAA... you@mac"
