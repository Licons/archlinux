#!/usr/bin/env bash
# «Open in Terminal» của Nemo (gsettings org.cinnamon.desktop.default-applications.terminal exec).
# Nemo chạy lệnh này với thư mục làm việc = thư mục đang xem, không truyền tham số.
# foot.ini chạy `tmux new-session -A -s main` ⇒ mở thêm cửa sổ foot chỉ gắn lại session cũ, không cd.
# Vì vậy: session main đã có ⇒ mở tab (window tmux) mới ở thư mục này; nếu đang ở niri thì cố
# đưa cửa sổ foot đang gắn session lên trước. Chưa có session/client ⇒ mở foot.
set -u
SESSION=main
dir=${1:-$PWD}

if ! tmux has-session -t "=$SESSION" 2>/dev/null; then
  exec foot
fi

tmux new-window -t "=$SESSION:" -c "$dir"

# Client hoạt động gần nhất; cha của tiến trình tmux client là foot.
client_pid=$(tmux list-clients -t "=$SESSION" -F '#{client_activity} #{client_pid}' 2>/dev/null | sort -rn | awk 'NR==1{print $2}')
[[ -n $client_pid ]] || exec foot

# Niri-only: focus cửa sổ foot đang gắn session (bỏ qua nếu không phải niri / thiếu jq).
foot_pid=$(ps -o ppid= -p "$client_pid" 2>/dev/null | tr -d ' ')
if [[ -n $foot_pid ]] && command -v niri >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
  win=$(niri msg -j windows 2>/dev/null | jq -r --argjson p "$foot_pid" 'first(.[] | select(.pid == $p) | .id) // empty')
  [[ -n $win ]] && niri msg action focus-window --id "$win"
fi
exit 0
