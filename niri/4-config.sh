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

# ~/.config/niri/dms/*.kdl do DMS sinh lại từ settings.json mỗi lần chạy ⇒ phải chép cả settings của DMS.
# --backup=numbered: chạy lại không làm mất bản đang dùng (giữ thành *.~N~).
mkdir -p ~/.config/niri ~/.config/dms ~/Pictures/Icons
cp -f --backup=numbered "$SCRIPT_DIR/config.kdl" ~/.config/niri/
# config.kdl spawn-at-startup script này: float cửa sổ họp của Teams.
install -Dm755 "$SCRIPT_DIR/teams-float.py" "$HOME/.local/bin/niri-teams-float"
cp -f --backup=numbered "$SCRIPT_DIR/dms/settings.json" "$SCRIPT_DIR/dms/plugin_settings.json" ~/.config/dms/
# Cài plugin DMS đúng commit trong lockfile; plugin đã có đúng bản thì bỏ qua.
dms plugins restore "$SCRIPT_DIR/dms/plugins.lock.json"
config_copy_icon "$SCRIPT_DIR"

config_gpu_tpm_reboot "$SCRIPT_DIR"
