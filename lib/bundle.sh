# A bundle installed along with a new system: a file or https link holding one package a line,
# "aur:NAME" for one from the AUR, as Arch Control saves them. Only names are read out of it.
# It goes in after everything else and only warns, so a bad list cannot break an install.
# shellcheck shell=bash

BUNDLE_REPO=() BUNDLE_AUR=()

# The raw file behind the page of a gist or a file on GitHub or GitLab.
bundle_address() {
    local url=${1%%#*}
    case $url in
        https://github.com/*/*/blob/*) url=${url/\/blob\//\/raw\/} ;;
        https://gitlab.com/*/-/blob/*) url=${url/\/-\/blob\//\/-\/raw\/} ;;
        https://gist.github.com/*/raw*) ;;
        https://gist.github.com/*) url=${url%/}/raw ;;
    esac
    echo "$url"
}

# fetch_bundle FROM OUT
fetch_bundle() {
    case $1 in
        https://*)
            curl -fsSL --proto '=https' --proto-redir '=https' --max-time 60 --max-filesize 200000 \
                -o "$2" "$(bundle_address "$1")" || { echo "Could not read $1"; return 1; } ;;
        *://*) echo "A link has to start with https://"; return 1 ;;
        *)
            [[ -f $1 ]] || { echo "No such file: $1"; return 1; }
            (($(stat -c %s "$1") <= 200000)) || { echo "$1 is too large to be a package list."; return 1; }
            cp "$1" "$2" ;;
    esac
}

# Sets BUNDLE_REPO and BUNDLE_AUR from file $1. Comments, list dashes and the version that
# "pacman -Q" adds are passed over; any other line that is not a name is left out.
read_bundle() {
    local line words name skipped=0 seen=" " name_re='^[A-Za-z0-9@_+][A-Za-z0-9@._+-]*$'
    BUNDLE_REPO=() BUNDLE_AUR=()
    if [[ $(tr -d '[:space:]' < "$1" | head -c 1) == "<" ]]; then
        echo "That is a web page, not a list. Link to the raw file."
        return 1
    fi
    while IFS= read -r line || [[ -n $line ]]; do
        read -ra words <<< "${line%%#*}" || true
        if [[ ${words[0]:-} == [-*] ]]; then words=("${words[@]:1}"); fi
        ((${#words[@]})) || continue
        if ((${#words[@]} == 2)) && [[ ${words[1]} == [0-9]* ]]; then words=("${words[0]}"); fi
        name=${words[0]#aur:}
        if ((${#words[@]} != 1)) || [[ ! $name =~ $name_re ]]; then skipped=$((skipped + 1)); continue; fi
        if [[ $seen == *" $name "* ]]; then continue; fi
        seen+="$name "
        if [[ ${words[0]} == aur:* ]]; then BUNDLE_AUR+=("$name"); else BUNDLE_REPO+=("$name"); fi
    done < "$1"
    if ((skipped)); then echo "$skipped lines of the list are not package names and are left out."; fi
    ((${#BUNDLE_REPO[@]} + ${#BUNDLE_AUR[@]})) || { echo "There are no package names in it."; return 1; }
}

ask_bundle() {
    local from
    while true; do
        ask_text bundle "A bundle or package list to install as well (a file or https link, empty for none)" ""
        from=$TEXT
        BUNDLE_REPO=() BUNDLE_AUR=()
        [[ -n $from && ${from,,} != none ]] || return 0
        if fetch_bundle "$from" "$WORK/bundle" && read_bundle "$WORK/bundle"; then break; fi
        if answered bundle || [[ $UNATTENDED == yes ]]; then die "The bundle cannot be used: $from"; fi
    done
    echo "Bundle: ${#BUNDLE_REPO[@]} packages from the repositories, ${#BUNDLE_AUR[@]} from the AUR."
    ((${#BUNDLE_AUR[@]})) || return 0
    echo "From the AUR: ${BUNDLE_AUR[*]}"
    echo "Anyone can publish there, and building one runs its author's script."
    ask_yes_no bundle_aur "Build these too? Their build files are not shown here." no || BUNDLE_AUR=()
}

bundle_plan_line() {
    ((${#BUNDLE_REPO[@]} + ${#BUNDLE_AUR[@]})) || return 0
    echo "Bundle: ${#BUNDLE_REPO[@]} repository and ${#BUNDLE_AUR[@]} AUR packages, installed last."
}

# In the new system. A name the repositories do not have is only warned about.
install_bundle() {
    local name found=() missing=()
    ((${#BUNDLE_REPO[@]} + ${#BUNDLE_AUR[@]})) || return 0
    echo "Installing the bundle..."
    if ((${#BUNDLE_REPO[@]})); then
        # Steam, Wine and the lib32 packages come from here.
        enable_multilib
        arch-chroot "$TARGET" pacman -Sy --noconfirm || echo "Warning: the package lists were not refreshed."
        for name in "${BUNDLE_REPO[@]}"; do
            if arch-chroot "$TARGET" pacman -Si "$name" >/dev/null 2>&1; then found+=("$name"); else missing+=("$name"); fi
        done
        if ((${#missing[@]})); then echo "Warning: not in the repositories, so left out: ${missing[*]}"; fi
        if ((${#found[@]})); then pacman_install_safe "${found[@]}"; fi
    fi
    if ((${#BUNDLE_AUR[@]})); then aur_install_each "${BUNDLE_AUR[@]}"; fi
    return 0
}
