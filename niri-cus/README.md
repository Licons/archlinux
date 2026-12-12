# Niri (custom, tối giản)

Script cài **Niri** (Wayland compositor) kèm các thành phần cần thiết để dùng ngay, theo kiểu tự ghép (không dùng full shell như Noctalia/DMS).

## Cài

```bash
bash niri-cus/install.sh
```

Chạy bằng user thường có `sudo` (không chạy root).

## Gồm những gì

- **Compositor:** `niri`, `xwayland-satellite`, portal GNOME/GTK
- **Bar / launcher / thông báo:** `waybar`, `fuzzel`, `mako`
- **Tiện ích Wayland:** `wl-clipboard`, `grim`+`slurp` (screenshot), `brightnessctl`, `playerctl`
- **Login:** `greetd` + `tuigreet` (chạy `niri-session`)
- **Cơ bản:** `foot`, `nemo`, PipeWire, NetworkManager, font

## Sau khi cài

```bash
sudo reboot
```

Đăng nhập phiên Niri từ tuigreet.

## Phím tắt (config tối giản mặc định)

- `Mod+Return` — terminal (foot)
- `Mod+D` — launcher (fuzzel)
- `Mod+Q` — đóng cửa sổ
- `Mod+Shift+E` — thoát Niri
- `Print` / `Shift+Print` / `Mod+Print` — chụp màn hình

## Tự tuỳ biến

- `~/.config/niri/config.kdl` — cấu hình Niri (phím, layout, autostart)
- `~/.config/waybar/` — thanh bar
- `~/.config/fuzzel/` — launcher
- `~/.config/mako/` — thông báo

Tham khảo: https://github.com/YaLTeR/niri/wiki/Configuration:-Overview
