# Niri + Noctalia (niri-noc)

Bản thay thế cho `niri-dms/`: giữ nguyên Niri nhưng dùng **Noctalia Shell v5** thay cho
DankMaterialShell (DMS).

## Khác biệt so với `niri-dms/`

| | `niri-dms/` (DMS) | `niri-noc/` (Noctalia) |
|---|---|---|
| Shell | `dms-shell` (AUR) | `noctalia` (repo `[extra]`) |
| Greeter | `dux-greeter-bin` (AUR) | `noctalia-greeter` (repo `[extra]`) |
| Cấu hình shell | `~/.config/dms/*.json` + `dms/plugins.lock.json` | `~/.config/noctalia/*.toml` |
| Khởi động shell | `systemctl --user add-wants niri.service dms` | `spawn-at-startup "noctalia"` trong `config.kdl` |
| Include trong niri | `include "dms/*.kdl"` | không cần |
| Polkit agent | DMS tự có | Noctalia tự có |

Noctalia đã lo bar, launcher, notification, lock screen, control center,
wallpaper, idle, âm lượng/độ sáng, wifi/bluetooth; nên **không** cài waybar,
mako/dunst, swaylock, swayidle, polkit-gnome.

## Thứ tự chạy

```bash
bash niri-noc/install.sh
```

Chạy sau khi đã cài Arch và đăng nhập user thường (có sudo, **không** chạy root).
Các phase:

1. `1-base.sh` — dịch vụ lõi, ufw, fish, fcitx5, font, sound theme, libheif.
2. `2-desktop.sh` — niri, noctalia, noctalia-greeter, portal, greetd, GTK/Qt, foot, nemo, tmux.
3. `fix-nemo-terminal.sh` — vá `nemo-terminal` theo upstream (chạy lại sau `pacman -Syu` nếu bị ghi đè).
4. `3-work-apps.sh` — app làm việc, docker, zram.
5. `4-config.sh` — zrok, git config, theme Layan, DNS, shell fish, cấu hình niri/Noctalia, gắn TPM cho LUKS (nếu có), hỏi GPU rồi **reboot**.

## Sau khi đăng nhập

- `Mod+Space` — launcher
- `Mod+S` — control center
- `Mod+Shift+Comma` — Settings
- Log Noctalia: `~/.cache/noctalia/noctalia.log`
- Kiểm tra config: `noctalia config validate`
- Cấu hình viết tay: `~/.config/noctalia/config.toml`
  (GUI ghi đè vào `~/.local/state/noctalia/settings.toml` và file đó thắng).

## Greeter

`2-desktop.sh` cài `greetd` + `noctalia-greeter`, sao lưu `/etc/greetd/config.toml`
cũ thành `.bak` rồi trỏ `[default_session].command` tới
`/usr/bin/noctalia-greeter-session`.

Giữ một TTY/root shell khi đổi display manager để phòng hờ.
