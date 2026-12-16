#!/bin/bash
set -euo pipefail

# Gỡ Microsoft Intune Company Portal (intune-portal) và các cấu hình do
# scripts/install-intune-portal.sh tạo.
# Gỡ gói AUR: dùng yay -Rns nếu có yay, nếu không dùng pacman -Rns
# (cách đúng cho gói build bằng makepkg; makepkg không có lệnh gỡ).
# Gỡ cả microsoft-identity-broker-bin (AUR, phụ thuộc của intune-portal) nếu có.
#
# Mặc định xóa cả dữ liệu đăng nhập của app:
#   ~/.config/intune, ~/.local/state/intune, ~/.cache/intune-portal
#
# Dùng:
#   bash scripts/uninstall-intune-portal.sh              # có hỏi xác nhận
#   bash scripts/uninstall-intune-portal.sh --yes        # không hỏi
#   bash scripts/uninstall-intune-portal.sh --keep-data  # giữ ~/.config/intune và ~/.local/state/intune

KEEP_DATA=0
ASSUME_YES=0

for arg in "$@"; do
  case "$arg" in
    --keep-data) KEEP_DATA=1 ;;
    --yes|-y) ASSUME_YES=1 ;;
    -h|--help)
      cat <<'USAGE'
Usage: bash scripts/uninstall-intune-portal.sh [--keep-data] [--yes]

  Mặc định gỡ app, cấu hình và dữ liệu đăng nhập (~/.config/intune,
  ~/.local/state/intune, ~/.cache/intune-portal).
  --keep-data   giữ ~/.config/intune và ~/.local/state/intune
  --yes         không hỏi xác nhận
USAGE
      exit 0
      ;;
    *)
      printf 'Tham số không hợp lệ: %s\n' "$arg" >&2
      exit 1
      ;;
  esac
done

log()  { printf '\n==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'Lỗi: %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] && die "Hãy chạy bằng user thường, script tự dùng sudo cho phần hệ thống."

# File do script tạo có marker này; wrapper cũ/manual cũng có biến DMABUF.
is_ours_wrapper() {
  grep -qE 'managed by install-intune-portal\.sh|WEBKIT_DISABLE_DMABUF_RENDERER' "$1" 2>/dev/null
}
is_ours_desktop() {
  grep -qE 'managed by install-intune-portal\.sh|/usr/local/bin/intune-portal' "$1" 2>/dev/null
}

if [[ $ASSUME_YES -eq 0 ]]; then
  echo "Sẽ gỡ: gói intune-portal-bin (và -debug, broker-bin nếu có), dịch vụ, wrapper,"
  echo "desktop entry override và cache."
  if [[ $KEEP_DATA -eq 0 ]]; then
    echo "và dữ liệu đăng nhập (~/.config/intune, ~/.local/state/intune)."
  else
    echo "và GIỮ dữ liệu đăng nhập (--keep-data)."
  fi
  read -r -p "Tiếp tục? [y/N] " ans || ans=""
  [[ ${ans:-} =~ ^[Yy]$ ]] || { echo "Đã huỷ."; exit 1; }
fi

log "Dừng process intune-portal"
pkill -x intune-portal 2>/dev/null || true
sleep 1
if pgrep -x intune-portal >/dev/null 2>&1; then
  warn "Vẫn còn process; kill -9."
  pkill -9 -x intune-portal 2>/dev/null || true
fi

log "Tắt/disable dịch vụ"
sudo systemctl disable --now intune-daemon.socket 2>/dev/null || true
sudo systemctl disable --now intune-daemon.service 2>/dev/null || true
systemctl --user disable --now intune-agent.timer intune-agent.service 2>/dev/null || true

log "Xoá wrapper (nếu do script tạo)"
WRAPPER=/usr/local/bin/intune-portal
if [[ -f $WRAPPER ]] && is_ours_wrapper "$WRAPPER"; then
  sudo rm -f "$WRAPPER"
else
  [[ -e $WRAPPER ]] && warn "$WRAPPER tồn tại nhưng không phải file do script tạo; giữ nguyên."
fi

USER_WRAPPER="$HOME/.local/bin/intune-portal"
if [[ -f $USER_WRAPPER ]] && is_ours_wrapper "$USER_WRAPPER"; then
  rm -f "$USER_WRAPPER"
else
  [[ -e $USER_WRAPPER ]] && warn "$USER_WRAPPER tồn tại nhưng không phải file do script tạo; giữ nguyên."
fi

log "Xoá desktop entry override"
DESKTOP="$HOME/.local/share/applications/intune-portal.desktop"
if [[ -f $DESKTOP ]] && is_ours_desktop "$DESKTOP"; then
  rm -f "$DESKTOP"
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" || true
  fi
else
  [[ -e $DESKTOP ]] && warn "$DESKTOP tồn tại nhưng không phải file do script tạo; giữ nguyên."
fi

log "Gỡ gói"
PKGS=()
if pacman -Q intune-portal-bin >/dev/null 2>&1; then PKGS+=(intune-portal-bin); fi
if pacman -Q intune-portal-bin-debug >/dev/null 2>&1; then PKGS+=(intune-portal-bin-debug); fi
if pacman -Q microsoft-identity-broker-bin >/dev/null 2>&1; then PKGS+=(microsoft-identity-broker-bin); fi
if ((${#PKGS[@]} > 0)); then
  if command -v yay >/dev/null 2>&1; then
    yay -Rns --noconfirm "${PKGS[@]}"
  else
    sudo pacman -Rns --noconfirm "${PKGS[@]}"
  fi
else
  echo "  Chưa cài gói nào."
fi

log "Dọn thư mục còn lại"
# /opt/microsoft/intune thuộc gói; xoá nếu còn sót (cài manual/sai).
sudo rm -rf /opt/microsoft/intune

if [[ $KEEP_DATA -eq 0 ]]; then
  log "Xoá dữ liệu đăng nhập/cache"
  rm -f "$HOME/.local/state/intune/registration.toml"
  rmdir "$HOME/.local/state/intune" 2>/dev/null || true
  rm -rf "$HOME/.config/intune"
else
  echo "  Giữ: ~/.config/intune, ~/.local/state/intune"
fi
# Cache thuộc app, xoá luôn (không chứa dữ liệu đăng nhập).
rm -rf "$HOME/.cache/intune-portal"

log "Kiểm tra"
if pacman -Q intune-portal-bin >/dev/null 2>&1; then
  warn "intune-portal-bin vẫn còn trong pacman."
else
  echo "  - Đã gỡ gói."
fi
[[ -e $WRAPPER ]] && warn "Wrapper vẫn còn: $WRAPPER"
[[ -e $DESKTOP ]] && warn "Desktop entry vẫn còn: $DESKTOP"

cat <<EOF

✅ Gỡ cài đặt xong.

Bạn có thể đăng xuất/đăng nhập lại (hoặc reboot) để PAM/keyring không còn tham gia.
Nếu dùng --keep-data và cài lại, app sẽ dùng lại registration cũ.

EOF