#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"

REPO_URL="${ELAN_REPO_URL:-https://github.com/Flaxenox/elan7001-rust.git}"

# Resolve the real user even if invoked with sudo (avoid cloning/building under /root)
TARGET_USER="${SUDO_USER:-$(id -un)}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
TARGET_HOME="${TARGET_HOME:-$HOME}"
REPO_DIR="${ELAN_DIR:-$TARGET_HOME/elan7001-rust}"

run_as_user() {
  if [[ "$EUID" -eq 0 && "$TARGET_USER" != "root" ]]; then
    sudo -u "$TARGET_USER" -H "$@"
  else
    "$@"
  fi
}

# Only run for allowed users (prince or flaxenox).
if [[ "$TARGET_USER" != "prince" && "$TARGET_USER" != "flaxenox" ]]; then
  info "Fingerprint installer is only enabled for users 'prince' or 'flaxenox' (current: '$TARGET_USER') — skipping"
  exit 0
fi

# Only run on machines with an ELAN7001 fingerprint sensor.
if ! compgen -G "/sys/bus/acpi/devices/ELAN7001*" >/dev/null \
  && ! compgen -G "/sys/bus/spi/devices/spi-ELAN7001*" >/dev/null; then
  info "No ELAN7001 fingerprint sensor detected — skipping"
  exit 0
fi

