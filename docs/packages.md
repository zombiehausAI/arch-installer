# Default packages

What a default install puts on the system. The lists live in the code
(`lib/system.sh`, `lib/desktop.sh`, `lib/hyprland.sh`, `lib/apps.sh`); this page follows them.
Everything is installed with `pacstrap` unless it says AUR (built with `paru`).

## Base system (every install)

| Group | Packages |
|---|---|
| Core | `base`, `base-devel`, `linux`, `sudo`, `nano`, `git`, `man-db`, `man-pages` |
| Firmware | `linux-firmware` and its vendor splits (`-liquidio`, `-marvell`, `-mellanox`, `-nfp`, `-qcom`, `-qlogic`), `sof-firmware`, `alsa-firmware`, `alsa-ucm-conf`, `wireless-regdb`, `iw`, `fwupd`, `amd-ucode`, `intel-ucode`; AUR: `wd719x-firmware`, `aic94xx-firmware`, `upd72020x-fw` |
| Filesystems | `btrfs-progs`, `e2fsprogs`, `xfsprogs`, `f2fs-tools`, `jfsutils`, `dosfstools` |
| Boot | `grub`, `efibootmgr`, `plymouth`, `sbsigntools`, `mokutil` |
| Snapshots | `snapper`, `snap-pac`, `grub-btrfs`, `inotify-tools` |
| Graphics drivers | `mesa`, `vulkan-radeon`, `vulkan-intel`, `intel-media-driver` |
| Network and Bluetooth | `networkmanager`, `bluez`, `bluez-utils`, `openssh`, `ufw` |
| Audio | `pipewire`, `pipewire-pulse`, `pipewire-alsa`, `pipewire-jack`, `wireplumber`, `rtkit`, `alsa-utils` (every install, with or without a desktop) |
| Kernel modules | `dkms`, `linux-headers`; with `linux-lts` or `linux-zen` also `linux-lts-headers` or `linux-zen-headers` |
| Printing | `cups`, `cups-filters`, `ghostscript`, `gutenprint`, `avahi`, `nss-mdns`, `ipp-usb`, `sane`, `sane-airscan`; with a desktop also `print-manager` (KDE Plasma) or `system-config-printer` and `simple-scan` (the others) |
| Tools | `reflector`, `pacman-contrib`, `pciutils`, `usbutils`, `smartmontools`, `nvme-cli`, `lm_sensors`, `rsync`, `wget`, `unzip`, `zip`, `7zip`, `cabextract`, `bash-completion`, `ffmpeg` |
| Virtualization | `qemu-desktop`, `libvirt`, `edk2-ovmf`, `swtpm`, `dnsmasq`, `dmidecode`, `virtiofsd` |
| AUR helper | `paru-bin` (AUR) |
| Printer drivers | AUR: `brlaser` (Brother lasers such as the HL-2270DW), `epson-inkjet-printer-escpr2` (Epson ESC/P-R such as the M2170) |

## Desktop

Chosen at install time. Every desktop gets `noto-fonts` and `xdg-user-dirs`, plus `virt-manager` and
`virt-viewer` (any desktop with a display manager).

