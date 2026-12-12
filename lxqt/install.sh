#!/usr/bin/env bash
set -euo pipefail

# Arch Linux - LXQt (lightweight desktop environment)
# Run as a normal user with sudo access (do NOT run as root).

[[ $EUID -eq 0 ]] && { echo "Run as normal user, not root."; exit 1; }

PACMAN=(sudo pacman -S --needed --noconfirm)

echo "==> Updating system"
sudo pacman -Syu --noconfirm

echo "==> Installing LXQt desktop"
"${PACMAN[@]}" \
  xorg-server xorg-xinit \
  lxqt \
  sddm \
  pipewire pipewire-alsa pipewire-pulse pipewire-audio wireplumber \
  networkmanager network-manager-applet \
  gvfs gvfs-mtp gvfs-gphoto2 \
  xdg-user-dirs \
  pavucontrol-qt \
  qterminal featherpad pcmanfm-qt \
  ark lximage-qt \
  noto-fonts noto-fonts-emoji ttf-dejavu

echo "==> Enabling services"
sudo systemctl enable sddm.service
sudo systemctl enable NetworkManager.service

echo "==> Done"
echo "Reboot, then log in to LXQt from SDDM: sudo reboot"
