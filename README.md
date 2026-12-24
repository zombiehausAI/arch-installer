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

## What can be kept

| Existing layout | What happens |
|---|---|
| Separate btrfs home | Home is not formatted. The system partition is. |
| btrfs `/home` on the system partition | Not formatted. The old system moves to `@old-*`. |
| Separate ext4 or XFS `/home` | Home is not formatted. The system partition is. |

Not supported: `/home` as a plain folder on an ext4 or XFS system partition, and
encrypted drives.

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
| `lib/system.sh` | Packages and configuration |

## Release

Push a tag starting with `v`. GitHub Actions checks the scripts, builds the tar and
publishes the release.

```bash
git tag v0.1.0
git push origin v0.1.0
```
