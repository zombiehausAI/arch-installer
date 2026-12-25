# What you get

## Desktop

KDE Plasma, GNOME, COSMIC, Xfce, Cinnamon, MATE, LXQt, Budgie, Hyprland, or none (boots to a text
console login). Each gets the desktop, a terminal, a file manager and the network, sound
and Bluetooth bits, and nothing else: no office suite, mail client, games or software
store. NetworkManager and Bluetooth come with every desktop choice, and PipeWire is the
sound server on every install (ALSA, PulseAudio and JACK programs all use it). The package
lists are in `lib/desktop.sh`.

KDE Plasma is the exception on admin tools: it also gets System Settings, Info Center, the
System Monitor, System Log, Partition Manager, the firewall and disk-health modules, and
Okular, Kate, Ark, Gwenview, Spectacle and KCalc, with the Plasma login manager as its
display manager (the full list is in [packages](packages.md)).

### Hyprland

Hyprland (a tiling Wayland compositor) comes ready to use, set up in `lib/hyprland.sh`:

- **Login:** `greetd` with `tuigreet`, a text login screen that starts `start-hyprland`
  (no X server or Qt needed).
- **Config:** Hyprland 0.57 reads only `~/.config/hypr/hyprland.lua`. The installer copies
  the example config that ships with the installed Hyprland package (so it always matches
  that version), swaps the file manager to Thunar, and adds a few lines. It goes in your
  home (unless you already have one there, as with a kept home) and in `/etc/skel`.
- **Started with the session:** Waybar (a bar with workspaces, window title, clock, sound,
  network, battery and tray), `mako` notifications, the NetworkManager and Bluetooth tray
  applets, and the polkit agent.
- **Included:** `kitty`, Thunar, `hyprlauncher`, `hyprlock`, `hyprpicker`, screenshots
  with `grim` and `slurp`, clipboard with `wl-clipboard`, `pavucontrol`, brightness and
  media keys, the Hyprland and GTK desktop portals, Qt Wayland, Font Awesome and emoji fonts.
- **Keys** (Super is the main key): `Q` terminal, `R` launcher, `E` files, `C` close,
  `M` exit, `L` lock, `1`-`0` workspaces, `Print` screenshot to the clipboard
  (`Shift+Print` for a region). The rest are the upstream defaults.

## Applications

You are asked which to install (answers key `apps`; `none` installs none). The default is
`brave,vscodium,vlc,obs,discord,mumble,moonlight,sunshine,steam,wine,dxvk,game-libs,lug-helper,python312` (with no desktop: just `python312`).

| Group | Choices |
|---|---|
| Browser, editor, media | `brave` (installs `brave-bin` and `brave-origin-bin`; the only browser), `vscodium`, `vlc`, `obs` (`obs-studio`, native) |
| Chat and streaming | `discord` and `mumble` (native), `moonlight` (`moonlight-qt`, client), `sunshine` (game streaming host, AUR; its ports, including the 47990 web UI, are opened in `ufw` at first boot and its user service is enabled for every login) |
| Games | `steam`, `wine` (with winetricks, mono and gecko), `game-libs` (OpenAL, SDL2/SDL3 and VA-API, with the 32-bit SDL3 and VA-API libraries Wine and Steam games load), `dxvk` (Direct3D 9/10/11 on Vulkan, with `vkd3d` for Direct3D 12 and the 32-bit Vulkan, GnuTLS, PulseAudio and PipeWire libraries it needs; `dxvk-bin` from the AUR), `lug-helper` (Star Citizen Linux Users Group helper), `lutris`, `gamescope`, `gamemode`, `mangohud`, `protontricks`, `protonup-qt`, `lact`, `vulkan-tools` |
| System | `btrbk`, `linux-lts`, `linux-zen` (both get GRUB entries and re-signing), `zram-generator`, `nftables` |
| Shell and tools | `zsh`, `tmux`, `neovim`, `btop`, `ripgrep`, `fastfetch` |
| Python | `python312`: Python 3.12 (`python3.12`) next to the system Python 3.14, for AI and ML projects that need it; `uv` comes with it |

