# Test results

What has been tested, how, and what has not. The tests run the real installer in a KVM
virtual machine ([how the suite works](testing.md)); nothing here was run against a real
machine's disks.

## Test setup

| | |
|---|---|
| Host | openSUSE Tumbleweed, QEMU 11.1.3 with KVM, OVMF (UEFI) firmware |
| Installer environment | Fedora 45 Workstation live ISO (the installer runs from a live USB like this) |
| Old system for keep/restore tests | openSUSE Tumbleweed minimal VM image (EFI + btrfs with `@/home`, as on the author's machine) |
| Installed system | Arch Linux, current packages from the mirrors at the time of the run (kernel 7.3.10) |
| Date of the runs | 2026-12-24 and 2026-12-25 (see "Release 1.1.0" below for what ran against which code) |

Each scenario builds its disks, runs the installer unattended, checks the result from the
live session, then **powers off, boots the installed Arch from the same disks** and checks it
from the inside (services, firewall, snapshots, `arch-doctor`).

## Results

Status: **passed** means the install checks and, where listed, the boot checks all passed. All 24 scenarios passed.

| Scenario | What it covers | Result |
|---|---|---|
| `blank-small` | Scratch install on a blank 40 GB disk (one btrfs for system and home); `/home` snapshots opted into (one daily, one weekly); after boot: `arch-apps`, then `arch-desktop add xfce` (login screen switched, Flathub for the user and no system remote) and `arch-desktop remove xfce` (packages other software needs are kept) | passed, booted |
| `blank-large` | Blank 500 GB disk plus a second 100 GB disk: 488M EFI, 61035M swap, 244140M system, home on the rest spanning both disks | passed, booted |
| `hyprland` | Hyprland desktop: greetd login, Lua config in the home and `/etc/skel`, `Hyprland --verify-config` | passed, booted |
| `full-defaults` | KDE Plasma with the default apps: brave, brave-origin, vscodium, vlc, Steam, Wine, DXVK (and its Vulkan and 32-bit libraries), lug-helper, OBS, Discord, Mumble, Moonlight, Sunshine, game libraries; Sunshine firewall rules; AUR builds; gaming settings; KVM and libvirt | passed, booted |
| `desktop-gnome` | GNOME: GDM login, Wayland session, GNOME text editor, Papers, File Roller, GPaste, the tray-icon and clipboard extensions switched on by a system dconf default, power-profiles-daemon, Flathub for the user only | passed, booted |
| `desktop-cosmic` | COSMIC: `cosmic-greeter`, Wayland session, COSMIC text editor, Papers, power-profiles-daemon | passed, booted |
| `desktop-xfce` | Xfce: LightDM, notifications, sound plugin and `pavucontrol`, screensaver, `blueman`, Mousepad, Papers, Xarchiver, Clipman | passed, booted |
| `desktop-cinnamon` | Cinnamon: LightDM, `blueman`, Xed, Xreader, File Roller, Parcellite, power-profiles-daemon | passed, booted |
| `desktop-mate` | MATE: LightDM, terminal, power manager, screensaver, media controls, `pavucontrol`, Pluma, Atril, Engrampa, Parcellite | passed, booted |
| `desktop-lxqt` | LXQt: SDDM, `lxqt-clip`, FeatherPad, Papers, `blueman` | passed, booted |
| `desktop-budgie` | Budgie (Wayland-only): LightDM, `copyq` started at login, `pavucontrol`, GNOME text editor, Papers, File Roller, power-profiles-daemon | passed, booted |
| `ext4-home` | Reformat everything except a separate ext4 `/home`; home keeps its marker file, UUID and label; old ext4 system erased | passed, booted |
| `home-two-drives` | btrfs `/home` across two whole drives with no partition tables, kept while the system is reformatted | passed, booted |
| `home-two-drives-swapped` | The same with the drives joined in the opposite order | passed, booted |
| `keep-separate` | Keep layout with a separate btrfs system partition and a separate btrfs home: nothing formatted, the old system set aside as `@old-*`, ESP volume ID unchanged | passed, booted |
| `tumbleweed-keep` | Keep layout next to a real openSUSE Tumbleweed with `@/home` on the system partition; home marker intact; old system set aside | passed, booted |
| `tumbleweed-restore` | The above, then a second run that restores Tumbleweed (default subvolume, `@arch-*`, `@restored-*`, EFI files) | passed (no boot step) |
| `tar-backup` | Scratch install over an ext4 system with a tar saved on another drive and verified; then `restore.sh` onto a blank partition: identical data, same UUID and label | passed, booted |
| `failed-rerun` | A second install over a finished one on the same disk (stale firmware boot entry) | passed, booted |
| `secure-boot` | Install with the shim plan, then boot with Secure Boot enforced: shim, then our signed GRUB, then our signed kernel; key in shim's list | passed, booted (key enrolled directly, see below) |

### What the installed system was checked for

UEFI boot, root on the snapper snapshot, NetworkManager running, `sshd` listening on port 22
(no root login), `ufw` active with SSH allowed, snapper working, DNS, `/home` mounted,
hardware clock in local time, KVM available (`/dev/kvm`), libvirt answering with its default
network, no failed systemd units, and `arch-doctor` reporting all checks passed. The
`full-defaults` run also checked `brave --version`, `brave-origin --version`, `paru`, VLC, the
gaming `vm.max_map_count`, `uinput` and multilib.

## Bugs the tests found (all fixed)

1. `/boot/grub` did not exist when `grub-mkconfig` first ran, which stopped every install.
2. `ufw` cannot add rules inside a chroot; the SSH rule is now added by a one-time service at
   first boot.
3. Reformatting a partition that held an old ext4 system failed: the old signature survived
   `mkfs.btrfs` and the new filesystem mounted as ext4. The system, EFI and swap partitions
   are now wiped first.
4. After a second install over an earlier one, the earlier "Arch" firmware boot entry pointed
   at a partition that no longer existed and the machine did not boot. Stale entries are now
   removed before installing.
5. Secure Boot setup could not get Fedora's shim: in Fedora 45 the real files are in
   `/usr/lib/efi/shim/<version>/EFI/fedora`, not `/boot/efi`. Both places are used now.
6. The signed GRUB image looked for `grub.cfg` at `/boot/grub`, which does not exist at the top
   of the filesystem when the root is the `@/.snapshots/1/snapshot` subvolume. The boot stopped
   at a `grub>` prompt. The path now comes from `grub-mkrelpath`.
7. One failing AUR build stopped every AUR package: paru aborts the whole transaction, so a
   flaky Sunshine build (a network timeout in its own checks) left out the browser and the other
   apps too. AUR packages are now built one at a time, each retried once, and repo packages fall
   back to one at a time when a batch fails.
8. `extra_aur` never worked in an installer run: the temporary passwordless sudo for the AUR
   builds had been removed by then, so `sudo` asked for a password.
9. `arch-desktop add` did not switch the login screen when there was none (a missing link was
   read as an existing one), and `arch-desktop remove` failed because packages such as `libpulse`
   and `xdg-utils` were still needed by other software. It now keeps what is still needed.
10. Arch's `flatpak` package ships a system-wide Flathub definition, so a system remote appeared
    next to the user one. The installer deletes it and stops pacman from restoring it.
11. The Xfce and MATE package groups lack pieces a desktop needs (notifications, sound control,
    screensaver, terminal, power manager); the missing ones were added to the desktop lists.

## Release 1.1.0

All 24 scenarios were run in full on 2026-12-25 while the release was being built. Changes made
after a scenario passed were re-checked as follows, so the table above is not all one run on
one commit:

- The second full run passed 23 of 24 scenarios (`blank-small` failed on the Flatpak system
  remote, bug 10, since fixed).
- A third run passed `blank-large`, `blank-small`, all seven desktops, `ext4-home` and
  `failed-rerun` on code that already had the Flatpak fix, then `full-defaults` found bugs 7 and
  8.
- After those two fixes, the `base-devel` and `git` defaults and the fallback to one package at
  a time, **only `full-defaults` was rerun, and it passed**. The other scenarios were not rerun
  on that last code, because the changes only touch the package installation steps that
  `full-defaults` exercises (including a nonexistent package next to a real one in both
  `extra_packages` and `extra_aur`).

## 2.0 development builds

Run in late December 2026 with the Fedora live ISO, on an Arch host.

| Scenario | What it covers | Result |
|---|---|---|
| `portable` | A portable drive: the internal disk and firmware entries unchanged; booted alone on fresh firmware | passed, booted (run before repair was added) |
| `portable-repair` | Two repairs of a portable drive; `/home` and computer name kept. It first failed: repair read its settings from an older snapshot, fixed | passed, booted |
| `wizard` | A scratch install answered through `--ask-window` | passed, booted |
| `blank-small` | The unattended install, again after the question functions changed | passed, booted |
| `disks` | `arch-disks` on virtual disks: refusals, preview, add (disk and partition), mirror, replace, remove, storage disk, mount, scrub; restarted with the system on two disks | passed, booted twice |

The other scenarios above have not been rerun on the 2.0 code. Arch Control is covered by unit
tests (`dotnet test ui/ArchUi.Tests`); its service and timer actions were also checked against a
stand-in `systemctl`. **Not tried:** the `--gui` window on a live system, a portable drive on real
hardware or built from an installed system, a real timer created from Arch Control, the Disks page
in the running app, `arch-disks` on real disks, and starting with a disk of a two-copy filesystem
missing.

## Other live systems

Run on 2026-12-27 (Arch Linux host), on the code that added support for other live systems.

| Scenario | What it covers | Result |
|---|---|---|
| `live-arch` | Install from the Arch Linux ISO as a USB disk; the stick is not offered, although the ISO copies itself to RAM and unmounts it | passed, booted |
| `live-debian` | Install from the Debian 13.8 standard live image with 4 GB of RAM, through the Arch bootstrap image; the stick is not offered | passed, booted |
| `bootstrap` | Fedora live forced through the bootstrap image, Secure Boot with the pinned shim download | passed, booted |

Also rerun on that code, all passed: `blank-small`, `blank-large`, `secure-boot`, `ext4-home`,
`home-two-drives`, `home-two-drives-swapped`, `keep-separate`, `tumbleweed-keep`,
`tumbleweed-restore`, `tar-backup` and `failed-rerun`. The desktop scenarios and `full-defaults`
were not rerun.

Found and fixed by these runs: the Arch ISO's USB stick was offered as a disk to erase (nothing
on it is mounted once it has copied itself to RAM), and `chroot` was not found on Debian.

