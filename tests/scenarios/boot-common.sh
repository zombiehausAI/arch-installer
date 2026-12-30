# Runs as root inside the installed system, after it has booted (serial console, tester).
pass=0 fail=0
check() {
    local what=$1
    shift
    if "$@" >/dev/null 2>&1; then echo "  ok   $what"; pass=$((pass + 1)); else echo "  FAIL $what"; fail=$((fail + 1)); fi
}
echo "kernel: $(uname -r)"
check "booted in UEFI mode" test -d /sys/firmware/efi
check "root is the snapper snapshot" findmnt -n -o SOURCE,FSROOT /
check "NetworkManager running" systemctl is-active NetworkManager
# A portable drive installs SSH and leaves it off.
if [[ ! -f /etc/arch-installer/portable ]]; then
    check "sshd listening on 22" bash -c 'ss -ltn | grep -q ":22 "'
fi
check "firewall active" bash -c 'ufw status | grep -q "Status: active"'
check "firewall allows ssh" bash -c 'ufw status | grep -q "22"'
check "snapper works" snapper -c root list
check "KVM test tools are installed" bash -c 'command -v qemu-system-x86_64 qemu-img mkisofs 7z python3 virt-fw-vars shellcheck && pacman -Q swtpm edk2-ovmf'
check "dkms and kernel headers installed" bash -c 'pacman -Q dkms linux-headers'
check "tools and their version are installed" bash -c 'test -x /usr/local/bin/arch-tools && test -s /usr/local/lib/arch-installer/VERSION'
check "arch-apps runs" bash -c 'arch-apps --list'
check "pipewire units enabled for users" bash -c 'systemctl --global is-enabled pipewire.socket pipewire-pulse.socket wireplumber.service'
check "no pulseaudio daemon installed" bash -c '! pacman -Q pulseaudio'
check "tools for Windows, USB stick and disc filesystems are installed" bash -c 'command -v mkfs.fat mkfs.exfat mkfs.ntfs ntfsfix mkudffs mlabel'
check "printer drivers installed" bash -c 'pacman -Q brlaser epson-inkjet-printer-escpr2'
check "network up (DNS)" getent hosts archlinux.org
check "/home is mounted" mountpoint -q /home
check "KVM is available (/dev/kvm)" test -c /dev/kvm
check "libvirt answers" virsh -c qemu:///system list
check "the default NAT network is active" bash -c 'virsh -c qemu:///system net-list | grep -q "default *active"'
check "UEFI firmware for VMs is there" bash -c 'ls /usr/share/edk2/x64/OVMF_CODE*.fd /usr/share/edk2/x64/OVMF*4m*.fd 2>/dev/null | grep -q .'
check "hardware clock is local" bash -c 'timedatectl | grep -q "RTC in local TZ: yes"'
check "no failed units" bash -c '[[ -z $(systemctl --failed --no-legend) ]]'
if declare -F extra_checks >/dev/null; then extra_checks; fi
echo "--- failed units:"; systemctl --failed --no-legend
echo "--- arch-doctor:"; arch-doctor
if ((fail)); then echo "RESULT: FAIL: $fail boot checks"; else echo "RESULT: PASS"; fi
