#
# ~/.bashrc
#

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

alias ls='ls --color=auto'
alias grep='grep --color=auto'
PS1='[\u@\h \W]\$ '

# Added by Antigravity CLI installer
export PATH="$HOME/.local/bin:$PATH"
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

# Matugen colors for bash (ls/eza, grep, man, fzf, fallback PS1) & Starship prompt
_qs_load_matugen() {
    local f="$HOME/.cache/matugen-bash.sh"
    [[ -r "$f" ]] || return 0
    local mtime
    mtime="$(stat -c %Y "$f" 2>/dev/null)" || return 0
    if [[ "$mtime" != "${_QS_MATUGEN_MTIME:-}" ]]; then
        _QS_MATUGEN_MTIME="$mtime"
        # shellcheck disable=SC1090
        source "$f"
    fi
}
if [[ -r "$HOME/.cache/matugen-starship.toml" ]]; then
    export STARSHIP_CONFIG="$HOME/.cache/matugen-starship.toml"
fi
_qs_load_matugen

# Smart cd (`z folder`)
eval "$(zoxide init bash)"

eval "$(starship init bash)"
PROMPT_COMMAND="_qs_load_matugen${PROMPT_COMMAND:+;$PROMPT_COMMAND}"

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
        local has_flag=0 reset_ts=0 skip_next=0 has_cmd=0 arg
        for arg in "$@"; do
            if (( skip_next )); then
                skip_next=0
                continue
            fi
            case "$arg" in
                --) has_cmd=1; break ;;
                -A|--askpass|-S|--stdin|-h|--help|-V|--version|-n|--non-interactive)
                    has_flag=1
                    break
                    ;;
                -k|-K|--reset-timestamp|--remove-timestamp)
                    reset_ts=1
                    ;;
                -u|-g|-p|-C|-D|-R|-T|-U|-r|-t|-a|-c|--user|--group|--prompt|--close-from|--chdir|--chroot|--type|--role|--other-user|--host)
                    skip_next=1
                    ;;
                -*) ;;
                *) has_cmd=1; break ;;
            esac
        done
        if (( has_flag || ! has_cmd )); then
            command sudo "$@"
        elif (( ! reset_ts )) && command sudo -n true 2>/dev/null; then
            command sudo "$@"
        else
            (( reset_ts )) && command sudo -k
            rm -f "${XDG_RUNTIME_DIR:-/tmp}/qs-askpass-retry"
            local -a clean_args=()
            local drop_reset=1
            for arg in "$@"; do
                if (( drop_reset )) && [[ "$arg" == "--" ]]; then
                    drop_reset=0
                    clean_args+=("$arg")
                elif (( drop_reset )) && [[ "$arg" == "-k" || "$arg" == "-K" || "$arg" == "--reset-timestamp" || "$arg" == "--remove-timestamp" ]]; then
                    continue
                else
                    clean_args+=("$arg")
                fi
            done
            if [[ -f /etc/pam.d/sudo ]] && grep -q "pam_elan7001.so" /etc/pam.d/sudo; then
                (
                    _qs_rt="${XDG_RUNTIME_DIR:-/tmp}"
                    _qs_cancel="$_qs_rt/qs-fp-cancel"
                    _qs_abort="$_qs_rt/qs-askpass-abort"
                    _qs_dir="$(mktemp -d "$_qs_rt/qs-sudofp.XXXXXX")"
                    chmod 700 "$_qs_dir"
                    _qs_fifo="$_qs_dir/fifo"
                    _qs_pwfile="$_qs_dir/pw"
                    _qs_errlog="$_qs_dir/err"
                    mkfifo -m 600 "$_qs_fifo"
                    rm -f "$_qs_cancel" "$_qs_abort"
                    _qs_sudo_pid=""
                    _qs_watch_pid=""
                    _qs_err_pid=""
                    _qs_cleanup() {
                        if [[ -n "$_qs_watch_pid" ]]; then
                            kill "$_qs_watch_pid" 2>/dev/null || true
                            wait "$_qs_watch_pid" 2>/dev/null || true
                        fi
                        if [[ -n "$_qs_err_pid" ]]; then
                            pkill -P "$_qs_err_pid" 2>/dev/null || true
                            kill "$_qs_err_pid" 2>/dev/null || true
                            wait "$_qs_err_pid" 2>/dev/null || true
                        fi
                        if [[ -n "$_qs_sudo_pid" ]] && kill -0 "$_qs_sudo_pid" 2>/dev/null; then
                            : > "$_qs_cancel"
                            : > "$_qs_abort"
                            kill "$_qs_sudo_pid" 2>/dev/null || true
                            for _ in 1 2 3 4 5 6 7 8 9 10; do
                                kill -0 "$_qs_sudo_pid" 2>/dev/null || break
                                sleep 0.05
                            done
                        fi
                        rm -f "$_qs_cancel" "$_qs_abort"
                        quickshell ipc --any-display call sudofp stop >/dev/null 2>&1 || true
                        rm -rf "$_qs_dir"
                    }
                    trap '_qs_cleanup' EXIT INT TERM

                    : > "$_qs_errlog"
                    quickshell ipc --any-display call sudofp start "$_qs_fifo" >/dev/null 2>&1 || true

                    # Watch output for live mismatch shakes without wrapping sudo in an extra subshell
                    # (so `wait $_qs_sudo_pid` tracks the real sudo process exit).
                    {
                        tail -n0 -F "$_qs_errlog" 2>/dev/null | while IFS= read -r _qs_line; do
                            if [[ "$_qs_line" == *"didn't match"* || "$_qs_line" == *"Try again"* ]]; then
                                quickshell ipc --any-display call sudofp error >/dev/null 2>&1 || true
                            fi
                            if [[ ! -f "$_qs_abort" && "$_qs_line" != *"Place finger on ELAN7001"* ]]; then
                                printf '%s\n' "$_qs_line" >&2
                            fi
                        done
                    } &
                    _qs_err_pid=$!
                    disown "$_qs_err_pid" 2>/dev/null || true

                    # Start real sudo -A -v directly (no extra subshell)
                    command sudo -A -v >"$_qs_errlog" 2>&1 &
                    _qs_sudo_pid=$!

                    # Wait for EITHER fingerprint auth completing OR user typing/cancelling in pill
                    {
                        if IFS= read -r _qs_in < "$_qs_fifo"; then
                            printf '%s' "$_qs_in" > "$_qs_pwfile"
                        fi
                    } &
                    _qs_watch_pid=$!
                    disown "$_qs_watch_pid" 2>/dev/null || true

                    while kill -0 "$_qs_sudo_pid" 2>/dev/null && [[ ! -f "$_qs_pwfile" ]]; do
                        sleep 0.04
                    done

                    if [[ -f "$_qs_pwfile" ]]; then
                        _qs_msg="$(cat "$_qs_pwfile")"
                        : > "$_qs_cancel"
                        : > "$_qs_abort"
                        # Wait for the real sudo -A -v to see qs-fp-cancel & exit cleanly
                        # (so pam_elan7001.so releases /dev/spidev* and askpass.sh never pops up).
                        wait "$_qs_sudo_pid" 2>/dev/null || true
                        _qs_sudo_pid=""
                        if [[ "$_qs_msg" == OK:* ]]; then
                            _qs_pw="${_qs_msg#OK:}"
                            if printf '%s\n' "$_qs_pw" | command sudo -S -p "" -v 2>/dev/null; then
                                rm -f "$_qs_cancel" "$_qs_abort"
                                exit 0
                            fi
                            # Wrong password: allow askpass.sh retry while keeping fingerprint skipped
                            rm -f "$_qs_abort"
                            printf '%s\n' "$(date +%s)" > "$_qs_rt/qs-askpass-retry"
                            command sudo -A -v
                            _qs_rc=$?
                            rm -f "$_qs_cancel"
                            exit "$_qs_rc"
                        fi
                        # Pill closed / Esc pressed: abort cleanly with failure
                        rm -f "$_qs_cancel" "$_qs_abort"
                        exit 1
                    fi

                    wait "$_qs_sudo_pid"
                    _qs_rc=$?
                    _qs_sudo_pid=""
                    exit "$_qs_rc"
                ) || return $?
                command sudo "${clean_args[@]}"
            else
                command sudo -A "${clean_args[@]}"
            fi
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


