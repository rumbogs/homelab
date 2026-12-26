#!/usr/bin/env bash
# List every host folder that is mounted into an LXC, and the disk it
# really lives on. Runs on the Proxmox host as root. Read-only.
# Usage: bind-mounts.sh
# The output holds real paths and CT names: keep it out of the repo.
set -euo pipefail

row() { printf '%-5s %-10s %-22s %-14s %-4s %s\n' "$@"; }

# value is one mpN setting, e.g. /mnt/pve/disk/music,mp=/music,ro=1
print_mount() {
  local id=$1 name=$2 value=$3 source target mode disk

  # TODO(you) [SEC]: the source: everything in $value before the first
  # comma. `${var%PATTERN}` cuts the shortest match off the end of var,
  # `${var%%PATTERN}` cuts the longest. PATTERN is a glob, so `*` means
  # anything.
  source=${value%%,*}

  target=${value#*,mp=}
  target=${target%%,*}

  # LEARN [SEC]: a bind mount's source is a host path. A volume's source
  # is <storage>:<volume>, which Proxmox manages and vzdump can include
  # with backup=1, so it isn't what this script looks for.
  [[ $source == /* ]] || return 0

  # TODO(you) [SEC]: "ro" when the option ro=1 is set, else "rw". Write
  # the glob that finds it as a whole option anywhere in the list. The
  # commas added around $value mean every option has one on each side.
  case ",$value," in
    *,ro=1,*) mode=ro ;;
    *) mode=rw ;;
  esac

  # TODO(you) [SEC]: the device that holds $source, e.g. /dev/sdb1. Same
  # tool and flags as the guard in copy-verify.sh, but a different
  # column. If a disk isn't mounted but the folder exists, this shows the
  # root disk. If the folder doesn't exist, findmnt fails without a word.
  disk=$(findmnt --target "$source" -n -o "SOURCE") || disk=missing

  row "$id" "$name" "$source" "$target" "$mode" "$disk"
}

row CT NAME SOURCE TARGET MODE DISK
ct_ids=$(pct list | awk 'NR>1 {print $1}')
for id in $ct_ids; do
  config=$(pct config "$id")
  name=$(awk '$1 == "hostname:" {print $2}' <<<"$config")
  while read -r key value; do
    case $key in
      mp[0-9]*) print_mount "$id" "$name" "$value" ;;
      # Raw LXC syntax, set by hand. Printed as is, to read by eye.
      lxc.mount.entry:) echo "$id $name raw: $value" ;;
    esac
  done <<<"$config"
done
