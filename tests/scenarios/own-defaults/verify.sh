# Installs what defaults.conf says (answers.conf names no apps), so a fork can test its own file.
# Checks every package of those apps and of extra_packages and extra_aur. Failed AUR builds are
# only warnings to the installer; here they fail the scenario.
# shellcheck shell=bash disable=SC2154
die() { fail "$@"; }
# shellcheck source=/dev/null
source "$P/lib/defaults.sh"
# shellcheck source=/dev/null
source "$P/lib/apps.sh"
load_defaults "$P/defaults.conf"
apply_default_apps

mount_new "$(part "$D0" 3)" "$(part "$D0" 1)"
verify_base_system tester
pq() { pacman -r "$CHECK" --dbpath "$CHECK/var/lib/pacman" "$@"; }
have() { pq -Q "$1" || [[ -n $(pq -Qgq "$1") ]]; }
wanted="${ANSWERS[extra_packages]:-} ${ANSWERS[extra_aur]:-}"
for app in ${DEFAULT_APPS//,/ }; do wanted+=" ${APP_REPO[$app]:-} ${APP_AUR[$app]:-}"; done
for pkg in ${wanted//,/ }; do
    check "package installed: $pkg" have "$pkg"
done
enable_test_console
unmount_new
