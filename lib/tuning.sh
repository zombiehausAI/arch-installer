# Package manager settings, mirrors, upkeep timers, shell colors, and the helper scripts.
# shellcheck shell=bash disable=SC2034

# The two-letter country of the chosen timezone (first one listed), for the mirror list.
timezone_country() {
    awk -v tz="$TIMEZONE" '$3 == tz {split($1, c, ","); print c[1]; exit}' /usr/share/zoneinfo/zone1970.tab 2>/dev/null || true
}

# Enables units in the new system; a missing one only warns.
enable_units() {
    local unit
    for unit in "$@"; do
        arch-chroot "$TARGET" systemctl enable "$unit" >/dev/null 2>&1 || echo "Warning: could not enable $unit"
    done
}

install_shell_colors() {
    install -D -m 644 "$HERE/lib/shell-colors.sh" "$TARGET/etc/profile.d/gentoo-colors.sh"
    printf '\n# Gentoo-style colors\n[ -r /etc/profile.d/gentoo-colors.sh ] && . /etc/profile.d/gentoo-colors.sh\n' \
        >> "$TARGET/etc/bash.bashrc"
    # The stock skel prompt would override the colored one for new users.
    sed -i '/^PS1=/d' "$TARGET/etc/skel/.bashrc"
}

install_tools() {
    bash "$HERE/lib/install-tools.sh" --target "$TARGET" >/dev/null
}

# Runs early in configure_system, before anything installs packages in the chroot.
setup_tuning() {
    local cc
    sed -i 's/^#Color/Color/; s/^#ParallelDownloads/ParallelDownloads/; s/^#VerbosePkgLists/VerbosePkgLists/' \
        "$TARGET/etc/pacman.conf"
    # One job per thread, but no more than one per 2 GB of memory: a large C++ build (Sunshine)
    # is otherwise killed. Worked out at each build, as a portable drive moves between PCs.
    # shellcheck disable=SC2016
    sed -i 's|^#\?MAKEFLAGS=.*|MAKEFLAGS="-j$(awk -v n="$(nproc)" '\''/^MemTotal/ {j = int($2 / 2097152 + 0.5); if (j < 1) j = 1; print (j < n ? j : n)}'\'' /proc/meminfo)"|' \
        "$TARGET/etc/makepkg.conf"
    cc=$(timezone_country)
    install -d "$TARGET/etc/xdg/reflector"
    printf '%s\n' '--save /etc/pacman.d/mirrorlist' '--protocol https' "--country ${cc:-US}" \
        '--latest 20' '--sort rate' > "$TARGET/etc/xdg/reflector/reflector.conf"
    enable_units reflector.timer paccache.timer 'btrfs-scrub@-.timer'
    if [[ $HOME_TYPE == btrfs && $HOME_UUID != "$(probe UUID "$SYSTEM")" ]]; then
        enable_units btrfs-scrub@home.timer
    fi
    # nano is installed on every system; make it the editor git, sudoedit and friends use.
    # shellcheck disable=SC2016
    printf '%s\n' '# Default editor (set by the installer)' 'export EDITOR="${EDITOR:-nano}"' 'export VISUAL="${VISUAL:-$EDITOR}"' \
        > "$TARGET/etc/profile.d/editor.sh"
    install_shell_colors
    install_tools
    setup_ssh_firewall
    setup_printing
    setup_audio
}

