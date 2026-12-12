#!/usr/bin/env bash
set -euo pipefail

# Arch Linux workstation - DESKTOP
# Niri + Noctalia Shell + greetd (noctalia-greeter) + GTK/Qt tools

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ $EUID -eq 0 ]] && { echo "Run as normal user, not root."; exit 1; }

PACMAN=(sudo pacman -S --needed --noconfirm)

echo "==> [DESKTOP] Installing Niri + Noctalia"
# Noctalia v5 là shell native, đã có trong repo [extra]: pacman -S noctalia.
# Không cần AUR / quickshell / noctalia-shell (đó là bản v4 cũ).
"${PACMAN[@]}" \
  niri \
  noctalia \
  xwayland-satellite \
  xdg-desktop-portal \
  xdg-desktop-portal-gnome \
  xdg-desktop-portal-gtk \
  xorg-xhost \
  wl-clipboard cliphist \
  grim slurp \
  matugen cava \
  qt6-multimedia-ffmpeg \
  flatpak

echo "==> [DESKTOP] Display manager and desktop integration"
"${PACMAN[@]}" \
  greetd \
  noctalia-greeter \
  polkit \
  gnome-keyring libsecret \
  nwg-look adw-gtk-theme adwaita-icon-theme capitaine-cursors \
  qt5ct qt6ct kvantum \
  tela-circle-icon-theme-all

echo "==> [DESKTOP] Applications and filesystem integration"
"${PACMAN[@]}" \
  foot \
  nemo nemo-terminal nemo-share nemo-fileroller \
  file-roller viewnior \
  gnome-calculator gnome-characters \
  pavucontrol blueman \
  gvfs gvfs-mtp gvfs-gphoto2 tumbler udiskie udisks2

echo "==> [DESKTOP] Enabling greetd"
sudo systemctl enable greetd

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

echo "==> [DESKTOP] Environment"
mkdir -p "$HOME/.config/environment.d"
cat > "$HOME/.config/environment.d/90-desktop.conf" <<'EOF'
QT_QPA_PLATFORM=wayland
QT_QPA_PLATFORMTHEME=gtk3
ELECTRON_OZONE_PLATFORM_HINT=auto
TERMINAL=foot
EOF

echo "==> [DESKTOP] XDG autostart"
mkdir -p "$HOME/.config/autostart"

cat > "$HOME/.config/autostart/udiskie.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=udiskie
Exec=udiskie --tray
Terminal=false
OnlyShowIn=niri;
EOF
# Không thêm polkit-gnome: Noctalia đã có polkit agent riêng, agent thứ hai làm nó đăng ký thất bại.

echo "==> [DESKTOP] GTK defaults"
mkdir -p "$HOME/.config/gtk-3.0" "$HOME/.config/gtk-4.0"

cat > "$HOME/.config/gtk-3.0/settings.ini" <<'EOF'
[Settings]
gtk-theme-name=Adwaita
gtk-icon-theme-name=Adwaita
gtk-font-name=Adwaita Sans 10
gtk-cursor-theme-name=capitaine-cursors-light
gtk-cursor-theme-size=24
gtk-application-prefer-dark-theme=1
EOF

cat > "$HOME/.config/gtk-4.0/settings.ini" <<'EOF'
[Settings]
gtk-theme-name=Adwaita
gtk-icon-theme-name=Adwaita
gtk-font-name=Adwaita Sans 10
gtk-cursor-theme-name=capitaine-cursors-light
gtk-cursor-theme-size=24
gtk-application-prefer-dark-theme=1
EOF

# Font mặc định của phiên niri: niri (hotkey overlay, màn chụp) và app gọi sans-serif/monospace đi qua
# fontconfig ⇒ đặt Adwaita Sans/Mono lên đầu, không thì fontconfig chọn Noto Sans / DejaVu Sans Mono.
mkdir -p "$HOME/.config/fontconfig"
cat > "$HOME/.config/fontconfig/fonts.conf" <<'EOF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <alias binding="strong">
    <family>sans-serif</family>
    <prefer><family>Adwaita Sans</family></prefer>
  </alias>
  <alias binding="strong">
    <family>sans</family>
    <prefer><family>Adwaita Sans</family></prefer>
  </alias>
  <alias binding="strong">
    <family>monospace</family>
    <prefer><family>Adwaita Mono</family></prefer>
  </alias>
</fontconfig>
EOF
fc-cache -f >/dev/null

# xdg-desktop-portal-gnome exposes GNOME UI settings to Flatpak.
if command -v dconf >/dev/null 2>&1; then
    dconf write /org/gnome/desktop/interface/color-scheme "'prefer-dark'" || true
fi

# «Open in Terminal» của Nemo: foot luôn chạy tmux session main ⇒ không mở cửa sổ foot mới mà mở tab tmux
# mới ở thư mục đang xem (nemo-open-terminal.sh); chưa có session thì mới mở foot.
install -Dm755 "$SCRIPT_DIR/nemo-open-terminal.sh" "$HOME/.local/bin/nemo-open-terminal"
gsettings set org.cinnamon.desktop.default-applications.terminal exec "$HOME/.local/bin/nemo-open-terminal"

mkdir -p  $HOME/.config/foot
tee $HOME/.config/foot/foot.ini>/dev/null <<'EOF'
[main]
font=Adwaita Mono:size=10
# Gạch chân 2px sát đáy ô: vạch tím của tab tmux đang chọn không đè lên chữ
underline-offset=3px
underline-thickness=2px

shell=tmux new-session -A -s main
EOF

cp -fv "$SCRIPT_DIR/.tmux.conf" "$HOME"
mkdir -p "$HOME/.config/fastfetch" && cp -fv "$SCRIPT_DIR/fastfetch.jsonc" "$HOME/.config/fastfetch/config.jsonc"

echo "==> [DESKTOP] Done"
echo "Log out/reboot, then log in to Niri via greetd (Noctalia greeter)."
echo "Noctalia logs: ~/.cache/noctalia/noctalia.log (hoặc journalctl --user -f)"
