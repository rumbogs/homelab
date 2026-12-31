# Runs without a server: every Proxmox call is faked.
mock_provider "proxmox" {
  mock_resource "proxmox_download_file" {
    defaults = {
      id = "local:import/debian.qcow2"
    }
  }
}

# LEARN [TF]: Terraform refuses `import` blocks against a bare `mock_provider`;
# `override_resource` mocks the imported resource's target state during tests.
override_resource {
  target = proxmox_virtual_environment_container.legacy
}

variables {
  proxmox_endpoint = "https://192.0.2.10:8006/"
  vm_address       = "192.0.2.20/24"
  gateway          = "192.0.2.1"
  dns_servers      = ["192.0.2.1"]
  ssh_public_key   = "ssh-ed25519 AAAAexample test"
  legacy_containers = {
    example_a = {
      vm_id        = 201
      hostname     = "example-a"
      cores        = 1
      memory_mb    = 512
      swap_mb      = 0
      disk_size_gb = 4
      ipv4_address = "192.0.2.31/24"
      ipv4_gateway = "192.0.2.1"
      ipv6_address = ""
      dns_domain   = ""
      dns_servers  = []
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
      ipv4_gateway = ""
      ipv6_address = "2001:db8::2/64"
      ipv6_gateway = "2001:db8::1"
      dns_domain   = "example.internal"
      dns_servers  = ["192.0.2.1"]
      features     = {}
      startup = {
        order    = 1
        up_delay = 30
      }
    }
  }
}

run "legacy_containers_plan_cleanly" {
  command = plan

  assert {
    condition     = length(proxmox_virtual_environment_container.legacy) == 2
    error_message = "Expected two legacy containers in the import map."
  }

  assert {
    condition     = proxmox_virtual_environment_container.legacy["example_a"].vm_id == 201
    error_message = "example_a must keep its configured vm_id."
  }

  assert {
    condition     = proxmox_virtual_environment_container.legacy["example_a"].unprivileged == true
    error_message = "Legacy containers should default to unprivileged = true unless overridden."
  }

  assert {
    condition     = length(proxmox_virtual_environment_container.legacy["example_a"].cpu) == 0
    error_message = "cores = 1 must omit the cpu block to match bpg/proxmox import behavior."
  }

  assert {
    condition     = length(proxmox_virtual_environment_container.legacy["example_b"].cpu) == 1
    error_message = "cores > 1 must emit a cpu block."
  }

  assert {
    condition     = length(proxmox_virtual_environment_container.legacy["example_a"].memory) == 0
    error_message = "memory_mb = 512 with swap_mb = 0 must omit the memory block to match bpg/proxmox import behavior."
  }

  assert {
    condition     = length(proxmox_virtual_environment_container.legacy["example_b"].memory) == 1
    error_message = "Non-default memory/swap must emit a memory block."
  }

  assert {
    condition     = length(proxmox_virtual_environment_container.legacy["example_a"].initialization[0].dns) == 0
    error_message = "Empty dns_domain and dns_servers must omit the dns block."
  }

  assert {
    condition     = length(proxmox_virtual_environment_container.legacy["example_a"].initialization[0].ip_config[0].ipv6) == 0
    error_message = "Empty ipv6_address must omit the ipv6 block."
  }

  assert {
    condition     = proxmox_virtual_environment_container.legacy["example_a"].features[0].nesting == true
    error_message = "Optional features block must pass through nesting = true."
  }

  assert {
    condition     = proxmox_virtual_environment_container.legacy["example_b"].initialization[0].ip_config[0].ipv4[0].address == "dhcp" && proxmox_virtual_environment_container.legacy["example_b"].initialization[0].ip_config[0].ipv4[0].gateway == null
    error_message = "DHCP containers must pass address = \"dhcp\" and normalize empty ipv4_gateway to null."
  }

  assert {
    condition     = length(proxmox_virtual_environment_container.legacy["example_b"].features) == 0
    error_message = "All-false features = {} must omit the features block."
  }

  assert {
    condition     = proxmox_virtual_environment_container.legacy["example_b"].initialization[0].dns[0].domain == "example.internal"
    error_message = "Populated dns settings must pass through to initialization.dns."
  }

  assert {
    condition     = proxmox_virtual_environment_container.legacy["example_b"].initialization[0].ip_config[0].ipv6[0].gateway == "2001:db8::1"
    error_message = "Static IPv6 gateway must pass through to ip_config.ipv6.gateway."
  }

  assert {
    condition     = proxmox_virtual_environment_container.legacy["example_b"].startup[0].order == 1 && proxmox_virtual_environment_container.legacy["example_b"].startup[0].up_delay == 30
    error_message = "Optional startup settings must pass through to the startup block."
  }
}

run "unlimited_cores_omits_cpu_block" {
  command = plan

  variables {
    legacy_containers = {
      unlimited = {
        vm_id        = 203
        hostname     = "unlimited"
        cores        = 0
        memory_mb    = 1024
        disk_size_gb = 8
        ipv4_address = "dhcp"
      }
    }
  }

  assert {
    condition     = length(proxmox_virtual_environment_container.legacy["unlimited"].cpu) == 0
    error_message = "cores = 0 (unlimited) must omit the cpu block to match bpg/proxmox import behavior."
  }
}

run "rejects_non_integer_vm_id" {
  command = plan

  variables {
    legacy_containers = {
      bad_float = {
        vm_id        = 201.5
        hostname     = "bad-float"
        cores        = 1
        memory_mb    = 512
        disk_size_gb = 4
        ipv4_address = "dhcp"
      }
    }
  }

  expect_failures = [var.legacy_containers]
}

run "rejects_duplicate_vm_id" {
  command = plan

  variables {
    legacy_containers = {
      first = {
        vm_id        = 201
        hostname     = "first"
        cores        = 1
        memory_mb    = 512
        disk_size_gb = 4
        ipv4_address = "dhcp"
      }
      second = {
        vm_id        = 201
        hostname     = "second"
        cores        = 1
        memory_mb    = 512
        disk_size_gb = 4
        ipv4_address = "dhcp"
      }
    }
  }

  expect_failures = [var.legacy_containers]
}
