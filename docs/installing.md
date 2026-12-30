# Installing

## Interactive

1. Boot a live USB in UEFI mode: Fedora (tested), or [another](#which-live-system). Secure Boot
   can stay on if the live system boots with it.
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

All questions come first. Nothing is changed until you answer yes to the plan, and the
plan lists exactly what will be erased, kept or set aside.

The installer needs the live session to have network access. Nothing is changed on your disks
until the plan is confirmed. A failed install is safe to run again.

## A bundle of your own (2.0)

The installer asks for a bundle: a list of packages to install on the new system besides what you
chose. Leave it empty for none. Give a file (with its full path) or an `https` link to one: a
bundle saved by [Arch Control](system.md#curated-bundles-and-your-own) (**Share…**), a gist, a
file on GitHub or GitLab, or a plain list such as `pacman -Qqe` prints.

- One package a line; `#` starts a comment. Only names are read, nothing in the list is run.
- `aur:NAME` is a package from the AUR. The installer lists these and asks before building them,
  because it does not show their build files. A name without `aur:` is only looked for in the
  repositories.
- The bundle is installed last. A name that does not exist, or a package that conflicts, is
  reported and left out; it does not stop the install.
- A list made from another PC's installed packages may hold its graphics drivers: take those out.

## In a window

On a live system with a desktop, the same installer can ask its questions in a window:

```bash
bash arch-installer/arch-install.sh --gui
```

Run it without `sudo`. It installs `webkit2gtk` into the live session if that is missing,
downloads the window from the same release (checked against its SHA-256), and asks for root
itself. x86_64 only. `--portable`, `--repair` and `--config` work with it.

The window shows one question at a time, with what the installer says about it above, and
**Back** and **Next** below. The sidebar lists the steps answered so far; click one to go back to
it. The questions after it are asked again, starting with what you had picked. **Details** opens everything it has said. The last screen is the
approval: the plan, with **Install**. Nothing is changed before that, and while it installs the
window cannot be closed. After **Back** the installer goes through the earlier questions again
with your answers, which takes a moment; you type a password again only if you go back past it.
If it stops on an answer it cannot use, **Back** is still there.

## Which live system

**Any x86_64 Linux live USB booted in UEFI mode. Fedora is the one the installer is tested with:**
the [full test suite](testing.md) runs from it. If you have the choice, use Fedora.

| Live system | How the installer gets its tools | Tested |
|---|---|---|
| Fedora (and Nobara) | `dnf`, into the live session | Fedora: the whole suite. Nobara: not tried |
| Arch Linux ISO | `pacman`, into the live session | one install in a VM |
| Anything else (Debian, Ubuntu, Mint, openSUSE, ...) | runs inside Arch's official bootstrap image | Debian: one install in a VM. The others: not tried |

For "anything else", the installer downloads Arch's bootstrap image (about 130 MB), checks it
against the checksum on archlinux.org, unpacks it in memory and continues inside it. Nothing is
installed into the live system. That needs:

- 4 GB of RAM or more;
- `tar`, `zstd`, `sha256sum`, `chroot`, `mount`, `findmnt`, and `curl` or `wget` (live systems
  have them);
- the installer, and any file your config names, outside the system folders (`/usr`, `/etc`,
  `/var` and the like): your home folder, `/tmp` or a mounted drive are fine.

On every live system the disks it runs from are never offered, and neither is a USB or removable
disk with an ISO image on it, since a live system copied to RAM (the Arch ISO does this) no longer
has its stick mounted. A Ventoy stick whose live system was copied to RAM is not recognised: check
the disk you pick.

## Unattended

The defaults (apps, packages, setup) are the owner's choices; the config file below is how you
install your own. See [customizing](customizing.md).

Every question has a key (see [`arch-install.conf.example`](../arch-install.conf.example)).
Put the answers in a file and nothing is asked:

```bash
cp arch-installer/arch-install.conf.example my.conf   # edit it, then:
bash arch-installer/arch-install.sh --config my.conf --unattended
```

- With `--unattended`, an unanswered question stops the script before anything is changed,
  unless the question has a default (hostname, timezone, apps, home_snapshots, copy_network, secure_boot,
  restore, rollback_home).
- The disk, the layout, the backup choice and `confirm=yes` have **no default on purpose**:
  they decide what is erased.
- Without `--unattended`, the file only pre-answers, and the rest is asked.
- The file is read, never run. It may hold a plain `password`; use `password_hash`
  (from `openssl passwd -6`) or keep the file private.
- Choices match a device name, the first word of a choice, or the start of its text. Use
  `/dev/disk/by-id/...` for disks: `nvme0` and `nvme1` can swap between boots.

### Answer keys

| Key | Meaning |
|---|---|
| `layout` | `keep`, `reformat` or `start` (see [layouts](layouts.md)) |
| `keep_home`, `home_uuid` | Keep a found home; pick one by filesystem UUID if several |
| `system`, `efi`, `swap` | Partitions for keep/reformat |
| `disk`, `extra_disk` | The disk to erase for `start`, and an optional second disk added to `/home` |
| `username`, `password` / `password_hash` | The account; with a kept home, the name of the existing folder |
| `hostname`, `timezone` | Default: the old system's, else `archbox` / the live session's |
| `desktop` | KDE Plasma, GNOME, COSMIC, Xfce, Cinnamon, MATE, LXQt, Budgie, Hyprland, None |
| `apps` | Comma list, or `none` (see [system](system.md)) |
| `default_apps`, `default_apps_console` | Replace the built-in default lists, for the install and `arch-apps` (see [customizing](customizing.md)) |
| `update_repo` | The GitHub `owner/name` that `arch-tools` updates from |
| `extra_packages`, `extra_aur`, `extra_services` | More packages, AUR packages and units |
| `bundle`, `bundle_aur` | A [bundle](#a-bundle-of-your-own-20) to install as well; `yes` builds its AUR packages (default none, and no) |
| `post_install` | A script run as root inside the new system at the very end |
| `home_snapshots` | Snapshot `/home` too (one daily, one weekly); only asked when `/home` is btrfs (default no) |
| `copy_network` | Copy the live session's saved Wi-Fi/network settings (default yes) |
| `backup`, `backup_folder` | Save a tar of an old system first (see [backup](backup-and-restore.md)) |
| `secure_boot` | Set up Secure Boot while it is off in the firmware (default no) |
| `restore`, `restore_which`, `rollback_home` | Restore a set-aside system instead of installing |
| `confirm` | The final go-ahead. Nothing is changed before this is `yes` |
| `nvidia` | NVIDIA's driver, experimental (default no; asked only with a supported card) |
| `install_ui` | Arch Control (default no; needs a desktop) |
| `portable` | Make a [portable drive](portable.md) instead of installing here (or `--portable`) |
| `portable_serial` | Last 4 characters of the drive's serial number, to confirm it (no default) |
| `install_tools` | Portable only: install what the building computer lacks (no default) |
| `remove_old` | `--repair` only: delete older system copies on the drive (default no) |
| `reboot` | Reboot when finished (default yes, after 30 seconds) |
