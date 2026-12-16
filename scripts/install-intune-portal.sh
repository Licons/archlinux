#!/bin/bash
set -euo pipefail

# Cài Microsoft Intune Company Portal (intune-portal) trên Arch Linux.
#
# Dùng gói AUR intune-portal-bin (bản Ubuntu 24.04 repackage, có patch os-release)
# vì Microsoft chỉ chính thức hỗ trợ Ubuntu 24.04/26.04 và RHEL 9/10.
# Không có yay thì clone AUR và build bằng git + makepkg
# (microsoft-identity-broker do AUR cung cấp, build trước).
#
# Script cũng cấu hình:
#   - bật intune-daemon.socket/service và intune-agent.service/timer
#   - symlink ~/.local/state/intune/registration.toml -> ~/.config/intune/registration.toml
#   - wrapper /usr/local/bin/intune-portal tắt DMA-BUF/GPU (tránh cửa sổ auth đen)
#   - desktop entry override ~/.local/share/applications/intune-portal.desktop
#
# Chạy bằng user thường (script tự sudo cho phần hệ thống):
#   bash scripts/install-intune-portal.sh
#
# Cập nhật gói: yay -Syu intune-portal-bin
# Gỡ cài: bash scripts/uninstall-intune-portal.sh

log()  { printf '\n==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'Lỗi: %s\n' "$*" >&2; exit 1; }

BUILD_DIR=""
cleanup_build() {
  if [[ -n ${BUILD_DIR:-} && -d $BUILD_DIR ]]; then
    rm -rf "$BUILD_DIR"
  fi
  return 0
}
trap cleanup_build EXIT

[[ $EUID -eq 0 ]] && die "Hãy chạy bằng user thường, script tự dùng sudo cho phần hệ thống."
[[ -r /etc/os-release ]] || die "Không tìm thấy /etc/os-release."
# shellcheck source=/dev/null
. /etc/os-release
[[ ${ID:-} == arch ]] || die "Script chỉ dành cho Arch Linux (hiện tại: ${ID:-unknown})."

command -v pacman >/dev/null || die "Không tìm thấy pacman."
# yay là tùy chọn; không có thì build bằng git + makepkg (xem install_aur_pkg).

build_aur_pkg() {
  local repo=$1
  echo "  Clone AUR: $repo"
  git clone --depth 1 "https://aur.archlinux.org/${repo}.git" "$BUILD_DIR/$repo"
  echo "  Build & cài: $repo"
  (
    cd "$BUILD_DIR/$repo"
    makepkg -si --noconfirm
  )
}

install_aur_pkg() {
  if pacman -Q intune-portal-bin >/dev/null 2>&1; then
    pacman -Q intune-portal-bin
    echo "  Gói đã cài, bỏ qua bước cài (cập nhật: yay -Syu intune-portal-bin)."
    return 0
  fi

  if command -v yay >/dev/null 2>&1; then
    echo "  Dùng yay để cài intune-portal-bin từ AUR..."
    yay -S --noconfirm intune-portal-bin
    return 0
  fi

  warn "Không có yay, sẽ build từ AUR bằng git + makepkg."
  command -v git >/dev/null 2>&1 || sudo pacman -S --noconfirm --needed git
  command -v makepkg >/dev/null 2>&1 || sudo pacman -S --noconfirm --needed base-devel

  BUILD_DIR=$(mktemp -d "${TMPDIR:-/tmp}/intune-portal-aur.XXXXXX")

  # intune-portal-bin phụ thuộc microsoft-identity-broker (do AUR cung cấp).
  if ! pacman -T microsoft-identity-broker >/dev/null 2>&1; then
    build_aur_pkg microsoft-identity-broker-bin
  fi
  build_aur_pkg intune-portal-bin

  pacman -Q intune-portal-bin
}

log "Cài/kiểm tra gói AUR intune-portal-bin"
install_aur_pkg

log "Bật dịch vụ hệ thống"
sudo systemctl enable --now intune-daemon.socket
sudo systemctl enable intune-daemon.service

log "Bật dịch vụ user"
if systemctl --user cat intune-agent.timer >/dev/null 2>&1; then
  systemctl --user enable --now intune-agent.service intune-agent.timer \
    || warn "Không bật được dịch vụ user; chạy lại trong phiên đăng nhập desktop."
  case "${XDG_CURRENT_DESKTOP:-}" in
    *GNOME*)
      systemctl --user enable --now gnome-keyring-daemon.socket gnome-keyring-daemon.service \
        || warn "Không bật được gnome-keyring-daemon."
      ;;
    *KDE*)
      echo "  KDE: nếu libsecret/kwallet lỗi, xem KDE_Wallet#Automatic_D-Bus_activation (postinstall)."
      ;;
  esac
