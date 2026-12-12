#!/usr/bin/env bash
set -euo pipefail

# Arch Linux - BASE (for Umbriel + Noctalia setup)
# Run as a normal user with sudo access.

[[ $EUID -eq 0 ]] && { echo "Run as normal user, not root."; exit 1; }

PACMAN=(sudo pacman -S --needed --noconfirm)

echo "==> [BASE] Updating system"
sudo pacman -Syu --noconfirm

echo "==> [BASE] Core services, CLI, audio, fonts"
"${PACMAN[@]}" \
  networkmanager \
  bluez bluez-utils \
  pipewire pipewire-alsa pipewire-pulse pipewire-audio wireplumber \
  git git-lfs curl wget unzip less man-db bash-completion \
  fastfetch fish \
  noto-fonts noto-fonts-emoji ttf-dejavu ttf-jetbrains-mono \
  xdg-user-dirs xdg-utils

echo "==> [BASE] Enabling system services"
sudo systemctl enable NetworkManager.service
sudo systemctl enable bluetooth.service

echo "==> [BASE] Done"
