# Portable drive

A full, writable Arch system on a USB drive that boots on different PCs, stays up to date and
carries the installer. A SATA SSD in a USB enclosure works well; it must be 64 GB or more.

**In development** (the `development` branch). It has been tested in virtual machines only.

```bash
bash arch-install.sh --portable
```

Without `--portable`, the installer asks at the start whether to make one.

## Before you make one

- **Secure Boot must be off** on every PC that starts the drive. On a Windows PC with
  BitLocker, turning it off can make Windows ask for its recovery key. Without the key the
  Windows drive stays locked, so have it first.
- **The drive is not encrypted.** Whoever holds it can read your files and saved Wi-Fi
  passwords. Keeping it safe is up to you.

## Which drive can be chosen

The drive is erased, so any doubt refuses it, and the installer says why. It must be a USB
drive of 64 GB or more with a serial number. It is refused if it holds the running system, has
a mounted partition or swap, is used by this computer's `fstab`, encryption, LVM or RAID, or
shares a filesystem with another drive (such as a `/home` spread over several). You confirm it
by typing the last 4 characters of its serial number, and it is checked again right before it
is erased. A Linux system already on it gets the usual [backup](backup-and-restore.md) offer.

## What is not changed on the building computer

No firmware boot entries, no next-boot setting, no clock, no mirror list, and no package sync
or upgrade. If a tool is missing, it asks before installing it.

## What is on the drive

- A 1 GB EFI partition and one btrfs for system and home, mounted `noatime,compress=zstd`.
  Swap is zram (compressed memory).
- KDE Plasma unless you choose another desktop, with your user and password.
- Graphics drivers for any PC, with a boot menu:

  | Entry | For |
  |---|---|
  | Normal (default) | AMD, Intel, older NVIDIA |
  | NVIDIA | GTX 16, RTX 20 and newer |
  | Safe graphics | a black screen |

- The clock is kept in local time, as Windows expects.
- SSH is installed but off: `sudo systemctl enable --now sshd`.
- The installer itself: run `arch-installer`. It first upgrades the drive's system, and stops
  for a restart if the kernel changed. `arch-tools update` also updates this copy.

## Not there yet

Repairing or rebuilding a drive, the `arch-portable` command, the Arch Control screen and the
graphical installer are [planned](portable-drive-plan.md).
