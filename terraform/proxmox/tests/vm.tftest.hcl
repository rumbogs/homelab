# Runs without a server: every Proxmox call is faked.
mock_provider "proxmox" {
  mock_resource "proxmox_download_file" {
    defaults = {
      id = "local:import/debian.qcow2"
    }
  }
}

variables {
  proxmox_endpoint  = "https://192.0.2.10:8006/"
  vm_address        = "192.0.2.20/24"
  gateway           = "192.0.2.1"
  dns_servers       = ["192.0.2.1"]
  ssh_public_key    = "ssh-ed25519 AAAAexample test"
  legacy_containers = {}
}

run "vm_fits_on_the_host" {
  # Wide limits on purpose: they catch GB typed as MB and a VM that leaves
  # nothing for the containers. They don't say which number is best.
  assert {
    condition = (
      proxmox_virtual_environment_vm.k3s.memory[0].dedicated >= 4096 &&
      proxmox_virtual_environment_vm.k3s.memory[0].dedicated <= 20480
    )
    error_message = "Memory is in MB, and the containers need RAM too."
  }

  assert {
    condition     = output.vm_ip == "192.0.2.20"
    error_message = "vm_ip must be the address without the prefix."
  }
}