Not tried: Ubuntu, Mint, openSUSE, Nobara and other live systems, any of them on real hardware,
and `restore.sh` installing a missing tool on a live system without `dnf`.

## Installing from a portable drive

Run on 2026-12-29 and 2026-12-30 (Arch Linux host, 6 GB VMs), with
`tests/run.sh --from-portable`: each scenario boots a portable drive made from the working copy
and runs the installer carried on it. All 25 scenarios that apply passed (`live-arch`,
`live-debian` and `bootstrap` need their own live systems). The first full run passed 21; the
other four passed after the fixes below, on a rebuilt drive. The 21 were not rerun on that drive.

The same code then passed all 28 scenarios from their own live systems (`tests/run.sh`).

Found and fixed:

1. On a PC whose clock is UTC, a portable drive starts hours off until it syncs. An install
   begun before that made the new system's package key with the wrong time, and the new system
   then rejected package signatures. The installer on a drive now waits for the clock.
2. Sunshine's build was killed for lack of memory: `makepkg` ran one job per thread. It now
   runs at most one per 2 GB of memory.
3. In the tests themselves: the portable scenarios emptied the live system's mirror list, and a
   passing `portable` run deleted the disks of `portable-repair`.

The `aic94xx-firmware` AUR package was not installed in these runs: its source server refused
the download (HTTP 429). The installer warns and continues; no test checks for that package.

