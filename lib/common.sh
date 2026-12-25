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
COPY_NET=no LIVE_NET=/etc/NetworkManager/system-connections
OLD_TZ="" OLD="" OLD_DEFAULT="" HOME_SNAP="" HOME_ORIG="" HOME_SNAPSHOTS=no
DISK="" EXTRA_DISK="" ESP="" SWAP="" SYSTEM="" HOMEPART=""
USER_NAME="" USER_ID="" GROUP_ID="" PASS_HASH="" HOST_NAME="" MAKE_HOME=no

die() { echo "ERROR: $*" >&2; exit 1; }

cleanup() {
    local dir
    for dir in "$TARGET" "$TOP" "$HOMETOP"; do
        umount -R "$dir" 2>/dev/null || true
    done
    umount "$WORK/esp" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

UNATTENDED=no
declare -A ANSWERS=()

answered() { [[ -n ${ANSWERS[$1]+x} ]]; }

# Reads "key=value" lines; blank lines and full-line # comments are skipped. Never sourced.
load_answers() {
    local line key value
    [[ -r $1 ]] || die "Cannot read the answers file: $1"
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line =~ ^[[:space:]]*(#|$) ]]; then continue; fi
        [[ $line == *=* ]] || die "Bad line in $1: $line"
        key=${line%%=*} value=${line#*=}
        key=${key//[[:space:]]/}
        value=${value#"${value%%[![:space:]]*}"}
        value=${value%"${value##*[![:space:]]}"}
        if [[ $value == \"*\" || $value == \'*\' ]]; then value=${value:1:${#value}-2}; fi
        ANSWERS[$key]=$value
    done < "$1"
}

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
    echo
    for ((i = 1; i <= $#; i++)); do echo "[$i] ${!i}"; done
    read -rp "$prompt: " n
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
        read -rp "$prompt [y/n]: " answer || die "No answer."
        case $answer in
            [yY] | [yY][eE][sS]) return 0 ;;
            [nN] | [nN][oO]) return 1 ;;
        esac
    done
}

# ask_text key "prompt" [default] : sets TEXT. With --unattended a default must be given.
ask_text() {
    local key=$1 prompt=$2
    if answered "$key"; then TEXT=${ANSWERS[$key]}; echo "$prompt: $TEXT"; return; fi
    if [[ $UNATTENDED == yes ]]; then
        (($# >= 3)) || die "No answer for '$key' ($prompt)."
        TEXT=$3
        echo "$prompt: $TEXT (default)"
        return
    fi
    read -rp "$prompt${3:+ [$3]}: " TEXT || die "No answer."
    TEXT=${TEXT:-${3:-}}
}

ask_username() {
    ask_text username "Username (lowercase)"
    USER_NAME=$TEXT
    [[ $USER_NAME =~ ^[a-z_][a-z0-9_-]*$ && $USER_NAME != root ]] || die "Invalid username."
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
    live=$(timedatectl show -p Timezone --value 2>/dev/null || true)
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

preflight() {
    [[ -d /sys/firmware/efi ]] || die "Boot the USB stick in UEFI mode."
    curl -fsI --retry 10 --retry-delay 3 --retry-all-errors https://archlinux.org >/dev/null \
        || die "No internet connection."
    dnf install -y pacman arch-install-scripts archlinux-keyring gdisk \
        btrfs-progs dosfstools e2fsprogs xfsprogs efibootmgr openssl
    btrfs device scan
    mkdir -p "$TARGET" "$TOP" "$HOMETOP"
}