else
  warn "Không thấy session systemd --user; bỏ qua dịch vụ user. Chạy lại trong phiên đăng nhập desktop."
fi

log "Tạo symlink registration.toml"
mkdir -p "$HOME/.config/intune" "$HOME/.local/state/intune"
LINK="$HOME/.local/state/intune/registration.toml"
TARGET="$HOME/.config/intune/registration.toml"
if [[ -L "$LINK" ]]; then
  ln -sfn "$TARGET" "$LINK"
elif [[ -e "$LINK" ]]; then
  warn "$LINK đã tồn tại và không phải symlink; giữ nguyên."
else
  ln -s "$TARGET" "$LINK"
fi

log "Tạo wrapper /usr/local/bin/intune-portal"
command -v bwrap >/dev/null 2>&1 || sudo pacman -S --noconfirm --needed bubblewrap
WRAPPER=/usr/local/bin/intune-portal
if [[ -f $WRAPPER ]] && ! grep -q 'managed by install-intune-portal.sh' "$WRAPPER"; then
  sudo cp -a "$WRAPPER" "$WRAPPER.bak.$(date +%Y%m%d-%H%M%S)"
  warn "Đã backup wrapper cũ."
fi
sudo tee "$WRAPPER" >/dev/null <<'EOF'
#!/bin/sh
# managed by install-intune-portal.sh
# Tắt DMA-BUF/GPU: một số driver không tạo GBM buffer -> cửa sổ auth đen.
export WEBKIT_DISABLE_COMPOSITING_MODE=1
export WEBKIT_DISABLE_DMABUF_RENDERER=1
export LIBGL_ALWAYS_SOFTWARE=1
# Gói AUR chỉ bind os-release Ubuntu cho daemon/agent; portal đọc os-release Arch
# (thiếu VERSION_ID) -> IWS CompanyTerms 400 -> popup "Cannot sign in".
exec bwrap --dev-bind / / \
  --ro-bind /opt/microsoft/intune/share/os-release /usr/lib/os-release \
  /opt/microsoft/intune/bin/intune-portal "$@"
EOF
sudo chmod +x "$WRAPPER"

log "Tạo desktop entry override"
DESKTOP_DIR="$HOME/.local/share/applications"
mkdir -p "$DESKTOP_DIR"
DESKTOP="$DESKTOP_DIR/intune-portal.desktop"
if [[ -f $DESKTOP ]] && ! grep -q 'managed by install-intune-portal.sh' "$DESKTOP"; then
  cp -a "$DESKTOP" "$DESKTOP.bak.$(date +%Y%m%d-%H%M%S)"
  warn "Đã backup desktop entry cũ."
fi
cat > "$DESKTOP" <<'EOF'
# managed by install-intune-portal.sh
[Desktop Entry]
Type=Application
Name=Microsoft Intune
Comment=Microsoft Intune
Exec=/usr/local/bin/intune-portal
Icon=intune
Terminal=false
Categories=Office;Finance;
EOF
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$DESKTOP_DIR" || true
fi

log "Kiểm tra"
pacman -Q intune-portal-bin
test -x /opt/microsoft/intune/bin/intune-portal || die "Thiếu /opt/microsoft/intune/bin/intune-portal."
test -x "$WRAPPER" || die "Wrapper không thực thi được."
test -s "$DESKTOP" || die "Thiếu desktop entry."

cat <<EOF

✅ Cài đặt xong.

Các bước tiếp theo:
  1. Mở "Microsoft Intune" từ launcher (Super -> gõ "Intune").
  2. Bấm "Sign in" bằng tài khoản công ty. Cửa sổ auth (tiêu đề rỗng) là bình thường.
  3. Nên reboot để PAM/keyring nối đầy đủ (theo thông báo post-install).

Lưu ý:
  - Dùng "intune-portal" (wrapper) hoặc launcher; đừng chạy /opt/microsoft/intune/bin/intune-portal
    trực tiếp nếu muốn apply fix DMABUF.
  - Gói AUR không do Microsoft hỗ trợ.
  - Gỡ cài: bash scripts/uninstall-intune-portal.sh

EOF