`brave`, `vscodium`, `sunshine`, `lug-helper`, `protonup-qt` and `python312` come from the AUR and are built with
`paru`; the rest come from the repos. Steam and gamemode turn on the `multilib` repo and
install the 32-bit Mesa and Vulkan drivers first. `lug-helper` brings `zenity` and `polkit`.

The answers file can add more with `extra_packages`, `extra_aur`, `extra_services` and a
`post_install` script (see [installing](installing.md)).

### Updating the helper commands

The helper commands are copies made at install time. `arch-tools update` brings them (and the
lists `arch-apps` uses) to the latest release. A system installed before `arch-tools` existed
unpacks a release and runs `sudo bash arch-installer/lib/install-tools.sh` once. Neither
changes anything else: not the system, the boot setup or your files. `arch-tools` trusts the
release it downloads as much as you trusted the installer, and verifies it against the
published SHA-256.

There is no Flatpak and no software store. If Flatpak is ever added it will be user-scope
only.

## Flatpak apps in a kept home

When a kept home holds user Flatpak apps and this install added the native version of the same
app (OBS, Moonlight, Sunshine, Discord, Mumble, VLC, Steam, Lutris, Brave, VSCodium, ProtonUp-Qt),
the installer writes `~/FLATPAK-CONFLICTS.txt` listing them. Flatpak is not installed here, so the
Flatpak copies cannot start, and the native apps read other settings folders. The note explains
how to remove either copy. Nothing is deleted, and an existing note is never overwritten.

## Gaming setup

When any game application is chosen, matched to a working gaming install:

- `vm.max_map_count` raised to 16777216 (the kernel default 1048576 is too low for Star
  Citizen), in `/etc/sysctl.d/80-gaming.conf`.
- `uinput` loaded for Steam Input.
- Controller and VR udev rules (`steam-devices`).
- `ntsync` loaded (`ntsync-autoload`).
- DXVK for Windows games under Wine: `dxvk-bin` is installed, but a Wine prefix only uses it
  after `setup_dxvk install` is run in that prefix (Steam and Proton bring their own DXVK).
- Your user in the `video`, `render` and `input` groups.

## Every install also gets

- **Packages:** `reflector`, `pacman-contrib`, `bluez-utils`, `pciutils`, `usbutils`,
  `man-pages`, `smartmontools`, `nvme-cli`, `lm_sensors`, `rsync`, `wget`, `unzip`, `zip`, `7zip`, `cabextract`,
  `bash-completion`, `openssh`, `ufw` and `ffmpeg`, plus the printing and virtualization packages below.
- **DKMS:** `dkms` and `linux-headers` (plus the headers for `linux-lts` or `linux-zen` when you
  choose them), so out-of-tree kernel modules such as `v4l2loopback-dkms` (OBS virtual camera)
  build on install and on every kernel update. With Secure Boot set up, DKMS signs the modules
  with the installer's own key, the one you enroll at the blue screen. Choosing `obs` also
  installs `v4l2loopback-dkms` and loads it at boot, for OBS's virtual camera.
- **Printing:** CUPS (started on demand by `cups.socket`) with `cups-filters`, Ghostscript and
  Gutenprint drivers. `avahi` and `nss-mdns` find network printers (the firewall allows
  5353/udp for it), and `ipp-usb` handles USB printers that speak IPP. Add printers in System
  Settings (Plasma, `print-manager`), `system-config-printer` (other desktops), or
  `http://localhost:631`. `brlaser` (AUR) is the driver for Brother laser printers such as the HL-2270DW, and `epson-inkjet-printer-escpr2` (AUR) for Epson ESC/P-R printers such as the M2170. `sane` and `sane-airscan` scan on network all-in-ones (the Epson M2170 scans driverless over eSCL). Other vendor drivers, such as `hplip`, are not included.
