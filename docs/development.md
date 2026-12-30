# Development

## Files

| File | Purpose |
|---|---|
| `arch-install.sh` | Entry point; only the order of steps |
| `arch-install.conf.example` | Every prompt key for `--config` / `--unattended` |
| `defaults.conf` | A fork's own default apps, packages and update repo |
| `lib/defaults.sh` | Reads `--config` and `defaults.conf` files |
| `lib/common.sh` | Settings, shared globals, cleanup, questions, preflight |
| `lib/detect.sh` | Read-only discovery of disks and home data |
| `lib/disk.sh` | Planning, partitioning, formatting, subvolumes, mounting |
| `lib/restore.sh` | Saves restore data (manifest, EFI files); restores a set-aside system |
| `lib/backup.sh` | Optional tar of an old non-kept system, saved before formatting |
| `lib/restore-tar.sh` | Copied next to each tar as `restore.sh` |
| `lib/remove-old.sh` | Installed as `arch-remove-old` |
| `lib/desktop.sh` | Desktop list, display manager, AUR helper (`paru-bin`) |
| `lib/hyprland.sh` | Hyprland packages, greetd login, the starting Lua config and Waybar config |
| `lib/apps.sh` | Optional apps and extras, gaming setup, `extra_*` and `post_install` |
| `lib/apps-ask.sh` | The installer's questions about apps and Arch Control |
| `lib/tuning.sh` | pacman/makepkg/reflector settings, timers, SSH and firewall, home snapper, installs colors and helper scripts |
| `lib/portable.sh` | `--portable`: the flow and settings of a portable USB drive; see [portable](portable.md) |
| `lib/portable-disk.sh` | Which drive may be erased for it; any doubt refuses |
| `lib/portable-grub.sh` | Installed on the drive in `/etc/grub.d`: boot entries that choose the graphics driver |
| `lib/boot.sh` | GRUB, Plymouth, Secure Boot |
| `lib/sign-boot.sh` | Installed as `arch-sign-boot` |
| `lib/shell-colors.sh` | Installed as `/etc/profile.d/gentoo-colors.sh` |
| `lib/arch-doctor.sh`, `arch-update.sh`, `arch-rollback.sh`, `arch-apps.sh`, `arch-desktop.sh`, `arch-tools.sh`, `arch-check-updates.sh` | Installed as the helper commands |
| `lib/arch-channel.sh` | Installed as `arch-channel`: chooses stable releases or development pre-releases |
| `lib/nvidia.sh` | NVIDIA detection and driver (experimental). `PCI_DEVICES` points detection at a fake tree |
| `lib/portable-repair.sh` | Repairing a portable drive |
| `lib/arch-portable.sh`, `arch-portable-helper.sh` | `arch-portable` and the root helper of the Portable drive screen |
| `lib/arch-pkg.sh` | Root helper of Arch Control; `lib/arch-pkg-ask.sh` for what asks every time |
| `lib/arch-disks.sh`, `arch-disks-change.sh` | `arch-disks` and the Disks page: btrfs disks, and which one may be written to |
| `lib/arch-settings.sh`, `arch-firewall.sh`, `arch-udev.sh` | The Settings, Firewall and Devices pages, and the same from a terminal |
| `lib/arch-service.sh`, `arch-timer.sh` | The Services and Timers pages, and the same from a terminal |
| `lib/gui.sh`, `ui/ArchUi/Installer/` | The installer in a window: `--gui`, and the questions `--ask-window` sends |
| `lib/bundle.sh` | A bundle installed with a new system: reading the list, and installing it last |
| `lib/live.sh` | Differences between live systems (tools, live disk, Arch bootstrap image) |
| `lib/remove-apps.sh` | Removal for `arch-apps --remove`, and the list of apps removed or left out |
| `lib/install-ui.sh` | Installs Arch Control from the matching release |
| `ui/` | Arch Control (.NET 10, Photino). Test with `dotnet test ui/ArchUi.Tests`; set `ARCH_UI_DOCTOR` to a script to run the app against sample output |
| `lib/arch-check-updates.service`, `.timer` | User units for the update check (weekly unless a user chose otherwise) |
| `lib/install-tools.sh` | Installs the helper commands (the installer calls it; it also updates an installed system from an unpacked release) |
| `lib/system.sh` | pacstrap, configuration, reboot |
| `tests/` | The KVM test suite ([testing](testing.md)); `tests/clean.sh` frees its space |
| `VERSION` | Release number |
| `DEV_VERSION` | On `development`: the release being worked towards |

