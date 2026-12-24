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
OLD="" OLD_DEFAULT="" HOME_SNAP="" HOME_ORIG=""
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

# choose "prompt" item... : sets CHOICE (no question if there is only one item)
choose() {
    local prompt=$1 i n
    shift
    (($#)) || die "Nothing to choose for: $prompt"
    if (($# == 1)); then CHOICE=$1; return; fi
    echo
    for ((i = 1; i <= $#; i++)); do echo "[$i] ${!i}"; done
    read -rp "$prompt: " n
    if ! [[ $n =~ ^[1-9][0-9]*$ ]] || ((n > $#)); then die "Invalid choice."; fi
    CHOICE=${!n}
}

ask_yes_no() {
    local answer
    while true; do
        read -rp "$1 [y/n]: " answer || die "No answer."
        case $answer in
            [yY] | [yY][eE][sS]) return 0 ;;
            [nN] | [nN][oO]) return 1 ;;
        esac
    done
}

ask_username() {
    read -rp "Username (lowercase): " USER_NAME
    [[ $USER_NAME =~ ^[a-z_][a-z0-9_-]*$ && $USER_NAME != root ]] || die "Invalid username."
    MAKE_HOME=yes
}

ask_password() {
    local first second
    while true; do
        read -rsp "Password for $USER_NAME: " first || die "No password."; echo
        read -rsp "Repeat it: " second || die "No password."; echo
        [[ -n $first && $first == "$second" ]] && break
        echo "Empty or did not match, try again."
    done
    PASS_HASH=$(printf '%s' "$first" | openssl passwd -6 -stdin)
}

ask_hostname() {
    local answer default=${HOST_NAME:-archbox}
    read -rp "Hostname [$default]: " answer
    HOST_NAME=${answer:-$default}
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
    if [[ $(mokutil --sb-state 2>/dev/null || true) == *"SecureBoot enabled"* ]]; then
        die "Turn Secure Boot off in the firmware setup, then run this again."
    fi
    curl -fsI --retry 10 --retry-delay 3 --retry-all-errors https://archlinux.org >/dev/null \
        || die "No internet connection."
    dnf install -y pacman arch-install-scripts archlinux-keyring gdisk \
        btrfs-progs dosfstools e2fsprogs xfsprogs efibootmgr openssl
    btrfs device scan
    mkdir -p "$TARGET" "$TOP" "$HOMETOP"
}
