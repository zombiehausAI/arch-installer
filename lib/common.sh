# Settings, cleanup and questions shared by the other files.
# shellcheck shell=bash disable=SC2034

TARGET=/mnt/arch
TOP=/mnt/top
HOMETOP=/mnt/hometop
TIMEZONE=America/Chicago
LOCALE=en_US.UTF-8
KEYMAP=us
LOG=/tmp/arch-install.log
WORK=$(mktemp -d)

MODE=new
HOME_UUID="" HOME_TYPE=btrfs HOME_SUB=@home SHARED=no
HOME_DEVS=()
KEEP_LAYOUT=no HOME_NEW=no
COPY_NET=no LIVE_NET=${LIVE_NET:-/etc/NetworkManager/system-connections}
OLD_TZ="" OLD="" OLD_DEFAULT="" HOME_SNAP="" HOME_ORIG="" HOME_SNAPSHOTS=no
DISK="" EXTRA_DISK="" ESP="" SWAP="" SYSTEM="" HOMEPART=""
USER_NAME="" USER_ID="" GROUP_ID="" PASS_HASH="" HOST_NAME="" MAKE_HOME=no

# A portable drive (--portable). Mount options differ there.
PORTABLE=no BTRFS_MOUNT=defaults HOME_COMPRESS=zstd:1
# --repair: a new system on a portable drive that keeps /home.
REPAIR=no REMOVE_OLD=no

die() { echo "ERROR: $*" >&2; exit 1; }

portable() { [[ $PORTABLE == yes ]]; }

