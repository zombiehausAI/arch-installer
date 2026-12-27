# Installing

## Interactive

1. Boot a Fedora live USB in UEFI mode. Secure Boot can stay on.
2. Connect to the network.
3. Download `arch-installer.tar.gz` from the latest release, either in the live session's browser
   (it lands in `~/Downloads`) or from the terminal:

```bash
cd ~/Downloads        # or any folder you like
curl -fLO https://github.com/zombiehausAI/arch-installer/releases/latest/download/arch-installer.tar.gz
ls arch-installer.tar.gz        # must list the file
tar -xzf arch-installer.tar.gz
bash arch-installer/arch-install.sh
```

All questions come first. Nothing is changed until you answer yes to the plan, and the
plan lists exactly what will be erased, kept or set aside.

The installer needs the live session to have network access. It installs what it needs
into the live session with `dnf` (pacman, arch-install-scripts, the filesystem tools and
so on); nothing is installed on your disks until the plan is confirmed.

A failed install is safe to run again.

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
| `post_install` | A script run as root inside the new system at the very end |
| `home_snapshots` | Snapshot `/home` too (one daily, one weekly); only asked when `/home` is btrfs (default no) |
| `copy_network` | Copy the live session's saved Wi-Fi/network settings (default yes) |
| `backup`, `backup_folder` | Save a tar of an old system first (see [backup](backup-and-restore.md)) |
| `secure_boot` | Set up Secure Boot while it is off in the firmware (default no) |
| `restore`, `restore_which`, `rollback_home` | Restore a set-aside system instead of installing |
| `confirm` | The final go-ahead. Nothing is changed before this is `yes` |
| `reboot` | Reboot when finished (default yes, after 30 seconds) |
