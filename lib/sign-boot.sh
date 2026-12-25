#!/usr/bin/env bash
# Installed on the new system as arch-sign-boot, and run by a pacman hook after the kernel or
# GRUB is upgraded. Builds a standalone GRUB image, and signs it and the kernel with the MOK
# key that shim trusts. shim loads grubx64.efi (Fedora, Debian) or grub.efi (SUSE), so both
# names are written.
set -euo pipefail

KEY=/etc/secure-boot/mok.key.pem
CRT=/etc/secure-boot/mok.crt.pem
ESP_DIR=/boot/efi/EFI/Arch

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

uuid=$(grub-probe --target=fs_uuid /boot/grub)
# Where /boot/grub is on that filesystem. On btrfs it is inside the default subvolume, so the
# path starts with something like /@/.snapshots/1/snapshot (the same path grub-install uses).
rel=$(grub-mkrelpath /boot/grub)
# Finds the root filesystem, then hands over to the normal grub.cfg (grub-mkconfig, grub-btrfs).
# prefix must stay inside this image: under Secure Boot, insmod from disk is prohibited.
cat > "$work/embedded.cfg" <<CFG
search --no-floppy --fs-uuid --set=root $uuid
configfile (\$root)$rel/grub.cfg
CFG
# Modules built into the image; the rest (all of them) are in its memdisk, as the Arch wiki
# describes for grub-mkstandalone with shim.
modules="all_video boot btrfs cat chain configfile echo ext2 fat font gettext gfxterm gzio halt
    jpeg loadenv linux ls minicmd normal part_gpt part_msdos png probe reboot regexp search
    search_fs_uuid search_fs_file search_label sleep test true video xfs"
grub-mkstandalone --compress=xz --format=x86_64-efi --modules="${modules//$'\n'/ }" \
    --sbat=/usr/share/grub/sbat.csv --output="$work/grub.efi" "/boot/grub/grub.cfg=$work/embedded.cfg"
sbsign --key "$KEY" --cert "$CRT" --output "$work/grub.signed.efi" "$work/grub.efi"
for name in grubx64.efi grub.efi; do
    install -m 644 "$work/grub.signed.efi" "$ESP_DIR/$name.new"
    mv "$ESP_DIR/$name.new" "$ESP_DIR/$name"
done

for kernel in /boot/vmlinuz-*; do
    [[ -f $kernel ]] || continue
    if sbverify --cert "$CRT" "$kernel" >/dev/null 2>&1; then continue; fi
    sbsign --key "$KEY" --cert "$CRT" --output "$kernel.signed" "$kernel"
    mv "$kernel.signed" "$kernel"
done
echo "Signed GRUB and the kernel for Secure Boot."
