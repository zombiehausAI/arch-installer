mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
pq() { pacman -r "$CHECK" --dbpath "$CHECK/var/lib/pacman" -Q "$@"; }
for pkg in plasma-desktop systemsettings okular kinfocenter plasma-systemmonitor partitionmanager plasma-firewall plasma-login-manager cups cups-filters avahi nss-mdns ipp-usb gutenprint print-manager steam wine vlc ffmpeg qemu-desktop libvirt virt-manager swtpm edk2-ovmf cdrtools virt-firmware python shellcheck libpulse playerctl webkit2gtk-4.1 libnotify wl-clipboard xclip libayatana-appindicator kdialog power-profiles-daemon noto-fonts-emoji xdg-utils flatpak vulkan-tools mesa-utils btrbk base-devel git nano htop yay-bin \
    paru-bin brave-bin brave-origin-bin vscodium-bin lug-helper steam-devices ntsync-autoload dxvk-bin vkd3d lib32-vkd3d lib32-vulkan-icd-loader lib32-gnutls obs-studio discord mumble moonlight-qt sunshine sdl3 lib32-sdl3 lib32-libva openal wine-gecko wine-mono openrazer-daemon openrazer-driver-dkms python-openrazer polychromatic; do
    check "package installed: $pkg" pq "$pkg"
done
check "no firefox" bash -c "! pacman -r $CHECK --dbpath $CHECK/var/lib/pacman -Q firefox"
check "multilib enabled" grep -q '^\[multilib\]' "$CHECK/etc/pacman.conf"
check "vm.max_map_count set" grep -q 16777216 "$CHECK/etc/sysctl.d/80-gaming.conf"
check "uinput module list" test -f "$CHECK/etc/modules-load.d/uinput.conf"
check "VKB udev rule" grep -q 'idVendor}=="231d".*uaccess' "$CHECK/etc/udev/rules.d/50-vkb.rules"
check "user is in video, render, input" bash -c "grep -E '^(video|render|input):' $CHECK/etc/group | grep -c tester | grep -qx 3"
check "user is in openrazer" bash -c "grep -E '^openrazer:' $CHECK/etc/group | grep -qw tester"
check "Razer driver built" bash -c "find $CHECK/usr/lib/modules -name 'razerkbd.ko*' | grep -q ."
check "weekly update check enabled" test -L "$CHECK/etc/systemd/user/timers.target.wants/arch-check-updates.timer"
check "Plasma login manager enabled" test -L "$CHECK/etc/systemd/system/display-manager.service"
check "wobbly windows on for the new user" grep -q wobblywindowsEnabled=true "$CHECK/home/tester/.config/kwinrc"
check "wobbly windows on for new users (skel)" grep -q wobblywindowsEnabled=true "$CHECK/etc/skel/.config/kwinrc"
check "wobbly windows effect ships with kwin" test -f "$CHECK/usr/share/kwin/builtin-effects/wobblywindows.json"
check "power-profiles-daemon enabled" test -L "$CHECK/etc/systemd/system/graphical.target.wants/power-profiles-daemon.service"
check "the package's system-wide Flathub definition is gone" bash -c "! test -e $CHECK/usr/share/flatpak/remotes.d/flathub.flatpakrepo"
check "pacman will not bring it back" grep -q '^NoExtract.*flathub.flatpakrepo' "$CHECK/etc/pacman.conf"
check "Flathub added for the user" grep -q 'remote "flathub"' "$CHECK/home/tester/.local/share/flatpak/repo/config"
check "no system-wide Flatpak remote" bash -c "! grep -qs 'remote \"' $CHECK/var/lib/flatpak/repo/config"
check "nano is the default editor" grep -q "EDITOR:-nano" "$CHECK/etc/profile.d/editor.sh"
check "Brave Origin is the default browser" grep -q 'x-scheme-handler/https=brave-origin.desktop' "$CHECK/etc/xdg/mimeapps.list"
check "Brave Origin has its desktop file" test -f "$CHECK/usr/share/applications/brave-origin.desktop"
check "KDE starts on Wayland (a Wayland session, no X11 session)" bash -c '[[ -f $1/usr/share/wayland-sessions/plasma.desktop ]] && ! ls $1/usr/share/xsessions/plasma*.desktop' _ "$CHECK"
check "Flathub files belong to the user" test "$(stat -c %u "$CHECK/home/tester/.local/share/flatpak")" = 1000
enable_test_console
unmount_new
