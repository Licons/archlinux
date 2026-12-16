# arch

Cài Arch Linux + niri (Wayland) + một trong ba bộ shell: `niri-dms/` (Niri + DankMaterialShell), `niri-noc/` (Niri + Noctalia), hoặc `um-noc/` (Umbriel + Noctalia, không cần Niri — setup hiện tại).

## Chọn bộ cài

| | Không mã hoá | Có mã hoá (LUKS2) |
|---|---|---|
| Trên ISO live (root) | `root.sh` | `root-luks.sh` |
| Trong `arch-chroot` | `install.sh` | `install-luks.sh` |

`root-luks.sh` tạo LUKS2 cho `/`, swap mã hoá bằng khoá ngẫu nhiên mỗi lần boot, và để `/boot` là ESP **không mã hoá** — nhờ vậy GRUB không phải mở LUKS và TPM có thể mở khoá `/` im lặng.

## Thứ tự chạy

1. Trên ISO live (root): `bash root.sh` hoặc `bash root-luks.sh`.
   Script partition, format, `pacstrap` rồi vào `arch-chroot`. Hỏi disk, số partition bắt đầu, có Windows không.
   `root-luks.sh` hỏi passphrase LUKS **2 lần** (nhập + xác nhận), không cần gõ `YES` in hoa.
   Nếu lần chạy trước bị dở dang, script tự `umount /mnt` + đóng `cryptroot` rồi làm lại.
2. Trong `arch-chroot`: `bash install.sh` hoặc `bash install-luks.sh`.
   Hỏi hostname, username, timeout GRUB, mật khẩu root/user. Đặt timezone, locale, sudo cho `wheel`, multilib, mkinitcpio, GRUB (theme tela), bật NetworkManager/timesyncd/fstrim.
3. Sau khi reboot, đăng nhập user thường (có sudo, **không** chạy bằng root) và chạy một trong ba bộ:
   - `um-noc/install.sh` — Umbriel + Noctalia (full, không cần Niri; setup hiện tại), xem `um-noc/README.md`.
   - `niri-noc/install.sh` — Niri + Noctalia, xem `niri-noc/README.md`.
   - `niri-dms/install.sh` — Niri + DankMaterialShell (bản DMS).
   Cùng thứ tự phase:
   - `1-base.sh`: dịch vụ lõi, ufw, fish, fcitx5, font.
   - `2-desktop.sh`: compositor + shell, greetd, GTK/Qt, foot, nemo, tmux.
   - `fix-nemo-terminal.sh`: vá nemo-terminal theo upstream (chạy lại sau `pacman -Syu` nếu bị ghi đè).
   - `3-work-apps.sh`: app làm việc, docker, zram.
   - `4-config.sh`: zrok, git config, theme Layan, DNS, shell fish, cấu hình compositor/shell, gắn TPM cho LUKS, hỏi GPU rồi **reboot**.
4. `bash scripts/apps.sh` — .NET SDK, npm global, Chrome, Teams (flatpak), agent CLI.

## LUKS + TPM

- `root-luks.sh` ghi `/etc/crypttab`:
  - `cryptroot` — LUKS2, `tpm2-device=auto,x-initrd.attach`.
  - `cryptswap` — plain dm-crypt với `/dev/urandom`, format lại mỗi boot (không hỗ trợ hibernation).
- `install-luks.sh` đổi `HOOKS` sang `systemd` + `sd-encrypt` (busybox `encrypt` không hỗ trợ TPM2), cài GRUB vào `/boot` (ESP).
- Lần boot đầu vẫn hỏi passphrase vì chưa có token TPM. Sau khi vào hệ thống:
  - `um-noc/4-config.sh` / `niri-noc/4-config.sh` / `niri-dms/4-config.sh` tự chạy `scripts/luks-tpm.sh` trước khi reboot.
  - Hoặc chạy tay bằng user thường (script tự gọi sudo): `luks-tpm` (được `install-luks.sh` cài sẵn) hoặc `bash scripts/luks-tpm.sh`.
- Script gắn TPM2 vào PCR 7 và giữ nguyên passphrase làm dự phòng. Đổi BIOS/bật-tắt Secure Boot/reset TPM sẽ phải nhập passphrase lại rồi enroll lại.
- Máy không LUKS hoặc không có `/dev/tpmrm0`: script tự bỏ qua.

## Khác

- `sudo bash scripts/cleanup.sh` — dọn cache pacman/yay, gói mồ côi, journal cũ, `~/.cache`.
- `files/`: theme, cursor, Kvantum, zrok. `pictures/`: ảnh nền GRUB, icon.

## Máy ảo

niri **bắt buộc có GL/EGL + GBM phần cứng** — nó từ chối renderer phần mềm (llvmpipe). Vì vậy VM không có 3D thật sẽ đen màn hình hoặc crash khi login.

- **QEMU/KVM (khuyến nghị)**: dùng `virtio-vga-gl` / `virtio-gpu-gl-pci` + `-display gtk,gl=on` (VirGL). Trong virt-manager: Video = **Virtio**, bật **3D acceleration**. Chọn GPU `o` trong `4-config.sh` (không cần driver riêng, `mesa` đã là dependency của niri).
  - Mạng QEMU CLI: `-nic user,model=virtio-net-pci` → guest tự nhận DHCP `10.0.2.15`, gateway `10.0.2.2`, DNS `10.0.2.3`.
    Nếu dùng `-netdev user,id=n0` thì **phải** thêm `-device virtio-net-pci,netdev=n0`; thiếu `-device` là guest không có card mạng.
  - virt-manager: dùng network **default (NAT)**; nếu chưa có thì `sudo virsh net-start default && sudo virsh net-autostart default` (network không autostart sau reboot host là nguyên nhân phổ biến nhất của "không DHCP được").
  - Guest không có mạng: `Ctrl+Alt+F3` → `ip -br a`, `nmcli device status`, `sudo journalctl -u NetworkManager -b | tail -50`.
    Không thấy interface = thiếu `-device`/network; có interface mà `disconnected` thì `sudo nmcli device connect <if>`.
    Fallback tĩnh cho user-mode NAT: `sudo nmcli con add type ethernet ifname <if> con-name qemu-nat ipv4.method manual ipv4.addresses 10.0.2.15/24 ipv4.gateway 10.0.2.2 ipv4.dns 10.0.2.3 && sudo nmcli con up qemu-nat`.
  - TPM 2.0 (swtpm): thêm vào XML VM rồi tắt/bật lại VM:
    ```xml
    <tpm model='tpm-crb'>
      <backend type='emulator' version='2.0'/>
    </tpm>
    ```
- **VirtualBox**: chỉ hợp với **VMSVGA + 3D Acceleration** (VRAM ≥ 256 MB). `VBoxSVGA` không có GL đúng → niri không render được, dễ treo/tắt VM. Nếu VMSVGA+3D vẫn đen/abort:
  - kiểm tra `Logs/VBox.log` trên host tìm `Guru Meditation`, `VERR_`, `aborted`;
  - cập nhật VirtualBox host và guest additions cùng phiên bản;
  - thử kernel `linux-lts` trong guest (vmwgfx ổn định hơn với kernel mới);
  - 3D trên Linux guest của VirtualBox vốn kém ổn định với Wayland — nên chuyển sang QEMU/KVM.
- Vẫn lỗi: `Ctrl+Alt+F3` để vào TTY, xem `journalctl -b -u greetd`, `journalctl -b --grep='niri|noctalia|drm|egl'`.
- VM tắt ngay khi login thường là **VirtualBox abort do đường GL**, không phải lỗi script cài.
