#
# ~/.bashrc
#

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

alias ls='ls --color=auto'
alias grep='grep --color=auto'
PS1='[\u@\h \W]\$ '

# Added by Antigravity CLI installer
export PATH="/home/flaxenox/.local/bin:$PATH"

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

export PATH="/home/flaxenox/.local/bin:$PATH"
export EDITOR="nvim"

# Better command history
HISTSIZE=5000
HISTFILESIZE=10000
HISTCONTROL=ignoreboth:erasedups
shopt -s histappend

# Aliases
# alias ls='eza --icons --group-directories-first'
alias ll='eza -la --icons --group-directories-first'
alias v='nvim'
alias c='clear'
alias grep='grep --color=auto'
alias ls='eza -lh --icons --color=auto --group-directories-first'

# Smart cd (`z folder`)
eval "$(zoxide init bash)"

eval "$(starship init bash)"

# opencode
export PATH=/home/flaxenox/.opencode/bin:$PATH

# Route sudo / paru / ssh / git password prompts in Kitty to the Quickshell pill
if [[ -x "$HOME/.config/quickshell/scripts/askpass.sh" ]]; then
    export SUDO_ASKPASS="$HOME/.config/quickshell/scripts/askpass.sh"
else
    export SUDO_ASKPASS="$HOME/dotfiles/.config/quickshell/scripts/askpass.sh"
fi
export SSH_ASKPASS="$SUDO_ASKPASS"
export SSH_ASKPASS_REQUIRE="prefer"
export GIT_ASKPASS="$SUDO_ASKPASS"

sudo() {
    if [[ -n "${WAYLAND_DISPLAY:-}" && -x "$SUDO_ASKPASS" ]]; then
        local has_flag=0 skip_next=0 arg
        for arg in "$@"; do
            if (( skip_next )); then
                skip_next=0
                continue
            fi
            case "$arg" in
                --) break ;;
                -A|--askpass|-S|--stdin|-h|--help|-V|--version|-k|-K|--reset-timestamp|--remove-timestamp|-n|--non-interactive)
                    has_flag=1
                    break
                    ;;
                -u|-g|-p|-C|-D|-R|-T|-U|-r|-t|-a|-c|--user|--group|--prompt|--close-from|--chdir|--chroot|--type|--role|--other-user|--host)
                    skip_next=1
                    ;;
                -*) ;;
                *) break ;;
            esac
        done
        if (( has_flag )) || command sudo -n true 2>/dev/null; then
            command sudo "$@"
        else
            rm -f "${XDG_RUNTIME_DIR:-/tmp}/qs-askpass-retry"
            command sudo -A "$@"
        fi
    else
        command sudo "$@"
    fi
}

paru() {
    if [[ -n "${WAYLAND_DISPLAY:-}" && -x "$SUDO_ASKPASS" ]]; then
        rm -f "${XDG_RUNTIME_DIR:-/tmp}/qs-askpass-retry"
        command paru --sudoflags="-A" "$@"
    else
        command paru "$@"
    fi
}
