#!/usr/bin/env bash
set -euo pipefail

# Arch Linux workstation - WORK APPS (shared)
# Usage: 3-work-apps.sh [dms|noctalia]

GREETER_MODE="${1:-noctalia}"

[[ $EUID -eq 0 ]] && { echo "Run as normal user, not root."; exit 1; }

PACMAN=(sudo pacman -S --needed --noconfirm)

echo "==> [WORK] Installing desktop/work applications"
"${PACMAN[@]}" \
  network-manager-applet \
  vulkan-icd-loader lib32-vulkan-icd-loader \
  pacman-contrib system-config-printer jq \
  firefox vlc vlc-plugin-ffmpeg ffmpeg libreoffice-fresh \
  meld gitfourchette \
  geany geany-plugins \
  nodejs npm \
  postgresql \
  docker docker-compose docker-buildx \
  fuse2 tmux \
  python-openpyxl python-opencv python-docx \
  zram-generator \
  telegram-desktop \
  azure-cli

echo "==> [WORK] Docker"
sudo systemctl enable docker.service
sudo usermod -aG docker "$USER"

sudo tee /etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
swap-priority = 100
EOF

sudo tee /etc/sysctl.d/99-memory.conf <<'EOF'
vm.swappiness=150
vm.vfs_cache_pressure=100
EOF

sudo systemctl daemon-reload
sudo systemctl start /dev/zram0

case "$GREETER_MODE" in
  dms)
    # greetd-dms-greeter-bin đã bị xoá khỏi AUR (kẹt ở 2.0.0); dux-greeter-bin thay thế, vẫn cài lệnh dms-greeter.
    rm -rf /tmp/dux-greeter-bin
    git clone https://aur.archlinux.org/dux-greeter-bin.git /tmp/dux-greeter-bin
    (cd /tmp/dux-greeter-bin && makepkg -si --noconfirm)
    dms-greeter enable
    ;;
  noctalia)
    # Không cần greeter từ AUR: Noctalia dùng noctalia-greeter (repo [extra], cài ở 2-desktop.sh)
    # và greetd đã được trỏ tới noctalia-greeter-session ở bước đó.
    echo "==> [WORK] Greeter: noctalia-greeter (extra) đã cài ở 2-desktop.sh"
    ;;
  *)
    echo "==> [WORK] Unknown greeter mode: $GREETER_MODE (skip greeter setup)" >&2
    ;;
esac