- **Services on by default:** NetworkManager, `sshd` (no root login over SSH), the `ufw`
  firewall (incoming denied, SSH allowed; the SSH rule is added by a one-time service at
  first boot because `ufw` cannot add rules inside a chroot), Bluetooth, weekly `fstrim`,
  time sync, weekly mirror refresh (`reflector`, for your timezone's country),
  `paccache` cleanup and monthly btrfs scrubs.
- **Virtualization (KVM):** `qemu-desktop`, `libvirt` (started at boot, with its default NAT
  network), UEFI firmware (`edk2-ovmf`), a TPM emulator (`swtpm`), `dnsmasq`, `dmidecode` and
  `virtiofsd`. Your user is in the `kvm` and `libvirt` groups, so `virsh` and VMs work
  without a password. With a desktop, `virt-manager` and `virt-viewer` are added too.
- **Package manager:** pacman `Color`, `ParallelDownloads` and `VerbosePkgLists`;
  `makepkg` uses all cores.
- **All firmware:** every `linux-firmware` part (including the server NIC ones),
  `sof-firmware`, `alsa-firmware`, `alsa-ucm-conf`, `wireless-regdb`, `fwupd`, both AMD and
  Intel microcode, and the three AUR firmware packages that silence mkinitcpio warnings.
- **Graphics:** Mesa with the AMD and Intel drivers. NVIDIA is not set up; install its
  driver yourself.
- **AUR ready:** `paru` is built from the AUR for your user during the install.

## Snapshots

Snapper with `snap-pac` takes a snapshot before and after each pacman run. `grub-btrfs`
adds the snapshots to the GRUB menu so you can boot into one. A separate btrfs `/home`
gets its own light snapper config (3 daily, 1 weekly); a big game library there makes
snapshots costly, so keep games on their own subvolume if that matters.

## Network

NetworkManager runs on every install, with its own front end per desktop (Plasma's
`plasma-nm`, GNOME and COSMIC built in, `nm-applet` on the rest). With no desktop, `nmtui`
(a menu) and `nmcli` connect to Wi-Fi from the console, and a note in `/etc/motd` says how.
The Wi-Fi regulatory country is copied from the live session. The Wi-Fi and network
connections saved in the live session are copied to the new system (you are asked), after
any found on your old system.

## Console colors

Gentoo-style: a green `user@host` and blue path prompt (red host for root), colored `ls`,
`grep`, `diff` and `ip`, and colored man pages, for every user
(`/etc/profile.d/gentoo-colors.sh`).

## Helper commands

| Command | What it does |
|---|---|
| `arch-doctor` | Checks boot, Secure Boot signing, snapshots, services, network and the gaming setup |
| `arch-tools` | `arch-tools check` compares the installed tools with the latest GitHub release; `arch-tools update` downloads it, checks its SHA-256 and replaces only the helper commands and their lists. `--file TARBALL` updates from a release you already downloaded |
| `arch-apps` | Installs the default applications you are missing, from the lists of your release (`--list` only shows them, `--only a,b` installs just those). For a newer release's defaults, run `arch-tools update` first. It updates the system first |
| `arch-update` | Shows Arch news, refreshes mirrors, runs `paru -Syu`, cleans the package cache |
| `arch-rollback` | A snapper rollback of `/` plus a rebuilt boot menu |
| `arch-sign-boot` | Rebuilds and signs GRUB and the kernel (run by a pacman hook) |
| `arch-remove-old` | Deletes the kept old system and leftovers (see [backup](backup-and-restore.md)) |

## Locale and timezone

The timezone is asked: your old system's, else the live session's, else America/Chicago.
Locale and keymap (en_US, us) are set in `lib/common.sh`. The hardware clock is kept in
**local time** (`hwclock --systohc --localtime`, so `/etc/adjtime` says `LOCAL`), the way
Windows keeps it, so a dual-boot machine does not shift its time. systemd prints a warning
about a local-time RTC; it works. Hibernation is not set up.
