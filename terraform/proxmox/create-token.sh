#!/usr/bin/env bash
# Creates the Proxmox user and API token that Terraform uses. Runs once, as
# root on the Proxmox host. It prints the token, so use your own terminal:
#   ssh <proxmox-host> 'bash -s' <terraform/proxmox/create-token.sh
#
# LEARN [SEC]: an ACL is "this user has this role on this path". A role is a
# list of privileges. The token inherits the user's ACLs (--privsep=0).
set -euo pipefail

node="$(hostname)"

# TODO(you) [SEC]: the path where Terraform may create, change and delete
# VMs. Your existing containers live on the same host. Choose one:
#   /                 everything on this host
#   /vms              every VM and container, also future ones
#   /vms/120          only the k3s VM, by its ID
#   /pool/terraform   only VMs created in the pool "terraform" (made below)
# Proxmox deletes the ACLs of /vms/<id> when that VM is destroyed. ACLs on a
# pool stay. Terraform sometimes replaces a VM: destroy, then create.
# What could a leaked token delete with each one? Which ones still work
# after a replace?
vm_path="/pool/terraform"

[[ "$vm_path" == /* ]] || { echo "fill in vm_path first" >&2; exit 1; }
echo "create-token: node=$node vm_path=$vm_path"

pveum pool add terraform --comment "VMs managed by Terraform"
pveum user add terraform@pve --comment "Terraform API access"

pveum acl modify "$vm_path" --users terraform@pve --roles PVEVMAdmin
pveum acl modify /pool/terraform --users terraform@pve --roles PVEPoolUser
pveum acl modify /storage/local-lvm --users terraform@pve \
  --roles PVEDatastoreUser
pveum acl modify /sdn/zones/localnetwork/vmbr0 --users terraform@pve \
  --roles PVESDNUser

# LEARN [SEC]: downloading an image needs these. Deleting one needs
# Datastore.Allocate, which would also allow deleting the vzdump backups on
# the same storage. So Terraform can add images, and you remove old ones.
# Changing the image is a delete too: before you do, run
# `terraform state rm proxmox_download_file.debian`.
pveum role add TerraformImages \
  --privs "Datastore.AllocateTemplate Datastore.Audit"
pveum role add TerraformNode --privs "Sys.AccessNetwork Sys.Audit"
pveum acl modify /storage/local --users terraform@pve --roles TerraformImages
pveum acl modify "/nodes/$node" --users terraform@pve --roles TerraformNode

pveum user token add terraform@pve provider --privsep=0
