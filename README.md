# arch-installer

Installs Arch Linux with KDE Plasma (Wayland) from a Fedora live USB. UEFI only.
It looks for existing `/home` data and offers to keep it.

> **This erases disks and partitions.** It has been rehearsed on virtual disks with
> package installation and boot setup simulated, not yet run on real hardware.
> Back up your data first.

## Use

1. Turn Secure Boot off and boot a Fedora live USB in UEFI mode.
2. Connect to the network.
3. Download `arch-installer.tar.gz` from the latest release, then:

```bash
tar -xzf arch-installer.tar.gz
bash arch-installer/arch-install.sh
```

All questions come first. Nothing is changed until you answer yes to the plan.

## Choices

When a home is found you pick one of three:

- **Keep the current layout:** nothing is formatted. The old system moves to `@old-*`
  on its partition and a fresh system is created next to your home.
- **Reformat everything except /home:** EFI, swap and system are formatted.
If a Linux system is found but no home can be kept (for example `/home` is inside
the system partition), you are asked too: keep the layout (the old system, with its
/home, moves to `@old-*` and a new `@home` is made) or start from scratch.

- **Start from scratch:** a disk is erased and laid out like the author's machine
  (EFI 488M, swap ~60G, btrfs system ~240G with openSUSE-style subvolumes, btrfs
  `@home` for the rest; disks under 400 GB get a smaller one-filesystem layout).

## Going back, and cleaning up

Every time the old system is kept (`@old-*` on btrfs), the installer also saves the
old default subvolume, the firmware boot entries and a copy of the EFI partition, and
keeps the EFI and swap IDs unchanged. Run the installer again and it offers to
restore: Arch is moved into `@arch-*` (nothing is deleted), the old system and its
boot entries come back, and `/home` can be rolled back to the snapshot taken before
the install. This only works on btrfs.

Once you trust the new system, run `sudo arch-remove-old`. It lists the old system,
the home snapshot and any leftovers, and deletes each one only if you say yes.
Deleting `@old-*` ends the ability to restore.

## What can be kept

| Existing layout | What happens |
|---|---|
| Separate btrfs home | Home is not formatted. The system partition is. |
| btrfs `/home` on the system partition | Not formatted. The old system moves to `@old-*`. |
| Separate ext2/3/4, XFS, F2FS or JFS `/home` | Home is not formatted. The system partition is. |

Not supported: `/home` as a plain folder on a non-btrfs system partition (the system
partition is reformatted as btrfs), other filesystems, LVM, RAID and encrypted drives.

In all cases the EFI partition is formatted unless it holds Windows boot files, and
the swap partition is recreated.

## What you get

Plasma with Plasma Login Manager, PipeWire, NetworkManager, Bluetooth, GRUB, and
Snapper with automatic snapshots. Booting into a snapshot to roll back is not set up.
Timezone, locale and keymap (America/Chicago, en_US, us) are set in `lib/common.sh`.

## Files

| File | Purpose |
|---|---|
| `arch-install.sh` | Entry point and order of steps |
| `lib/common.sh` | Settings, cleanup and questions |
| `lib/detect.sh` | Finds home data |
| `lib/disk.sh` | Partitions, formats and mounts |
| `lib/restore.sh` | Saves what a restore needs; restores a set-aside system |
| `lib/remove-old.sh` | Becomes `arch-remove-old` on the new system |
| `lib/system.sh` | Packages and configuration |

## Release

Change the number in `VERSION` and push to `main`. GitHub Actions checks the scripts,
builds `arch-installer.tar.gz`, tags the commit `v<version>` and publishes the release.
If that release already exists nothing happens, so other pushes do not republish.

```bash
echo 0.2.0 > VERSION
git commit -am "Release 0.2.0" && git push
```

Pushing a `v*` tag by hand also works, but the tag must match `VERSION`.