## Reports from real hardware

| Date | What was run | Result |
|---|---|---|
| 2026-12-25 | A fresh install (new layout) from a Fedora live USB, KDE Plasma | Took about 7 minutes and booted into a KDE Plasma desktop. **Secure Boot did not work**: the blue key enrollment screen did not let the tester through, so the system was booted with Secure Boot off. Cause not yet known (the enrollment password is the suspect; see the [Secure Boot page](boot-and-secure-boot.md)). |

| 2026-12-25 | Release 1.1.0, "reformat but keep home" on the tester's main machine | The kept `@home` subvolume was left intact and the machine booted straight into it. `arch-doctor` passed except the signing key, which was not enrolled because Secure Boot was left off and the enrollment was skipped. Secure Boot enrollment has not been retried yet. |

The set-aside (`@old-*`) on real hardware, tar backups, restoring and `arch-remove-old` have no
real-hardware report yet.

## Not tested

- **The blue MokManager key-enrollment screen.** The Secure Boot test puts the installer's key
  directly into shim's key list in the VM's firmware variables, so that screen was not driven.
  Everything else in the chain was exercised: firmware, shim, signed GRUB, signed kernel. Also
  not tested: a shim reused from another distribution's EFI partition, and firmware where the
  Microsoft 3rd party UEFI CA is off. See [boot and Secure Boot](boot-and-secure-boot.md).
- **Real hardware.** Everything above is virtual: virtio disks, QEMU's UEFI firmware, no GPU.
  See "Reports from real hardware" below for the one run outside the VMs.
- **The Python 3.12 option** (`python312` with `uv`), which was added late and left out of the
  runs on purpose.
- **A graphical session.** The VM has no display, so every desktop was installed and booted to
  its login manager (its service running, its session files and packages present) but nobody
  logged in. That includes the GNOME extension defaults, Budgie's CopyQ autostart, the power
  profile switch, the Hyprland clipboard keys, Wobbly Windows in KDE, and the Wayland sessions
  themselves. Budgie's Wayland session starting from LightDM has not been seen.
- **`arch-tools check` and `arch-tools update` over the network**, which need a public release
  with a checksum, and the Sunshine build when the network is slow (it failed once on a timeout
  and passed on retry).
- **Booting into a snapshot** from the GRUB menu (`grub-btrfs`) and `arch-rollback`.
- **Booting a restored system** (the restored Tumbleweed has no known login), and
  `arch-remove-old`.
- The Plymouth boot splash (needs a display).
- Windows on the EFI partition, XFS, F2FS, JFS, ext2 and ext3 homes (only ext4 and btrfs were
  tested), and Wi-Fi network copying.
- NVIDIA, encrypted drives, LVM and RAID are not supported.
