#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

if ! command -v paru &>/dev/null; then
  info "Bootstrapping paru-bin from AUR..."
  sudo pacman -S --needed --noconfirm base-devel git
  rm -rf /tmp/paru-bin
  git clone https://aur.archlinux.org/paru-bin.git /tmp/paru-bin
  (cd /tmp/paru-bin && makepkg -si --noconfirm)
  rm -rf /tmp/paru-bin
  ok "paru installed"
else
  ok "paru is already installed"
fi
