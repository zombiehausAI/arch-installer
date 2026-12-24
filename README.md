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

## Unattended

Every question has a key (see `arch-install.conf.example`). Put the answers in a file
and nothing is asked:

```bash
cp arch-installer/arch-install.conf.example my.conf   # edit it, then:
bash arch-installer/arch-install.sh --config my.conf --unattended
```

With `--unattended` an unanswered question stops the script before anything is changed,
unless it has a default (hostname, timezone, secure boot, restore). The disk, the layout,
the backup choice and `confirm=yes` have no default on purpose: they decide what is
erased. Without `--unattended`, the file only pre-answers and the rest is asked. The file
is read, never run, and may hold a plain `password`; use `password_hash` or keep the file
private.

## Choices

When a home or an existing Linux system is found you pick one of three:

- **Keep the current layout:** nothing is formatted. The old system moves to `@old-*`
  on its partition and a fresh system is created next to your home. Moving into
  `@old-*` needs a btrfs system partition, so this is offered only for btrfs. A
  system on ext4, XFS or another filesystem cannot be kept in place: it is listed,
  and you can only reformat it or start from scratch.
- **Reformat everything except /home:** EFI, swap and system are formatted. The old
  system is erased and cannot be restored. Needs a separate home to keep.
- **Start from scratch:** a disk is erased and laid out like the author's machine
  (EFI 488M, swap ~60G, btrfs system ~240G with openSUSE-style subvolumes, btrfs
  `@home` for the rest; disks under 400 GB get a smaller one-filesystem layout).

If a btrfs Linux system is found but no home can be kept (for example `/home` is
inside the system partition), keeping the layout moves the whole old system, with its
`/home`, to `@old-*` and makes a new `@home`.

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

## Backup tar of an old system

When the old system's partition is going to be formatted (so it cannot go to `@old-*`,
for example it is ext4 or XFS), the installer asks whether to save a tar of it first.
You choose where: your kept `/home` (default, in `.arch-installer-backups`) or any
writable folder, such as another drive. The warnings are shown before you decide. The
tar is read back and checked before anything is formatted. Next to it are the EFI
files, the firmware entries and `restore.sh`.

To restore, boot a live USB and run `bash restore.sh` from that folder. It erases the
partition you pick, recreates the old filesystem (same type, UUID and label where the
filesystem allows), unpacks the tar and brings back the EFI files and boot entries.
`sudo arch-remove-old` offers to delete tars kept in `/home`; a tar saved elsewhere
you delete yourself.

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

- **Desktop of your choice, kept minimal:** KDE Plasma, GNOME, COSMIC, Xfce, Cinnamon,
  MATE, LXQt, Budgie, or none (boots to a text console login). Each gets the desktop, a
  terminal, a file manager and the network, sound and Bluetooth bits, and nothing else:
  no office suite, mail client, games or software store. PipeWire, NetworkManager and
  Bluetooth come with every desktop choice. The lists are in `lib/desktop.sh`.
- **Your applications:** you are asked which to install: `brave` and `vscodium` (both
  from the AUR, built with `paru`) and `firefox`. The default is brave and vscodium.
- **AUR ready:** `paru` is built from the AUR for your user during the install.
- **Boot splash:** Plymouth (`bgrt` theme), a quiet kernel command line and a hidden GRUB
  menu (press Esc during boot to show it).
- **Snapshots:** Snapper with `snap-pac` (a snapshot before and after each pacman run).
  `grub-btrfs` adds the snapshots to the GRUB menu so you can boot into one.
- **All firmware:** every `linux-firmware` part (including the server NIC ones),
  `sof-firmware`, `alsa-firmware`, `alsa-ucm-conf`, `wireless-regdb`, `fwupd`, both AMD and
  Intel microcode, and the three AUR firmware packages that silence mkinitcpio warnings.
- **Network:** NetworkManager runs on every install, with its own front end per desktop
  (Plasma's `plasma-nm`, GNOME and COSMIC built in, `nm-applet` on the rest). With no
  desktop, `nmtui` (a menu) and `nmcli` connect to Wi-Fi from the console, and a note in
  `/etc/motd` says how. The Wi-Fi regulatory country is copied from the live session. The
  Wi-Fi and network connections saved in the live session are copied to
  the new system (you are asked), after any found on your old system.
- **Graphics:** Mesa with the AMD and Intel drivers. NVIDIA is not set up; install its
  driver yourself.
- **Timezone** is asked: your old system's, else the live session's, else
  America/Chicago. Locale and keymap (en_US, us) are set in `lib/common.sh`.

## Secure Boot

Arch has no boot loader that firmware trusts, so the installer boots it through **shim**,
the same way openSUSE and Fedora do, with GRUB and the kernel signed by a key made during
the install. Secure Boot can stay on, and no firmware reset is needed.

- **shim:** if any EFI partition already has one (for example openSUSE's), it is reused.
  Otherwise Fedora's signed shim is downloaded. It is copied before anything is formatted.
- **First boot:** shim starts a blue key screen once. Choose *Enroll MOK*, *Continue*,
  *Yes*, type **your account password** (US keyboard), then *Reboot*. Arch starts after that.
- **Updates:** a pacman hook (`arch-sign-boot`) rebuilds and re-signs GRUB and the kernel
  whenever either is upgraded. The key is in `/etc/secure-boot`; back it up.
- **Revoked shims:** Microsoft's 2011 signing CA expired in June 2026 and some older shims
  were then revoked. A shim that already boots on this computer works; one copied from
  elsewhere may not. If shim will not start, enable "Microsoft 3rd party UEFI CA" in the
  firmware setup (some Secured-core PCs ship with it off).
- **Not signed:** the initramfs and `grub.cfg` are not checked by shim, the same as on
  other distributions.
- If Secure Boot is off you are asked whether to set it up for later. A TPM is not
  needed: it only matters for disk encryption, which is not supported.

## Files

| File | Purpose |
|---|---|
| `arch-install.sh` | Entry point and order of steps |
| `arch-install.conf.example` | Every answer key, for `--config` |
| `lib/common.sh` | Settings, cleanup and questions |
| `lib/detect.sh` | Finds home data |
| `lib/disk.sh` | Partitions, formats and mounts |
| `lib/restore.sh` | Saves what a restore needs; restores a set-aside system |
| `lib/backup.sh` | Optional tar of the old system before it is formatted |
| `lib/restore-tar.sh` | Saved beside the tar as `restore.sh` |
| `lib/remove-old.sh` | Becomes `arch-remove-old` on the new system |
| `lib/desktop.sh` | Desktop choice, display manager, AUR helper |
| `lib/boot.sh` | GRUB, Plymouth and Secure Boot |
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