| Desktop | Packages | Login |
|---|---|---|
| KDE Plasma (default) | `plasma-desktop`, `plasma-login-manager`, `plasma-nm`, `plasma-pa`, `bluedevil`, `kscreen`, `kwallet-pam`, `xdg-desktop-portal-kde`, `konsole`, `dolphin`; admin tools: `systemsettings`, `kinfocenter`, `plasma-systemmonitor`, `ksystemlog`, `partitionmanager`, `plasma-firewall`, `plasma-disks`, `plymouth-kcm`, `print-manager`, `skanpage`, `kde-gtk-config`, `breeze-gtk`, `kdeplasma-addons`, `drkonqi`, `kwalletmanager`; apps: `okular`, `kate`, `ark`, `gwenview`, `spectacle`, `kcalc` | `plasmalogin` |
| GNOME | `gnome-shell`, `gnome-session`, `gdm`, `gnome-control-center`, `nautilus`, `gnome-console`, `gnome-keyring`, `xdg-desktop-portal-gnome`, `gvfs` | `gdm` |
| COSMIC | `cosmic-session`, `cosmic-greeter`, `cosmic-settings`, `cosmic-terminal` | `cosmic-greeter` |
| Xfce | `xfce4` | `lightdm` |
| Cinnamon | `cinnamon`, `gnome-terminal` | `lightdm` |
| MATE | `mate` | `lightdm` |
| Budgie | `budgie`, `nautilus`, `gnome-terminal` | `lightdm` |
| LXQt | `lxqt` | `sddm` |
| Hyprland | `hyprland`, `hyprlauncher`, `hyprland-guiutils`, `hyprshutdown`, `hyprlock`, `hyprpicker`, `hyprpolkitagent`, `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`, `kitty`, `waybar`, `mako`, `thunar`, `gvfs`, `network-manager-applet`, `blueman`, `pavucontrol`, `brightnessctl`, `playerctl`, `grim`, `slurp`, `wl-clipboard`, `qt5-wayland`, `qt6-wayland`, `otf-font-awesome`, `noto-fonts-emoji`, `greetd`, `greetd-tuigreet` | `greetd` |
| None | nothing | console |

Xfce, Cinnamon, MATE, Budgie and LXQt also get `xorg-server` and `network-manager-applet`;
all but LXQt get `lightdm` and `lightdm-gtk-greeter`.

## Applications (the default answer)

`apps` defaults to `brave,vscodium,vlc,obs,discord,mumble,moonlight,sunshine,steam,wine,dxvk,game-libs,lug-helper,python312`
(with no desktop: just `python312`). Each choice brings:

| Choice | Packages |
|---|---|
| `brave` | AUR: `brave-bin`, `brave-origin-bin` |
| `vscodium` | AUR: `vscodium-bin` |
| `vlc` | `vlc` |
| `obs` | `obs-studio`, `v4l2loopback-dkms` (virtual camera, loaded at boot) |
| `discord`, `mumble` | `discord`, `mumble` |
| `moonlight` | `moonlight-qt` |
| `sunshine` | AUR: `sunshine` |
| `steam` | `steam`, `steam-devices`, `lib32-mesa`, `lib32-vulkan-radeon`, `lib32-vulkan-intel`, `ttf-liberation`, `ntsync-autoload` |
| `wine` | `wine`, `winetricks`, `wine-mono`, `wine-gecko`, `ntsync-autoload` |
| `dxvk` | `vulkan-icd-loader`, `lib32-vulkan-icd-loader`, `vkd3d`, `lib32-vkd3d`, `lib32-gnutls`, `lib32-libpulse`, `lib32-pipewire`, `lib32-alsa-plugins`; AUR: `dxvk-bin` |
| `game-libs` | `openal`, `libva`, `lib32-libva`, `sdl2-compat`, `sdl3`, `lib32-sdl3` |
| `lug-helper` | `zenity`, `polkit`; AUR: `lug-helper` |
| `python312` | `uv`; AUR: `python312` |

## Optional (not installed unless chosen)

`lutris`, `gamescope`, `gamemode` (with `lib32-gamemode`), `mangohud`, `protontricks`, `lact`,
`vulkan-tools` (with `mesa-utils`), `protonup-qt` (AUR), `btrbk`, `linux-lts`, `linux-zen`,
`zram-generator`, `nftables`, `zsh`, `tmux`, `neovim`, `btop`, `ripgrep` (with `fd`), `fastfetch`.
More can be added with `extra_packages` and `extra_aur` in the answers file.

## Not installed

No Firefox (Brave is the only browser), no Flatpak and no software store, no office suite or
mail client, no NVIDIA driver. See [system](system.md) for services and settings.
