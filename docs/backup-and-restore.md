# Going back, backups and cleaning up

## Restoring a set-aside system (btrfs)

Every time the old system is kept (`@old-*` on btrfs), the installer also saves the old
default subvolume, the firmware boot entries and a copy of the EFI partition, and keeps
the EFI and swap IDs unchanged. Run the installer again and it offers to restore:

- Arch is moved into `@arch-*` (nothing is deleted).
- The old system and its boot entries come back; the set-aside folder becomes `@restored-*`.
- `/home` can optionally be rolled back to the snapshot taken before the install (the
  current home is kept as `@home-after-restore-*`).

This only works on btrfs.

## Cleaning up: `arch-remove-old`

Once you trust the new system, run `sudo arch-remove-old`. It lists the old system, the
home snapshot and any leftovers (`@old-*`, `@home-before-arch-*`, `@arch-*`, `@restored-*`,
`@home-after-restore-*`, and tars kept in `/home`) and deletes each one only if you say yes.
Deleting `@old-*` ends the ability to restore.

## Backup tar of an old system

When an old Linux system is going to be erased (its partition is formatted so it cannot go
to `@old-*`, for example ext4 or XFS, or it is on a disk you chose to erase), the installer
lists it and asks whether to save a tar of it first. This covers every Linux system found
on the erased disk, one tar each.

- **Where:** with a kept `/home`, the default is `/home` (in `.arch-installer-backups`).
  Otherwise, and always when starting from scratch, a writable folder on a drive that is
  not erased, such as another drive or a USB stick. Limits are shown as warnings first.
- **Checked:** the tar is read back and verified before anything is formatted or
  partitioned. A failed or unverifiable tar stops the run.
- **Contents:** next to `system.tar.zst` are the manifest, the EFI files (`esp.tar`), the
  firmware entries (`efibootmgr.txt`) and `restore.sh`.

To restore, boot a live USB (any Linux one) and run `bash restore.sh` from that folder. It erases the
partition you pick, recreates the old filesystem (same type, UUID and label where the
filesystem allows; F2FS and JFS cannot set a UUID, so the fstab is patched with a warning),
unpacks the tar and brings back the EFI files and boot entries.

`sudo arch-remove-old` offers to delete tars kept in `/home`; a tar saved elsewhere you
delete yourself.
