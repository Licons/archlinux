#!/bin/bash
set -Eeuo pipefail

# root-luks.sh - bản LUKS của root.sh (chạy trên ISO live, bằng root).
#
# Layout:
#   p1  EFI (vfat)  -> mount tại /boot  (kernel/initramfs nằm NGOÀI LUKS
#                                        để GRUB không phải mở khoá)
#   p2  swap        -> mã hoá bằng khoá ngẫu nhiên mỗi lần boot (/dev/urandom)
#   p3  root        -> LUKS2 + ext4, mở khoá bằng passphrase/TPM
#
# Sau khi script chạy xong, trong arch-chroot hãy chạy install-luks.sh.

if [[ $EUID -ne 0 ]]; then
    echo "Please run as root!"
    exit 1
fi

# Input
read -rp "Your disk (e.g. sda, nvme0n1): " DISK_NAME
read -rp "Start partition number: " DISK_NUM
read -rp "Has Windows (y/n): " HAS_WIN

# Validate disk
if [[ ! -b "/dev/$DISK_NAME" ]]; then
    echo "Disk /dev/$DISK_NAME does not exist!"
    exit 1
fi

if [[ ! "$DISK_NUM" =~ ^[0-9]+$ ]]; then
    echo "Invalid partition number!"
    exit 1
fi

# Detect partition naming scheme
if [[ "$DISK_NAME" =~ [0-9]$ ]]; then
    PART_PREFIX="${DISK_NAME}p"
else
    PART_PREFIX="$DISK_NAME"
fi

partition() {
    echo "/dev/${PART_PREFIX}$1"
}

# Partition numbers
EFI_NUM=$DISK_NUM
SWAP_NUM=$((DISK_NUM + 1))
ROOT_NUM=$((DISK_NUM + 2))

EFI_PART=$(partition "$EFI_NUM")
SWAP_PART=$(partition "$SWAP_NUM")
ROOT_PART=$(partition "$ROOT_NUM")

# Windows EFI
WIN_DISK=""

case "$HAS_WIN" in
    y|Y)
        read -rp "Windows EFI partition (e.g. nvme0n1p1): " WIN_DISK

        if [[ ! -b "/dev/$WIN_DISK" ]]; then
            echo "Windows EFI partition does not exist!"
            exit 1
        fi
        ;;
    n|N)
        ;;
    *)
        echo "Invalid input!"
        exit 1
        ;;
esac

# Check partitions
for PART in "$EFI_PART" "$SWAP_PART" "$ROOT_PART"; do
    if [[ ! -b "$PART" ]]; then
        echo "Partition $PART does not exist!"
        exit 1
    fi
done

# Confirmation
echo
echo "========== INSTALL CONFIG (LUKS) =========="
echo "EFI  : $EFI_PART  -> /boot (không mã hoá)"
echo "SWAP : $SWAP_PART  -> cryptswap (khoá ngẫu nhiên mỗi boot)"
echo "ROOT : $ROOT_PART  -> LUKS2 + ext4"

if [[ -n "$WIN_DISK" ]]; then
    echo "WIN EFI: /dev/$WIN_DISK"
fi

echo "==========================================="
echo
read -rp "Continue? This will FORMAT partitions! (yes/no): " CONFIRM

if [[ "$CONFIRM" != "yes" ]]; then
    echo "Cancelled."
    exit 1
fi

# Dọn trạng thái từ lần chạy dở dang (nếu có) trước khi format.
# umount trước, rồi close mapping: nếu /mnt còn mount thì close sẽ báo busy.
umount -R /mnt 2>/dev/null || true
cryptsetup close cryptroot 2>/dev/null || true

# Format EFI
echo "[1/7] Formatting EFI..."
mkfs.fat -F32 "$EFI_PART"
# Xoá signature cũ trên swap/root: cryptsetup từ chối format đè lên LUKS cũ
# và live ISO có thể đang swapon swap (wipefs sẽ báo busy).
swapoff "$SWAP_PART" 2>/dev/null || true
wipefs -a "$SWAP_PART" || true
wipefs -a "$ROOT_PART" || true

# Encrypt root
echo "[2/7] Creating LUKS2 on $ROOT_PART..."
echo "    cryptsetup sẽ hỏi passphrase LUKS 2 lần (nhập + xác nhận)."
# -q: bỏ câu hỏi xác nhận trùng lặp của cryptsetup — script đã hỏi 'yes' ở trên.
#    (Gõ 'yes' thường ở prompt đó chính là nguyên nhân lỗi 'Operation aborted.')
# --verify-passphrase: vẫn bắt nhập passphrase 2 lần để tránh gõ sai.
cryptsetup luksFormat -q --verify-passphrase --type luks2 "$ROOT_PART"
# Cho TRIM đi qua LUKS để fstrim.timer dọn được / (lưu vào header LUKS2).
cryptsetup open --allow-discards --persistent "$ROOT_PART" cryptroot
mkfs.ext4 /dev/mapper/cryptroot

# Mount
echo "[3/7] Mounting..."
mount /dev/mapper/cryptroot /mnt
mount --mkdir "$EFI_PART" /mnt/boot

if [[ -n "$WIN_DISK" ]]; then
    mount --mkdir "/dev/$WIN_DISK" /mnt/win_efi
fi

# PARTUUID dùng cho cryptswap (mkswap mỗi boot làm UUID thường đổi).
SWAP_PARTUUID=$(blkid -s PARTUUID -o value "$SWAP_PART")
if [[ -z "$SWAP_PARTUUID" ]]; then
    echo "Không đọc được PARTUUID của $SWAP_PART; cần GPT (UEFI)." >&2
    exit 1
fi
LUKS_UUID=$(cryptsetup luksUUID "$ROOT_PART")

# Install base system
echo "[4/7] Installing base system..."
pacstrap -K /mnt \
    base base-devel \
    linux linux-firmware linux-headers \
    efibootmgr networkmanager \
    grub git sudo nano os-prober \
    cryptsetup tpm2-tools

# Generate fstab
echo "[5/7] Generating fstab + crypttab..."
genfstab -U /mnt > /mnt/etc/fstab

# tpm2-device=auto: trước khi enroll TPM thì systemd tự hỏi passphrase;
# sau khi chạy scripts/luks-tpm.sh thì mở khoá im lặng.
# cryptswap dùng PARTUUID vì mkswap mỗi boot làm đổi UUID thường.
install -m 600 /dev/null /mnt/etc/crypttab
cat > /mnt/etc/crypttab <<EOF
# <name>     <device>                                               <password>     <options>
cryptroot    UUID=$LUKS_UUID                                         none           luks,tpm2-device=auto,x-initrd.attach
cryptswap    PARTUUID=$SWAP_PARTUUID                                 /dev/urandom   swap,cipher=aes-xts-plain64,size=512
EOF

# crypttab 'swap' chỉ tạo + mkswap /dev/mapper/cryptswap; swapon vẫn cần fstab.
# Bỏ dòng swap cũ (nếu live ISO tự swapon) để không mount nhầm ổ chưa mã hoá.
sed -i '/[[:space:]]swap[[:space:]]/d' /mnt/etc/fstab
echo "/dev/mapper/cryptswap none swap defaults 0 0" >> /mnt/etc/fstab

# Enter installed system
echo "[6/7] Entering installed system..."
echo
echo "Arch Linux base (LUKS) completed!"
echo "Trong chroot, chạy: bash install-luks.sh"
echo

arch-chroot /mnt

# Cleanup
echo "[7/7] Installation shell exited."

umount -R /mnt || true
cryptsetup close cryptroot || true

echo "Done!"
