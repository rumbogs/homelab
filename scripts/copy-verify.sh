#!/usr/bin/env bash
# Copy one folder to a backup drive formatted exFAT or NTFS, then prove
# the copy matches byte for byte. Runs on the Proxmox host as root.
# Usage: copy-verify.sh <source dir> <destination dir>
# Safe to rerun: a second run copies only what changed since the first.
# It never deletes or moves anything on either side.
set -euo pipefail

die() { echo "copy-verify: ERROR: $*" >&2; exit 1; }

# Strip repeated trailing `/` and `/.` components without resolving symlinks
# so spellings like `link//` or `link/.` cannot slip past `-L "$dst"`.
normalize_path() {
  local p=$1
  [[ -n $p ]] || return 1
  while [[ $p != "/" ]]; do
    if [[ $p == */ ]]; then
      p=${p%/}
    elif [[ $p == */. ]]; then
      p=${p%/.}
    else
      break
    fi
    [[ -n $p ]] || { p="/"; break; }
  done
  printf '%s\n' "$p"
}

[[ $# -eq 2 ]] || die "usage: copy-verify.sh <source dir> <destination dir>"
[[ -n $1 ]] || die "source must not be empty"
[[ -n $2 ]] || die "destination must not be empty"
src=$(normalize_path "$1")
dst=$(normalize_path "$2")
[[ $dst != "/" && $dst != "." && $dst != ".." && $dst != ../* && $dst != */.. && $dst != */../* ]] ||
  die "destination must be a concrete path (no '..' or root): $2"
parent=$(dirname "$dst")
facl="$dst.facl"
[[ -d $src ]] || die "source is not a directory: $src"
[[ -d $parent ]] || die "destination parent does not exist: $parent"
[[ ! -L $dst ]] || die "destination must not be a symlink: $dst"
[[ ! -L $facl ]] || die "metadata path must not be a symlink: $facl"
[[ ! -d $facl ]] || die "metadata path must not be a directory: $facl"
echo "copy-verify: src=$src dst=$dst parent=$parent"

# LEARN [SEC]: if the backup drive isn't mounted, $parent is a plain
# folder on the root disk and the copy would fill it. Checking the
# filesystem type proves the drive is really there.
# TODO(you) [SEC]: print only the filesystem type of the mount that holds
# $parent. `findmnt --target PATH` finds the mount containing PATH, `-n`
# drops the header and `-o COLUMN` picks one column (`findmnt -H` lists
# the column names).
fstype=$(findmnt --target "$parent" -n -o "FSTYPE")
echo "copy-verify: destination filesystem=$fstype"
case $fstype in
  exfat | ntfs | ntfs3 | fuseblk) ;;
  *) die "expected the exFAT/NTFS backup drive, found '$fstype'" ;;
esac
parent_mount=$(findmnt --target "$parent" -n -o TARGET)
if [[ -e $dst ]]; then
  dst_mount=$(findmnt --target "$dst" -n -o TARGET)
  [[ $dst_mount == "$parent_mount" ]] ||
    die "destination is mounted at '$dst_mount', expected '$parent_mount'"
fi

# LEARN [SEC]: exFAT can't store Linux owners, groups or modes, so
# `rsync -a` fails on every chown; NTFS drivers drop them silently or
# hide them in xattrs. Copy contents and times only, and keep the
# metadata in a separate file (below).
# TODO(you) [SEC]: rsync flags that copy folders recursively and keep
# modification times (rsync's quick check compares size + mtime, so a
# rerun skips unchanged files), allow a 1-second mtime difference (the
# man page's advice for FAT-family drives), and show one overall
# progress line. Find them in `man rsync`.
rsync --info=progress2 -r --modify-window=1 -t "$src/" "$dst/"
echo "copy-verify: rsync done"

# TODO(you) [SEC]: from inside $src, dump owners, groups, modes and ACLs
# of every file, recursively, with paths relative to $src, so
# `cd <restored dir> && setfacl --restore=FILE` can put them back.
# `getfacl` prints them; check `getfacl -h` for the recursive flag.
[[ ! -L $facl ]] || die "metadata path must not be a symlink: $facl"
(cd "$src" && getfacl -R -n .) >"$facl"
echo "copy-verify: metadata saved to $facl ($(wc -l <"$facl") lines)"

# LEARN [SEC]: rsync's exit code says the transfer finished, not that the
# copy is right. Only reading every byte on both sides proves that.
# Trailing slashes let a symlinked $src directory match rsync's behavior while
# `--no-dereference` still compares symlinks inside the trees without following them.
# TODO(you) [SEC]: diff flags that compare the two trees recursively and
# only name the files that differ (photos are binary; their contents
# can't be printed usefully). diff exits 0 when identical, 1 when not.
diff -r -q --no-dereference "$src/" "$dst/"
echo "copy-verify: OK, $dst matches $src"
