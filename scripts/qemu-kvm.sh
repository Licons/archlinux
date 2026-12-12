#!/bin/bash
set -euo pipefail

# Cài QEMU/KVM + virtio-gpu-gl (libvirt/virt-manager) và cấu hình UFW cho mạng libvirt.

if [[ $EUID -eq 0 ]]; then
  echo "Run as normal user, not root." >&2
  exit 1
fi

PKGS=(
  qemu-desktop
  qemu-img
  libvirt
  virt-manager
  virt-install
  virt-viewer
  edk2-ovmf
  swtpm
  virtiofsd
  dnsmasq
  dmidecode
)

echo "==> Cài gói..."
sudo pacman -S --needed --noconfirm "${PKGS[@]}"

echo "==> Bật libvirtd..."
sudo systemctl enable --now libvirtd.socket

# dnsmasq.service (hệ thống) chiếm port 53 và làm mạng default của libvirt không start được.
# libvirt tự chạy dnsmasq riêng cho mạng NAT nên ta tắt service hệ thống.
if systemctl is-enabled --quiet dnsmasq.service 2>/dev/null; then
  echo "==> Tắt dnsmasq.service hệ thống (xung đột với libvirt default network)..."
  sudo systemctl disable --now dnsmasq.service
fi

echo "==> Bật mạng default của libvirt..."
sudo virsh net-autostart default || true
sudo virsh net-start default 2>/dev/null || true

# Thêm user vào nhóm libvirt (cần đăng xuất/đăng nhập để có hiệu lực).
if ! id -nG "$USER" | grep -qw libvirt; then
  echo "==> Thêm $USER vào nhóm libvirt..."
  sudo usermod -aG libvirt "$USER"
fi

echo "==> Cấu hình UFW cho libvirt (virbr0)..."
if ! command -v ufw >/dev/null 2>&1; then
  echo "==> Cài ufw..."
  sudo pacman -S --needed --noconfirm ufw
fi
sudo ufw allow in on virbr0
sudo ufw allow out on virbr0
sudo ufw route allow in on virbr0
sudo ufw route allow out on virbr0
sudo ufw --force enable

echo
echo "==> Xong."
echo "    - Kiểm tra: virsh net-list --all"
echo "    - Kiểm tra UFW: sudo ufw status"
echo "    - Nếu vừa được thêm vào nhóm libvirt, hãy đăng xuất/đăng nhập lại."
