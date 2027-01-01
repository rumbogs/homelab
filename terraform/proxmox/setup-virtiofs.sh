#!/usr/bin/env bash
# Creates Proxmox directory mappings for the host data folders and grants
# `terraform@pve` least-privilege access to attach ONLY those mappings to VMs.
# Runs as root on the Proxmox host:
#   ssh <proxmox-host> 'bash -s' <terraform/proxmox/setup-virtiofs.sh
#
# LEARN [SEC]: creating a directory mapping requires `Mapping.Modify`, which
# would let a leaked Terraform token map `/` or `/etc/pve/priv` into VM 120.
# Creating the mappings as root and giving `terraform@pve` only `Mapping.Use`
# on `/mapping/dir/<id>` keeps the blast radius limited to pre-approved paths.
set -euo pipefail

node="$(hostname)"

# TODO(you) [SEC]: the built-in Proxmox role to bind to `terraform@pve` on
# `/mapping/dir/<id>` for the three pre-approved host directories.
# Choose one:
#   PVEMappingAdmin  includes Mapping.Modify: Terraform could create new
#                    mappings to any host path (including `/` or `/root/.ssh`)
#   PVEAuditor       includes only Mapping.Audit: read-only; Proxmox rejects
#                    attaching virtiofs to VM 120 with HTTP 403
#   PVEMappingUser   includes Mapping.Use + Mapping.Audit: Terraform can attach
#                    these pre-approved mappings to VM 120, never change paths
# Why does keeping `Mapping.Modify` off `terraform@pve` matter if the token leaks?
mapping_role="PVEMappingUser"

[[ "$mapping_role" == "PVEMappingUser" ]] || {
  echo "refusing non-least-privilege role: $mapping_role (expected PVEMappingUser)" >&2
  exit 1
}

if ! dpkg-query -W -f='${Status}\n' virtiofsd 2>/dev/null | grep -q "install ok installed"; then
  echo "virtiofsd is not installed; install it first: apt-get update && apt-get install -y virtiofsd" >&2
  exit 1
fi

shares=(hdd-data usb-hdd usb-music)
if [[ "$#" -gt 0 ]]; then
  shares=("$@")
fi

# Validate every share ID, confirm each host path is actually mounted, and
# verify any pre-existing directory mapping points to the approved node/path
# BEFORE changing Proxmox config (no partial setup, no exposing an empty
# root-disk stub if a USB drive failed to mount).
declare -A existing_mappings=()

for tag in "${shares[@]}"; do
  [[ "$tag" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] || {
    echo "invalid share ID: $tag" >&2
    exit 1
  }
  path="/mnt/pve/$tag"
  mountpoint -q "$path" || {
    echo "refusing to map $path: not a mountpoint (check findmnt / mount on host)" >&2
    exit 1
  }
  if existing_json="$(pvesh get "/cluster/mapping/dir/$tag" --output-format json 2>/dev/null)"; then
    if ! printf '%s' "$existing_json" | perl -MJSON::PP -e '
      my ($want_node, $want_path) = @ARGV;
      local $/;
      my $data = decode_json(<STDIN>);
      my $matched = 0;
      for my $entry (@{ $data->{map} // [] }) {
        my %kv = map { split /=/, $_, 2 } split /,/, $entry;
        if (($kv{node} // "") eq $want_node) {
          exit 1 if ($kv{path} // "") ne $want_path;
          $matched = 1;
        }
      }
      exit($matched ? 0 : 1);
    ' "$node" "$path"; then
      echo "refusing to grant ACL on existing mapping '$tag': target does not match node=$node,path=$path" >&2
      exit 1
    fi
    existing_mappings["$tag"]=1
  fi
done

for tag in "${shares[@]}"; do
  path="/mnt/pve/$tag"
  if [[ -n "${existing_mappings[$tag]:-}" ]]; then
    echo "setup-virtiofs: directory mapping '$tag' already exists with expected target (leaving unchanged)"
  else
    echo "setup-virtiofs: creating /cluster/mapping/dir/$tag -> $node:$path"
    pvesh create /cluster/mapping/dir \
      --id "$tag" \
      --map "node=$node,path=$path" \
      --description "Host share exposed read-only to VM 120 via virtiofs"
  fi
  echo "setup-virtiofs: /mapping/dir/$tag -> terraform@pve ($mapping_role)"
  pveum acl modify "/mapping/dir/$tag" --users terraform@pve --roles "$mapping_role"
done
