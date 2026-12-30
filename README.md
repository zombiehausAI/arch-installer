# arch-installer

<img src="ui/ArchUi/arch-control.svg" alt="arch-installer icon: a blue stone arch with a white keystone" width="128">

[![Platform](https://img.shields.io/badge/Platform-Linux-FCC624?logo=linux&logoColor=black)](#)
[![Shell](https://img.shields.io/badge/Shell-Bash-4EAA25?logo=gnubash&logoColor=white)](#)
[![License](https://img.shields.io/badge/License-MIT-green)](LICENSE)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/zombiehaus)

Installs Arch Linux from a Linux live USB, with the desktop you choose (or none). UEFI only.
It looks for existing `/home` data and old Linux systems, and offers to keep, back up or
restore them.

> **This erases disks and partitions.** Back up your data first.

> [!NOTE]
> **A Bash script first.** It runs in a terminal from any live environment that has a shell. On a
> live system with a desktop, `--gui` asks the same questions [in a window](docs/installing.md#in-a-window)
> (new in 2.0).

> [!NOTE]
> **2.0 is in development.** What is marked "2.0" here is in the pre-releases of the
> `development` branch, not yet in the latest release ([how to try it](#trying-20)).

> [!NOTE]
> **Any live system will do; Fedora is the one it is tested with.** The full test suite runs from
> the Fedora live USB, so use that if you can. Other live systems work too
> ([what they need](docs/installing.md#which-live-system)).

> [!NOTE]
> **Project Context & Disclaimer**:
> - **Not an official Arch Linux project**: it is for Arch Linux, and is neither made nor endorsed by the Arch Linux team.
> - **Solo Developer Side Project**: arch-installer is an independent side project created and maintained by a single developer. Due to full-time work and outside commitments, I'm unable to dedicate full-time hours to it. Updates, bug fixes, and maintenance happen as personal time permits. Your patience and understanding are greatly appreciated!
> - **Use at Your Own Risk**: The installer formats and partitions disks, and a mistake can destroy data. Back up first, read the plan it shows before you confirm it, and never run it on a disk you cannot afford to lose.
> - **Third-Party Software**: The installer downloads and installs packages from the Arch repositories and the AUR, plus Fedora's signed shim. It does not distribute those programs. You are responsible for the licenses of what you install, and all trademarks belong to their owners.
> - **AI-Assisted Development**: This installer and its documentation were created with AI assistance. In the spirit of complete transparency: if you prefer not to use AI-assisted code, please feel free to pass on this project.

> [!IMPORTANT]
> **The defaults are curated for the owner.** The app list, the packages every install gets and
> the way things are set up are what the owner wants on their own machines. You are not expected
> to agree. Pick another desktop, set `apps=none`, add your own packages, or change anything else
> in a config file and run the installer with `--unattended`: it then builds the system exactly
> as the file says.
>
> **Forks are encouraged.** Put your own default apps and packages in
> [`defaults.conf`](defaults.conf), publish a release from your fork, and install from that.
> See [docs/customizing.md](docs/customizing.md).

## Quick start

1. Boot a live USB in UEFI mode: Fedora (tested), or [another](docs/installing.md#which-live-system).
   Secure Boot can stay on if the live system boots with it.
2. Connect to the network.
3. Download `arch-installer.tar.gz` from the latest release, either in the live session's browser
   (it lands in `~/Downloads`) or from the terminal:

```bash
cd ~/Downloads        # or any folder you like
curl -fLO https://github.com/zombiehausAI/arch-installer/releases/latest/download/arch-installer.tar.gz
ls arch-installer.tar.gz        # must list the file
# no curl? use: wget with the same address
tar -xzf arch-installer.tar.gz
bash arch-installer/arch-install.sh
```

All questions come first. Nothing is changed until you answer yes to the plan.

For a fully automated install, put the answers in a file
(see `arch-install.conf.example`) and run
`bash arch-installer/arch-install.sh --config my.conf --unattended`.

### Trying 2.0

On a system that already has the helper commands, `arch-channel development` switches them and
Arch Control to the newest development build, and `arch-channel stable` switches back. For a new
install from development, download `arch-installer.tar.gz` from the newest `v2.0.0-dev-NN`
pre-release on the [releases page](https://github.com/zombiehausAI/arch-installer/releases)
instead of the latest release. The builds are for testing; see [what has been tested](docs/test-results.md).

### Only the helper commands, on an Arch system you already have

The commands do not need the installer. On a working Arch system, download and unpack the same
tar, then:

```bash
sudo bash arch-installer/lib/install-tools.sh
```

That installs the [helper commands](docs/system.md#helper-commands) (and the update check's
timer) and nothing else; with a desktop it then asks once whether you also want Arch Control. After that, `arch-tools update` keeps them current.

## What it does

- **Keeps your data:** finds an existing `/home` (btrfs, ext2/3/4, XFS, F2FS or JFS) and
  keeps it. You choose to keep the current layout, reformat everything except `/home`, or
  start from scratch.
- **Sets the old system aside** on btrfs (`@old-*`) so it can be restored, or saves a
  verified tar of an old system that is about to be erased.
- **Installs** a minimal desktop (KDE Plasma, GNOME, COSMIC, Xfce, Cinnamon, MATE, LXQt,
  Budgie, Hyprland with usable defaults, or none) with brave, vscodium, vlc, Steam, Wine, the LUG Helper and Python 3.12 (next to the system Python, for AI work) by default.
- **Sets up the basics:** NetworkManager, SSH, a firewall, KVM with libvirt, snapshots (Snapper with
  `grub-btrfs`), the AUR (`paru`), all firmware, a Plymouth boot splash, Secure Boot
  through shim, and Gentoo-style console colors, and a hardware clock kept in local time.
- **Starts with your packages** (2.0): give it a [bundle](docs/installing.md#a-bundle-of-your-own-20), a list of
  package names from a file or a link, and the new system gets them too.
- **Makes portable drives** (2.0): a full Arch system on a USB drive that starts on other PCs,
  built from a live USB or from an installed system, and repairable without losing `/home`
  ([portable drive](docs/portable.md)).
- **Adds helper commands** you can run from the terminal on the new system:
  - `arch-doctor`: checks the install (boot, Secure Boot, snapshots, services, network, gaming) and prints ok or FAIL for each check.
  - `arch-apps`: installs any default apps you are missing; `--remove` uninstalls apps, and they stay removed, as do the ones you leave out at install.
  - `arch-desktop`: `arch-desktop add xfce` installs another desktop; `arch-desktop remove xfce` removes it and the packages only it needed.
  - `arch-tools`: `arch-tools update` brings these commands (and the default app list) up to the latest release.
  - `arch-channel` (2.0): chooses between releases and test builds.
  - `arch-disks` (2.0): adds, removes and replaces btrfs disks, and keeps two copies across disks.
  - `arch-firewall`, `arch-udev`, `arch-settings` (2.0): open and close ports; rules for USB devices; mirrors, package cache, snapshots and 32-bit packages.
  - `arch-service`, `arch-timer` (2.0): manage systemd services, and run a command on a schedule.
  - `arch-portable` (2.0): makes and repairs portable drives.
  - Arch Control (optional, the installer asks): a window for the health check, updates, a package manager (repositories and AUR), apps, desktops and your own bundles of packages, and, in 2.0, the firewall, devices, disks, services, timers, portable drives, logs and settings ([details](docs/system.md#arch-control)).
  - `arch-check-updates`: runs weekly (or daily or monthly, your choice) and notifies you when updates or new Arch news are waiting; it installs nothing ([details and how to turn it off](docs/system.md#update-check)).
  - `arch-update`: shows the latest Arch news, then updates the system and AUR packages in one go, with snapshots around it.
  - `arch-rollback`: rolls the system back to a snapper snapshot.
  - `arch-sign-boot`: re-signs the boot files for Secure Boot; a hook runs it after kernel and GRUB upgrades, so you rarely need it.
  - `arch-remove-old`: deletes the old system and other data the installer kept; this cannot be undone.

**NVIDIA testers wanted:** the optional NVIDIA driver has not been tried on real hardware. See
[what to test and report](docs/system.md#nvidia-experimental-testers-wanted).

## Documentation

| Page | Covers |
|---|---|
| [docs/installing.md](docs/installing.md) | Interactive, windowed and unattended installs, every answer key |
| [docs/customizing.md](docs/customizing.md) | Making it yours: the config file, unattended installs, what you can change and what is not optional |
| [docs/layouts.md](docs/layouts.md) | The three choices, what can be kept, the new layout |
| [docs/backup-and-restore.md](docs/backup-and-restore.md) | Restoring a set-aside system, tar backups, `arch-remove-old` |
| [docs/portable.md](docs/portable.md) | A portable Arch system on a USB drive (2.0) |
| [docs/system.md](docs/system.md) | Desktops, apps, gaming setup, defaults and helper commands |
| [docs/packages.md](docs/packages.md) | Every package a default install gets |
| [docs/boot-and-secure-boot.md](docs/boot-and-secure-boot.md) | GRUB, Plymouth, shim and MOK |
| [docs/testing.md](docs/testing.md) | The KVM test suite |
| [docs/test-results.md](docs/test-results.md) | What was tested, the results, the bugs found, and what is not tested |
| [docs/development.md](docs/development.md) | File layout, code style, safety rules, releases, known gaps |

## Support

If this installer saved you time, consider supporting ongoing development:

[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/zombiehaus)

## License

[MIT](LICENSE)