# SSH and a firewall on by default: incoming traffic denied except SSH, no root login over SSH.
# A portable drive joins other people's networks, so there SSH is installed but not started.
setup_ssh_firewall() {
    install -d "$TARGET/etc/ssh/sshd_config.d"
    printf '%s\n' 'PermitRootLogin no' > "$TARGET/etc/ssh/sshd_config.d/10-arch-installer.conf"
    sed -i 's/^ENABLED=.*/ENABLED=yes/' "$TARGET/etc/ufw/ufw.conf"
    sed -i 's/^DEFAULT_INPUT_POLICY=.*/DEFAULT_INPUT_POLICY="DROP"/' "$TARGET/etc/default/ufw"
    # ufw cannot add rules inside a chroot, so a one-time service adds the SSH rule at first boot.
    printf '%s\n' '[Unit]' 'Description=Allow SSH through the firewall (first boot)' 'After=ufw.service' \
        'Requires=ufw.service' '' '[Service]' 'Type=oneshot' 'ExecStart=/usr/bin/ufw allow ssh' 'ExecStart=/usr/bin/ufw allow 5353/udp' \
        'ExecStartPost=/usr/bin/systemctl disable arch-firewall-ssh.service' '' '[Install]' \
        'WantedBy=multi-user.target' > "$TARGET/etc/systemd/system/arch-firewall-ssh.service"
    enable_units ufw.service arch-firewall-ssh.service
    portable || enable_units sshd.service
}

# Audio: PipeWire is the only sound server, for ALSA, PulseAudio and JACK clients alike
# (pipewire-alsa, pipewire-pulse, pipewire-jack; WirePlumber manages devices and Bluetooth
# audio). Its units are enabled for every user, and rtkit gives it realtime priority.
setup_audio() {
    arch-chroot "$TARGET" systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service \
        || echo "Warning: could not enable the PipeWire user units."
}

# Printing: CUPS starts on demand (socket), network printers are found over mDNS (avahi, with
# hostname lookups through nss-mdns; the firewall rule for 5353/udp is in setup_ssh_firewall),
# and USB printers that speak IPP are set up by ipp-usb.
setup_printing() {
    sed -i '/^hosts:/{/mdns_minimal/!s/\bresolve\b/mdns_minimal [NOTFOUND=return] resolve/}' "$TARGET/etc/nsswitch.conf"
    enable_units cups.socket avahi-daemon.service ipp-usb.service
}

# KVM: the packages come with every install (BASE_EXTRAS). Your user may use KVM and manage
# system VMs without a password, the daemon starts at boot and the default NAT network
# (virbr0) starts with it.
setup_virtualization() {
    arch-chroot "$TARGET" usermod -aG kvm,libvirt "$USER_NAME" || echo "Warning: could not add $USER_NAME to kvm and libvirt."
    install -d "$TARGET/etc/libvirt/qemu/networks/autostart"
    ln -sf ../default.xml "$TARGET/etc/libvirt/qemu/networks/autostart/default.xml"
    enable_units libvirtd.service virtlogd.socket
}

# Snapshots of /home are opt-in: a game library inside it makes snapshots expensive. Only asked
# when /home is a btrfs subvolume (the only kind snapper can snapshot).
ask_home_snapshots() {
    HOME_SNAPSHOTS=no
    [[ $HOME_TYPE == btrfs && -n $HOME_SUB ]] || return 0
    echo
    if ask_yes_no home_snapshots "Take snapshots of /home too? (one daily and one weekly, only the newest of each kept; large game folders make them costly)" no; then
        HOME_SNAPSHOTS=yes
    fi
}

# Light snapshots of /home: one daily and one weekly, nothing else.
setup_home_snapper() {
    [[ $HOME_SNAPSHOTS == yes && $HOME_TYPE == btrfs && -n $HOME_SUB ]] || return 0
    if ! arch-chroot "$TARGET" snapper --no-dbus -c home create-config /home; then
        echo "Warning: no snapshots of /home were set up."
        return 0
    fi
    arch-chroot "$TARGET" snapper --no-dbus -c home set-config \
        TIMELINE_LIMIT_HOURLY=0 TIMELINE_LIMIT_DAILY=1 TIMELINE_LIMIT_WEEKLY=1 \
        TIMELINE_LIMIT_MONTHLY=0 TIMELINE_LIMIT_YEARLY=0
    sed -i 's/^SNAPPER_CONFIGS=.*/SNAPPER_CONFIGS="root home"/' "$TARGET/etc/conf.d/snapper"
}
