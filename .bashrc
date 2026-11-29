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
