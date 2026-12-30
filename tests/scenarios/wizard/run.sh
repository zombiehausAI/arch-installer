# shellcheck shell=bash disable=SC2154
# The installer as the graphical window runs it: --ask-window, and no answers beforehand. This
# stands in for the window and answers each question from answers.conf as it comes.
declare -A SAY=()
while IFS='=' read -r key value; do SAY[$key]=$value; done < /root/answers.conf

# The line the window would send for question TYPE KEY with choices or default in the rest.
reply() {
    local type=$1 key=$2 want i=0 item
    shift 2
    [[ -n ${SAY[$key]+x} ]] || return 1
    want=${SAY[$key]}
    case $type in
        choose)
            if [[ $want == /dev/* ]]; then want=$(readlink -f "$want"); fi
            for item in "$@"; do
                i=$((i + 1))
                if [[ ${item,,} == "${want,,}"* ]]; then echo "$i"; return 0; fi
            done
            return 1 ;;
        yesno | approve) echo "${want:0:1}" ;;
        *) echo "$want" ;;
    esac
}

# A name that is nowhere must only be warned about; paru-bin is there already and tries the AUR path.
printf '%s\n' '# test' htop 'tree 2.0-1' no-such-package-xyz 'aur:paru-bin' 'rm -rf /' > /root/test.bundle

coproc INSTALLER { bash "$INSTALLER" --ask-window 2>&1; }
asked=() back=no
exec {from}<&"${INSTALLER[0]}" {to}>&"${INSTALLER[1]}"
pid=$INSTALLER_PID
while IFS= read -r line <&"$from"; do
    if [[ $line != @@ask$'\t'* ]]; then echo "$line"; continue; fi
    IFS=$'\t' read -ra field <<< "$line"
    answer=$(reply "${field[1]}" "${field[2]}" "${field[@]:4}") || fail "the window had no answer for: $line"
    echo ">>> asked ${field[2]} (${field[1]})"
    asked+=("${field[2]}")
    # Back once, as the window does: the questions start over and are all answered again.
    if [[ ${field[2]} == hostname && $back == no ]]; then back=yes answer=$'\x18'; fi
    echo "$answer" >&"$to"
done
wait "$pid" || fail "installer exited with $?"
check "Back started the questions over" test "$(printf '%s\n' "${asked[@]}" | grep -cx username)" = 2
for key in username password hostname apps bundle bundle_aur confirm reboot; do
    check "the window was asked for $key" grep -qw "$key" <<< "${asked[*]}"
done
