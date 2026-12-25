mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
check "greetd is the display manager" test -L "$CHECK/etc/systemd/system/display-manager.service"
check "greetd starts Hyprland" grep -q start-hyprland "$CHECK/etc/greetd/config.toml"
check "Hyprland config in the user's home" test -s "$CHECK/home/tester/.config/hypr/hyprland.lua"
check "config also in /etc/skel" test -s "$CHECK/etc/skel/.config/hypr/hyprland.lua"
check "config has the added autostart" grep -q 'waybar' "$CHECK/home/tester/.config/hypr/hyprland.lua"
check "file manager is thunar" grep -q '^local fileManager = "thunar"' "$CHECK/home/tester/.config/hypr/hyprland.lua"
check "waybar config is valid JSON" python3 -c "import json,sys; json.load(open('$CHECK/home/tester/.config/waybar/config.jsonc'))"
uid=$(awk -F: '$1 == "tester" {print $3}' "$CHECK/etc/passwd")
check "config belongs to the user" test "$(stat -c %u "$CHECK/home/tester/.config/hypr/hyprland.lua")" = "$uid"
for pkg in xorg-xwayland gnome-text-editor papers file-roller thunar-archive-plugin cliphist wofi power-profiles-daemon; do
    check "package installed: $pkg" pacman -r "$CHECK" --dbpath "$CHECK/var/lib/pacman" -Q "$pkg"
done
check "clipboard history in the Hyprland config" grep -q cliphist "$CHECK/home/tester/.config/hypr/hyprland.lua"
check "Hyprland session is Wayland" test -f "$CHECK/usr/share/wayland-sessions/hyprland.desktop"
enable_test_console
unmount_new
