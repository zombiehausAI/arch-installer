# arch-installer

[![Platform](https://img.shields.io/badge/Platform-Linux-FCC624?logo=linux&logoColor=black)](#)
[![Shell](https://img.shields.io/badge/Shell-Bash-4EAA25?logo=gnubash&logoColor=white)](#)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/zombiehaus)

Installs Arch Linux from a Fedora live USB, with the desktop you choose (or none). UEFI only.
It looks for existing `/home` data and old Linux systems, and offers to keep, back up or
restore them.

> **This erases disks and partitions.** Back up your data first.

> [!NOTE]
> **Project Context & Disclaimer**:
> - **Solo Developer Side Project**: arch-installer is an independent side project created and maintained by a single developer. Due to full-time work and outside commitments, I'm unable to dedicate full-time hours to it. Updates, bug fixes, and maintenance happen as personal time permits. Your patience and understanding are greatly appreciated!
> - **Proof of Concept**: This installer and its documentation are an early **proof of concept**. It has been tested in virtual machines (see [test results](docs/test-results.md)). One tester has also run a fresh install on real hardware, which worked, but the Secure Boot key enrollment screen did not let them through; nothing else has been run on real hardware yet. Firmware, disk layouts, GPUs and existing installs differ a lot, so what works in one setup may need adjustments in yours. Issue reports and real-world test reports are warmly welcomed!
> - **Use at Your Own Risk**: The installer formats and partitions disks, and a mistake can destroy data. Back up first, read the plan it shows before you confirm it, and never run it on a disk you cannot afford to lose.
> - **Third-Party Software**: The installer downloads and installs packages from the Arch repositories and the AUR, plus Fedora's signed shim. It does not distribute those programs. You are responsible for the licenses of what you install, and all trademarks belong to their owners.
> - **AI-Assisted Development**: This installer and its documentation were created with AI assistance. In the spirit of complete transparency: if you prefer not to use AI-assisted code, please feel free to pass on this project.

## Quick start

1. Boot a Fedora live USB in UEFI mode. Secure Boot can stay on.
2. Connect to the network.
3. Download `arch-installer.tar.gz` from the latest release in the live session's browser. It
   lands in `~/Downloads`, so the terminal has to look there first:

```bash
cd ~/Downloads
ls arch-installer.tar.gz        # must list the file; "No such file" means the download did not finish
tar -xzf arch-installer.tar.gz
bash arch-installer/arch-install.sh
```

All questions come first. Nothing is changed until you answer yes to the plan.

For a fully automated install, put the answers in a file
(see `arch-install.conf.example`) and run
`bash arch-installer/arch-install.sh --config my.conf --unattended`.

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
- **Adds helper commands** you can run from the terminal on the new system:
  - `arch-doctor`: checks the install (boot, Secure Boot, snapshots, services, network, gaming) and prints ok or FAIL for each check.
  - `arch-update`: shows the latest Arch news, then updates the system and AUR packages in one go, with snapshots around it.
  - `arch-rollback`: rolls the system back to a snapper snapshot.
  - `arch-sign-boot`: re-signs the boot files for Secure Boot; a hook runs it after kernel and GRUB upgrades, so you rarely need it.
  - `arch-remove-old`: deletes the old system and other data the installer kept; this cannot be undone.

## Documentation

| Page | Covers |
|---|---|
| [docs/installing.md](docs/installing.md) | Interactive and unattended installs, every answer key |
| [docs/layouts.md](docs/layouts.md) | The three choices, what can be kept, the new layout |
| [docs/backup-and-restore.md](docs/backup-and-restore.md) | Restoring a set-aside system, tar backups, `arch-remove-old` |
| [docs/system.md](docs/system.md) | Desktops, apps, gaming setup, defaults and helper commands |
| [docs/packages.md](docs/packages.md) | Every package a default install gets |
| [docs/boot-and-secure-boot.md](docs/boot-and-secure-boot.md) | GRUB, Plymouth, shim and MOK |
| [docs/testing.md](docs/testing.md) | The KVM test suite |
| [docs/test-results.md](docs/test-results.md) | What was tested, the results, the bugs found, and what is not tested |
| [docs/development.md](docs/development.md) | File layout, code style, safety rules, releases, known gaps |

## Support

If this installer saved you time, consider supporting ongoing development:

[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/zombiehaus)
