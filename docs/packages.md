# Default packages

What a default install puts on the system. The lists live in the code
(`lib/system.sh`, `lib/desktop.sh`, `lib/hyprland.sh`, `lib/apps.sh`); this page follows them.
Everything is installed with `pacstrap` unless it says AUR (built with `paru`).

## Base system (every install)

| Group | Packages |
|---|---|
| Core | `base`, `base-devel`, `linux`, `sudo`, `nano` (the default editor: `EDITOR=nano`), `git`, `man-db`, `man-pages` |
| Firmware | `linux-firmware` and its vendor splits (`-liquidio`, `-marvell`, `-mellanox`, `-nfp`, `-qcom`, `-qlogic`), `sof-firmware`, `alsa-firmware`, `alsa-ucm-conf`, `wireless-regdb`, `iw`, `fwupd`, `amd-ucode`, `intel-ucode`; AUR: `wd719x-firmware`, `aic94xx-firmware`, `upd72020x-fw` |
| Filesystems | `btrfs-progs`, `e2fsprogs`, `xfsprogs`, `f2fs-tools`, `jfsutils`, `dosfstools` |
| Boot | `grub`, `efibootmgr`, `plymouth`, `sbsigntools`, `mokutil` |
| Snapshots | `snapper`, `snap-pac`, `grub-btrfs`, `inotify-tools` |
| Graphics drivers | `mesa`, `vulkan-radeon`, `vulkan-intel`, `intel-media-driver` |
| Network and Bluetooth | `networkmanager`, `bluez`, `bluez-utils`, `openssh`, `ufw` |
| Audio | `pipewire`, `pipewire-pulse`, `pipewire-alsa`, `pipewire-jack`, `wireplumber`, `rtkit`, `alsa-utils` (every install, with or without a desktop) |
| Kernel modules | `dkms`, `linux-headers`; with `linux-lts` or `linux-zen` also `linux-lts-headers` or `linux-zen-headers` |
| Printing | `cups`, `cups-filters`, `ghostscript`, `gutenprint`, `avahi`, `nss-mdns`, `ipp-usb`, `sane`, `sane-airscan`; with a desktop also `print-manager` (KDE Plasma) or `system-config-printer` and `simple-scan` (the others) |
| Tools | `reflector`, `pacman-contrib`, `libnotify`, `pciutils`, `usbutils`, `smartmontools`, `nvme-cli`, `lm_sensors`, `rsync`, `wget`, `unzip`, `zip`, `7zip`, `cabextract`, `bash-completion`, `ffmpeg` |
| Virtualization | `qemu-desktop`, `libvirt`, `edk2-ovmf`, `swtpm`, `dnsmasq`, `dmidecode`, `virtiofsd`; to run the VM test suite also `cdrtools` (mkisofs), `virt-firmware` (virt-fw-vars), `python`, `shellcheck` |
| AUR helper | `paru-bin` (AUR) |
| Printer drivers | AUR: `brlaser` (Brother lasers such as the HL-2270DW), `epson-inkjet-printer-escpr2` (Epson ESC/P-R such as the M2170) |

## Desktop