## Code style

- One file, one purpose. Keep files short and readable; 500 lines is the ceiling.
- Strict OTBS: an opening brace never sits on its own line.
- `set -euo pipefail`; 4-space indent; quote expansions; `local` in functions.
- No placeholders for the user to fill in. Detect values or ask for them.
- Every prompt goes through `choose`, `ask_yes_no` or `ask_text` with a key, so it can be
  answered from a config file. Never call `read` directly in an install step, and keep
  `arch-install.conf.example` in step with the keys. Destructive questions get no default.

## Safety rules

- Ask every question first. Change nothing before the plan is confirmed.
- Never format, wipe or partition any device of a home filesystem being kept.
- Find things by content (blkid, `@home`, partition type), never by device name.
- Shared btrfs (system and home together): never `mkfs`. Move the old system into
  `@old-*`; delete nothing.
- A failed install must be safe to run again.
- Any old Linux system the install erases gets a tar offer, and a failed or unverifiable
  tar stops the run.

## Release

Change the number in `VERSION` and push to `main`. GitHub Actions checks the scripts,
builds `arch-installer.tar.gz`, tags the commit `v<version>` and publishes the release.
If that release already exists nothing happens, so other pushes do not republish.

```bash
echo 0.2.0 > VERSION
git commit -am "Release 0.2.0" && git push
```

Pushing a `v*` tag by hand also works, but the tag must match `VERSION`.

## Testing the development branch

Every push to `development` publishes a pre-release named `v<DEV_VERSION>-dev-<number>`
(`v2.0.0-dev-01`, `-02`, ...), with the same files as a release. Stable systems never see it,
and only the five newest are kept. `DEV_VERSION` is the release being worked towards; `VERSION`
stays at the last release, so merging to `main` publishes nothing until it is changed.

- **First time, on a system with a released version:** download `arch-installer.tar.gz` from the
  pre-release and run `arch-tools update --file arch-installer.tar.gz`.
- **Switch:** `arch-channel stable` or `arch-channel development`. `arch-channel` alone shows the
  channel.
- **Update:** `arch-tools update` follows the channel.
- A switch changes the helper commands and Arch Control only, not packages or system settings.
- To install a new system from development, use the pre-release tar. A git checkout says it is
  the released version, so `--gui` from a checkout fetches that release's window: set
  `ARCH_INSTALLER_UI_FILE` to a downloaded `arch-ui-linux-x64.tar.gz` instead.

## Known gaps

- The blue MokManager enrollment screen, Plymouth, and booting into snapshots with
  `grub-btrfs` have not been exercised; plain and Secure Boot boots are covered by the VM
  tests ([results](test-results.md)).
- Real hardware: one fresh install has been reported working (Secure Boot enrollment failed, see
  [test results](test-results.md)); keep-home, backup and restore have only run in VMs.
- A home already mounted in the live session may not be detected.
- 2.0: the `--gui` window and portable drives have not been tried on real hardware
  ([results](test-results.md#20-development-builds)).
- 2.0: the disk manager has only run on virtual disks; starting with a disk of a two-copy
  filesystem missing (the `degraded` steps in [system.md](system.md#disks-20)) is untested.
- 2.0, still to do: try a portable drive on two real PCs (it boots each entry that applies;
  network, sound and graphics work; a full update and reboot on both; installing a PC from it and
  building a second drive from it).
- Only one user from a kept home is created.
- No NVIDIA driver; no TPM or disk encryption; no encrypted drives, LVM or RAID; no
  `/home` as a folder on a non-btrfs system partition; no Windows resize.
