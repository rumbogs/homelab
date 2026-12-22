# 05: Back up bind-mounted data

- Plan phase: 0 (safety net)
- Tags: SEC

## Goal

Make a verified second copy of every bind-mounted data folder on the
cold backup drive, before any later phase touches the server. "Verified"
means `diff -r` finds no difference between the original and the copy.

## Context

- Proxmox's vzdump backs up each LXC's root disk but skips bind mounts
  (its log says "excluding bind mount point"), and volume mount points
  too unless they have `backup=1`. So the existing backups hold the
  services, not the data. Folders to copy (host paths come
  from step 3):
  - the photos folder (Immich phone uploads, likely the only copy)
  - the photo archive (skip if an identical copy is already on the
    cold drive; step 5 checks)
  - the Nextcloud data folder
- The cold drive is a USB disk plugged into the Proxmox host, formatted
  exFAT or NTFS (step 4 confirms which). Neither reliably keeps Linux
  owners, groups or modes.
- The LXCs are unprivileged: a container's uid 0 is uid 100000 on the
  host, so data files on the host are owned by 100000 and up. A restore
  needs those numbers back or the services can't read their files.
- The data disk is about 91% full. Nothing in this phase writes to it.
- Private values (host paths, CT IDs, device names, sizes) go in the
  handoff only, never in the repo.

## Data safety rules that apply

1. Copy, never move. No `--delete`, no `--remove-source-files`, no `mv`.
   The originals stay exactly where they are.
2. Deleting is its own explicit step, done by you. The only thing this
   runbook deletes is the throwaway test folder in step 6.

Read every `rsync` line twice before pressing Enter: source first,
destination second.

## Files

- `scripts/copy-verify.sh`: 4 `...` blanks. It checks the destination
  is really the backup drive, copies with rsync, saves owners and modes
  to a `.facl` file next to the copy, then compares both trees with
  `diff`. Each blank is one command or flag list.

## Concepts

- A backup you haven't compared or restored is a hope. `diff -r` reads
  every byte on both sides; rsync's exit code only says the transfer
  ended.
- 3-2-1: three copies, two kinds of media, one offsite. This phase gets
  two copies, one of them offline. Offsite comes in phase 61.
- Cold (offline) means unplugged after the copy, so a bad `rm -rf`,
  ransomware or a failing host can't reach it.
- rsync trailing slash: `rsync src/ dst/` copies the contents of `src`
  into `dst`; `rsync src dst/` creates `dst/src`. The script always
  passes `"$src/" "$dst/"`.
- rsync's quick check skips a file when size and mtime match. Keeping
  times (`-t`) is what makes a rerun fast. `--checksum` reads every file
  instead and is much slower.
- exFAT on Linux keeps no owners or modes (`chown` fails, so `rsync -a`
  errors on every file) and no symlinks. It is case-insensitive
  (`IMG.JPG` and `img.jpg` collide) and rejects `\ : * ? " < > |` in
  names. NTFS depends on the driver: ntfs-3g (`fuseblk`) silently
  ignores `chown`, ntfs3 hides owners in WSL-style extended attributes.
  Either way the `.facl` file is the record. `diff -r` catches anything
  lost.
- exFAT keeps mtimes to 10 ms and rsync compares whole seconds, so
  `--modify-window=1` is a margin borrowed from FAT (2-second times),
  not a necessity there.
- `getfacl -R` writes owner, group, mode and ACLs per path as text;
  `setfacl --restore=FILE` applies them again, owners included.
- The unmounted-drive trap: if the drive isn't mounted, `/mnt/cold` is
  an empty folder on the root disk and the copy fills it. `findmnt
  --target PATH` names the filesystem that really holds PATH.
- `set -euo pipefail`: stop on the first failing command, treat unset
  variables as errors, and fail a pipeline if any part fails.
- Copying a live folder: files can change mid-copy. Pass 1 runs with
  services up and moves the bulk; pass 2 runs with the writers stopped
  and copies only the difference in minutes. Its `diff` still reads
  every byte, so downtime is about as long as pass 1's diff. The apps'
  databases live in the CT root disks (covered by vzdump), so the
  database and the data copy are from different moments. Nextcloud
  fixes that with `occ files:scan` after a restore.
- tmux keeps a job running when SSH drops. `Ctrl-b d` detaches,
  `tmux attach -t copy` reattaches.
- `diff` exit codes: 0 identical, 1 different, 2 trouble.

## Warm-up (left over from phase 04)

- Nomad has ACLs and workload identity. In one sentence, what is the
  honest reason you didn't pick it here?
- What would make you supersede ADR-0001?
- Say the ADR's Decision out loud in 30 seconds. Time it.

## Runbook

Steps 1 and 10 run on the Mac. Everything else runs as root on the
Proxmox host, inside tmux. `<host>` is your SSH alias for it.

1. Fill the blanks, then `bash -n scripts/copy-verify.sh` (syntax only).
   Copy it over: `scp -p scripts/copy-verify.sh <host>:/root/`
2. Tools: `command -v rsync findmnt getfacl tmux`. Install what's
   missing (`apt install acl` gives getfacl; `apt install tmux`). Then
   `tmux new -s copy`.
