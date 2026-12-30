# arch-install.sh --gui: the installer's questions in a window. Runs as your user on a live
# system with a desktop. The window is Arch Control started with --installer; it starts the
# installer as root with --ask-window and only passes questions and answers to and fro.
# shellcheck shell=bash

gui_has_webview() { ldconfig -p 2>/dev/null | grep -q 'libwebkit2gtk-4\.1\.so' || compgen -G "/usr/lib*/libwebkit2gtk-4.1.so*" >/dev/null; }

# The one library the window needs that a live system may lack.
gui_install_webview() {
    gui_has_webview && return 0
    echo "Installing the web view the window draws with..."
    if command -v dnf >/dev/null; then
        sudo dnf install -y webkit2gtk4.1
    elif [[ -f ${PORTABLE_MARKER:-/etc/arch-installer/portable} ]]; then
        # A portable drive persists, so it is never left half upgraded.
        sudo pacman -Syu --needed --noconfirm webkit2gtk-4.1
    elif command -v pacman >/dev/null; then
        sudo pacman -Sy --needed --noconfirm webkit2gtk-4.1
    elif command -v apt-get >/dev/null; then
        sudo apt-get update && sudo apt-get install -y libwebkit2gtk-4.1-0
    else
        die "This live system has no webkit2gtk 4.1. Run the installer without --gui."
    fi
}

run_gui() {
    local arg args=() dir file=() config=no status=0
    [[ $EUID -ne 0 ]] || die "Run --gui without sudo: the window runs as you, and asks for root itself."
    [[ -n ${WAYLAND_DISPLAY:-}${DISPLAY:-} ]] || die "--gui needs a desktop. Run the installer without it."
    [[ $(uname -m) == x86_64 ]] || die "The window is built for x86_64 only."
    for arg in "$@"; do
        if [[ $config == yes ]]; then
            # The installer may be started from another folder.
            args+=("$(readlink -f "$arg")") config=no
        elif [[ $arg == --config ]]; then
            args+=("$arg") config=yes
        elif [[ $arg != --gui ]]; then
            args+=("$arg")
        fi
    done
    # An installed Arch Control of this very release has the window already, as on a portable drive.
    local app=${ARCH_UI_DIR:-/usr/local/lib/arch-ui}
    if [[ -z ${ARCH_INSTALLER_UI_FILE:-} && -f $app/wwwroot/installer.html ]] \
        && cmp -s "$app/VERSION" "$HERE/VERSION"; then
        "$app/arch-ui" --installer "$HERE/arch-install.sh" "${args[@]}"
        return
    fi
    gui_install_webview
    dir=$(mktemp -d)
    # A downloaded or self-built archive can stand in for the release's.
    if [[ -n ${ARCH_INSTALLER_UI_FILE:-} ]]; then file=(--file "$ARCH_INSTALLER_UI_FILE"); fi
    echo "Fetching the window..."
    if ! bash "$HERE/lib/install-ui.sh" --unpack "$dir/app" "${file[@]}"; then
        rm -rf "${dir:?}"
        die "Could not fetch it. The installer also runs without --gui."
    fi
    if [[ -f $dir/app/wwwroot/installer.html ]]; then
        "$dir/app/arch-ui" --installer "$HERE/arch-install.sh" "${args[@]}" || status=$?
    else
        status=1
        echo "This release's window cannot install. Run the installer without --gui." >&2
    fi
    rm -rf "${dir:?}"
    return "$status"
}
