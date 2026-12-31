# LEARN [TF]: declarative `import` blocks (Terraform 1.5+, `for_each` in 1.7+)
# live in git, are reviewed in PRs, and show up in `terraform plan` BEFORE any
# state changes happen — unlike the old imperative `terraform import` command.
import {
  for_each = var.legacy_containers
  to       = proxmox_virtual_environment_container.legacy[each.key]

  # TODO(you) [TF]: the `bpg/proxmox` import ID for an LXC container.
  # A bare VMID is not globally unique across a Proxmox cluster, so the
  # provider requires `<node_name>/<vm_id>` built from `var.node_name` and
  # `each.value.vm_id`.
  id = "${var.node_name}/${each.value.vm_id}"
}

resource "proxmox_virtual_environment_container" "legacy" {
  for_each = var.legacy_containers

  node_name     = var.node_name
  vm_id         = each.value.vm_id
  description   = each.value.description
  tags          = each.value.tags
  unprivileged  = each.value.unprivileged
  start_on_boot = each.value.start_on_boot
  started       = each.value.started
  protection    = each.value.protection

  # LEARN [TF SEC]: defense in depth. Even before Proxmox's read-only ACL
  # rejects a destructive API call, `prevent_destroy` makes Terraform refuse
  # any plan that would destroy or replace (`-/+`) a legacy container.
  lifecycle {
    prevent_destroy = true

    # TODO(you) [TF]: attributes Terraform should ignore when comparing imported
    # legacy containers against live Proxmox state.
    # Proxmox does not retain `operating_system.template_file_id` after creation
    # (so comparing `operating_system` triggers false replacement), and legacy
    # containers may also have unmodeled `console`, `mount_point`, or
    # `initialization[0].user_account` state.
    # Choose one:
    #   all                                                            hides ALL drift (defeats the point of importing)
    #   []                                                             ignores nothing (causes false operating_system drift/replace)
    #   [operating_system, console, mount_point, initialization[0].user_account]
    #                                                                  ignores only unmodeled create-time fields while still tracking CPU, RAM, disk, network, features, and boot flags
    ignore_changes = [operating_system, console, mount_point, initialization[0].user_account]
  }

  # bpg/proxmox 0.127.0 omits `cpu` on import when cores is 0 (unlimited) or 1
  # (with default arch/limit/units), so match that to avoid a false update
  # (403 under PVEAuditor). Trade-off: live drift between 1 core and unlimited
  # is not surfaced by this resource.
  dynamic "cpu" {
    for_each = contains([0, 1], each.value.cores) ? [] : [each.value.cores]
    content {
      cores = cpu.value
    }
  }

  # bpg/proxmox 0.127.0 omits `memory` on import when dedicated = 512 and swap = 0.
  dynamic "memory" {
    for_each = each.value.memory_mb == 512 && each.value.swap_mb == 0 ? [] : [1]
    content {
      dedicated = each.value.memory_mb
      swap      = each.value.swap_mb
    }
  }

  disk {
    datastore_id = each.value.datastore_id
    size         = each.value.disk_size_gb
  }

  dynamic "startup" {
    for_each = (
      each.value.startup != null && (
        each.value.startup.order != null ||
        each.value.startup.up_delay != null ||
        each.value.startup.down_delay != null
      )
    ) ? [each.value.startup] : []
    content {
      order      = startup.value.order
      up_delay   = startup.value.up_delay
      down_delay = startup.value.down_delay
    }
  }

  dynamic "features" {
    for_each = (
      each.value.features != null && (
        each.value.features.fuse ||
        each.value.features.keyctl ||
        each.value.features.mknod ||
        each.value.features.nesting
      )
    ) ? [each.value.features] : []
    content {
      fuse    = features.value.fuse
      keyctl  = features.value.keyctl
      mknod   = features.value.mknod
      nesting = features.value.nesting
    }
  }

  network_interface {
    name     = each.value.nic_name
    bridge   = each.value.bridge
    firewall = each.value.firewall
    vlan_id  = each.value.vlan_id
  }

  initialization {
    hostname = each.value.hostname

    dynamic "dns" {
      for_each = (
        (each.value.dns_domain != null && each.value.dns_domain != "") ||
        (each.value.dns_servers != null && length(each.value.dns_servers) > 0)
      ) ? [1] : []
      content {
        domain  = each.value.dns_domain != "" ? each.value.dns_domain : null
        servers = each.value.dns_servers != null && length(each.value.dns_servers) > 0 ? each.value.dns_servers : null
      }
    }

    ip_config {
      ipv4 {
        address = each.value.ipv4_address
        gateway = each.value.ipv4_gateway != "" ? each.value.ipv4_gateway : null
      }

      dynamic "ipv6" {
        for_each = (
          (each.value.ipv6_address != null && each.value.ipv6_address != "") ||
          (each.value.ipv6_gateway != null && each.value.ipv6_gateway != "")
        ) ? [1] : []
        content {
          address = each.value.ipv6_address != "" ? each.value.ipv6_address : null
          gateway = each.value.ipv6_gateway != "" ? each.value.ipv6_gateway : null
        }
      }
    }
  }
}