# Notify when a command finishes (suppressed automatically by Quickshell when the terminal is focused)
_QS_AT_PROMPT=0
_QS_IN_CMD=0
_QS_CMD_START=0
_QS_CMD_NAME=""
_qs_preexec() {
    [[ -n "${COMP_LINE:-}" ]] && return
    (( _QS_AT_PROMPT )) || return
    case "${BASH_COMMAND:-}" in
        _qs_cmd_notify*|_qs_prompt_done*|_qs_load_matugen*|starship_precmd*|__zoxide_hook*) return ;;
    esac
    _QS_AT_PROMPT=0
    _QS_IN_CMD=1
    _QS_CMD_START=$SECONDS
    local h
    h="$(HISTTIMEFORMAT='' builtin history 1 2>/dev/null)"
    h="$(printf '%s' "$h" | sed -E 's/^[[:space:]]*[0-9]+\*?[[:space:]]+//')"
    _QS_CMD_NAME="${h:-$BASH_COMMAND}"
}
_qs_cmd_notify() {
    local rc=$?
    _QS_AT_PROMPT=0
    if (( _QS_IN_CMD )); then
        _QS_IN_CMD=0
        local elapsed=$(( SECONDS - _QS_CMD_START ))
        local cmd="$_QS_CMD_NAME"
        _QS_CMD_NAME=""
        if (( elapsed >= 3 )) && [[ -n "$cmd" ]] && command -v notify-send >/dev/null 2>&1; then
            case "$cmd" in
                clear|c|fastfetch|exit|logout) ;;
                *)
                    local short_cmd="${cmd:0:64}"
                    local title="Command finished (${elapsed}s)"
                    local urgency="normal"
                    if (( rc != 0 )); then
                        title="Command failed — exit ${rc} (${elapsed}s)"
                    fi
                    if [[ -n "${QS_BUILTIN_TERM:-}" ]]; then
                        ( notify-send -u "$urgency" -a "Terminal" \
                            -h "string:desktop-entry:qs-terminal" \
                            -h "int:qs-builtin-term:1" \
                            "$title" "$short_cmd" >/dev/null 2>&1 & )
                    elif [[ -n "${KITTY_PID:-}" ]]; then
                        ( notify-send -u "$urgency" -a "Kitty" \
                            -h "string:desktop-entry:kitty" \
                            -h "int:sender-pid:${KITTY_PID}" \
                            "$title" "$short_cmd" >/dev/null 2>&1 & )
                    else
                        ( notify-send -u "$urgency" -a "Terminal" \
                            -h "string:desktop-entry:terminal" \
                            -h "int:sender-pid:$$" \
                            "$title" "$short_cmd" >/dev/null 2>&1 & )
                    fi
                    ;;
            esac
        fi
    fi
    return "$rc"
}
_qs_prompt_done() {
    _QS_AT_PROMPT=1
    _QS_IN_CMD=0
    _QS_CMD_NAME=""
}
PROMPT_COMMAND="_qs_cmd_notify${PROMPT_COMMAND:+;$PROMPT_COMMAND};_qs_prompt_done"
trap '_qs_preexec' DEBUG

# Added by Antigravity CLI installer
export PATH="/home/flaxenox/.local/bin:$PATH"
