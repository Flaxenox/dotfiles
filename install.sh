#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$DOTFILES/installscripts"
source "$SCRIPTS/common.sh"

FAILED_STEPS=()

run_step() {
  local step="$1"
  local title="$2"
  shift 2
  heading "$step" "$title"
  local rc=0
  if "$@"; then
    ok "Step ${step} completed"
  else
    rc=$?
    if ((rc == 130 || rc == 143)); then
      exit "$rc"
    fi
    err "Step ${step} failed (exit ${rc}): ${title}"
    FAILED_STEPS+=("[${step}] ${title} (exit ${rc})")
  fi
}

banner "DOTFILES INSTALLER" "Hyprland · Quickshell · Matugen · Kitty · Neovim"

run_step "1/14" "Installing paru (if missing)" bash "$SCRIPTS/paru.sh"
run_step "2/14" "Installing official pacman packages" bash "$SCRIPTS/packages.sh"
run_step "3/14" "Installing AUR apps via paru" bash "$SCRIPTS/paru-apps.sh"
run_step "4/14" "Installing Flatpak apps via Flathub" bash "$SCRIPTS/flatpak-apps.sh"
run_step "5/14" "Linking dotfiles & setting script permissions" bash "$SCRIPTS/dotfiles.sh"
run_step "6/14" "Enabling system & user services" bash "$SCRIPTS/services.sh"
run_step "7/14" "Initializing theme & wallpaper cache" bash "$SCRIPTS/theme.sh"
run_step "8/14" "Installing BreezeX-Light cursor & GTK settings" bash "$SCRIPTS/cursor-gtk.sh"
run_step "9/14" "Applying Flatpak theme overrides" bash "$SCRIPTS/flatpak.sh"
run_step "10/14" "Installing & configuring Spicetify" bash "$SCRIPTS/spicetify.sh"
run_step "11/14" "Installing Kura file manager" bash "$SCRIPTS/kura.sh"
run_step "12/14" "Installing ELAN7001 fingerprint driver" env FROM_INSTALLER=1 bash "$SCRIPTS/fingerprint.sh"
run_step "13/14" "Installing & configuring Tailscale" env FROM_INSTALLER=1 bash "$SCRIPTS/tailscale.sh" "$(id -un)"
run_step "14/14" "Installing Hyprland boot service" sudo env FROM_INSTALLER=1 bash "$SCRIPTS/hyprland.sh" "$(id -un)"

if ((${#FAILED_STEPS[@]} > 0)); then
  banner "DONE WITH ${#FAILED_STEPS[@]} FAILED STEP(S)" "Fix the issues below and re-run ./install.sh (or the individual script)."
  for item in "${FAILED_STEPS[@]}"; do
    err "$item"
  done
  printf '\n'
  exit 1
fi

banner "ALL DONE!" "Reboot, or run:  hyprctl reload && qs -n -d"
