
#!/bin/bash
set -Eeuo pipefail

# Check root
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
echo "========== INSTALL CONFIG =========="
echo "EFI  : $EFI_PART"
echo "SWAP : $SWAP_PART"
echo "ROOT : $ROOT_PART"

if [[ -n "$WIN_DISK" ]]; then
    echo "WIN EFI: /dev/$WIN_DISK"
fi

echo "===================================="
echo
read -rp "Continue? This will FORMAT partitions! (yes/no): " CONFIRM

if [[ "$CONFIRM" != "yes" ]]; then
    echo "Cancelled."
    exit 1
fi

# Format partitions
echo "[1/6] Formatting partitions..."

mkfs.fat -F32 "$EFI_PART"
mkswap "$SWAP_PART"
mkfs.ext4 "$ROOT_PART"

# Mount partitions
echo "[2/6] Mounting partitions..."

mount "$ROOT_PART" /mnt
mount --mkdir "$EFI_PART" /mnt/boot/efi

if [[ -n "$WIN_DISK" ]]; then
    mount --mkdir "/dev/$WIN_DISK" /mnt/win_efi
fi

swapon "$SWAP_PART"

# Install base system
echo "[3/6] Installing base system..."

pacstrap -K /mnt \
    base base-devel \
    linux linux-firmware linux-headers \
    efibootmgr networkmanager \
    grub git sudo nano os-prober

# Generate fstab
echo "[4/6] Generating fstab..."

genfstab -U /mnt >> /mnt/etc/fstab

# Enter installed system
echo "[5/6] Entering installed system..."

echo
echo "Arch Linux base installation completed!"
echo "Configure timezone, locale, hostname, user and GRUB inside chroot."
echo

lsblk -f
arch-chroot /mnt

# Cleanup
echo "[6/6] Installation shell exited."

swapoff "$SWAP_PART" || true
umount -R /mnt || true

echo "Done!"
