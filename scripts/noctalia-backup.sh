#!/usr/bin/env bash
# Backup / restore cấu hình desktop: noctalia, umbriel (có keybinds), tmux, fish, fastfetch, foot, GTK/Qt, fcitx5...
# Dùng: noctalia-backup.sh backup [thư-mục-đích] | restore <file.tar.gz>
# Không backup: clipboard, notification_history*, plugin-cache, plugins/{sources,materialized} (tải lại được), weather/location.
set -euo pipefail
C="${XDG_CONFIG_HOME:-$HOME/.config}"
S="${XDG_STATE_HOME:-$HOME/.local/state}"
# đường dẫn tương đối so với $HOME
PATHS=(
  "${C#$HOME/}/noctalia"
  "${S#$HOME/}/noctalia/plugins/data"
  "${S#$HOME/}/noctalia/community-palettes"
  "${S#$HOME/}/noctalia/community-templates"
  "${S#$HOME/}/noctalia/recently_used.json"
)
for p in .tmux.conf .config/{umbriel,fish,fastfetch,foot,gtk-3.0,gtk-4.0,Kvantum,qt6ct,fcitx5,fcitx,nwg-look,xsettingsd,btop,environment.d,nemo,autostart,mimeapps.list} .local/share/nemo/actions .local/share/nemo/scripts .config/systemd/user; do
  PATHS+=("$p")
done

case "${1:-}" in
  backup)
    dir="${2:-$HOME/Backups}"; mkdir -p "$dir"
    out="$dir/noctalia-${HOSTNAME:-pc}-$(date +%Y%m%d-%H%M%S).tar.gz"
    existing=(); for p in "${PATHS[@]}"; do [ -e "$HOME/$p" ] && existing+=("$p"); done
    # lưu home nguồn để restore đổi path trong nội dung file
    m=$(mktemp); printf %s "$HOME" > "$m"
    tar -C "$HOME" -czf "$out" "${existing[@]}" -C "$(dirname "$m")" --transform "s|^$(basename "$m")\$|.backup-home|" "$(basename "$m")"; rm -f "$m"
    echo "OK: $out"; tar -tzf "$out" | grep -v '/$' | wc -l | xargs echo "files:" ;;
  restore)
    f="${2:?thiếu file .tar.gz}"; [ -f "$f" ] || { echo "không thấy $f" >&2; exit 1; }
    # lưu bản hiện tại trước khi ghi đè
    bash "$(readlink -f "${BASH_SOURCE[0]}")" backup "$HOME/Backups/pre-restore" >/dev/null
    tar -C "$HOME" -xzf "$f"
    # file backup chứa home máy gốc -> đổi sang $HOME hiện tại
    old=$(tar -xzOf "$f" .backup-home 2>/dev/null || true); rm -f "$HOME/.backup-home"
    if [ -n "$old" ] && [ "$old" != "$HOME" ]; then
      tar -tzf "$f" | grep -v '/$' | grep -vx '.backup-home' | sed "s|^|$HOME/|" | xargs -d '\n' grep -IlF "$old" 2>/dev/null \
        | xargs -r -d '\n' sed -i "s|$old|$HOME|g" || true
    fi
    echo "Đã restore từ $f (bản cũ ở ~/Backups/pre-restore). Reload shell: đăng nhập lại hoặc restart noctalia." ;;
  *) echo "Dùng: $0 backup [dir] | restore <file>" >&2; exit 1 ;;
esac
