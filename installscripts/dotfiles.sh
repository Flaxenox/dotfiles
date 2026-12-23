#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

mkdir -p "$HOME/.config" "$HOME/.cache"

link_item() {
  local src="$1"
  local dest="$2"
  if [[ -e "$dest" && ! -L "$dest" ]]; then
    warn "Backing up existing $dest -> ${dest}.bak"
    mv "$dest" "${dest}.bak"
  fi
  ln -sfn "$src" "$dest"
  ok "Linked $dest -> $src"
}

link_item "$DOTFILES/.bashrc" "$HOME/.bashrc"
link_item "$DOTFILES/.config/starship.toml" "$HOME/.config/starship.toml"

for dir in hypr kitty nvim fastfetch gtk-3.0 gtk-4.0 matugen quickshell; do
  link_item "$DOTFILES/.config/$dir" "$HOME/.config/$dir"
done

mkdir -p "$HOME/.config/VSCodium/User" "$HOME/.vscode-oss"
link_item "$DOTFILES/.config/codium-flags.conf" "$HOME/.config/codium-flags.conf"
link_item "$DOTFILES/.config/VSCodium/User/settings.json" "$HOME/.config/VSCodium/User/settings.json"
link_item "$DOTFILES/.vscode-oss/extensions" "$HOME/.vscode-oss/extensions"

mkdir -p "$HOME/.config/BraveSoftware/Brave-Origin/Default"
link_item "$DOTFILES/.config/BraveSoftware/Brave-Origin/Default/Extensions" "$HOME/.config/BraveSoftware/Brave-Origin/Default/Extensions"
# Copy sanitized Preferences (Brave replaces it atomically on write, which breaks direct symlinks)
brave_prefs_src="$DOTFILES/.config/BraveSoftware/Brave-Origin/Default/Preferences"
brave_prefs_dest="$HOME/.config/BraveSoftware/Brave-Origin/Default/Preferences"
if [[ -f "$brave_prefs_src" ]]; then
  if pgrep -x brave >/dev/null 2>&1 || pgrep -x brave-origin >/dev/null 2>&1; then
    warn "Brave Origin is running — skipped copying Preferences (close Brave and re-run to apply)"
  else
    if [[ -e "$brave_prefs_dest" && ! -L "$brave_prefs_dest" ]]; then
      warn "Backing up existing $brave_prefs_dest -> ${brave_prefs_dest}.bak"
      cp -a "$brave_prefs_dest" "${brave_prefs_dest}.bak"
    elif [[ -L "$brave_prefs_dest" ]]; then
      rm -f "$brave_prefs_dest"
    fi
    cp "$brave_prefs_src" "$brave_prefs_dest"
    ok "Copied Brave Origin Preferences -> $brave_prefs_dest"
  fi
fi

if [[ -d /opt/vscodium-bin/resources/app ]]; then
  info "Setting ownership of /opt/vscodium-bin/resources/app to $(whoami)..."
  sudo chown -R "$(whoami)" '/opt/vscodium-bin/resources/app'
  ok "VSCodium app ownership updated"
fi

chmod +x "$DOTFILES"/.config/quickshell/scripts/*.sh "$DOTFILES"/.config/quickshell/scripts/*.py "$DOTFILES"/installscripts/*.sh
ok "Script permissions updated"

cat > "$DOTFILES/.config/hypr/xdph.conf" <<EOF
screencopy {
    custom_picker_binary = $HOME/.config/quickshell/scripts/xdph-picker.sh
}
EOF
ok "Generated .config/hypr/xdph.conf for $HOME"
