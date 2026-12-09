# arch

Cài Arch Linux + niri (Wayland) + DankMaterialShell.

## Thứ tự chạy

1. `bash install.sh` — trong `arch-chroot`, sau `pacstrap`. Hỏi hostname, username, timeout GRUB, mật khẩu root/user. Đặt timezone, locale, sudo cho `wheel`, multilib, mkinitcpio, GRUB (theme tela), bật NetworkManager/timesyncd/fstrim.
2. `niri/install.sh` — sau khi reboot, đăng nhập user thường (có sudo, **không** chạy bằng root). Chạy lần lượt:
   - `1-base.sh`: dịch vụ lõi, ufw, fish, fcitx5, font.
   - `2-desktop.sh`: niri, DMS, greetd, GTK/Qt, foot, nemo, tmux.
   - `fix-nemo-terminal.sh`: vá nemo-terminal theo upstream (chạy lại sau `pacman -Syu` nếu bị ghi đè).
   - `3-work-apps.sh`: app làm việc, docker, zram, greeter `dux-greeter-bin` (AUR).
   - `4-config.sh`: zrok, git config, theme Layan, DNS, shell fish, cấu hình niri/DMS, hỏi GPU rồi **reboot**.
3. `bash scripts/apps.sh` — .NET SDK, npm global, Chrome, Teams (flatpak), agent CLI.

## Khác

- `sudo bash scripts/cleanup.sh` — dọn cache pacman/yay, gói mồ côi, journal cũ, `~/.cache`.
- `files/`: theme, cursor, Kvantum, zrok. `pictures/`: ảnh nền GRUB, icon.
