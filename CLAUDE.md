# arch-installer

Bash installer for Arch Linux with KDE Plasma (Wayland), run from a Linux live USB
(UEFI only; tested with Fedora's). It finds existing `/home` data and offers to keep it. It formats disks,
so a mistake here destroys data.

## Layout

| File | Purpose |
|---|---|
| `arch-install.sh` | Entry point; only the order of steps |
| `arch-install.conf.example` | Every prompt key for `--config` / `--unattended` |
| `defaults.conf` | A fork's own default apps, packages and update repo; all commented out here |
| `lib/defaults.sh` | Reads `--config` and `defaults.conf` files; installed for `arch-apps` and `arch-tools` |
| `lib/common.sh` | Settings, shared globals, cleanup, questions, preflight |
| `lib/live.sh` | What differs between live systems: hides the live disk, installs the tools, and runs in the Arch bootstrap image where there is no `dnf` or `pacman` |
| `lib/detect.sh` | Read-only discovery of disks and home data |
| `lib/disk.sh` | Planning, partitioning, formatting, subvolumes, mounting |
| `lib/restore.sh` | Saves restore data (manifest, EFI files); restores a set-aside system |
| `lib/backup.sh` | Optional tar of an old non-kept system, saved before formatting |
| `lib/restore-tar.sh` | Copied next to each tar as `restore.sh`; recreates the filesystem and unpacks |
| `lib/remove-old.sh` | Installed as `arch-remove-old` on the new system; deletes the kept old data |
| `lib/desktop.sh` | Desktop list (minimal package sets), display manager, AUR helper (paru-bin) |
| `lib/apps.sh` | Optional apps and extras (games, kernels, tools), gaming sysctl/groups, `extra_*` and `post_install` |
| `lib/apps-ask.sh` | The installer's questions about apps and Arch Control |
| `lib/nvidia.sh` | NVIDIA card detection and the optional, experimental driver |
| `lib/arch-pkg.sh` | Installed as `arch-pkg` with Arch Control: the only root part of Arch Control besides the health check (pkexec): packages, app setup and removal, desktops, tool updates and the release channel; fixed requests only |
| `lib/arch-pkg-ask.sh` | Installed as `arch-pkg-ask`: firewall off, adding a udev rules file, creating a system timer and changing disks, which ask for the password every time |
| `lib/arch-settings.sh`, `arch-firewall.sh`, `arch-udev.sh` | Installed as `arch-settings`, `arch-firewall` (ufw ports) and `arch-udev` (your own device rules); behind Arch Control's Settings, Firewall and Devices pages |
| `lib/arch-disks.sh`, `arch-disks-change.sh` | Installed as `arch-disks` (btrfs disks: show, scrub, add, remove, replace, mirror, storage); the second file holds the changes and the rules for which disk may be written to. Behind Arch Control's Disks page |
| `lib/arch-service.sh`, `arch-timer.sh` | Installed as `arch-service` (systemd services) and `arch-timer` (timers you make), system and user; behind Arch Control's Services and Timers pages |
| `lib/remove-apps.sh` | `arch-apps --remove`: uninstalls apps with unused dependencies, keeps shared and system packages, records them (and the defaults left out at install) so they are not reinstalled |
| `lib/tuning.sh` | pacman/makepkg/reflector settings, upkeep timers, home snapper, installs shell colors and helper scripts |
| `lib/shell-colors.sh` | Installed as `/etc/profile.d/gentoo-colors.sh` |
| `lib/arch-doctor.sh`, `arch-update.sh`, `arch-rollback.sh`, `arch-apps.sh`, `arch-desktop.sh`, `arch-tools.sh` | Installed as `arch-doctor`, `arch-update`, `arch-rollback`, `arch-apps` (installs missing default apps from `DEFAULT_APPS` in `apps.sh`), `arch-desktop` (adds or removes a desktop using the lists in `desktop.sh`), `arch-tools` (updates the installed tools from the latest release) |
| `lib/arch-channel.sh` | Installed as `arch-channel`: switches the helper commands and Arch Control between releases and the `development` pre-releases |
| `lib/arch-check-updates.sh`, `.service`, `.timer` | Installed as `arch-check-updates` and the user timer that runs it (weekly, or `--every daily|monthly`); notifies only |
| `lib/install-tools.sh` | Installs all the helper commands; used by the installer and to update an installed system from an unpacked release |
| `lib/install-ui.sh` | Downloads and installs Arch Control from the matching release; used by the installer and `arch-tools --install-ui` |
| `ui/` | Arch Control, the optional .NET Photino app (health, updates, packages (with apps and desktops), firewall, devices, disks, services, timers, portable drive, logs and settings screens, tray icon); front end over the helper commands, never runs as root (changes go through `arch-pkg`) |
| `lib/gui.sh` | `--gui`: the installer's questions in a window (`ui/ArchUi/Installer`, Arch Control started with `--installer`); it only passes questions and answers |
| `lib/bundle.sh` | `bundle=`: a package list (file or https link) installed last with a new system or portable drive; only names are read, failures only warn, AUR ones are asked about |
| `lib/portable.sh` | `--portable`: the flow and settings of a portable USB drive; see `docs/portable.md` |
| `lib/portable-disk.sh` | Which drive may be erased for it; any doubt refuses |
| `lib/portable-grub.sh` | Installed on the drive in `/etc/grub.d`: boot entries that choose the graphics driver |
| `lib/portable-repair.sh` | `--repair`: a new system on a portable drive that keeps `/home`; accepts only a drive with the marker |
| `lib/arch-portable.sh`, `arch-portable-helper.sh` | Installed as `arch-portable` (list, build, repair from an installed system) and, with Arch Control, as the root helper of its Portable drive screen (answers on stdin, every one checked) |
| `lib/boot.sh` | GRUB, Plymouth, Secure Boot (reuses an existing shim, else Fedora's; own MOK key) |
| `lib/sign-boot.sh` | Installed as `arch-sign-boot`; builds and signs the GRUB image and kernel |
| `lib/system.sh` | pacstrap, configuration, reboot |
| `docs/` | The documentation; `README.md` is the only other documentation file in the root |
| `tests/` | KVM test suite (`tests/run.sh`); see `docs/testing.md` |
| `VERSION` | Release number; changing it on `main` publishes `v<version>` and the tar |
| `DEV_VERSION` | The release `development` works towards; its pushes publish `v<it>-dev-NN` pre-releases |
| `.github/workflows/release.yml` | Checks on push; a new `VERSION` (or a matching `v*` tag) publishes the tar |

## Code style

- One file, one purpose. Keep files short and readable; 500 lines is the ceiling.
- Strict OTBS: an opening brace never sits on its own line.
- `set -euo pipefail`; 4-space indent; quote expansions; `local` in functions.
- No placeholders for the user to fill in. Detect values or ask for them.
- Every prompt goes through `choose`, `ask_yes_no` or `ask_text` with a key, so it can be
  answered from a config file or in the `--gui` window. Never call `read` directly in an install step, and keep
  `arch-install.conf.example` in step with the keys. Destructive questions get no default.

## Working rules

- Edit one file at a time, with the whole project in mind.
- Fix any issue you find as you find it.
- Before finishing, all of these must pass:

```bash
for f in arch-install.sh lib/*.sh; do bash -n "$f"; done
shellcheck -x arch-install.sh lib/remove-old.sh lib/restore-tar.sh lib/sign-boot.sh \
    lib/arch-doctor.sh lib/arch-update.sh lib/arch-rollback.sh lib/arch-apps.sh lib/arch-desktop.sh lib/arch-tools.sh lib/arch-channel.sh lib/arch-check-updates.sh lib/install-tools.sh lib/install-ui.sh lib/arch-pkg.sh lib/arch-settings.sh lib/arch-firewall.sh lib/arch-disks.sh lib/arch-udev.sh lib/arch-timer.sh lib/arch-service.sh lib/arch-pkg-ask.sh lib/arch-portable.sh lib/arch-portable-helper.sh lib/remove-apps.sh lib/nvidia.sh lib/apps.sh lib/defaults.sh lib/tuning.sh \
    lib/hyprland.sh lib/live.sh lib/portable-grub.sh tests/run.sh tests/clean.sh
dotnet test ui/ArchUi.Tests   # when ui/ changes
```

- Search for current information before relying on memory for Arch or Fedora
  package names, services and defaults.

## Safety invariants

- Ask every question first. Change nothing before the plan is confirmed.
- Never format, wipe or partition any device of a home filesystem being kept. It can
  span several drives, including whole drives with no partition table.
- Find things by content (blkid, `@home`, partition type), never by device name.
  `nvme0` and `nvme1` can swap between boots.
- `detect.sh` mounts read-only. Query devices with `probe` (`blkid -p`).
- Shared btrfs (system and home together): never `mkfs`. Move the old system into
  `@old-*`; delete nothing.
- A failed install must be safe to run again.
- Any old Linux system the install erases (the formatted system partition in keep mode, or any
  on the erased disks in scratch mode) gets a tar offer. `backup_old_system` runs in `main`
  before `partition_new` and `build_system`, and a failed or unverifiable tar stops the run.
- Never run the installer, or any disk command, against this machine's real disks.

## Target layout

- Disks over 400 GB: ESP 488M, swap 61035M, system btrfs 244140M, home btrfs (rest).
- Smaller disks: ESP 1G, swap 8G, one btrfs for system and home.
- System subvolumes as openSUSE lays them out: `@`, `@/{home,var,usr/local,srv,root,opt,
  .snapshots}`, with `@/.snapshots/1/snapshot` as the default. `var` is nodatacow.
- Home is `@home` for new installs. Existing `@home`, `home`, `@/home` and separate
  ext2/3/4, XFS, F2FS and JFS home partitions are recognized (`HOME_FS_TYPES` in `detect.sh`).

## Modes

`MODE=new` is from scratch. `MODE=keep` keeps a home; `KEEP_LAYOUT=yes` also leaves ESP,
swap and system unformatted (`keeps_system` covers it and the shared-btrfs case). `HOME_NEW=yes` is keep-layout with
no home to keep: a new `@home` is made on the old system's btrfs.

## Portable drive

`--portable` must not change the building computer (no `efibootmgr`, `hwclock`, `mokutil`,
host mirror list, package sync or upgrade), and offers only a drive that passes every rule in
`lib/portable-disk.sh`. Secure Boot stays off there. The `portable` VM scenario checks this.

## Testing

Rehearse disk changes on sparse files attached with `losetup -fP`, never on real
disks. Override `list_disks` to return only the loop devices, and stub `dnf`,
`pacstrap`, `arch-chroot`, `efibootmgr`, `systemctl` and `curl`. Scenarios to cover:

1. Separate btrfs home spanning two drives (also with the drive order swapped)
2. `@/home` on the system partition
3. Separate ext4 home partition
4. Blank disk, both large and small
5. A failed package install followed by a second run
6. Keep-layout with a separate btrfs system partition and with a shared one
7. Scratch install over a disk holding an ext4 Linux system, with the tar saved elsewhere,
   then `restore.sh` onto a fresh partition

Each run that keeps a home must leave a marker file in it intact.

## Known gaps

- Real hardware: one fresh install (2026-12-25 report, `MODE=new`) worked and booted KDE, but Secure Boot
  enrollment failed at the blue MokManager screen. Keep-home (`MODE=keep`, reformat the system,
  2026-12-25, v1.1.0) also worked: `@home` intact, booted into it. The set-aside, tar backup and
  restore have no real-hardware report. The VM suite (`tests/run.sh`, results in `docs/test-results.md`)
  installs and boots every scenario, including Secure Boot.
- A home already mounted in the live session may not be detected.
- Only one user from a kept home is created.
- Booting into snapshots (grub-btrfs), Plymouth and the MokManager enrollment screen have not
  been exercised by any test.
- The optional NVIDIA driver (`lib/nvidia.sh`) has no real-hardware report; no VM test can cover it. TPM and disk encryption are not handled.
- No support for encrypted drives, LVM or RAID, or `/home` as a folder on a non-btrfs system partition.