Wayland is the default wherever the desktop supports it: KDE Plasma, GNOME, COSMIC, Budgie (Wayland-only
since 10.10) and Hyprland. Xfce, Cinnamon, MATE and LXQt stay on X11 because their Wayland sessions are
experimental or missing upstream (Xfce's and Cinnamon's are in the login screen's session menu).
Brave, VSCodium and Discord choose Wayland on their own in a Wayland session. Non-KDE desktops get a
text editor, a PDF viewer and an archive manager too.

Chosen at install time. Every desktop gets `noto-fonts`, `noto-fonts-emoji`, `xdg-user-dirs` and `xdg-utils`, plus `virt-manager` and
`virt-viewer` (any desktop with a display manager). Every desktop with a display manager also gets what the
owner's own apps (gasp, StickLock) need, but not the apps: `libpulse`, `playerctl`, `webkit2gtk-4.1`,
`flatpak` (Flathub for your user only), `libnotify`, `wl-clipboard`, `xclip`, `libayatana-appindicator`, a file picker (`kdialog` on KDE Plasma,
`zenity` elsewhere), and `gnome-shell-extension-appindicator` on GNOME.

| Desktop | Packages | Login |
|---|---|---|
| KDE Plasma (default) | `plasma-desktop`, `plasma-login-manager`, `plasma-nm`, `plasma-pa`, `bluedevil`, `kscreen`, `kwallet-pam`, `xdg-desktop-portal-kde`, `konsole`, `dolphin`; admin tools: `systemsettings`, `kinfocenter`, `plasma-systemmonitor`, `ksystemlog`, `partitionmanager`, `plasma-firewall`, `plasma-disks`, `plymouth-kcm`, `print-manager`, `skanpage`, `kde-gtk-config`, `breeze-gtk`, `kdeplasma-addons`, `drkonqi`, `kwalletmanager`; apps: `okular`, `kate`, `ark`, `gwenview`, `spectacle`, `kcalc`; `power-profiles-daemon` (the power profile switch in the tray; Wobbly Windows from `kwin` is switched on for new users) | `plasmalogin` |
| GNOME | `gnome-shell`, `gnome-session`, `gdm`, `gnome-control-center`, `nautilus`, `gnome-console`, `gnome-keyring`, `xdg-desktop-portal-gnome`, `gvfs`, `gnome-text-editor`, `papers`, `file-roller`, `gpaste` (clipboard history; with the tray-icon extension, both switched on for every user), `power-profiles-daemon` | `gdm` |
| COSMIC | `cosmic-session`, `cosmic-greeter`, `cosmic-settings`, `cosmic-terminal`, `cosmic-text-editor`, `papers` (archives are handled by `cosmic-files`), `power-profiles-daemon` | `cosmic-greeter` |
| Xfce | `xfce4`, `xfce4-notifyd`, `xfce4-pulseaudio-plugin`, `xfce4-screensaver`, `pavucontrol`, `blueman`, `gvfs`, `mousepad`, `papers`, `xarchiver`, `thunar-archive-plugin`, `xfce4-clipman-plugin` | `lightdm` |
| Cinnamon | `cinnamon`, `gnome-terminal`, `blueman`, `gvfs`, `xed`, `xreader`, `file-roller`, `parcellite`, `power-profiles-daemon` | `lightdm` |
| MATE | `mate`, `mate-terminal`, `mate-power-manager`, `mate-screensaver`, `mate-media`, `pavucontrol`, `blueman`, `gvfs`, `pluma`, `atril`, `engrampa`, `parcellite` | `lightdm` |
| Budgie | `budgie`, `nautilus`, `gnome-terminal`, `blueman`, `pavucontrol`, `gvfs`, `gnome-text-editor`, `papers`, `file-roller`, `copyq` (started at login), `power-profiles-daemon` | `lightdm` |
| LXQt | `lxqt`, `gvfs`, `blueman`, `featherpad`, `papers` | `sddm` |
| Hyprland | `hyprland`, `hyprlauncher`, `hyprland-guiutils`, `hyprshutdown`, `hyprlock`, `hyprpicker`, `hyprpolkitagent`, `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`, `kitty`, `waybar`, `mako`, `thunar`, `gvfs`, `network-manager-applet`, `blueman`, `pavucontrol`, `brightnessctl`, `playerctl`, `grim`, `slurp`, `wl-clipboard`, `qt5-wayland`, `qt6-wayland`, `otf-font-awesome`, `noto-fonts-emoji`, `greetd`, `greetd-tuigreet`, `xorg-xwayland`, `gnome-text-editor`, `papers`, `file-roller`, `thunar-archive-plugin`, `cliphist`, `wofi` (Super+Shift+V picks from the clipboard history), `power-profiles-daemon` (a module in the waybar bar) | `greetd` |
| None | nothing | console |

Xfce, Cinnamon, MATE, Budgie and LXQt also get `xorg-server` and `network-manager-applet`;
all but LXQt get `lightdm` and `lightdm-gtk-greeter`.

## Applications (the default answer)

`apps` defaults to `brave,vscodium,vlc,obs,discord,mumble,moonlight,sunshine,steam,wine,dxvk,game-libs,lug-helper,openrazer,polychromatic,vulkan-tools,btrbk,base-devel,git,python312`
(with no desktop: `base-devel`, `git`, `btrbk` and `python312`). Each choice brings:

| Choice | Packages |
|---|---|
| `brave` | AUR: `brave-bin`, `brave-origin-bin` (Brave Origin is made the system default browser by the installer, in `/etc/xdg/mimeapps.list`; a user's own `~/.config/mimeapps.list` wins; `arch-apps` never changes a default browser) |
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
| `openrazer` | `openrazer-daemon`, `openrazer-driver-dkms`, `python-openrazer`; the user joins the `openrazer` group |
| `polychromatic` | AUR: `polychromatic` (settings app for OpenRazer) |
| `vulkan-tools` | `vulkan-tools`, `mesa-utils` |
| `btrbk` | `btrbk` |
| `base-devel`, `git` | `base-devel`, `git` (also part of the base install, so `arch-apps` can restore them if removed) |
| `python312` | `uv`; AUR: `python312` |

A default app you leave out at install, or remove later, is not installed again by `arch-apps`
([removing apps](system.md#removing-apps)).

## Optional (not installed unless chosen)

`lutris`, `gamescope`, `gamemode` (with `lib32-gamemode`), `mangohud`, `protontricks`, `lact`,
`protonup-qt` (AUR), `input-remapper` (AUR; changes what keys and buttons do, its service is enabled), `proton-mail` (AUR: `proton-mail-bin`), `nzbget` (with `unrar` and `7zip`; see [system](system.md#nzbget)), `linux-lts`, `linux-zen`,
`zram-generator`, `nftables`, `zsh`, `tmux`, `neovim`, `btop`, `ripgrep` (with `fd`), `fastfetch`.
More can be added with `extra_packages` and `extra_aur` in the answers file.

## Not installed

No Firefox (Brave is the only browser), no system-wide Flatpak remote and no software store, no office suite or
mail client. The NVIDIA driver is [optional and experimental](system.md#nvidia-experimental-testers-wanted). See [system](system.md) for services and settings.
