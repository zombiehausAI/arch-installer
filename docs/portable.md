# Portable drive

A full, writable Arch system on a USB drive that boots on different PCs, stays up to date and
carries the installer. A SATA SSD in a USB enclosure works well; it must be 64 GB or more.

**In development** (the `development` branch). It has been tested in virtual machines only.

```bash
bash arch-install.sh --portable
```

Without `--portable`, the installer asks at the start whether to make one.

On a system that already has the helper commands, no live USB is needed:

```bash
arch-portable            # the drives, and why one cannot be used
arch-portable build      # make one (erases it)
arch-portable repair     # new system on one, keeping /home
```

Arch Control has the same under **Portable drive**. It asks for your password every time you
make or repair a drive. Both use the installer of the release your tools are from, downloaded
once and checked against its published checksum (a portable drive carries its own). Making a
drive from an installed Arch system rather than a live USB has not been tested yet.

## Starting with your packages

A new or repaired drive can install a [bundle](installing.md#a-bundle-of-your-own-20) as well.
From a terminal or the live USB it is a question (a file or a link). In Arch Control, pick one of
**your own bundles** under **Also install a bundle**; if it has AUR packages, tick the box to
build them too.

## Repair, keep my files

For a drive whose system broke. Run it from another system, never from that drive
(`arch-portable repair`, or `bash arch-install.sh --repair`). Only a drive this installer made
is offered.

- **Kept:** `/home`, your user, the computer name, the timezone and saved networks.
- **Replaced:** the system. Other changes in `/etc` do not carry over, and users other than
  yours are not created again.
- Nothing is formatted. The old system stays on the drive in an `@old-*` folder; you are asked
  whether to delete older copies, to free space.
- A repair that fails partway can be run again.
- A drive whose `/home` is on another filesystem is refused.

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

- The clock is kept in local time, as Windows expects. On a PC whose clock is UTC the drive
  is hours off until it syncs; the installer on it waits for that before it starts.
- SSH is installed but off: `sudo systemctl enable --now sshd`.
- The installer itself: run `arch-installer`. It first upgrades the drive's system, and stops
  for a restart if the kernel changed. `arch-tools update` also updates this copy.

## In a window

On a live system with a desktop, the installer can ask its questions in a window:
`bash arch-install.sh --gui --portable` ([how it works](installing.md#in-a-window)). A portable
drive has **Arch Installer** in its app menu (or `arch-installer --gui`), to install Arch on the
PC it is started on, or to make another drive. Only the window opens when the drive has Arch
Control; without it, a terminal opens too, while the window is fetched. A drive made before
2.0.0-dev-18 gets the entry when it is repaired.

## Not tried yet

Real hardware, building a drive from an installed system, and a second drive built from a
drive. See [what was tested](test-results.md).
