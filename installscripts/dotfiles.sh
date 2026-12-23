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
