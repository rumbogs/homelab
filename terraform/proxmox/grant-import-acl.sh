#!/usr/bin/env bash
# Grants the Terraform API user read-only access to specific legacy LXCs so
# Terraform can import them and report drift without being able to edit or
# destroy them. Runs as root on the Proxmox host:
#   ssh <proxmox-host> 'bash -s -- <ct-id-1> <ct-id-2>' \
#     <terraform/proxmox/grant-import-acl.sh
#
# LEARN [SEC]: `terraform@pve` has PVEVMAdmin only on `/pool/terraform`.
# Keeping legacy containers OUT of `/pool/terraform` and granting a per-CT
# read-only ACL on `/vms/<id>` means Proxmox itself rejects any accidental
# write or delete with HTTP 403 — defense in depth behind `prevent_destroy`.
set -euo pipefail

# TODO(you) [SEC]: the Proxmox role to bind to `terraform@pve` on `/vms/<id>`
# for the two legacy containers you are importing to inspect drift.
# Choose one:
#   PVEAdmin     full control over the container and its ACLs
#   PVEVMAdmin   same role as `/pool/terraform`: can edit, stop, and destroy
#   PVEAuditor   read-only (includes VM.Audit): Terraform can import and run
#                `plan` to report drift, while Proxmox blocks writes/deletes
# Why is this safer than adding the legacy containers to `/pool/terraform`?
import_role="PVEAuditor"

[[ "$import_role" == "PVEAuditor" ]] || {
  echo "refusing non-read-only role: $import_role (expected PVEAuditor)" >&2
  exit 1
}

if [[ "$#" -lt 1 ]]; then
  echo "usage: $0 <ct-id> [<ct-id> ...]" >&2
  exit 1
fi

for id in "$@"; do
  [[ "$id" =~ ^[1-9][0-9]{2,8}$ ]] || {
    echo "invalid container ID (expected 100..999999999): $id" >&2
    exit 1
  }
done

for id in "$@"; do
  echo "grant-import-acl: /vms/$id -> terraform@pve ($import_role)"
  pveum acl modify "/vms/$id" --users terraform@pve --roles "$import_role"
done
