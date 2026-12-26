# Restore a bind-mounted folder from the cold drive

Undoes `scripts/copy-verify.sh`: contents come from `<name>/`, owners and modes
from `<name>.facl`. Runs as root on the Proxmox host, inside tmux.

What the copy doesn't hold: symlinks, and names containing `\ : * ? " < > |`. A
folder that needs those has to be copied as a tar file instead.

1. Mount the drive read-only, so a mistake here can't damage the only good copy:
   `mkdir -p /mnt/cold && mount -o ro /dev/<partition> /mnt/cold`, then
   `findmnt /mnt/cold`.
2. Set the names. `NEW` must not exist yet: restore next to the old folder,
   never on top of it. `ls` must say "No such file", `findmnt` must show the
   intended data disk mounted `rw` (not the root filesystem), and the disk needs
   more free space than `du` prints.

   ```sh
   BACKUP=/mnt/cold/bind-mounts/<name>
   NEW=/mnt/pve/<disk>/<name>-restored
   ls -d "$NEW"
   findmnt --target "$(dirname "$NEW")"
   df -h "$(dirname "$NEW")"; du -sh "$BACKUP"
   ```

3. Copy the contents back:

   ```sh
   # TODO(you) [SEC]: source and destination, so that $NEW ends up
   # holding the files themselves and not a <name> folder inside it.
   rsync -r -t --info=progress2 "$BACKUP/" "$NEW/"
   ```

4. Put owners, groups and modes back:

   ```sh
   # TODO(you) [SEC]: apply $BACKUP.facl. Its paths are relative to the
   # folder it was taken from. `man setfacl`, look for "restore".
   (cd "$NEW" && setfacl --restore="$BACKUP.facl")
   ```

5. Verify contents, then look at owners. For an unprivileged CT they must be
   100000 or higher (watch for `0:0` entries left by backup-only files not in
   `.facl`):

   ```sh
   diff -r -q --no-dereference "$BACKUP" "$NEW"; echo "exit=$?"
   find "$NEW" -maxdepth 2 -printf '%U:%G %m %p\n' | head
   ```

6. Swap it in. Check the bind-mount map first: if multiple CTs share or overlap
   this host folder, stop and update all of them together. With the affected
   CT(s) stopped (`pct shutdown <id>`), change the host path of each `mpN` line
   to `$NEW` with `pct set <id> --mpN "$NEW,mp=<target>"`, and `pct start <id>`.
   This replaces the whole line, so repeat its other options (`ro=1`). Keep the
   old folder until the service has worked for a while. After a Nextcloud
   restore, run `occ files:scan --all`, because its database is from another
   moment than the files.
7. `umount /mnt/cold` and unplug the drive.