# pacstrap leaves a gpg-agent running for the new system, and it keeps that system mounted.
stop_target_processes() {
    local proc root
    pkill -f "(gpg-agent|dirmngr|keyboxd) --homedir $TARGET/" 2>/dev/null || true
    for proc in /proc/[0-9]*; do
        root=$(readlink "$proc/root" 2>/dev/null) || continue
        if [[ $root == "$TARGET" || $root == "$TARGET"/* ]]; then kill "${proc#/proc/}" 2>/dev/null || true; fi
    done
}

cleanup() {
    local dir try
    stop_target_processes
    for dir in "$TARGET" "$TOP" "$HOMETOP"; do
        # A process that was just stopped can take a moment to let go.
        for try in 1 2 3 4 5; do
            mountpoint -q "$dir" 2>/dev/null || break
            umount -R "$dir" 2>/dev/null && break
            sleep 1
        done
        if mountpoint -q "$dir" 2>/dev/null; then echo "Warning: $dir is still mounted." >&2; fi
    done
    umount "$WORK/esp" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

UNATTENDED=no
# --ask-window: the graphical installer asks. Each question goes out as one line, tab separated,
# and its answer comes back as one line on standard input.
ASK_WINDOW=no

window() { [[ $ASK_WINDOW == yes ]]; }

# ask_window TYPE KEY PROMPT [EXTRA...] : sets REPLY to the answer.
ask_window() {
    local line=@@ask part
    for part in "$@"; do line+=$'\t'${part//[$'\t\r\n']/ }; done
    printf '\n%s\n' "$line"
    IFS= read -r REPLY || die "No answer."
    # Back, in the window. The control character cannot come from anything typed there.
    [[ $REPLY != $'\x18' ]] || exit "$BACK_STATUS"
}

# Back starts the questions over in a new run, and the window answers again those before the one
# gone back to. Nothing has been changed by then.
BACK_STATUS=75
ask_rounds() {
    local status=$BACK_STATUS
    while ((status == BACK_STATUS)); do
        status=0
        INSTALLER_ROUND=1 bash "$0" "$@" || status=$?
    done
    return "$status"
}

# approve "prompt" command... : the last question before anything changes. The command prints
# the plan, which the window shows on a screen of its own.
approve() {
    local prompt=$1 plan lines
    shift
    plan=$("$@")
    printf '\n%s\n' "$plan"
    if window && ! answered confirm && [[ $UNATTENDED == no ]]; then
        mapfile -t lines <<< "$plan"
        ask_window approve confirm "$prompt" "${lines[@]}"
        [[ $REPLY == y ]]
        return
    fi
    ask_yes_no confirm "$prompt" || return 1
    # Tells the window that changes start now.
    if window; then printf '\n@@approved\n'; fi
}

answered() { [[ -n ${ANSWERS[$1]+x} ]]; }

# choose key "prompt" item... : sets CHOICE. One item needs no question. An answer for the key
# picks an item by its first word, its whole text, or the start of its text (ambiguity is an error).
choose() {
    local key=$1 prompt=$2 i n want item first matches=()
    shift 2
    (($#)) || die "Nothing to choose for: $prompt"
    if (($# == 1)); then CHOICE=$1; return; fi
    if answered "$key"; then
        want=${ANSWERS[$key],,}
        if [[ $want == /dev/* && -e $want ]]; then want=$(readlink -f "$want"); fi
        for item in "$@"; do
            first=${item%% *}
            if [[ ${first,,} == "$want" || ${item,,} == "$want" ]]; then matches+=("$item"); fi
        done
        if ((${#matches[@]} == 0)); then
            for item in "$@"; do
                if [[ ${item,,} == "$want"* ]]; then matches+=("$item"); fi
            done
        fi
        ((${#matches[@]} == 1)) || die "Answer '$key=${ANSWERS[$key]}' does not match exactly one choice for: $prompt"
        CHOICE=${matches[0]}
        echo "$prompt: $CHOICE"
        return
    fi
    [[ $UNATTENDED == no ]] || die "No answer for '$key' ($prompt)."
    if window; then
        ask_window choose "$key" "$prompt" "$@"
        n=$REPLY
    else
        echo
        for ((i = 1; i <= $#; i++)); do echo "[$i] ${!i}"; done
        read -rp "$prompt: " n
    fi
    if ! [[ $n =~ ^[1-9][0-9]*$ ]] || ((n > $#)); then die "Invalid choice."; fi
    CHOICE=${!n}
}

# ask_yes_no key "prompt" [default] : with --unattended an answer is required unless a default is given.
ask_yes_no() {
    local key=$1 prompt=$2 default=${3:-} answer
    if answered "$key"; then
        case ${ANSWERS[$key],,} in
            y | yes | true) echo "$prompt: yes"; return 0 ;;
            n | no | false) echo "$prompt: no"; return 1 ;;
        esac
        die "Answer '$key' must be yes or no."
    fi
    if [[ $UNATTENDED == yes ]]; then
        [[ -n $default ]] || die "No answer for '$key' ($prompt)."
        echo "$prompt: $default (default)"
        [[ $default == yes ]]
        return
    fi
    while true; do
        if window; then
            ask_window yesno "$key" "$prompt" "$default"
            answer=$REPLY
        else
            read -rp "$prompt [y/n]: " answer || die "No answer."
        fi
        case $answer in
            [yY] | [yY][eE][sS]) return 0 ;;
            [nN] | [nN][oO]) return 1 ;;
        esac
    done
}

# ask_text key "prompt" [default [label]] : sets TEXT. With --unattended a default must be given.
# The label is shown in the brackets instead of a default too long to read there.
ask_text() {
    local key=$1 prompt=$2
    if answered "$key"; then TEXT=${ANSWERS[$key]}; echo "$prompt: $TEXT"; return; fi
    if [[ $UNATTENDED == yes ]]; then
        (($# >= 3)) || die "No answer for '$key' ($prompt)."
        TEXT=$3
        echo "$prompt: $TEXT (default)"
        return
    fi
    if window; then
        ask_window text "$key" "$prompt" "${3:-}"
        TEXT=$REPLY
    else
        read -rp "$prompt${3:+ [${4:-$3}]}: " TEXT || die "No answer."
    fi
    TEXT=${TEXT:-${3:-}}
}

ask_username() {
    while true; do
        ask_text username "Username (lowercase)"
        USER_NAME=$TEXT
        if [[ $USER_NAME =~ ^[a-z_][a-z0-9_-]*$ && $USER_NAME != root ]]; then break; fi
        if answered username || [[ $UNATTENDED == yes ]]; then die "Invalid username."; fi
        echo "A username starts with a lowercase letter and has no spaces. root cannot be used."
    done
    MAKE_HOME=yes
}

ask_password() {
    local first second
    if answered password_hash; then PASS_HASH=${ANSWERS[password_hash]}; return; fi
    if answered password; then
        PASS_HASH=$(printf '%s' "${ANSWERS[password]}" | openssl passwd -6 -stdin)
        return
    fi
    [[ $UNATTENDED == no ]] || die "No answer for 'password' or 'password_hash'."
    # The window asks for it twice itself.
    if window; then
        ask_window password password "Password for $USER_NAME"
        [[ -n $REPLY ]] || die "The password is empty."
        PASS_HASH=$(printf '%s' "$REPLY" | openssl passwd -6 -stdin)
        return
    fi
    while true; do
        read -rsp "Password for $USER_NAME: " first || die "No password."; echo
        read -rsp "Repeat it: " second || die "No password."; echo
        [[ -n $first && $first == "$second" ]] && break
        echo "Empty or did not match, try again."
    done
    PASS_HASH=$(printf '%s' "$first" | openssl passwd -6 -stdin)
}

ask_hostname() {
    ask_text hostname "Hostname" "${HOST_NAME:-archbox}"
    HOST_NAME=$TEXT
}

# Timezone: your old system's, else this live session's, else the built-in default.
ask_timezone() {
    local default=$TIMEZONE source="the built-in default" live
    live=${LIVE_TZ:-$(timedatectl show -p Timezone --value 2>/dev/null || true)}
    if [[ -n $OLD_TZ && -f /usr/share/zoneinfo/$OLD_TZ ]]; then
        default=$OLD_TZ source="your old system"
    elif [[ -n $live && $live != UTC && -f /usr/share/zoneinfo/$live ]]; then
        default=$live source="this live session"
    fi
    while true; do
        ask_text timezone "Timezone, from $source" "$default"
        if [[ -f /usr/share/zoneinfo/$TEXT ]]; then break; fi
        if answered timezone || [[ $UNATTENDED == yes ]]; then die "Unknown timezone: $TEXT"; fi
        echo "Unknown timezone. Examples: America/Chicago, Europe/Berlin (timedatectl list-timezones)."
    done
    TIMEZONE=$TEXT
}

countdown() {
    local left
    for ((left = $2; left > 0; left--)); do
        printf '\r%s in %2d s (Ctrl+C to stop) ' "$1" "$left"
        sleep 1
    done
    echo
}

# archlinux.org is sometimes slow or down when everything else works, so it is not the only one
# asked. When none answers, curl's own words say why.
check_internet() {
    local url why=""
    for url in https://archlinux.org https://geo.mirror.pkgbuild.com/core/os/x86_64/core.db https://github.com; do
        why=$(curl -sSfI -m 20 --retry 3 --retry-delay 3 --retry-all-errors -o /dev/null "$url" 2>&1) && return 0
    done
    die "No internet connection: ${why##*$'\n'}"
}

# Whether the time is within five minutes of what a web server says.
clock_matches_web() {
    local date
    date=$(curl -sSI -m 20 https://geo.mirror.pkgbuild.com 2>/dev/null | sed -n 's/^[Dd]ate: *//p' | tr -d '\r') || return 1
    [[ -n $date ]] || return 1
    date=$(date -d "$date" +%s) || return 1
    ((date - $(date +%s) < 300 && $(date +%s) - date < 300))
}

# A portable drive reads the hardware clock as local time, so on a PC whose clock is UTC it
# starts hours off until it syncs. A package key made then stops verifying once the clock is
# corrected. Only for a system running from such a drive: no other computer's time is touched.
wait_for_clock() {
    local _
    [[ -f ${PORTABLE_MARKER:-/etc/arch-installer/portable} ]] || return 0
    [[ $(timedatectl show -p NTPSynchronized --value) != yes ]] || return 0
    echo "Waiting for the clock to synchronize ..."
    # Tries now instead of at its next retry.
    systemctl restart systemd-timesyncd || true
    for _ in {1..30}; do
        sleep 2
        [[ $(timedatectl show -p NTPSynchronized --value) != yes ]] || return 0
    done
    # Networks that block time servers: a clock set by hand is as good.
    clock_matches_web || die "The clock is wrong and could not be synchronized. Set it, then run this again: sudo timedatectl set-ntp false && sudo timedatectl set-time 'YYYY-MM-DD HH:MM:SS'. No disk was touched."
}

preflight() {
    [[ -d /sys/firmware/efi ]] || die "Boot the USB stick in UEFI mode."
    check_internet
    wait_for_clock
    install_live_tools
    btrfs device scan
    mkdir -p "$TARGET" "$TOP" "$HOMETOP"
}
