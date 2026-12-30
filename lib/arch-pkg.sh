#!/usr/bin/env bash
# Installed as arch-pkg with Arch Control: the only part of it that runs as root, through pkexec
# (so the desktop asks for the password). It takes these requests and no options:
#   arch-pkg upgrade [PKG...]     update the whole system and install PKG (never a partial upgrade)
#   arch-pkg deps PKG...          install repo packages as dependencies (after upgrade)
#   arch-pkg remove PKG...        uninstall with unused dependencies; refuses critical packages
#   arch-pkg files PKG.tar...     install built packages
#   arch-pkg asdeps PKG...        mark as installed as a dependency
#   arch-pkg apps-setup a,b       set up installed apps (arch-apps --setup)
#   arch-pkg apps-remove a,b      uninstall apps (arch-apps --remove)
#   arch-pkg desktop add|remove NAME    (arch-desktop)
#   arch-pkg tools update               newer helper commands and Arch Control (arch-tools)
#   arch-pkg tools stable|development   switch the release channel (arch-channel)
#   arch-pkg doctor                     the health check (arch-doctor)
#   arch-pkg settings ...               system settings (arch-settings)
#   arch-pkg firewall ...               ports (arch-firewall)
#   arch-pkg disks show|scrub|plan ...  btrfs disks (arch-disks); changes to them are arch-pkg-ask
#   arch-pkg udev add|remove ...        device rules (arch-udev)
#   arch-pkg service start|stop|restart|enable|disable NAME.service   (arch-service)
#   arch-pkg timer run|enable|disable|remove NAME.timer               (arch-timer)
#   arch-pkg portable-list              the drives, for the Portable drive screen (changes nothing)
# What must ask for the password every time (firewall off, adding a rules file, making a system
# timer) is arch-pkg-ask.
# pacman runs with --noconfirm: where it would ask to replace a conflicting package the answer is
# no, so it stops and changes nothing.
set -euo pipefail

# pkexec leaves /usr/local out, and the helper commands call each other by name.
export PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/usr/sbin:/bin:/sbin

LOG=${ARCH_PKG_LOG:-/var/log/arch-pkg.log}
PROTECTED=(base linux linux-lts linux-zen linux-firmware pacman sudo grub systemd mkinitcpio shim-signed
    networkmanager polkit filesystem glibc bash plasma-desktop plasma-workspace gnome-shell cosmic-session
    xfce4-session cinnamon mate-session-manager lxqt-session budgie-desktop hyprland
    plasma-login-manager gdm cosmic-greeter lightdm sddm greetd)

die() { echo "ERROR: $*" >&2; exit 1; }

check_names() {
    local name
    for name in "$@"; do
        [[ $name =~ ^[a-zA-Z0-9@_+][a-zA-Z0-9@._+-]*$ ]] || die "Not a package name: $name"
    done
}

# A closed window must not stop pacman halfway: the pipe to the app may break, tee carries on.
run() {
    trap '' PIPE
    echo "== $(date '+%F %T') $*" >> "$LOG"
    "$@" 2>&1 | tee -a -p "$LOG"
}

# The helper commands expect to be run with sudo by a user: that user is whoever pkexec asked.
run_for_user() {
    local user
    [[ ${PKEXEC_UID:-} =~ ^[0-9]+$ ]] || die "Run this through pkexec."
    user=$(id -un "$PKEXEC_UID") || die "Run this through pkexec."
    SUDO_USER=$user run "$@"
}

# The apps that are installed now, one name a line.
installed_apps() {
    [[ -x /usr/local/bin/arch-apps ]] || return 0
    /usr/local/bin/arch-apps --status | awk -F'\t' '$2 == "yes" { print $1 }'
}

# Removing an app's packages here is removing the app: arch-apps must not bring it back.
remember_gone() { # remember_gone APPS_BEFORE
    local now gone
    [[ -n $1 ]] || return 0
    now=$(installed_apps) || return 1
    gone=$(grep -vxF -f <(printf '%s\n' "$now") <<< "$1" | paste -sd,) || return 0
    run_for_user /usr/local/bin/arch-apps --remember "$gone"
}

