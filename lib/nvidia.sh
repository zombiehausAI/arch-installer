# NVIDIA's driver, offered only for cards it supports: the open kernel modules, which Arch ships,
# need a Turing (GTX 16, RTX 20) or newer card. EXPERIMENTAL: not yet tested on real hardware.
# The packages themselves blacklist nouveau, turn on kernel mode setting and handle suspend.
# Sourced with apps.sh by the installer and arch-apps.
# shellcheck shell=bash disable=SC2034

PCI_DEVICES=${PCI_DEVICES:-/sys/bus/pci/devices}

# Prints supported, old or none, from the display devices with NVIDIA's vendor id.
nvidia_card() {
    local dev result=none
    for dev in "$PCI_DEVICES"/*; do
        [[ -r $dev/vendor && $(< "$dev/vendor") == 0x10de && $(< "$dev/class") == 0x03* ]] || continue
        # Turing's first device id is 0x1e02; everything older is below 0x1e00.
        if (($(< "$dev/device") >= 0x1e00)); then echo supported; return 0; fi
        result=old
    done
    echo "$result"
}

# The driver is only for a supported card. Every other application fits every machine.
app_available() { [[ $1 != nvidia || $(nvidia_card) == supported ]]; }

# Asked after the application list; a yes adds "nvidia" to it.
ask_nvidia() {
    local card
    card=$(nvidia_card)
    if has_app nvidia && [[ $card != supported ]]; then
        echo "Warning: nvidia was left out: there is no NVIDIA card its driver supports."
        APPS=",$APPS," APPS=${APPS//,nvidia,/,} APPS=${APPS#,} APPS=${APPS%,}
    fi
    case $card in
        supported)
            has_app nvidia && return 0
            echo
            echo "NVIDIA card found. The driver is EXPERIMENTAL here: nobody has tested it on real hardware yet."
            echo "Without it the card runs on nouveau, which is much slower in games."
            if ask_yes_no nvidia "Install NVIDIA's driver?" no; then APPS=${APPS:+$APPS,}nvidia; fi ;;
        old)
            echo "Note: this NVIDIA card is older than the current driver supports, so it uses nouveau." ;;
    esac
}

# nouveau is blacklisted by nvidia-utils, so a driver whose module did not build would leave no
# working graphics: take it out again.
check_nvidia_module() {
    has_app nvidia || return 0
    [[ -z $(find "$TARGET/usr/lib/modules" -name 'nvidia.ko*' -print -quit 2>/dev/null) ]] || return 0
    echo "Warning: the NVIDIA kernel module was not built. Removing the driver again, so nouveau keeps working."
    arch-chroot "$TARGET" pacman -Rns --noconfirm nvidia-open-dkms nvidia-utils lib32-nvidia-utils libva-nvidia-driver \
        || echo "Warning: remove it by hand: pacman -Rns nvidia-open-dkms nvidia-utils"
}
