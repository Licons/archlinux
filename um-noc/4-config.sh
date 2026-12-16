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

# Config Umbriel (keybind/output/rule của máy này). Umbriel reload live khi file đổi.
# --backup=numbered: chạy lại không làm mất bản đang dùng (giữ thành *.~N~).
mkdir -p ~/.config/umbriel ~/.config/noctalia ~/Pictures/Icons ~/Pictures/Screenshots
cp -f --backup=numbered "$SCRIPT_DIR/config.toml" ~/.config/umbriel/config.toml

# Config mẫu của Noctalia (có thể chỉnh tiếp bằng GUI; GUI ghi đè vào
# ~/.local/state/noctalia/settings.toml và luôn thắng file này).
if compgen -G "$SCRIPT_DIR"/noctalia/*.toml > /dev/null; then
    cp -f --backup=numbered "$SCRIPT_DIR"/noctalia/*.toml ~/.config/noctalia/
fi

if compgen -G "$SCRIPT_DIR"/noctalia/palettes/*.json > /dev/null; then
    mkdir -p ~/.config/noctalia/palettes
    cp -f --backup=numbered "$SCRIPT_DIR"/noctalia/palettes/*.json ~/.config/noctalia/palettes/
fi

config_copy_icon "$SCRIPT_DIR"

config_gpu_tpm_reboot "$SCRIPT_DIR"
