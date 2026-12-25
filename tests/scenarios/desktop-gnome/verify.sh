mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
pq() { pacman -r "$CHECK" --dbpath "$CHECK/var/lib/pacman" -Q "$@"; }
for pkg in gnome-shell gpaste gnome-text-editor papers file-roller gnome-keyring power-profiles-daemon flatpak noto-fonts-emoji xdg-utils; do
    check "package installed: $pkg" pq "$pkg"
done
check "gdm is the display manager" bash -c '[[ $(readlink "$1/etc/systemd/system/display-manager.service") == *gdm.service ]]' _ "$CHECK"
check "a session is installed" bash -c 'compgen -G "$1/usr/share/wayland-sessions/*.desktop" || compgen -G "$1/usr/share/xsessions/*.desktop"' _ "$CHECK"
check "Flathub added for the user" grep -q 'remote "flathub"' "$CHECK/home/tester/.local/share/flatpak/repo/config"
check "no system-wide Flatpak remote" bash -c "! grep -qs 'remote \"' $CHECK/var/lib/flatpak/repo/config"
check "a Wayland session exists" bash -c 'compgen -G "$1/usr/share/wayland-sessions/*.desktop"' _ "$CHECK"
check "extensions switched on by default" grep -q appindicatorsupport "$CHECK/etc/dconf/db/local.d/00-arch-installer"
check "dconf database built" test -s "$CHECK/etc/dconf/db/local"
check "power-profiles-daemon enabled" test -L "$CHECK/etc/systemd/system/graphical.target.wants/power-profiles-daemon.service"
enable_test_console
unmount_new
