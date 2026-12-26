variable "proxmox_endpoint" {
  description = "Proxmox API URL, like https://192.0.2.10:8006/."
  type        = string
}

variable "node_name" {
  description = "Proxmox node that runs the VM."
  type        = string
  default     = "pve"
}

variable "vm_address" {
  description = "Static address of the VM with its prefix, outside DHCP."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.vm_address))
    error_message = "Use IPv4 CIDR notation, like 192.0.2.20/24."
  }
}

variable "gateway" {
  description = "Default gateway of the LAN."
  type        = string
}

# LEARN [K8S]: not Blocky. It moves into this VM in phase 26, and a node that
# needs its own pod for DNS can't pull that pod's image after a reboot.
variable "dns_servers" {
  description = "DNS servers for the VM."
  type        = list(string)
}

variable "ssh_public_key" {
  description = "Public key that may log in to the VM."
  type        = string
}
