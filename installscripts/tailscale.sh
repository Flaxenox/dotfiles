#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

TARGET_USER="${1:-${SUDO_USER:-$(id -un)}}"

if [[ "${FROM_INSTALLER:-0}" != "1" ]]; then
  heading "TAILSCALE" "Installing & configuring Tailscale"
fi

if ! command -v tailscale &>/dev/null; then
  info "Installing tailscale via pacman..."
  sudo pacman -S --needed --noconfirm tailscale
  ok "tailscale installed"
else
  ok "tailscale is already installed"
fi

info "Enabling and starting tailscaled.service..."
sudo systemctl enable --now tailscaled.service
ok "tailscaled.service enabled"

if [[ -n "$TARGET_USER" && "$TARGET_USER" != "root" ]]; then
  info "Allowing '$TARGET_USER' to manage Tailscale without sudo..."
  sudo tailscale set --operator="$TARGET_USER" 2>/dev/null || true
fi

if tailscale status &>/dev/null; then
  ts_ip="$(tailscale ip -4 2>/dev/null | head -n1 || true)"
  ok "Tailscale is already connected${ts_ip:+ ($ts_ip)}"
elif [[ -n "${TAILSCALE_AUTHKEY:-}" ]]; then
  info "Authenticating Tailscale using TAILSCALE_AUTHKEY..."
  if [[ -n "$TARGET_USER" && "$TARGET_USER" != "root" ]]; then
    sudo tailscale up --authkey="$TAILSCALE_AUTHKEY" --operator="$TARGET_USER"
  else
    sudo tailscale up --authkey="$TAILSCALE_AUTHKEY"
  fi
  ts_ip="$(tailscale ip -4 2>/dev/null | head -n1 || true)"
  ok "Tailscale connected${ts_ip:+ ($ts_ip)}"
elif [[ -t 0 && -t 1 ]]; then
  printf '  %s?%s Log in to Tailscale now? (shows URL + QR code for your phone) [Y/n] ' "$C_MAUVE" "$C_RESET"
  read -r reply
  if [[ "${reply:-Y}" =~ ^[Yy]$ ]]; then
    info "Scan the QR code with your phone (or open the URL in a browser)..."
    if [[ -n "$TARGET_USER" && "$TARGET_USER" != "root" ]]; then
      sudo tailscale up --qr --operator="$TARGET_USER"
    else
      sudo tailscale up --qr
    fi
    ts_ip="$(tailscale ip -4 2>/dev/null | head -n1 || true)"
    ok "Tailscale connected${ts_ip:+ ($ts_ip)}"
  else
    warn "Skipped login for now — run 'tailscale up' anytime in a terminal once inside Hyprland."
  fi
else
  warn "Run 'tailscale up' interactively (or pass TAILSCALE_AUTHKEY=...) to log in."
fi
