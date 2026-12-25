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

The defaults live in one place, `DEFAULT_APPS` in [`lib/apps.sh`](../lib/apps.sh); the desktop
lists are in [`lib/desktop.sh`](../lib/desktop.sh). Fork the repository and edit them if you
want different defaults without a config file.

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

- `arch-apps` installs the default apps you are missing. It never runs by itself, and it never
  changes your default browser. Skip it if you chose your own list.
- `arch-desktop add NAME` and `arch-desktop remove NAME` add or remove a desktop later.
- `arch-tools update` updates the helper commands to the newest release. It does not touch
  your system. See [system](system.md).
