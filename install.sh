#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$HOME/dotfiles"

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

echo "==> 3. Linking dotfiles..."
mkdir -p "$HOME/.config"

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

for dir in hypr kitty nvim fastfetch gtk-3.0 gtk-4.0; do
  link_item "$DOTFILES/.config/$dir" "$HOME/.config/$dir"
done

echo "==> 4. Applying GTK / gsettings..."
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
gsettings set org.gnome.desktop.interface cursor-theme 'BreezeX-Light'
gsettings set org.gnome.desktop.interface cursor-size 16
gsettings set org.gnome.desktop.interface font-name 'Comic Mono 10'
gsettings set org.gnome.desktop.interface monospace-font-name 'Comic Mono 10'
gsettings set org.gnome.desktop.wm.preferences button-layout ':'

echo "==> Done!"
