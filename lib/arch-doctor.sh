#!/usr/bin/env bash
# Installed as arch-doctor. Checks the install: boot and Secure Boot, snapshots, services,
# network and the gaming setup. Prints [ ok ] or [FAIL] per check; exits 1 if any failed.
set -uo pipefail

[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
FAILS=0
ok() { printf '  [ ok ] %s\n' "$*"; }
bad() { printf '  [FAIL] %s\n' "$*"; FAILS=$((FAILS + 1)); }
note() { printf '  [ -- ] %s\n' "$*"; }
section() { printf '\n%s\n' "$*"; }

check_unit() {
    if ! systemctl cat "$1" >/dev/null 2>&1; then note "$1 is not installed"; return; fi
    if systemctl is-enabled --quiet "$1" 2>/dev/null; then ok "$1 is enabled"; else bad "$1 is not enabled"; fi
}

efivar_flag() {
    local file=/sys/firmware/efi/efivars/$1-8be4df61-93ca-11d2-aa0d-00e098032b8c
    if [[ -r $file ]]; then od -An -t u1 -j4 -N1 "$file" | tr -d ' '; else echo unknown; fi
}

check_boot() {
    local crt=/etc/secure-boot/mok.crt.pem file
    section "Boot"
    if [[ -d /sys/firmware/efi ]]; then ok "booted in UEFI mode"; else bad "not booted in UEFI mode"; fi
    if grep -q ' Arch' < <(efibootmgr 2>/dev/null); then ok "firmware has an Arch boot entry"; else note "no boot entry named Arch"; fi
    if [[ ! -f $crt ]]; then note "Secure Boot not set up (no key in /etc/secure-boot)"; return; fi
    local sb_on=no
    if [[ $(efivar_flag SecureBoot) == 1 ]]; then sb_on=yes; ok "Secure Boot is on"; else note "Secure Boot is off in the firmware"; fi
    if grep -q "Arch Linux Secure Boot key" < <(mokutil --list-enrolled 2>/dev/null); then
        ok "the signing key is enrolled"
    elif [[ $sb_on == yes ]]; then
        bad "the signing key is not enrolled (finish the blue screen at boot, or: mokutil --import /etc/secure-boot/mok.crt.der)"
    else
        note "the signing key is not enrolled yet; do that before turning Secure Boot on (mokutil --import /etc/secure-boot/mok.crt.der, then reboot)"
    fi
    for file in /boot/efi/EFI/Arch/grubx64.efi /boot/efi/EFI/Arch/grub.efi /boot/vmlinuz-*; do
        [[ -f $file ]] || continue
        if sbverify --cert "$crt" "$file" >/dev/null 2>&1; then ok "$file is signed"; else bad "$file is not signed (run arch-sign-boot)"; fi
    done
    for file in shimx64.efi mmx64.efi; do
        if [[ -f /boot/efi/EFI/Arch/$file ]]; then ok "$file is on the EFI partition"; else bad "$file is missing from the EFI partition"; fi
    done
}

check_snapshots() {
    local cfg
    section "Snapshots"
    command -v snapper >/dev/null || { note "snapper is not installed; skipped"; return; }
    for cfg in $(snapper list-configs 2>/dev/null | awk 'NR > 2 {print $1}'); do
        ok "snapper config $cfg ($(snapper -c "$cfg" list 2>/dev/null | awk 'NR > 2' | wc -l) snapshots)"
    done
    if ! grep -q '^root' < <(snapper list-configs 2>/dev/null); then bad "no snapper config for root"; fi
    note "default subvolume: $(btrfs subvolume get-default / 2>/dev/null)"
    for u in snapper-timeline.timer snapper-cleanup.timer grub-btrfsd.service; do check_unit "$u"; done
}

check_services() {
    local u dm
    section "Services"
    for u in NetworkManager.service fstrim.timer systemd-timesyncd.service reflector.timer paccache.timer bluetooth.service; do
        check_unit "$u"
    done
    dm=$(systemctl get-default)
    note "boots to: $dm"
    if [[ -n $(systemctl --failed --no-legend) ]]; then bad "failed units:"; systemctl --failed --no-legend | sed 's/^/         /'; else ok "no failed units"; fi
}

check_network() {
    section "Network"
    if [[ $(nmcli -t -f STATE general 2>/dev/null) == connected* ]]; then ok "NetworkManager is connected"; else note "NetworkManager is not connected"; fi
    if curl -fsI --max-time 8 https://archlinux.org >/dev/null 2>&1; then ok "archlinux.org is reachable"; else bad "archlinux.org is not reachable"; fi
}

check_nvidia() {
    pacman -Q nvidia-utils >/dev/null 2>&1 || return 0
    if [[ -f /etc/arch-installer/portable ]]; then
        # The boot menu chooses the driver there, so either one being loaded is right.
        section "Graphics (portable drive)"
        if grep -q '^nvidia_drm ' < <(lsmod); then
            ok "booted with NVIDIA's driver"
        else
            ok "booted without NVIDIA's driver (for a GTX 16, RTX 20 or newer card, choose NVIDIA in the boot menu)"
        fi
        return 0
    fi
    section "NVIDIA (experimental: please report how this works)"
    if grep -q '^nvidia_drm ' < <(lsmod); then ok "the NVIDIA driver is loaded"; else bad "the NVIDIA driver is not loaded (restart; then see dkms status)"; fi
    if [[ $(cat /sys/module/nvidia_drm/parameters/modeset 2>/dev/null) == Y ]]; then ok "kernel mode setting is on"; else bad "kernel mode setting is off"; fi
    if grep -q '^nouveau ' < <(lsmod); then bad "nouveau is loaded too"; else ok "nouveau is not loaded"; fi
}

check_gaming() {
    local maps
    pacman -Q steam wine lug-helper >/dev/null 2>&1 || pacman -Q steam >/dev/null 2>&1 || pacman -Q wine >/dev/null 2>&1 || return 0
    section "Gaming"
    maps=$(cat /proc/sys/vm/max_map_count)
    if ((maps >= 16777216)); then ok "vm.max_map_count is $maps"; else bad "vm.max_map_count is $maps (want 16777216)"; fi
    if grep -q '^\[multilib\]' /etc/pacman.conf; then ok "multilib is enabled"; else bad "multilib is not enabled"; fi
    if grep -q '^uinput' < <(lsmod); then ok "uinput is loaded"; else bad "uinput is not loaded"; fi
    if [[ -e /dev/ntsync ]]; then ok "ntsync is available"; else note "no /dev/ntsync (kernel too old?)"; fi
}

check_boot
check_snapshots
check_services
check_network
check_nvidia
check_gaming
echo
if ((FAILS)); then echo "$FAILS check(s) failed."; exit 1; fi
echo "All checks passed."
