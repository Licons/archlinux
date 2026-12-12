# Umbriel + Noctalia (full, không cần Niri)

Bộ cài **Umbriel** (Wayland compositor của Noctalia) + **Noctalia shell**. Đây là stack "full" của Noctalia nên **không cần Niri**.

## Lưu ý

- **Noctalia** là shell (bar/launcher/notification/lockscreen/...). Nó cần một compositor.
- **Umbriel** là compositor riêng của Noctalia (v1.0) — dùng combo này thì không cần Niri/Hyprland.
- Umbriel còn mới (v1.0), có thể còn rough edges. Nếu cần ổn định hơn, dùng `niri-noc/` (Niri + Noctalia).

## Cài

```bash
bash umbriel-noc/install.sh
```

Chạy bằng user thường có `sudo` (không chạy root).

## Gồm những gì

- **Compositor + shell:** `umbriel`, `noctalia` (repo `extra`)
- **Login:** `greetd` + `noctalia-greeter` (session Umbriel / `start-umbriel`)
- **Portal/cơ bản:** portal GTK, PipeWire, NetworkManager, foot, nemo, font
- **Config máy này:** `config.toml` (keybind + output + rule) được copy vào `~/.config/umbriel/config.toml`

## Sau khi cài

```bash
sudo reboot
```

Đăng nhập qua **noctalia-greeter** (chọn session Umbriel). Noctalia shell tự khởi động (autostart trong `config.toml`).

## Tùy biến

- `~/.config/umbriel/config.toml` — cấu hình compositor (autostart, layout, keybinds, output, rule; reload live). Kiểm tra: `umbriel config validate`
- Cấu hình Noctalia: `Mod+Comma` (Settings) hoặc `~/.config/noctalia/`
- Tên output/mode thật: `umbriel outputs` (rồi sửa mục `[output.*]` trong `config.toml`)

### Keybind chính (map từ niri/DMS máy này)

- `Mod+T`/`Mod+Return` terminal (foot), `Mod+B` Firefox, `Mod+E` Nemo
- `Mod+Space` launcher, `Mod+A` control center, `Mod+X` session menu, `Mod+Alt+L` lock, `Mod+V` clipboard, `Mod+Y` wallpaper
- `Mod+O`/`Mod+Tab` overview, `Mod+Q` đóng cửa sổ, `Mod+F` maximize, `Mod+Shift+F` fullscreen
- `Mod+1..9` workspace, `Mod+Shift+1..9` chuyển cửa sổ sang workspace
- Phím media/brightness dùng IPC Noctalia (có OSD, hoạt động khi lock)

Tham khảo: https://github.com/noctalia-dev/umbriel và https://docs.noctalia.dev/
