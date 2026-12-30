#!/usr/bin/env bash
# Installed on a portable drive as /etc/grub.d/09_arch-portable, and run by grub-mkconfig. The
# first three entries of the menu choose the graphics driver for the PC the drive is in.
set -euo pipefail

[[ -f /boot/vmlinuz-linux ]] || exit 0
uuid=$(grub-probe --target=fs_uuid /boot)
rel=$(grub-mkrelpath /boot)
# The same root subvolume 10_linux would name.
subvol=${rel%/boot}
subvol=${subvol#/}
nvidia_off=module_blacklist=nvidia,nvidia_drm,nvidia_modeset,nvidia_uvm
# The usual options, without a driver choice: each entry adds its own.
options=""
for word in ${GRUB_CMDLINE_LINUX:-} ${GRUB_CMDLINE_LINUX_DEFAULT:-}; do
    [[ $word == module_blacklist=* ]] || options+=" $word"
done

entry() { # entry TITLE ID OPTIONS
    cat <<ENTRY
menuentry '$1' --id arch-portable-$2 --class arch {
    load_video
    set gfxpayload=keep
    insmod gzio
    insmod part_gpt
    insmod btrfs
    search --no-floppy --fs-uuid --set=root $uuid
    linux $rel/vmlinuz-linux root=UUID=$uuid rw ${subvol:+rootflags=subvol=$subvol}$options $3
    initrd $rel/initramfs-linux.img
}
ENTRY
}

entry 'Arch Linux: Normal (AMD, Intel, older NVIDIA)' normal "$nvidia_off"
entry 'Arch Linux: NVIDIA (GTX 16, RTX 20 and newer)' nvidia "module_blacklist=nouveau"
entry 'Arch Linux: Safe graphics (for a black screen)' safe "nomodeset $nvidia_off"
