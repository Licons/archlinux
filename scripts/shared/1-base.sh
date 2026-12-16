#!/usr/bin/env bash
set -euo pipefail

[[ $EUID -eq 0 ]] && { echo "Run as normal user, not root."; exit 1; }

PACMAN=(sudo pacman -S --needed --noconfirm)

echo "==> [BASE] Updating system"
sudo pacman -Syu --noconfirm

echo "==> [BASE] Core services, CLI, shell, input method"
"${PACMAN[@]}" \
  networkmanager power-profiles-daemon \
  bluez bluez-utils blueman \
  pipewire pipewire-alsa pipewire-pulse pipewire-audio wireplumber pavucontrol \
  ufw ufw-extras gufw \
  git git-lfs curl wget unzip 7zip less man-db bash-completion \
  fastfetch fish \
  fcitx5-im fcitx5-configtool fcitx5-unikey \
  noto-fonts noto-fonts-emoji noto-fonts-cjk \
  ttf-dejavu ttf-liberation ttf-jetbrains-mono \
  tela-circle-icon-theme-all adw-gtk-theme adwaita-icon-theme capitaine-cursors \
  nwg-look qt5ct qt6ct \
  kvantum flatpak \
  ${1+"$@"}

echo "==> [BASE] Enabling system services"
sudo systemctl enable NetworkManager.service
sudo systemctl enable bluetooth.service
sudo systemctl enable ufw.service

echo "==> [BASE] Done"
