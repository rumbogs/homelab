# 06: Map bind mounts, restore drill, fix doc drift

- Plan phase: 0 (safety net, last part)
- Tags: SEC

## Goal

Know every host folder that is mounted into a container and which disk it
lives on, prove once that a cold copy can be restored with its owners
intact, and make the private server doc match the server.

## Context

- Phase 05 copied data to the cold drive with `scripts/copy-verify.sh`.
  A copy nobody has restored is still a guess, so this phase runs one
  small restore.
- Two results from phase 05 were never seen in a session: the Nextcloud
  copy (exFAT can't hold its symlinks, so `diff` never came out clean)
  and the older photo archive copy. Step 4 settles both.
- vzdump logs mention a container with a bind mount at `/data`. The old
  doc names a candidate. Newer containers aren't in the doc at all.
- Music and the media library are not copied, by choice.
- The private server doc is `HOMESERVER-SETUP.md`, outside this repo.
  Real paths, CT IDs, IPs and serials go there and in the handoff, never
  in this repo.
- Later phases depend on the map: phase 18 imports two containers, 19
  shares host folders with the VM, 20 manages the fstab.

## Data safety rules that apply

1. Everything on the server is read-only here, except the cold drive's
   `bind-mounts` folder and throwaway folders under `/root`.
2. Never edit `/etc/fstab` or a container's config in this phase. If the
   host itself looks wrong, write it in the handoff.
3. The only deletions are the drill's test folders in step 5.

## Files

- `scripts/bind-mounts.sh`: 3 `...` blanks. Lists the bind mounts of
  every container and the disk behind each.
- `scripts/testdata/bind-mounts/`: fake `pct` and `findmnt` commands with
  made-up containers, and the expected output. Lets you test on the Mac.
- `docs/runbooks/restore-bind-mounts.md`: 2 `...` blanks. The way back
  from a cold copy.
- One edit in `scripts/copy-verify.sh` (step 1).

## Concepts

- Bind mount vs volume mount point: a bind mount's source is a host path
  (`/mnt/...`) that Proxmox doesn't manage. A volume's source is
  `<storage>:<volume>`. vzdump always skips the first, and includes the
  second only with `backup=1`.
- Bash cuts strings without calling another program: `${v%%,*}` style
  expansions remove a glob match from the end, `${v#...}` from the
  start. One symbol is the shortest match, two is the longest.
- A fake command on `PATH`: the shell runs the first `pct` it finds, so a
  stub folder at the front of `PATH` replaces the real one. Same idea as
  `jest.mock`, but for programs.
- Two containers can mount overlapping host folders. Stopping one of them
  doesn't stop writes to the folder.
- Restoring owners needs numbers, not names. `getfacl` prints a name when
  the host knows one, and another host may map that name to another
  number. `-n` always prints numbers.
- Doc drift: the doc says one thing, the server does another, and nothing
  notices. Terraform and Flux compare the two for you from phase 07 on.
- CIDR: `/32` is exactly one IPv4 address, `/24` is 256. A tunnel network
  with several peers can't be a `/32`. A single peer's own entry on the
  server normally is one.

## Warm-up (left over from phases 04 and 05)

- `rsync src dst/` and `rsync src/ dst/`: what is on disk after each?
- `rsync -a` to an ntfs-3g drive reports no errors. Name everything it
  lost.
- The house burns down. Which copies are left? And if it doesn't, how old
  is the cold copy in six months?
- Nomad has ACLs and workload identity too. In one sentence, why not
  Nomad?

## Runbook

Steps 1, 7 and 8 are on the Mac. The rest runs as root on the Proxmox
host, inside tmux. `<host>` is your SSH alias for it.

1. Fill the 3 blanks in `scripts/bind-mounts.sh` until the check below
   prints `OK`. In `copy-verify.sh`, add `-n` to your `getfacl` line.
   Then `scp -p scripts/bind-mounts.sh scripts/copy-verify.sh
   <host>:/root/`
2. Run `/root/bind-mounts.sh` and paste the table in the handoff. Check
   that nothing is missing: `grep -E '^(mp[0-9]+|lxc\.mount\.entry):'
   /etc/pve/lxc/*.conf` shows the raw lines (snapshot sections repeat
   some). Any line that isn't in the table must be a volume. A source
   under `/dev/` is a whole device, not a folder.
   Then answer from the table:
   - Which container has `/data`?
   - Which host folders reach more than one container?
   - Is any DISK the root disk (`pve-root`), or `missing`?
3. For each source folder, note in the handoff: is there a second copy,
   and if not, what would losing it cost?
4. Plug in the cold drive and mount it as in phase 05 step 4, which also
   sets `COLD` and `DEST` (step 5 needs them too). Check both:
   `echo "$COLD $DEST"; findmnt "$COLD"`.
   Then the phase 05 leftovers. If you still have a result, paste it in
   the handoff instead of running it again.
   - Nextcloud, which also updates the copy:

     ```sh
     /root/copy-verify.sh <src> "$DEST/<name>" >/root/nextcloud.log 2>&1
     echo "exit=$?"
     grep -E '^(copy-verify: ERROR|(diff|rsync|getfacl):)' /root/nextcloud.log
     grep -E '^(Only in|Files?) ' /root/nextcloud.log |
       grep -vE '/appdata_[^/]*/preview[/:]'
     ```

     Expect `exit=1` and nothing from the first `grep`. If not, the
     compare may not have finished and an empty list proves nothing:
     stop and note it. The second lists differences, minus generated previews.
     Each must be a symlink (`find <src> -type l` lists them), a file
     changed during the run, or `Only in <copy>` (deleted from the
     source since phase 05). Anything else: stop and note it.
   - Photo archive: `diff -r -q <src> <copy>; echo "exit=$?"`. Lines
     starting with `Only in <copy>` are harmless: the source has
     everything it should. Note any other line, and any exit above 1.
5. Restore drill, on test files with two different owners:

   ```sh
   mkdir -p /root/cv-test/sub
   echo hi >/root/cv-test/a.txt
   echo secret >/root/cv-test/sub/b.txt
   chown -R 100000:100000 /root/cv-test
   chown 100033:100033 /root/cv-test/sub/b.txt
   chmod 640 /root/cv-test/sub/b.txt
   /root/copy-verify.sh /root/cv-test "$DEST/cv-test"; echo "exit=$?"
   ```

   Fill the 2 blanks in the restore runbook. Follow its steps 3 to 5 with
   `BACKUP=$DEST/cv-test` and `NEW=/root/cv-restored`. Run this before
   and after its step 4, and explain the difference:

   ```sh
   meta() { (cd "$1" && find . -printf '%p %U:%G %m\n' | sort); }
   diff <(meta /root/cv-test) <(meta /root/cv-restored); echo "exit=$?"
   ```

   After step 4 it must print nothing and `exit=0`. Then delete the test
   files: `rm -r /root/cv-test /root/cv-restored "${DEST:?}/cv-test"
   "${DEST:?}/cv-test.facl"`
6. Detach the drive: `sync && umount "$COLD"`, `findmnt "$COLD"` prints
   nothing, unplug it. Then collect the facts for step 7:
   `lscpu | grep 'Model name'`, `cat /etc/fstab`, `findmnt --verify`
   (checks the fstab, changes nothing), `lsblk -f`, `pct list`.
7. Fix `HOMESERVER-SETUP.md` from what you saw, not from memory:
   - CPU model
   - the second partition of the USB disk: label, mount point, ro or rw,
     in Hardware, Storage and fstab
   - the container table and the mount table: add what's missing
   - the WireGuard tunnel network: read it on the router's VPN page, in
     the server settings and in the phone's Allowed IPs
8. In `docs/PLAN.md` phase 0, mark the finished items ✅ and make the exit
   line true (some folders are not copied, by choice). No private values.
   Commit with hooks on, open a PR, merge when both checks pass.

## Check

```sh
# on the Mac, from the repo root
T=scripts/testdata/bind-mounts
PATH="$PWD/$T:$PATH" scripts/bind-mounts.sh | diff $T/expected.txt - &&
  echo OK
grep -nF '...' scripts/bind-mounts.sh docs/runbooks/*.md   # no output
```

The tutor explains and reads output. It never runs anything on the
server.

## Questions to answer

- `*ro=1*` would pass for most mounts. Which mount does it get wrong, and
  what could that mistake cost?
- The USB disk didn't mount at boot. What does DISK show if the source
  folder also exists on the root disk, and if it doesn't? In which case
  does the container start, and what do its writes fill up?
- Two containers share a folder. What does that change about "stop the
  service, then copy"?
- What did the restored files look like before `setfacl`, and what would
  the service have done with them?
- Why restore next to the old folder and mount the drive read-only?
- The doc was wrong for months without anyone noticing. What would have
  noticed?

## Done when

The check prints `OK`, every bind mount is in the handoff with its disk
and second-copy status, the `/data` container is named there, the
Nextcloud and archive results are recorded, the drill's metadata diff
exits 0, the private doc matches the server, the drive is unplugged, and
the PR is merged.
