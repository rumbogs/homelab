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

# LEARN [TF SEC]: Proxmox directory mapping IDs attached to the k3s VM as
# virtiofs devices. Host paths are created by root in `setup-virtiofs.sh`, so
# Terraform can attach only pre-approved mappings via `Mapping.Use`.
variable "virtiofs_shares" {
  description = "Proxmox directory mapping IDs exposed to the k3s VM via virtiofs."
  type        = list(string)
  default     = ["hdd-data", "usb-hdd", "usb-music"]

  validation {
    condition     = length(var.virtiofs_shares) <= 8
    error_message = "Proxmox supports at most 8 virtiofs shares per VM."
  }

  validation {
    condition = alltrue([
      for tag in var.virtiofs_shares :
      can(regex("^[A-Za-z][A-Za-z0-9_-]*$", tag))
    ])
    error_message = "Each virtiofs share ID must start with a letter and contain only letters, digits, _ or -."
  }

  validation {
    condition     = length(distinct(var.virtiofs_shares)) == length(var.virtiofs_shares)
    error_message = "Each virtiofs share ID must be unique."
  }
}

# LEARN [TF]: optional() object attributes let each legacy LXC in
# terraform.tfvars specify only what differs from standard Proxmox defaults,
# while keeping real CT IDs, hostnames, and LAN IPs out of the public repo.
variable "legacy_containers" {
  description = "Existing Proxmox LXCs imported read-only to observe drift. Keep real values in gitignored terraform.tfvars."
  type = map(object({
    vm_id         = number
    hostname      = string
    description   = optional(string)
    tags          = optional(list(string))
    unprivileged  = optional(bool, true)
    start_on_boot = optional(bool, true)
    started       = optional(bool, true)
    protection    = optional(bool, false)
    cores         = number
    memory_mb     = number
    swap_mb       = optional(number, 512)
    datastore_id  = optional(string, "local-lvm")
    disk_size_gb  = number
    nic_name      = optional(string, "eth0")
    bridge        = optional(string, "vmbr0")
    firewall      = optional(bool, false)
    vlan_id       = optional(number)
    ipv4_address  = string
    ipv4_gateway  = optional(string)
    ipv6_address  = optional(string)
    ipv6_gateway  = optional(string)
    dns_domain    = optional(string)
    dns_servers   = optional(list(string))
    startup = optional(object({
      order      = optional(number)
      up_delay   = optional(number)
      down_delay = optional(number)
    }))
    features = optional(object({
      fuse    = optional(bool, false)
      keyctl  = optional(bool, false)
      mknod   = optional(bool, false)
      nesting = optional(bool, false)
    }))
  }))
  default = {}

  validation {
    condition = alltrue([
      for ct in values(var.legacy_containers) :
      ct.vm_id >= 100 && ct.vm_id <= 999999999 && floor(ct.vm_id) == ct.vm_id
    ])
    error_message = "Proxmox container IDs must be integers between 100 and 999999999."
  }

  validation {
    condition = (
      length(distinct([for ct in values(var.legacy_containers) : ct.vm_id])) ==
      length(var.legacy_containers)
    )
    error_message = "Each entry in legacy_containers must have a unique vm_id."
  }

  validation {
    condition = alltrue([
      for ct in values(var.legacy_containers) :
      ct.ipv4_address == "dhcp" || can(cidrnetmask(ct.ipv4_address))
    ])
    error_message = "ipv4_address must be \"dhcp\" or IPv4 CIDR notation, like 192.0.2.30/24."
  }
}
