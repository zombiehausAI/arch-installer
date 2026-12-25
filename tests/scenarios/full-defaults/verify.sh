mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
pq() { pacman -r "$CHECK" --dbpath "$CHECK/var/lib/pacman" -Q "$@"; }
for pkg in plasma-desktop systemsettings okular kinfocenter plasma-systemmonitor partitionmanager plasma-firewall plasma-login-manager cups cups-filters avahi nss-mdns ipp-usb gutenprint print-manager steam wine vlc ffmpeg qemu-desktop libvirt virt-manager swtpm edk2-ovmf \
    paru-bin brave-bin brave-origin-bin vscodium-bin lug-helper steam-devices ntsync-autoload dxvk-bin vkd3d lib32-vkd3d lib32-vulkan-icd-loader lib32-gnutls obs-studio discord mumble moonlight-qt sunshine sdl3 lib32-sdl3 lib32-libva openal wine-gecko wine-mono; do
    check "package installed: $pkg" pq "$pkg"
done
check "no firefox" bash -c "! pacman -r $CHECK --dbpath $CHECK/var/lib/pacman -Q firefox"
check "multilib enabled" grep -q '^\[multilib\]' "$CHECK/etc/pacman.conf"
check "vm.max_map_count set" grep -q 16777216 "$CHECK/etc/sysctl.d/80-gaming.conf"
check "uinput module list" test -f "$CHECK/etc/modules-load.d/uinput.conf"
check "user is in video, render, input" bash -c "grep -E '^(video|render|input):' $CHECK/etc/group | grep -c tester | grep -qx 3"
check "Plasma login manager enabled" test -L "$CHECK/etc/systemd/system/display-manager.service"
enable_test_console
unmount_new
