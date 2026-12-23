#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

# 1. Ensure spotify & spicetify-cli are installed (also listed in packages/paru.txt)
missing=()
command -v spotify &>/dev/null || missing+=("spotify")
command -v spicetify &>/dev/null || missing+=("spicetify-cli")
if ((${#missing[@]} > 0)); then
  if ! command -v paru &>/dev/null; then
    err "paru is required to install: ${missing[*]}"
    exit 1
  fi
  info "Installing ${missing[*]} via paru..."
  paru -S --needed --noconfirm "${missing[@]}"
  ok "Installed ${missing[*]}"
else
  ok "spotify and spicetify-cli are already installed"
fi

# 2. Grant read/write permissions on /opt/spotify so spicetify can patch it
if [[ -d /opt/spotify ]]; then
  info "Setting permissions on /opt/spotify..."
  sudo chmod a+wr /opt/spotify
  if [[ -d /opt/spotify/Apps ]]; then
    sudo chmod a+wr /opt/spotify/Apps -R
  fi
  ok "Spotify permissions updated"
else
  warn "/opt/spotify not found — skipping permission changes"
  exit 0
fi

# 3. Link Spicetify config directory from dotfiles
src="$DOTFILES/.config/spicetify"
dest="$HOME/.config/spicetify"
if [[ -d "$src" ]]; then
  mkdir -p "$HOME/.config"
  if [[ -e "$dest" && ! -L "$dest" ]]; then
    warn "Backing up existing $dest -> ${dest}.bak"
    mv "$dest" "${dest}.bak"
  fi
  ln -sfn "$src" "$dest"
  ok "Linked $dest -> $src"
else
  warn "Dotfiles Spicetify directory not found: $src"
fi

# Ensure prefs_path matches the current user's home directory
if [[ -f "$dest/config-xpui.ini" ]]; then
  spicetify config prefs_path "$HOME/.config/spotify/prefs" >/dev/null 2>&1 || true
fi

# 4. Run spicetify backup apply (falls back to apply if already backed up)
if [[ ! -f "$HOME/.config/spotify/prefs" ]]; then
  warn "$HOME/.config/spotify/prefs not found yet — open Spotify and log in once, then run: spicetify backup apply"
else
  info "Running spicetify backup apply..."
  if spicetify backup apply; then
    ok "Spicetify backup & apply complete"
  else
    warn "spicetify backup apply returned non-zero — trying spicetify apply..."
    spicetify apply && ok "Spicetify applied" || warn "Spicetify apply did not complete — check Spotify version and run 'spicetify backup apply' manually"
  fi
fi
