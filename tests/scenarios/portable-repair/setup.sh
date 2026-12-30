# An installed Linux on the building PC's internal disk, which must come through untouched.
# shellcheck shell=bash disable=SC2154
need_tools
make_base_disk "$D0"
mkfs.btrfs -f "$(part "$D0" 3)" >/dev/null
mkdir -p /mnt/old && mount "$(part "$D0" 3)" /mnt/old
btrfs subvolume create /mnt/old/@home >/dev/null
fake_system /mnt/old "Internal Linux"
make_marker_home /mnt/old/@home
umount /mnt/old
sha256sum "$(readlink -f "$D0")" | cut -d' ' -f1 > /root/internal.sum
efibootmgr > /root/entries.before
# A list of this computer's own: a live system may have none until the pacman package brings one.
mkdir -p /etc/pacman.d
echo '# the building computer' >> /etc/pacman.d/mirrorlist
sha256sum /etc/pacman.d/mirrorlist > /root/mirrors.before
