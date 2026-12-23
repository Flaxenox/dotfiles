#!/usr/bin/env bash
# Shared styling, paths, and logging helpers for dotfiles installer scripts.

DOTFILES="${DOTFILES:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_BLUE=$'\033[1;38;2;152;204;249m'
  C_GREEN=$'\033[1;38;2;166;227;161m'
  C_YELLOW=$'\033[1;38;2;250;179;135m'
  C_MAUVE=$'\033[1;38;2;203;166;247m'
  C_RED=$'\033[1;38;2;243;139;168m'
  C_TEXT=$'\033[38;2;205;214;244m'
else
  C_RESET=""
  C_BOLD=""
  C_DIM=""
  C_BLUE=""
  C_GREEN=""
  C_YELLOW=""
  C_MAUVE=""
  C_RED=""
  C_TEXT=""
fi

banner() {
  local line="━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  printf '\n%s%s%s\n' "$C_BLUE" "$line" "$C_RESET"
  printf '  %s%s%s\n' "$C_MAUVE" "$1" "$C_RESET"
  if [[ -n "${2:-}" ]]; then
    printf '  %s%s%s\n' "$C_DIM" "$2" "$C_RESET"
  fi
  printf '%s%s%s\n\n' "$C_BLUE" "$line" "$C_RESET"
}

heading() {
  local step="$1"
  local title="$2"
  local inner="  [${step}]  ${title}"
  local pad=$((58 - ${#inner}))
  ((pad < 0)) && pad=0
  printf '\n%s╔══════════════════════════════════════════════════════════╗%s\n' "$C_BLUE" "$C_RESET"
  printf '%s║%s  %s[%s]%s  %s%s%s%*s%s║%s\n' \
    "$C_BLUE" "$C_RESET" \
    "$C_MAUVE" "$step" "$C_RESET" \
    "$C_BOLD$C_TEXT" "$title" "$C_RESET" \
    "$pad" "" \
    "$C_BLUE" "$C_RESET"
  printf '%s╚══════════════════════════════════════════════════════════╝%s\n' "$C_BLUE" "$C_RESET"
}

info() { printf '  %s→%s %s\n' "$C_BLUE" "$C_RESET" "$1"; }
ok()   { printf '  %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$1"; }
warn() { printf '  %s!%s %s%s%s\n' "$C_YELLOW" "$C_RESET" "$C_YELLOW" "$1" "$C_RESET"; }
err()  { printf '  %s✗%s %s%s%s\n' "$C_RED" "$C_RESET" "$C_RED" "$1" "$C_RESET" >&2; }
