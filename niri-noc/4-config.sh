#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../scripts/shared/4-config-common.sh
source "$SCRIPT_DIR/../scripts/shared/4-config-common.sh"

config_prompt_git
config_install_zrok "$SCRIPT_DIR"
config_setup_git
config_dns
config_theme_and_shell "$SCRIPT_DIR"

# Noctalia đọc mọi *.toml trong ~/.config/noctalia/ (merge alphabetically).
# --backup=numbered: chạy lại không làm mất bản đang dùng (giữ thành *.~N~).
mkdir -p ~/.config/niri ~/.config/noctalia ~/Pictures/Icons
cp -f --backup=numbered "$SCRIPT_DIR/config.kdl" ~/.config/niri/
# config.kdl spawn-at-startup script này: float cửa sổ họp của Teams.
install -Dm755 "$SCRIPT_DIR/teams-float.py" "$HOME/.local/bin/niri-teams-float"
# Config mẫu của Noctalia (có thể chỉnh tiếp bằng GUI; GUI ghi đè vào
# ~/.local/state/noctalia/settings.toml và luôn thắng file này).
cp -f --backup=numbered "$SCRIPT_DIR"/noctalia/*.toml ~/.config/noctalia/

if compgen -G "$SCRIPT_DIR"/noctalia/palettes/*.json > /dev/null; then
    mkdir -p ~/.config/noctalia/palettes
    cp -f --backup=numbered "$SCRIPT_DIR"/noctalia/palettes/*.json ~/.config/noctalia/palettes/
fi
config_copy_icon "$SCRIPT_DIR"

config_gpu_tpm_reboot "$SCRIPT_DIR"
