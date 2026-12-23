#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

for svc in NetworkManager bluetooth upower tuned tuned-ppd; do
  if systemctl list-unit-files "${svc}.service" &>/dev/null; then
    if sudo systemctl enable --now "${svc}.service" || sudo systemctl enable "${svc}.service"; then
      ok "Enabled ${svc}.service"
    else
      warn "Could not enable ${svc}.service"
    fi
  fi
done

if systemctl --user status &>/dev/null; then
  for usvc in pipewire pipewire-pulse wireplumber; do
    if systemctl --user list-unit-files "${usvc}.service" &>/dev/null; then
      if systemctl --user enable --now "${usvc}.service"; then
        ok "Enabled user ${usvc}.service"
      else
        warn "Could not enable user ${usvc}.service"
      fi
    fi
  done
fi
