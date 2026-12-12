#!/usr/bin/env bash
set -euo pipefail

# Arch Linux - Niri (Wayland compositor) + essential components
# Minimal, user-customizable desktop stack (no full shell like DMS/Noctalia).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ $EUID -eq 0 ]] && { echo "Run as normal user, not root."; exit 1; }

PACMAN=(sudo pacman -S --needed --noconfirm)

echo "==> [NIRI] Installing compositor and Wayland essentials"
"${PACMAN[@]}" \
  niri \
  xwayland-satellite \
  xdg-desktop-portal \
  xdg-desktop-portal-gnome \
  xdg-desktop-portal-gtk

echo "==> [NIRI] Installing bar, launcher, notifications, utilities"
"${PACMAN[@]}" \
  waybar \
  fuzzel \
  mako \
  wl-clipboard cliphist \
  grim slurp \
  brightnessctl \
  playerctl

echo "==> [NIRI] Display manager, theming, file manager"
"${PACMAN[@]}" \
  greetd tuigreet \
  nwg-look adwaita-icon-theme \
  qt5ct qt6ct \
  nemo file-roller gvfs gvfs-mtp gvfs-gphoto2 tumbler

echo "==> [NIRI] Enabling greetd"
sudo systemctl enable greetd.service

echo "==> [NIRI] Configuring greetd -> tuigreet (niri-session)"
# greetd ships a default config; back it up then write ours.
if [[ -f /etc/greetd/config.toml ]]; then
    sudo cp -f /etc/greetd/config.toml /etc/greetd/config.toml.bak
fi
sudo install -d -m 0755 /etc/greetd
sudo tee /etc/greetd/config.toml >/dev/null <<'EOF'
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd niri-session"
user = "greeter"
EOF

echo "==> [NIRI] Environment (Wayland/Qt/Electron)"
mkdir -p "$HOME/.config/environment.d"
cat > "$HOME/.config/environment.d/90-niri.conf" <<'EOF'
QT_QPA_PLATFORM=wayland
QT_QPA_PLATFORMTHEME=qt6ct
ELECTRON_OZONE_PLATFORM_HINT=auto
TERMINAL=foot
EOF

echo "==> [NIRI] Minimal niri user config (only if missing)"
mkdir -p "$HOME/.config/niri"
if [[ ! -f "$HOME/.config/niri/config.kdl" ]]; then
    cat > "$HOME/.config/niri/config.kdl" <<'EOF'
// Minimal Niri config. See: https://github.com/YaLTeR/niri/wiki/Configuration:-Overview
// Default keys are available; add your own binds and startup items below.

spawn-at-startup "waybar"
spawn-at-startup "mako"

binds {
    Mod+Return { spawn "foot"; }
    Mod+D { spawn "fuzzel"; }
    Mod+Q { close-window; }
    Mod+Shift+E { quit; }

    // Screenshots
    Print { screenshot; }
    Shift+Print { screenshot-screen; }
    Mod+Print { screenshot-window; }
}
EOF
fi

echo "==> [NIRI] Foot terminal config"
mkdir -p "$HOME/.config/foot"
cat > "$HOME/.config/foot/foot.ini" <<'EOF'
[main]
font=JetBrains Mono:size=10
EOF

# Optional helpers (if present in this folder)
if [[ -f "$SCRIPT_DIR/.tmux.conf" ]]; then
    cp -fv "$SCRIPT_DIR/.tmux.conf" "$HOME/.tmux.conf"
fi
if [[ -f "$SCRIPT_DIR/fastfetch.jsonc" ]]; then
    mkdir -p "$HOME/.config/fastfetch"
    cp -fv "$SCRIPT_DIR/fastfetch.jsonc" "$HOME/.config/fastfetch/config.jsonc"
fi

echo "==> [NIRI] Done"
echo "Reboot, then log in to Niri via tuigreet."
echo "Customize: ~/.config/niri/config.kdl  ~/.config/waybar/  ~/.config/fuzzel/  ~/.config/mako/"
