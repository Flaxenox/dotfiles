#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> 1. Installing paru (if missing)..."
if ! command -v paru &>/dev/null; then
  sudo pacman -S --needed --noconfirm base-devel git
  git clone https://aur.archlinux.org/paru-bin.git /tmp/paru-bin
  (cd /tmp/paru-bin && makepkg -si --noconfirm)
  rm -rf /tmp/paru-bin
fi

echo "==> 2. Installing packages from packages.txt..."
mapfile -t pkgs < <(grep -vE '^\s*(#|$)' "$DOTFILES/packages.txt" | awk '{print $1}')
paru -S --needed --noconfirm "${pkgs[@]}"

echo "==> 3. Linking dotfiles and setting script permissions..."
mkdir -p "$HOME/.config" "$HOME/.cache"

link_item() {
  local src="$1"
  local dest="$2"
  if [[ -e "$dest" && ! -L "$dest" ]]; then
    echo "Backing up existing $dest -> ${dest}.bak"
    mv "$dest" "${dest}.bak"
  fi
  ln -sfn "$src" "$dest"
  echo "Linked $dest -> $src"
}

link_item "$DOTFILES/.bashrc" "$HOME/.bashrc"
link_item "$DOTFILES/.config/starship.toml" "$HOME/.config/starship.toml"

for dir in hypr kitty nvim fastfetch gtk-3.0 gtk-4.0 matugen quickshell; do
  link_item "$DOTFILES/.config/$dir" "$HOME/.config/$dir"
done

mkdir -p "$HOME/.config/VSCodium/User" "$HOME/.vscode-oss/extensions"
link_item "$DOTFILES/.config/codium-flags.conf" "$HOME/.config/codium-flags.conf"
link_item "$DOTFILES/.config/VSCodium/User/settings.json" "$HOME/.config/VSCodium/User/settings.json"
link_item "$DOTFILES/.vscode-oss/extensions/matugen-theme" "$HOME/.vscode-oss/extensions/matugen-theme"

chmod +x "$DOTFILES"/.config/quickshell/scripts/*.sh "$DOTFILES"/.config/quickshell/scripts/*.py "$DOTFILES"/greeter/*.sh

echo "==> 4. Enabling system & user services (network, bluetooth, power, audio)..."
for svc in NetworkManager bluetooth upower tuned tuned-ppd; do
  if systemctl list-unit-files "${svc}.service" &>/dev/null; then
    sudo systemctl enable --now "${svc}.service" || sudo systemctl enable "${svc}.service" || true
  fi
done

if systemctl --user status &>/dev/null; then
  for usvc in pipewire pipewire-pulse wireplumber; do
    if systemctl --user list-unit-files "${usvc}.service" &>/dev/null; then
      systemctl --user enable --now "${usvc}.service" || true
    fi
  done
fi

echo "==> 5. Initializing theme & wallpaper cache..."
if [[ ! -f "$HOME/.cache/quickshell_wall" ]]; then
  first_wall="$(find "$DOTFILES/wallpapers" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) | sort | head -n1 || true)"
  if [[ -n "$first_wall" ]]; then
    printf '%s\n' "$first_wall" > "$HOME/.cache/quickshell_wall"
  fi
fi
if command -v python3 &>/dev/null && [[ -x "$DOTFILES/.config/quickshell/scripts/sync-themes.py" ]]; then
  python3 "$DOTFILES/.config/quickshell/scripts/sync-themes.py" || true
fi

if command -v gsettings &>/dev/null; then
  echo "==> 6. Applying GTK / gsettings..."
  gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' || true
  gsettings set org.gnome.desktop.interface icon-theme 'breeze-dark' || true
  gsettings set org.gnome.desktop.interface cursor-theme 'BreezeX-Light' || true
  gsettings set org.gnome.desktop.interface cursor-size 16 || true
  gsettings set org.gnome.desktop.interface font-name 'Comic Mono 10' || true
  gsettings set org.gnome.desktop.interface monospace-font-name 'Comic Mono 10' || true
  gsettings set org.gnome.desktop.wm.preferences button-layout ':' || true
fi

if command -v flatpak &>/dev/null; then
  echo "==> 7. Applying Flatpak theme overrides..."
  flatpak override --user --filesystem=xdg-config/gtk-3.0:ro
  flatpak override --user --filesystem=xdg-config/gtk-4.0:ro
  flatpak override --user --filesystem="$DOTFILES/.config/gtk-3.0:ro"
  flatpak override --user --filesystem="$DOTFILES/.config/gtk-4.0:ro"
  flatpak override --user --env=QT_QPA_PLATFORMTHEME=gtk3
fi

echo "==> 8. Installing Quickshell login greeter (greetd)..."
sudo bash "$DOTFILES/greeter/install-greeter.sh"

echo "==> Done! Reboot (or run 'hyprctl reload && qs -n -d') to apply everything."
