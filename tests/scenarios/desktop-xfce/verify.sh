mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
pq() { pacman -r "$CHECK" --dbpath "$CHECK/var/lib/pacman" -Q "$@"; }
for pkg in xfce4-panel xfce4-notifyd xfce4-pulseaudio-plugin xfce4-screensaver pavucontrol blueman mousepad papers xarchiver thunar-archive-plugin xfce4-clipman-plugin gvfs flatpak; do
    check "package installed: $pkg" pq "$pkg"
done
check "lightdm is the display manager" bash -c '[[ $(readlink "$1/etc/systemd/system/display-manager.service") == *lightdm.service ]]' _ "$CHECK"
check "a session is installed" bash -c 'compgen -G "$1/usr/share/wayland-sessions/*.desktop" || compgen -G "$1/usr/share/xsessions/*.desktop"' _ "$CHECK"
check "Flathub added for the user" grep -q 'remote "flathub"' "$CHECK/home/tester/.local/share/flatpak/repo/config"
check "no system-wide Flatpak remote" bash -c "! grep -qs 'remote \"' $CHECK/var/lib/flatpak/repo/config"
enable_test_console
unmount_new
