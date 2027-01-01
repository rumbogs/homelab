# 0007: virtiofs for host data mounts

- Status: accepted
- Date: 2026-12-31

## Context

The homeserver holds hundreds of gigabytes of photos, Nextcloud files, music,
and media on host-mounted drives (`hdd-data`, `usb-hdd`, `usb-music`). Legacy
LXC containers currently read and write those folders through Proxmox bind
mounts (`mp0`, `mp1`, ...), and they will keep running until each service is
migrated and verified in Kubernetes.

The k3s VM (`VM 120`) lives on an 80 GB thin disk on `local-lvm` and must stay
disposable — replacing it with Terraform + Ansible + Flux should never risk app
data. We need a way to expose the host directories into the k3s VM without
copying data into the VM disk or breaking the running LXCs.

## Decision

<!-- TODO(you) [ARCH]: two or three sentences in your own words: how host
     directories enter the k3s VM (Proxmox directory mappings + virtiofs),
     why the host disks stay on Proxmox, and how new mounts start (read-only
     until a service genuinely needs writes). -->

We are using premade mappings and only allowing Terraform to use them (not
destroy or create) through PVEMappingUser (Mapping.Use), exposing these through
virtiofs. Host disks stay on Proxmox so that LXC containers can still read them
until they're retired. New mounts start read-only until we actually require
writes at a later phase.

## Alternatives considered

| Option                                                                               | Why not                                                                                                                                                                             |
| ------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Put app data inside the VM's virtual disk (`local-lvm`)                              | Won't fit on the 80 GB NVMe disk, couples data lifetime to the VM disk, and blocks parallel migration alongside legacy LXCs                                                         |
| Raw disk passthrough (`scsi1: /dev/disk/by-id/...`)                                  | Exclusive to one guest — cannot be mounted by the Proxmox host and legacy LXCs at the same time (mounting one ext4 filesystem from two kernels corrupts it)                         |
| NFS or SMB server on the Proxmox host                                                | Extra daemon, network/auth config, and TCP overhead on the same physical machine; loses direct local POSIX/ACL semantics                                                            |
| Host-managed `proxmox_hardware_mapping_dir` with `Mapping.Modify` on `terraform@pve` | Lets a leaked Terraform token map arbitrary host paths like `/` or `/etc/pve/priv` into the VM; pre-creating mappings as root and granting only `Mapping.Use` keeps least privilege |

## Consequences

- Rebuilding VM 120 never touches host data; Kubernetes PVs pointing at
  `/mnt/host/...` with `persistentVolumeReclaimPolicy: Retain` keep data
  independent of both the VM and the cluster.
- While legacy LXCs still modify the shared folders, virtiofs runs with
  `cache = "never"` (no guest caching) to avoid stale reads; caching can be
  relaxed after phase 60 once the VM has exclusive access.
- `expose_acl = true` and `expose_xattr = true` pass POSIX ACLs through to the
  VM (needed later for Nextcloud), and raw host UIDs/GIDs are visible directly
  inside the VM (no LXC `100000` UID shift).
- <!-- TODO(you) [SEC]: one or two sentences on the read-only trust boundary:
       unlike LXC bind mounts (`ro=1`, enforced by the Proxmox host kernel),
       where is `ro` enforced for virtiofs, and what can vs cannot bypass it
       (unprivileged Kubernetes pods vs root inside VM 120)? -->
  `ro` is enforced as a virtiofs mount option by Ansible config through the
  guest kernel inside VM 120, Kubernetes pods can't bypass it or remount `rw`,
  this can be bypassed by root inside VM 120 though
