# Installed as /etc/profile.d/gentoo-colors.sh. Gentoo-style bash colors: a green user@host and
# blue path prompt (red host for root), and colored ls, grep, diff, ip, gcc and man pages.
[[ $- == *i* ]] || return 0
[ -n "${BASH_VERSION:-}" ] || return 0
[ -z "${GENTOO_STYLE_COLORS:-}" ] || return 0
GENTOO_STYLE_COLORS=1

if type -P dircolors >/dev/null; then
    if [[ -f ~/.dir_colors ]]; then
        eval "$(dircolors -b ~/.dir_colors)"
    elif [[ -f /etc/DIR_COLORS ]]; then
        eval "$(dircolors -b /etc/DIR_COLORS)"
    else
        eval "$(dircolors -b)"
    fi
    if [[ $EUID == 0 ]]; then
        PS1='\[\033[01;31m\]\h\[\033[01;34m\] \W \$\[\033[00m\] '
    else
        PS1='\[\033[01;32m\]\u@\h\[\033[01;34m\] \w \$\[\033[00m\] '
    fi
    alias ls='ls --color=auto'
    alias grep='grep --colour=auto'
    alias egrep='grep -E --colour=auto'
    alias fgrep='grep -F --colour=auto'
    alias diff='diff --color=auto'
    alias ip='ip -color=auto'
    export GCC_COLORS='error=01;31:warning=01;35:note=01;36:caret=01;32:locus=01:quote=01'
    export LESS_TERMCAP_md=$'\E[01;31m' LESS_TERMCAP_us=$'\E[01;32m' LESS_TERMCAP_so=$'\E[01;44;33m'
    export LESS_TERMCAP_me=$'\E[0m' LESS_TERMCAP_ue=$'\E[0m' LESS_TERMCAP_se=$'\E[0m'
fi

# A terminal title of user@host:dir, as Gentoo sets it.
case ${TERM:-} in
    xterm* | rxvt* | Eterm* | aterm | kterm | gnome* | konsole*)
        PS1='\[\033]0;\u@\h:\w\007\]'$PS1 ;;
esac
