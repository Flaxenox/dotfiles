#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

REPO_URL="${KURA_REPO_URL:-https://github.com/Flaxenox/kura.git}"

# Resolve the real user even if invoked with sudo (avoid cloning/building/installing under /root)
TARGET_USER="${SUDO_USER:-$(id -un)}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
TARGET_HOME="${TARGET_HOME:-$HOME}"
REPO_DIR="${KURA_DIR:-$TARGET_HOME/kura}"

run_as_user() {
  if [[ "$EUID" -eq 0 && "$TARGET_USER" != "root" ]]; then
    sudo -u "$TARGET_USER" -H "$@"
  else
    "$@"
  fi
}

# 1. Install required dependencies (Arch)
required_pkgs=(
  git
  qt6-base
  qt6-declarative
  qt6-webengine
  qt6-multimedia
  qt6-svg
  ttf-material-symbols-variable
  glib2
  zip
  unzip
  python-gobject
  cmake
  ninja
)
info "Installing Kura required dependencies..."
sudo pacman -S --needed --noconfirm "${required_pkgs[@]}"
ok "Required dependencies installed"

# 2. Install optional dependencies (Arch)
optional_pkgs=(
  tinysparql
  plocate
  ffmpegthumbnailer
  gvfs
  gvfs-smb
  7zip
  unrar
  xdg-utils
)
info "Installing Kura optional dependencies..."
sudo pacman -S --needed --noconfirm "${optional_pkgs[@]}"
ok "Optional dependencies installed"

# 3. Clone or update Kura in $TARGET_HOME/kura
if [[ -d "$REPO_DIR/.git" ]]; then
  if run_as_user git -C "$REPO_DIR" diff --quiet && run_as_user git -C "$REPO_DIR" diff --cached --quiet; then
    info "Updating $REPO_DIR..."
    run_as_user git -C "$REPO_DIR" pull --ff-only && ok "Updated $REPO_DIR" || warn "Could not fast-forward $REPO_DIR — building current checkout"
  else
    warn "$REPO_DIR has local changes — skipping git pull and building current checkout"
  fi
elif [[ -e "$REPO_DIR" ]]; then
  err "$REPO_DIR exists and is not a git repository"
  exit 1
else
  info "Cloning $REPO_URL -> $REPO_DIR..."
  run_as_user git clone "$REPO_URL" "$REPO_DIR"
  ok "Cloned $REPO_DIR"
fi

# 4. Configure, build, and install per-user (no root)
info "Configuring Kura (Release, Ninja)..."
run_as_user cmake -S "$REPO_DIR" -B "$REPO_DIR/build" -G Ninja -DCMAKE_BUILD_TYPE=Release

info "Building Kura..."
run_as_user cmake --build "$REPO_DIR/build"

info "Installing Kura (per-user)..."
run_as_user cmake --install "$REPO_DIR/build"
ok "Kura installed to $TARGET_HOME/.local/bin/kura"