request=${1:-}
[[ $# -eq 0 ]] || shift
case $request in
    upgrade) check_names "$@"; run pacman -Syu --needed --noconfirm -- "$@" ;;
    deps) (($#)) || die "No packages."; check_names "$@"; run pacman -S --needed --noconfirm --asdeps -- "$@" ;;
    asdeps) (($#)) || die "No packages."; check_names "$@"; run pacman -D --asdeps -- "$@" ;;
    remove)
        (($#)) || die "No packages."
        check_names "$@"
        # The whole list pacman would remove, dependencies included.
        going=$(pacman -Rs --print --print-format '%n' -- "$@") || die "pacman cannot remove these."
        for name in "${PROTECTED[@]}"; do
            if grep -qxF -- "$name" <<< "$going"; then die "$name is critical to the system and is not removed here."; fi
        done
        apps=$(installed_apps) || apps=""
        run pacman -Rns --noconfirm -- "$@"
        remember_gone "$apps" || echo "Warning: arch-apps may install a removed app again." >&2 ;;
    files)
        (($#)) || die "No files."
        for file in "$@"; do
            [[ $file == /*.pkg.tar* && $file != *.sig && -f $file ]] || die "Not a package file: $file"
        done
        run pacman -U --needed --noconfirm -- "$@" ;;
    apps-setup | apps-remove)
        [[ $# -eq 1 && $1 =~ ^[a-z0-9][a-z0-9._+-]*(,[a-z0-9][a-z0-9._+-]*)*$ ]] || die "Not a list of apps."
        if [[ $request == apps-setup ]]; then
            run_for_user /usr/local/bin/arch-apps --setup "$1"
        else
            run_for_user /usr/local/bin/arch-apps --remove "$1" --yes
        fi ;;
    desktop)
        [[ $# -eq 2 && $1 =~ ^(add|remove)$ && $2 =~ ^[a-z]+$ ]] || die "Usage: arch-pkg desktop add|remove NAME"
        run_for_user /usr/local/bin/arch-desktop "$1" "$2" --yes ;;
    tools)
        [[ $# -eq 1 && $1 =~ ^(update|stable|development)$ ]] || die "Usage: arch-pkg tools update|stable|development"
        if [[ $1 == update ]]; then run /usr/local/bin/arch-tools update; else run /usr/local/bin/arch-channel "$1"; fi ;;
    portable-list) [[ $# -eq 0 ]] || die "portable-list takes nothing."; exec /usr/local/bin/arch-portable list ;;
    doctor) [[ $# -eq 0 ]] || die "doctor takes nothing."; exec /usr/local/sbin/arch-doctor ;;
    settings)
        [[ ${1:-} =~ ^(mirrors|cache|snapshots|multilib|aur)$ ]] || die "Not a setting."
        run /usr/local/bin/arch-settings "$@" ;;
    firewall)
        # Not "off": that one asks for the password every time, so it has a program of its own.
        [[ ${1:-} =~ ^(show|on|open|close|service)$ ]] || die "Not a firewall request."
        run /usr/local/sbin/arch-firewall "$@" ;;
    disks)
        # Looking and checking only: what writes to a disk has a program of its own.
        case ${1:-} in
            show) (($# == 1)) || die "Not a disk request."; exec /usr/local/sbin/arch-disks show ;;
            plan)
                [[ ${2:-} =~ ^(add|remove|replace|mirror|storage|mount)$ ]] || die "Not a disk request."
                exec /usr/local/sbin/arch-disks --dry-run "${@:2}" ;;
            scrub) run /usr/local/sbin/arch-disks "$@" ;;
            *) die "Not a disk request." ;;
        esac ;;
    udev)
        # Not "import": a rule can run commands as root.
        [[ ${1:-} =~ ^(add|remove)$ ]] || die "Not a device rule request."
        run /usr/local/bin/arch-udev "$@" ;;
    service)
        [[ $# -eq 2 && $1 =~ ^(start|stop|restart|enable|disable)$ ]] || die "Not a service request."
        run /usr/local/bin/arch-service "$1" --system "$2" ;;
    timer)
        # Not "create": what a system timer runs, it runs as root.
        [[ $# -eq 2 && $1 =~ ^(run|enable|disable|remove)$ ]] || die "Not a timer request."
        run /usr/local/bin/arch-timer "$1" --system "$2" ;;
    *) die "Usage: arch-pkg doctor|settings|firewall|disks|udev|service|timer|upgrade|deps|asdeps|remove|files|apps-setup|apps-remove|desktop|tools ..." ;;
esac
