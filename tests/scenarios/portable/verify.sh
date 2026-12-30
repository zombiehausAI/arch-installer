# shellcheck shell=bash disable=SC2154
check "the internal disk is byte for byte unchanged" test "$(sha256sum "$(readlink -f "$D0")" | cut -d' ' -f1)" = "$(cat /root/internal.sum)"
efibootmgr > /root/entries.after
check "firmware boot entries are unchanged, no next boot set" diff /root/entries.before /root/entries.after
sha256sum /etc/pacman.d/mirrorlist > /root/mirrors.after
check "this computer's mirror list is unchanged" diff /root/mirrors.before /root/mirrors.after

# The drive rules, asked directly.
refusal() {
    bash -c 'source "$P/lib/common.sh"; source "$P/lib/live.sh"; source "$P/lib/detect.sh"; source "$P/lib/portable-disk.sh"
        find_live_system; portable_refusal "$1"' _ "$(readlink -f "$1")"
}
check "the internal disk is refused" grep -q 'not a USB drive' <<< "$(refusal "$D0")"
mkdir -p /mnt/usb && mount "$(part "$U1" 2)" /mnt/usb
check "a drive with a mounted partition is refused" grep -q 'mounted' <<< "$(refusal "$U1")"
umount /mnt/usb
check "the unmounted drive would be offered again" bash -c '[[ -z $1 ]]' _ "$(refusal "$U1")"

mount_new "$(part "$U1" 2)" "$(part "$U1" 1)"
check "one ESP and one btrfs, no swap" test "$(lsblk -lno TYPE "$U1" | grep -c part)" = 2
check "GRUB is at the removable path" test -f "$CHECK/boot/efi/EFI/BOOT/BOOTX64.EFI"
check "three graphics entries come first" bash -c "[[ \$(grep -o 'arch-portable-[a-z]*' $CHECK/boot/grub/grub.cfg | paste -sd' ') == 'arch-portable-normal arch-portable-nvidia arch-portable-safe' ]]"
check "the NVIDIA entry blocks only nouveau" bash -c "grep -A10 -- '--id arch-portable-nvidia' $CHECK/boot/grub/grub.cfg | grep 'linux ' | grep module_blacklist=nouveau | grep -vq 'module_blacklist=nvidia'"
check "the NVIDIA module was built" bash -c "find $CHECK/usr/lib/modules -name 'nvidia.ko*' | grep -q ."
check "the initramfs hooks keep every PC's drivers" grep -q 'microcode block keyboard keymap kms autodetect' "$CHECK/etc/mkinitcpio.conf.d/arch-installer.conf"
check "local time, on the drive only" grep -qx LOCAL "$CHECK/etc/adjtime"
check "SSH is installed but not enabled" bash -c "test -x $CHECK/usr/bin/sshd && ! test -e $CHECK/etc/systemd/system/multi-user.target.wants/sshd.service"
check "btrfs is noatime and compressed" bash -c "grep -E ' / btrfs noatime,compress=zstd ' $CHECK/etc/fstab"
check "the installer is carried along" test -x "$CHECK/usr/local/bin/arch-installer" -a -f "$CHECK/usr/local/share/arch-installer/lib/portable.sh"
check "the installer is in the app menu" grep -qx "Exec=/usr/local/bin/arch-installer-window" "$CHECK/usr/local/share/applications/arch-installer.desktop"
check "the drive is marked portable" test -f "$CHECK/etc/arch-installer/portable"
check "a mirror list is on the drive" grep -q '^Server' "$CHECK/etc/pacman.d/mirrorlist"
enable_test_console
unmount_new