3. Find the data folders (read only):
   `for id in $(pct list | awk 'NR>1 {print $1}'); do pct config "$id" |
   grep -E '^(mp[0-9]+|lxc\.mount\.entry):' | sed "s/^/CT $id /"; done`
   Each line shows a CT, its mount point, and the host path before the
   first comma (first word on `lxc.mount.entry` lines). Note in the
   handoff which host path is photos, photo archive and Nextcloud, and
   which CT writes to each. A `<storage>:<volume>` instead of a path is
   a volume mount point: note it too, and whether it has `backup=1`.
4. Find and mount the drive: `lsblk -f` (FSTYPE `exfat` or `ntfs`,
   label, size). Check whether it's already mounted:
   `findmnt -S /dev/<partition>`.
   - Not mounted: `mkdir -p /mnt/cold && mount /dev/<partition>
     /mnt/cold` (`-t ntfs3` for NTFS). If NTFS fails and `dmesg | tail`
     says the volume is dirty, run `chkdsk /f` on it in Windows; don't
     mount with `-o force`.
   - Mounted read-only (`ro` in OPTIONS): `mount -o remount,rw <mount
     point>`, and remount `ro` in step 9.
   Then `COLD=<mount point>; DEST=$COLD/bind-mounts; mkdir -p "$DEST"`.
5. Before copying, for each source folder:
   - Size vs space: `du -sh <src>` and `df -h "$COLD"`. Stop if the
     total doesn't fit with 10% spare. On exFAT each file takes at least
     one cluster (`stat -f -c %S "$COLD"` bytes, often 128 KiB), so add
     files (`find <src> -type f | wc -l`) times half a cluster.
   - Names exFAT can't hold (skip on NTFS):
     `find <src> -name '*[\\:*?"<>|]*' | head` and
     `find <src> | tr '[:upper:]' '[:lower:]' | sort | uniq -d | head`.
     Any output: stop and note it in the handoff.
   - Photo archive only: if the cold drive already has a copy,
     `diff -rq <src> <existing copy>; echo "exit=$?"`. Exit 0 means it's
     already verified: note it and skip that folder.
6. Test on a throwaway folder first:
   `mkdir -p /root/cv-test/sub && echo hi > /root/cv-test/sub/a.txt &&
   chown -R 100000:100000 /root/cv-test`
   `/root/copy-verify.sh /root/cv-test "$DEST/cv-test"; echo "exit=$?"`
   Expect `OK` and exit 0, and `head "$DEST/cv-test.facl"` shows
   `# owner: 100000`. Prove the guard refuses a non-backup disk:
   `/root/copy-verify.sh /root/cv-test /root/cv-copy; echo "exit=$?"`
   must die with "expected the exFAT/NTFS backup drive" and exit 1.
   Then delete the test data:
   `rm -r /root/cv-test "${DEST:?}/cv-test" "${DEST:?}/cv-test.facl"`
7. Pass 1, services up (slow; start it before a break). Once per folder:
   `/root/copy-verify.sh <src> "$DEST/<name>"; echo "exit=$?"`
   with `<name>` one of `photos`, `photo-archive`, `nextcloud`. `diff`
   may list files that changed during the copy; they should all be
   recent. If rsync fails, the script stops before `diff`. Exit 24
   (files vanished mid-copy) is normal with services up. Exit 23: read
   its errors (often a filename the drive can't hold) and note them in
   the handoff.
8. Pass 2, writers stopped: `pct shutdown <id>` for each CT from step 3,
   then `pct status <id>` until it says `stopped`. Rerun step 7 for each
   folder. Every run must end with `copy-verify: OK` and `exit=0`. Then
   `pct start <id>` and open each service in a browser.
9. Detach the drive: `sync && umount "$COLD"` (or
   `mount -o remount,ro "$COLD"` if it was `ro` in step 4 and stays
   plugged in). Unplug it and store it away from the server.
10. Commit the script with hooks on, open a PR, merge when both checks
    pass.

## Check

```sh
# pass 2, once per folder, on the host
/root/copy-verify.sh <src> "$DEST/<name>"; echo "exit=$?"
# last lines: copy-verify: OK, <dest> matches <src> / exit=0
ls "$DEST"   # one folder and one .facl file per copied folder
```

The tutor explains and reads output. It never runs anything on the
server.

## Questions to answer

- What exactly is in a vzdump backup of a CT with a bind mount, and
  what isn't?
- Why does the script pass `"$src/"` with a trailing slash?
- What would `rsync -a` do on this drive, and why not just ignore the
  errors?
- What happens without the filesystem check if the drive isn't
  mounted?
- Pass 2's rsync takes minutes where pass 1's took hours. Why, and why
  must the services stay down until its `diff` ends?
- `rsync -a` to an ntfs-3g drive reports no errors. What did it lose?
- On a fresh host, how do you restore the photos so the CT can read
  them?
- What disasters does this copy still not protect against?

## Done when

Every data folder (photos, Nextcloud, and the photo archive unless step
5 proved an identical copy) ends pass 2 with `copy-verify: OK`, each has
a `.facl` file, the services are back up, the drive is unplugged, and
the PR is merged. The user can explain the trailing slash and why the
`.facl` file exists.
