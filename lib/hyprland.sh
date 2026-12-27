# Hyprland: its packages, the greetd login screen, and a starting config for the user.
# shellcheck shell=bash disable=SC2034

# Hyprland 0.57 reads only hyprland.lua. The config is the one the package ships (so it always
# matches the installed version) with a file manager swapped in and a few lines added.
HYPRLAND_PKGS=(hyprland hyprlauncher hyprland-guiutils hyprshutdown hyprlock hyprpicker
    hyprpolkitagent xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    kitty waybar mako thunar gvfs network-manager-applet blueman pavucontrol
    brightnessctl playerctl grim slurp wl-clipboard qt5-wayland qt6-wayland
    otf-font-awesome noto-fonts-emoji greetd greetd-tuigreet)

# Lua appended to the packaged config: the bar, notifications, tray applets and a polkit agent
# start with Hyprland, plus lock (Super+L) and screenshot (Print) keys.
hyprland_extras() {
    cat <<'LUA'

-----------------------------------------
---- ADDED BY ARCH-INSTALLER (usable) ----
-----------------------------------------

hl.on("hyprland.start", function ()
  hl.exec_cmd("waybar")
  hl.exec_cmd("mako")
  hl.exec_cmd("nm-applet --indicator")
  hl.exec_cmd("blueman-applet")
  hl.exec_cmd("/usr/lib/hyprpolkitagent/hyprpolkitagent")
  hl.exec_cmd("sh -c 'command -v arch-ui && arch-ui --tray'")
end)

-- Clipboard history (cliphist); Super+Shift+V picks an entry.
hl.on("hyprland.start", function ()
  hl.exec_cmd("wl-paste --type text --watch cliphist store")
  hl.exec_cmd("wl-paste --type image --watch cliphist store")
end)
hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd("sh -c 'cliphist list | wofi --dmenu | cliphist decode | wl-copy'"))

hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("hyprlock"))
hl.bind("Print",           hl.dsp.exec_cmd("grim - | wl-copy"))
hl.bind("SHIFT + Print",   hl.dsp.exec_cmd("grim -g \"$(slurp)\" - | wl-copy"))
LUA
}

# A bar with workspaces, the window title, a clock, sound, network, battery and the tray.
waybar_config() {
    cat <<'JSON'
{
    "layer": "top",
    "height": 30,
    "modules-left": ["hyprland/workspaces", "hyprland/window"],
    "modules-center": ["clock"],
    "modules-right": ["pulseaudio", "network", "power-profiles-daemon", "battery", "tray"],
    "clock": {"format": "{:%a %d %b  %H:%M}"},
    "pulseaudio": {"format": "{icon} {volume}%", "format-muted": "muted", "on-click": "pavucontrol",
        "format-icons": {"default": ["", "", ""]}},
    "network": {"format-wifi": "{essid} ({signalStrength}%)", "format-ethernet": "{ipaddr}",
        "format-disconnected": "offline", "on-click": "nm-connection-editor"},
    "battery": {"format": "{capacity}%", "format-charging": "{capacity}% +"}
}
JSON
}

# Puts the config in /etc/skel for future users and in the new user's home unless one is there.
install_hyprland_config() {
    local pkg=$TARGET/usr/share/hypr/hyprland.lua dir=$TARGET/etc/skel/.config home=.config
    install -d "$dir/hypr" "$dir/waybar"
    if [[ -f $pkg ]]; then
        { sed 's/^local fileManager = .*/local fileManager = "thunar"/' "$pkg"; hyprland_extras; } > "$dir/hypr/hyprland.lua"
    else
        echo "Warning: no packaged Hyprland config; Hyprland will write its own example on first start."
    fi
    waybar_config > "$dir/waybar/config.jsonc"
    if [[ -d $TARGET/home/$USER_NAME && ! -e $TARGET/home/$USER_NAME/$home/hypr/hyprland.lua ]]; then
        install -d "$TARGET/home/$USER_NAME/$home"
        cp -a --no-clobber "$dir/." "$TARGET/home/$USER_NAME/$home/"
        arch-chroot "$TARGET" chown -R "$USER_NAME:" "/home/$USER_NAME/$home"
    fi
}

# greetd with tuigreet (a text login screen, no X or Qt) that starts Hyprland.
setup_hyprland() {
    printf '%s\n' '[terminal]' 'vt = 1' '' '[default_session]' \
        'command = "tuigreet --time --remember --cmd start-hyprland"' 'user = "greeter"' \
        > "$TARGET/etc/greetd/config.toml"
    install_hyprland_config
}
