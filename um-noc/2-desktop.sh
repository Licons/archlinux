#!/usr/bin/env bash
set -euo pipefail

# Arch Linux - Umbriel (Wayland compositor) + Noctalia shell (full stack)
# Umbriel is Noctalia's own compositor, so Niri is not needed.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ $EUID -eq 0 ]] && { echo "Run as normal user, not root."; exit 1; }

PACMAN=(sudo pacman -S --needed --noconfirm)

echo "==> [DESKTOP] Installing Umbriel + Noctalia"
"${PACMAN[@]}" \
  umbriel \
  noctalia \
  xdg-desktop-portal \
  xdg-desktop-portal-gtk \
  matugen cava \
  qt6-multimedia-ffmpeg

echo "==> [DESKTOP] Display manager and desktop integration"
"${PACMAN[@]}" \
  greetd \
  noctalia-greeter \
  polkit \
  gnome-keyring libsecret

echo "==> [DESKTOP] Applications and filesystem integration"
"${PACMAN[@]}" \
  foot \
  nemo nemo-terminal nemo-fileroller \
  file-roller viewnior \
  gnome-calculator gnome-characters \
  gvfs gvfs-mtp gvfs-gphoto2 tumbler udiskie udisks2 \
  wl-clipboard cliphist grim slurp satty

echo "==> [DESKTOP] wayscriber (AUR, vẽ lên màn hình - Mod+Shift+D)"
if ! pacman -Q wayscriber-bin >/dev/null 2>&1; then
    "${PACMAN[@]}" base-devel git
    rm -rf /tmp/wayscriber-bin
    git clone --depth 1 https://aur.archlinux.org/wayscriber-bin.git /tmp/wayscriber-bin
    (cd /tmp/wayscriber-bin && makepkg -si --noconfirm)
fi

echo "==> [DESKTOP] Enabling greetd"
sudo systemctl enable greetd.service

echo "==> [DESKTOP] Configuring greetd -> noctalia-greeter"
# greetd phải chạy wrapper noctalia-greeter-session, không phải binary noctalia-greeter.
GREETER_BIN="$(command -v noctalia-greeter-session)"
# Gói greetd có sẵn /etc/greetd/config.toml (mặc định agreety) ⇒ sao lưu rồi ghi config của mình.
if [[ -f /etc/greetd/config.toml ]]; then
    sudo cp -f /etc/greetd/config.toml /etc/greetd/config.toml.bak
fi
sudo install -d -m 0755 /etc/greetd
sudo tee /etc/greetd/config.toml >/dev/null <<EOF
[terminal]
vt = 1

[default_session]
command = "$GREETER_BIN"
user = "greeter"
EOF

# Thư mục state 0750 greeter:greeter + file greeter.toml/sync.toml.
sudo systemd-tmpfiles --create noctalia-greeter.conf 2>/dev/null || true
sudo noctalia-greeter-apply-appearance --setup-system 2>/dev/null || true
sudo noctalia-greeter passwordless-sync enable "${USER:-$(id -un)}" 2>/dev/null || true

echo "==> [DESKTOP] Environment"
mkdir -p "$HOME/.config/environment.d"
cat > "$HOME/.config/environment.d/90-desktop.conf" <<'EOF'
QT_QPA_PLATFORM=wayland
QT_QPA_PLATFORMTHEME=gtk3
ELECTRON_OZONE_PLATFORM_HINT=auto
TERMINAL=foot
EOF

echo "==> [DESKTOP] Umbriel config"
mkdir -p "$HOME/.config/umbriel"
if [[ -f "$SCRIPT_DIR/config.toml" ]]; then
    # Config máy này (keybind + output + rule). --backup=numbered: giữ bản cũ khi chạy lại.
    cp -f --backup=numbered "$SCRIPT_DIR/config.toml" "$HOME/.config/umbriel/config.toml"
else
    # Fallback tối thiểu nếu thiếu file config kèm theo.
    if [[ ! -f "$HOME/.config/umbriel/config.toml" ]]; then
        cat > "$HOME/.config/umbriel/config.toml" <<'EOF'
# Minimal Umbriel config. See: https://github.com/noctalia-dev/umbriel
# Umbriel reloads config live.

[general]
# Launch Noctalia shell when the compositor starts.
autostart = ["noctalia"]
EOF
    fi
fi

echo "==> [DESKTOP] Nemo terminal integration"
# «Open in Terminal» của Nemo: mở tab tmux mới ở thư mục đang xem (nemo-open-terminal.sh);
# chưa có session thì mở foot. (Script đã bỏ phần focus cửa sổ đặc thù niri.)
if [[ -f "$SCRIPT_DIR/nemo-open-terminal.sh" ]]; then
    install -Dm755 "$SCRIPT_DIR/nemo-open-terminal.sh" "$HOME/.local/bin/nemo-open-terminal"
    gsettings set org.cinnamon.desktop.default-applications.terminal exec "$HOME/.local/bin/nemo-open-terminal" || true
fi

echo "==> [DESKTOP] Foot terminal config"
mkdir -p "$HOME/.config/foot"
cat > "$HOME/.config/foot/foot.ini" <<'EOF'
[main]
font=JetBrains Mono:size=10
# Gạch chân 2px sát đáy ô: vạch tím của tab tmux đang chọn không đè lên chữ
underline-offset=3px
underline-thickness=2px

shell=tmux new-session -A -s main
EOF

# Optional helpers (if present in this folder)
if [[ -f "$SCRIPT_DIR/.tmux.conf" ]]; then
    cp -fv "$SCRIPT_DIR/.tmux.conf" "$HOME/.tmux.conf"
fi
if [[ -f "$SCRIPT_DIR/fastfetch.jsonc" ]]; then
    mkdir -p "$HOME/.config/fastfetch"
    cp -fv "$SCRIPT_DIR/fastfetch.jsonc" "$HOME/.config/fastfetch/config.jsonc"
fi

echo "==> [DESKTOP] Done"
echo "Reboot, then log in via noctalia-greeter (chọn session Umbriel/start-umbriel)." 
echo "Noctalia logs: ~/.cache/noctalia/noctalia.log"
