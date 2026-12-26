output "vm_ip" {
  description = "Goes in ansible/inventory.local.yml."
  value       = split("/", var.vm_address)[0]
}