# 1. Ensure git and Rust toolchain (cargo/rustc) are installed
missing_pkgs=()
command -v git &>/dev/null || missing_pkgs+=("git")
command -v cargo &>/dev/null || missing_pkgs+=("rust")
if ((${#missing_pkgs[@]} > 0)); then
  info "Installing build dependencies (${missing_pkgs[*]})..."
  sudo pacman -S --needed --noconfirm "${missing_pkgs[@]}"
  ok "Installed ${missing_pkgs[*]}"
fi

# 2. Clone or update elan7001-rust in $TARGET_HOME/elan7001-rust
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

# 3. Build release binaries as the target user (not root)
info "Building elan7001-cli, pam_elan7001.so, and elan7001-installer (release)..."
run_as_user cargo build --release --manifest-path "$REPO_DIR/Cargo.toml" \
  -p elan7001-cli -p elan7001-pam -p elan7001-installer
ok "Build complete"

INSTALLER_BIN="$REPO_DIR/target/release/elan7001-installer"
if [[ ! -x "$INSTALLER_BIN" ]]; then
  err "Installer binary not found at $INSTALLER_BIN"
  exit 1
fi

# 4. Run the standalone CLI installer & print doctor report
info "Running elan7001-installer install..."
sudo "$INSTALLER_BIN" install --yes --repo "$REPO_DIR"
ok "ELAN7001 fingerprint driver installed"

info "Running elan7001-installer doctor..."
sudo "$INSTALLER_BIN" doctor --repo "$REPO_DIR" || true

# 5. Interactive optional setup: enroll a finger & enable PAM (lock screen + sudo)
if [[ -t 0 && -t 1 && "${FROM_INSTALLER:-0}" != "1" ]]; then
  echo
  read -r -p "Enroll a fingerprint for '$TARGET_USER' now? [y/N]: " ans_enroll
  if [[ "$ans_enroll" =~ ^[Yy]([Ee][Ss])?$ ]]; then
    read -r -p "Finger name [right-index]: " finger_name
    finger_name="${finger_name:-right-index}"
    info "Enrolling '$finger_name' for $TARGET_USER..."
    sudo /usr/local/bin/elan7001-cli enroll --user "$TARGET_USER" --finger "$finger_name" --confirm-hardware-write \
      && ok "Enrolled '$finger_name' for $TARGET_USER" \
      || warn "Enrollment did not complete — retry anytime with: sudo elan7001-cli enroll --user $TARGET_USER --finger $finger_name --confirm-hardware-write"
  fi

  echo
  read -r -p "Enable fingerprint unlock in Quickshell lock screen (/etc/sudoers.d/elan7001-verify)? [y/N]: " ans_lock
  if [[ "$ans_lock" =~ ^[Yy]([Ee][Ss])?$ ]]; then
    # Scoped strictly to `verify --user <user> --confirm-hardware-write` so Quickshell
    # (running unprivileged) can unlock via fingerprint without exposing /dev/spidev*.
    tmp_sudoers="$(mktemp)"
    printf '%s ALL=(root) NOPASSWD: /usr/local/bin/elan7001-cli verify --user %s --confirm-hardware-write\n' "$TARGET_USER" "$TARGET_USER" > "$tmp_sudoers"
    if sudo visudo -cf "$tmp_sudoers" >/dev/null 2>&1; then
      sudo install -m 0440 -o root -g root "$tmp_sudoers" /etc/sudoers.d/elan7001-verify
      rm -f "$tmp_sudoers"
      sudo rm -f /etc/pam.d/elan7001-fp
      ok "Installed /etc/sudoers.d/elan7001-verify (validated with visudo)"
    else
      rm -f "$tmp_sudoers"
      err "visudo validation failed — skipped /etc/sudoers.d/elan7001-verify"
    fi
  fi

  echo
  read -r -p "Enable fingerprint auth in Polkit agent (/etc/pam.d/polkit-1 + systemd spidev drop-in)? [y/N]: " ans_polkit
  if [[ "$ans_polkit" =~ ^[Yy]([Ee][Ss])?$ ]]; then
    sudo mkdir -p /etc/systemd/system/polkit-agent-helper@.service.d
    sudo tee /etc/systemd/system/polkit-agent-helper@.service.d/elan7001.conf >/dev/null <<'EOF'
[Service]
PrivateDevices=no
DeviceAllow=char-spidev rw
ReadOnlyPaths=/var/lib/elan7001
EOF
    sudo tee /etc/pam.d/polkit-1 >/dev/null <<'EOF'
#%PAM-1.0
auth       [success=done ignore=ignore default=ignore] pam_elan7001.so timeout=15 tries=3
auth       include      system-auth
account    include      system-auth
password   include      system-auth
session    include      system-auth
EOF
    sudo chmod 644 /etc/pam.d/polkit-1 /etc/systemd/system/polkit-agent-helper@.service.d/elan7001.conf
    sudo systemctl daemon-reload
    ok "Enabled fingerprint in Polkit (/etc/pam.d/polkit-1 + polkit-agent-helper@.service.d/elan7001.conf)"
    info "Rollback anytime with: sudo rm -f /etc/pam.d/polkit-1 /etc/systemd/system/polkit-agent-helper@.service.d/elan7001.conf && sudo systemctl daemon-reload"
  fi

  echo
  read -r -p "Enable fingerprint auth for sudo (/etc/pam.d/sudo, with backup)? [y/N]: " ans_sudo
  if [[ "$ans_sudo" =~ ^[Yy]([Ee][Ss])?$ ]]; then
    if grep -q "pam_elan7001.so" /etc/pam.d/sudo; then
      ok "/etc/pam.d/sudo already includes pam_elan7001.so"
    else
      sudo cp -a /etc/pam.d/sudo /etc/pam.d/sudo.bak-elan7001
      sudo python3 - <<'PY'
path = "/etc/pam.d/sudo"
line = "auth       [success=done ignore=ignore default=ignore] pam_elan7001.so timeout=15 tries=3\n"
with open(path, "r", encoding="utf-8") as f:
    lines = f.readlines()
out = []
inserted = False
for l in lines:
    if not inserted and l.lstrip().startswith("auth") and "system-auth" in l:
        out.append(line)
        inserted = True
    out.append(l)
if not inserted:
    out.insert(1 if out and out[0].startswith("#%") else 0, line)
with open(path, "w", encoding="utf-8") as f:
    f.writelines(out)
PY
      ok "Updated /etc/pam.d/sudo (backup saved to /etc/pam.d/sudo.bak-elan7001)"
      info "Rollback anytime with: sudo cp -a /etc/pam.d/sudo.bak-elan7001 /etc/pam.d/sudo"
    fi
  fi
fi
