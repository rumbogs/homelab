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
node="${node%%.*}"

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
declare -A seen_shares=()
declare -A existing_mappings=()

all_mappings_json="$(pvesh get /cluster/mapping/dir --output-format json)"

for tag in "${shares[@]}"; do
  [[ "$tag" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]] || {
    echo "invalid share ID: $tag" >&2
    exit 1
  }
  if [[ -n "${seen_shares[$tag]:-}" ]]; then
    echo "duplicate share ID: $tag" >&2
    exit 1
  fi
  seen_shares["$tag"]=1
  path="/mnt/pve/$tag"
  mountpoint -q "$path" || {
    echo "refusing to map $path: not a mountpoint (check findmnt / mount on host)" >&2
    exit 1
  }
  mapping_status="$(
    printf '%s' "$all_mappings_json" | perl -MJSON::PP -e '
      my ($want_id, $want_node, $want_path) = @ARGV;
      local $/;
      my $list = decode_json(<STDIN>);
      die "expected JSON array\n" unless ref($list) eq "ARRAY";
      my ($found) = grep { ref($_) eq "HASH" && ($_->{id} // "") eq $want_id } @$list;
      if (!defined $found) { print "missing\n"; exit 0; }
      my $entries = $found->{map};
      if (ref($entries) ne "ARRAY" || @$entries == 0) { print "mismatch\n"; exit 0; }
      for my $entry (@$entries) {
        if (!defined $entry || ref($entry)) { print "mismatch\n"; exit 0; }
        my %kv;
        for my $part (split /,/, $entry) {
          my ($k, $v) = split /=/, $part, 2;
          if (!defined $v || length($k) == 0) { print "mismatch\n"; exit 0; }
          $kv{$k} = $v;
        }
        if (($kv{node} // "") ne $want_node || ($kv{path} // "") ne $want_path) {
          print "mismatch\n";
          exit 0;
        }
      }
      print "existing\n";
    ' "$tag" "$node" "$path"
  )"
  case "$mapping_status" in
    existing)
      existing_mappings["$tag"]=1
      ;;
    missing)
      ;;
    *)
      echo "refusing to grant ACL on existing mapping '$tag': target does not exclusively match node=$node,path=$path" >&2
      exit 1
      ;;
  esac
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
