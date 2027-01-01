# LEARN [TF]: a dated image with a checksum. "latest" would give a different
# VM each time, and nobody would notice a tampered file.
# "generic" and not "genericcloud": the cloud kernel has no GPU drivers, and
# the iGPU moves into this VM in phase 58.
resource "proxmox_download_file" "debian" {
  node_name          = var.node_name
  datastore_id       = "local"
  content_type       = "import"
  file_name          = "debian-13-generic-amd64-20261217-2695.qcow2"
  url                = "https://cloud.debian.org/images/cloud/trixie/20261217-2695/debian-13-generic-amd64-20261217-2695.qcow2"
  checksum_algorithm = "sha512"
  checksum           = "9f1a8c1fbca490070086a4c815400a9e6da6815aabe14cc855f295177feb51b4d24eb88beeafcd8979231f7b0571b03cea264aa4a1c4eb8e18fcbcf8fb953c96"

  # The checksum pins the file, so don't compare its size with the URL on
  # every plan. Debian removes old builds from there.
  overwrite = false
}

resource "proxmox_virtual_environment_vm" "k3s" {
  name        = "k3s"
  description = "Managed by Terraform"
  node_name   = var.node_name
  vm_id       = 120
  pool_id     = "terraform"
  on_boot     = true
  machine     = "q35"

  # The guest agent isn't installed, so don't wait for it on destroy.
  stop_on_destroy = true

  # LEARN [TF]: once workloads store state on the VM disk (starting with ntfy
  # in phase 13), prevent_destroy blocks any Terraform plan that would replace
  # or destroy the VM by accident.
  lifecycle {
    prevent_destroy = true
  }

  cpu {
    cores = 4
    # The VM sees the real CPU. Fine with one host: "host" only gets in the
    # way when VMs move between different CPUs.
    type = "host"
  }

  memory {
    # TODO(you) [K8S]: memory for the VM, in MB (1 GB = 1024).
    # The host has 32 GB. The containers use about 5 GB in total now, but
    # their limits add up to 33 GB. The rest of "used" is Proxmox itself,
    # about 2 GB. "Free" RAM isn't wasted: Linux caches files in it.
    # In the VM: k3s needs about 1.5 GB, monitoring (phase 23) about 3 GB,
    # and Immich, Nextcloud and Jellyfin move in after phase 21.
    # The VM keeps what it has touched, so the host won't get it back.
    # Changing the number later costs one VM reboot. Choose a number and say
    # what happens on the host if it's too high, and in the VM if too low.
    # The test accepts 4096 to 20480.
    dedicated = 10240
  }

  # LEARN [TF]: the disk is thin, so it only takes the space that's written.
  # It can grow later but never shrink. `import_from` is only read when the VM
  # is created: a new image changes nothing until the VM is replaced.
  scsi_hardware = "virtio-scsi-single"
  disk {
    datastore_id = "local-lvm"
    import_from  = proxmox_download_file.debian.id
    interface    = "scsi0"
    size         = 80
    discard      = "on"
    iothread     = true
    ssd          = true
  }

  network_device {
    bridge = "vmbr0"
  }

  operating_system {
    type = "l26"
  }

  # Debian cloud images log their boot to a serial console.
  serial_device {}

  # LEARN [TF SEC]: virtiofs exposes pre-approved Proxmox directory mappings to
  # VM 120 without copying host data onto the 80 GB VM disk. Rebuilding VM 120
  # never touches host files. `expose_acl = true` preserves Nextcloud POSIX ACLs
  # and implies `expose_xattr = true` (set explicitly to match bpg/proxmox readback).
  dynamic "virtiofs" {
    for_each = var.virtiofs_shares
    content {
      mapping      = virtiofs.value
      expose_acl   = true
      expose_xattr = true

      # TODO(you) [TF]: guest caching policy for virtiofs shares while legacy
      # LXCs on the Proxmox host are still running and writing to these same
      # host directories. Choose one:
      #   "always"    guest caches file data and directory entries indefinitely;
      #               requires exclusive VM access (stale reads/corruption if host writes)
      #   "metadata"  caches directory listings and metadata, not file data;
      #               still requires exclusive VM access
      #   "auto"      close-to-open consistency with ~1s metadata cache (like NFS);
      #               can briefly serve stale metadata while host LXCs write
      #   "never"     disables guest caching so every read goes to virtiofsd;
      #               required by virtiofsd when processes outside the VM still
      #               modify the shared directories
      # Once legacy LXCs are retired in phase 60, this can be relaxed.
      cache = "never"
    }
  }

  # LEARN [TF]: cloud-init. Proxmox attaches a small disk with these values,
  # and the image reads it on first boot. It creates the user, the key and
  # the network. Everything after that is Ansible's job.
  initialization {
    datastore_id = "local-lvm"

    dns {
      servers = var.dns_servers
    }

    ip_config {
      ipv4 {
        address = var.vm_address
        gateway = var.gateway
      }
    }

    user_account {
      username = "debian"
      keys     = [var.ssh_public_key]
    }
  }
}
