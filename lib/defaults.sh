# Reads config files, including a fork's defaults.conf. Used by the installer, arch-apps and
# arch-tools. The callers provide die().
# shellcheck shell=bash disable=SC2034

declare -A ANSWERS=()

# The only keys a defaults.conf may set. It is committed to a fork and read without being asked
# for, so it can never answer a question about disks or confirm a plan.
DEFAULTS_KEYS=(default_apps default_apps_console extra_packages extra_aur extra_services update_repo)

# parse_conf FILE ARRAY: reads "key=value" lines into ARRAY; blank lines and full-line # comments
# are skipped. Never sourced.
parse_conf() {
    local line key value
    local -n _into=$2
    [[ -r $1 ]] || die "Cannot read the answers file: $1"
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line =~ ^[[:space:]]*(#|$) ]]; then continue; fi
        [[ $line == *=* ]] || die "Bad line in $1: $line"
        key=${line%%=*} value=${line#*=}
        key=${key//[[:space:]]/}
        value=${value#"${value%%[![:space:]]*}"}
        value=${value%"${value##*[![:space:]]}"}
        if [[ $value == \"*\" || $value == \'*\' ]]; then value=${value:1:${#value}-2}; fi
        # shellcheck disable=SC2004  # an associative array: the $ is needed
        _into[$key]=$value
    done < "$1"
}

load_answers() { parse_conf "$1" ANSWERS; }

# load_defaults FILE...: adds what the defaults files set and is not answered yet, so the first
# to set a key wins (--config, then each file in order). Missing files are skipped.
load_defaults() {
    local file key
    for file in "$@"; do
        [[ -f $file ]] || continue
        local -A found=()
        parse_conf "$file" found
        for key in "${!found[@]}"; do
            [[ " ${DEFAULTS_KEYS[*]} " == *" $key "* ]] \
                || die "$file: '$key' cannot be set there (only: ${DEFAULTS_KEYS[*]}). Use --config."
            [[ -n ${ANSWERS[$key]+x} ]] || ANSWERS[$key]=${found[$key]}
        done
        unset found
    done
}
