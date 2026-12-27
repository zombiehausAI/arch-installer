# Making it yours

This installer is **curated for its owner**: the default apps, the packages every system gets
and the way things are set up are what the owner wants on their own machines (a gaming and
streaming PC, KVM for testing, printing, Brave Origin as the browser, and so on). You do not have
to agree with any of it. Everything you can change is answered in a config file, and an
unattended install builds the system exactly as that file says.

## The short way

```bash
cp arch-installer/arch-install.conf.example my.conf     # every question, with its default
nano my.conf                                             # answer them your way
bash arch-installer/arch-install.sh --config my.conf --unattended
```

- Without `--unattended` the file only pre-answers the questions, and the rest is asked.
- With `--unattended` nothing is asked. A question with no answer and no default stops the script
  before anything is changed. The disk, the layout and `confirm=yes` have no default on purpose:
  they decide what is erased. See [installing](installing.md) for every key.

## What you can change

| You want | Set |
|---|---|
| No desktop at all, a console system | `desktop=None` |
| A different desktop | `desktop=GNOME` (or COSMIC, Xfce, Cinnamon, MATE, LXQt, Budgie, Hyprland) |
| None of the default apps | `apps=none` |
| Only some of them | `apps=vlc,steam` (the choices are listed in [system](system.md) and [packages](packages.md)) |
| Your own packages | `extra_packages=htop,git` and `extra_aur=spotify` |
| Your own services turned on | `extra_services=...` |
| Anything else | `post_install=/path/script.sh`: runs as root inside the new system at the very end |
| Snapshots of `/home` | `home_snapshots=yes` (off by default: game folders make them costly) |
| Secure Boot | `secure_boot=yes` or `no` (only asked when it is off in the firmware) |

## Your own default applications

`apps=` picks what one install gets. Default apps you leave out of it (all of them with
`apps=none`) count as [removed](system.md#removing-apps): a later `arch-apps` does not install
them, and `arch-apps --only NAME` brings one back. To replace the **defaults**, so that `arch-apps` on the
installed system also follows your list and not the owner's, set these:

```
default_apps=brave,vlc,git          # names from lib/apps.sh, or none
default_apps_console=git            # the same, for desktop=None
extra_packages=firefox,thunderbird  # anything else from the repos
extra_aur=spotify                   # anything else from the AUR
```

In a `--config` file they are used for the install and saved to
`/etc/arch-installer/defaults.conf` on the new system. You can edit that file later, or create
it on a system that does not have it, and `arch-apps` follows it.

## Fork it

**You are encouraged to fork this repository and make it yours.** Your choices then live in one
place and you have your own download to install from:

1. Fork the repository on GitHub, and enable Actions on the fork (GitHub turns them off).
2. Edit [`defaults.conf`](../defaults.conf): your default apps and packages, and
   `update_repo=yourname/arch-installer`.
3. Change the number in `VERSION` and push to `main`. The workflow publishes your release.
4. Install from your own link:
   `https://github.com/yourname/arch-installer/releases/latest/download/arch-installer.tar.gz`

The installer uses your `defaults.conf`, and on the installed system `arch-apps` uses it too and
`arch-tools update` updates from your releases (without `update_repo` it would fetch the
owner's). Upstream leaves every line of that file commented out, so merging upstream changes
rarely conflicts.

The file takes only `default_apps`, `default_apps_console`, `extra_packages`, `extra_aur`,
`extra_services` and `update_repo`. It can never pick a disk or confirm a plan. A `--config`
file overrides it, and so does `/etc/arch-installer/defaults.conf` on an installed system. It is
public in a public fork, so put no secrets in it.

Test your file in a VM before you publish it: see [testing your fork](testing.md#testing-your-fork).

To change more than this, edit the code: the app names are in [`lib/apps.sh`](../lib/apps.sh)
and the desktop lists in [`lib/desktop.sh`](../lib/desktop.sh).

## Two examples

A plain console system with nothing extra:

```
layout=start
disk=/dev/disk/by-id/nvme-YOUR-DISK
username=alice
password_hash=$6$...        # openssl passwd -6
desktop=None
apps=none
confirm=yes
```

GNOME with a short list of apps and your own packages:

```
layout=start
disk=/dev/disk/by-id/nvme-YOUR-DISK
username=alice
password_hash=$6$...
desktop=GNOME
apps=brave,vlc
extra_packages=htop,tmux
confirm=yes
```

## What is not optional

These come with every install today, because the owner uses them everywhere. They are not
questions in the config file:

- the base system, NetworkManager, SSH (no root login) and the `ufw`
  firewall;
- KVM and libvirt with the tools the VM test suite needs, PipeWire for audio, CUPS printing
  (with the Brother and Epson drivers the owner's printers use), DKMS and kernel headers;
- Snapper snapshots of the system with `grub-btrfs`, the Plymouth boot splash, weekly mirror
  refresh and monthly btrfs scrubs;
- the AUR helper `paru`, the helper commands (`arch-doctor`, `arch-update`, `arch-rollback`,
  `arch-apps`, `arch-desktop`, `arch-tools`), and, with a desktop, Flatpak with Flathub for your
  user only.

If one of these is not for you, remove it after the install with `post_install`, for example
`pacman -Rns --noconfirm cups avahi`, or change `BASE_EXTRAS` in `lib/apps.sh` in your own
fork. Nothing in the installer depends on them being absent.

## After the install

- `arch-apps` installs the default apps you are missing: yours if you set them (above), otherwise
  the owner's. It never runs by itself, and it never changes your default browser.
- `arch-desktop add NAME` and `arch-desktop remove NAME` add or remove a desktop later.
- `arch-tools update` updates the helper commands to the newest release. It does not touch
  your system. See [system](system.md).
