need_tools
make_base_disk "$D0"
mkfs.ext4 -q -L oldroot "$(part "$D0" 3)"
mkdir -p /mnt/s && mount "$(part "$D0" 3)" /mnt/s
fake_system /mnt/s "Debian GNU/Linux 13"
umount /mnt/s
sgdisk -Z "$D1" >/dev/null && sgdisk -n1:0:0 -t1:8300 "$D1" >/dev/null && partprobe "$D1" && udevadm settle
mkfs.ext4 -q -L ext4home "$(part "$D1" 1)"
mount "$(part "$D1" 1)" /mnt/s
make_marker_home /mnt/s
mkdir -p /mnt/s/tester/.local/share/flatpak/app/{com.obsproject.Studio,org.mozilla.firefox}
chown -R 1000:1000 /mnt/s/tester/.local
umount /mnt/s
blkid -s UUID -o value "$(part "$D1" 1)" > /root/home.uuid
