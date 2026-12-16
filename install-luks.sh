#!/bin/bash
set -e

# install-luks.sh - bản LUKS của install.sh (chạy TRONG arch-chroot, bằng root).
# Dùng cùng root-luks.sh: /boot là ESP không mã hoá, / là LUKS2.
#
# Khác install.sh:
#   - HOOKS dùng systemd + sd-encrypt (encrypt của busybox không hỗ trợ TPM2).
#   - crypttab có cryptroot + cryptswap; sd-encrypt chép dòng x-initrd.attach
#     vào initramfs.
#   - GRUB cài vào /boot (ESP) nên không cần GRUB mở LUKS.

if [[ $EUID -ne 0 ]]; then
    echo "Please run as root (inside arch-chroot)!"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# cp --backup=numbered file file báo "same file" nên tự đánh số trước.
backup_numbered() {
    local f=$1 n=1
    while [[ -e "$f.~$n~" ]]; do n=$((n + 1)); done
    cp -p "$f" "$f.~$n~"
}

pacman -Syu --noconfirm --needed fish wget cryptsetup tpm2-tools

read -p "Your hostname: " HOST_NAME
read -p "Your username: " USER_NAME
read -p "Timeout for GRUB: " TIMEOUT_GRUB

echo
echo
echo "##################################################"
echo "###              SETUP TIMEZONE                ###"
echo "##################################################"
echo
echo

ln -sf /usr/share/zoneinfo/Asia/Ho_Chi_Minh /etc/localtime
timedatectl set-timezone Asia/Ho_Chi_Minh
timedatectl set-ntp true

echo
echo
echo "##################################################"
echo "###             CONFIGURE LOCALE               ###"
echo "##################################################"
echo
echo

echo "en_US.UTF-8 UTF-8" > /etc/locale.gen
locale-gen
echo "LANG=en_US.UTF-8" > /etc/locale.conf

echo
echo
echo "##################################################"
echo "###           CONFIGURE HOSTNAME               ###"
echo "##################################################"
echo
echo

echo "$HOST_NAME" > /etc/hostname
echo "127.0.0.1 $HOST_NAME" > /etc/hosts

echo
echo
echo "##################################################"
echo "###           PASSWORD FOR ROOT                ###"
echo "##################################################"
echo
echo

passwd root

echo
echo
echo "##################################################"
echo "###           PASSWORD FOR USER                ###"
echo "##################################################"
echo
echo

echo "==> Create and setup password for user: $USER_NAME"
useradd -mG wheel "$USER_NAME"
passwd $USER_NAME

echo
echo
echo "##################################################"
echo "###              SETUP WHEEL                   ###"
echo "##################################################"
echo
echo

sed -i -e 's|^# %wheel ALL=|%wheel ALL=|' /etc/sudoers
# EDITOR=nano visudo

echo
echo
echo "##################################################"
echo "###           CONFIGURE PACMAN                 ###"
echo "##################################################"
echo
echo

sed -i '/^\#\[multilib\]/{n;s/^#Include = \/etc\/pacman\.d\/mirrorlist/Include = \/etc\/pacman\.d\/mirrorlist/;s/^#//}' /etc/pacman.conf
sed -i 's/^#\[multilib\]/\[multilib\]/' /etc/pacman.conf

echo
echo
echo "##################################################"
echo "###         CONFIGURE LUKS / CRYPTTAB          ###"
echo "##################################################"
echo
echo

# Xác định ổ LUKS chứa / (trực tiếp hoặc qua LVM) để bổ sung crypttab nếu
# root-luks.sh chưa ghi, hoặc nếu cài bằng archinstall rồi chạy script này.
ROOT_SRC=$(findmnt -nvo SOURCE /)
LUKS_DEV=$(lsblk -nslpo NAME,TYPE,FSTYPE "$ROOT_SRC" | awk '$3=="crypto_LUKS"{print $1; exit}')
MAP_NAME=$(lsblk -nslpo NAME,TYPE "$ROOT_SRC" | awk '$2=="crypt"{print $1; exit}')
MAP_NAME=${MAP_NAME##*/}

if [[ -z "$LUKS_DEV" ]]; then
    echo "CẢNH BÁO: không thấy ổ LUKS dưới /." >&2
    echo "Đây là bản LUKS; máy không mã hoá hãy dùng install.sh." >&2
    exit 1
fi

if [[ -z "$MAP_NAME" ]]; then
    echo "Không xác định được tên mapping của $LUKS_DEV." >&2
    exit 1
fi

LUKS_UUID=$(cryptsetup luksUUID "$LUKS_DEV")
[[ -e /etc/crypttab ]] || install -m 600 /dev/null /etc/crypttab
CRYPTTAB_NEW=$(mktemp)
awk -v u="$LUKS_UUID" -v d="$LUKS_DEV" -v n="$MAP_NAME" 'BEGIN{OFS="\t"; found=0}
  $1 !~ /^#/ && (index($2,u) || $2==d) {
    if ($3 == "") $3 = "none"
    if ($4 !~ /tpm2-device=/) $4 = ($4 == "" ? "tpm2-device=auto" : $4 ",tpm2-device=auto")
    if ($4 !~ /x-initrd\.attach/) $4 = $4 ",x-initrd.attach"
    found=1
  }
  { print }
  END {
    if (!found) print n, "UUID=" u, "none", "tpm2-device=auto,x-initrd.attach"
  }' /etc/crypttab > "$CRYPTTAB_NEW"
if ! cmp -s "$CRYPTTAB_NEW" /etc/crypttab; then
  cp --backup=numbered "$CRYPTTAB_NEW" /etc/crypttab
  chmod 600 /etc/crypttab
fi
rm -f "$CRYPTTAB_NEW"

echo
echo
echo "##################################################"
echo "###         CONFIGURE MKINITCPIO               ###"
echo "##################################################"
echo
echo

echo "KEYMAP=us" > /etc/vconsole.conf

# systemd + sd-encrypt: TPM2 token chỉ hoạt động với bộ hook này.
# Giữ nguyên các hook khác (lvm2, btrfs...) và bỏ trùng.
HOOKS_LINE=$(sed -n 's/^HOOKS=//p' /etc/mkinitcpio.conf | tail -n1)
HOOKS=${HOOKS_LINE%%#*}
HOOKS=${HOOKS//[()]/}
HOOKS=${HOOKS//[\"\']/}
read -ra HOOKS_ARR <<<"$HOOKS"
HOOKS_CLEAN="${HOOKS_ARR[*]}"

NEW_HOOKS=()
add_hook() {
    local h
    for h in "${NEW_HOOKS[@]}"; do
        [[ "$h" == "$1" ]] && return 0
    done
    NEW_HOOKS+=("$1")
}

for h in $HOOKS; do
    case "$h" in
        encrypt|sd-encrypt) add_hook sd-encrypt ;;
        udev|systemd)       add_hook systemd ;;
        keymap)             add_hook sd-vconsole ;;
        consolefont)        ;;
        *)                  add_hook "$h" ;;
    esac
done

# Chèn hook sau một hook có sẵn, không có thì thêm cuối.
ensure_after() {
    local target=$1 after=$2 h inserted=0
    local -a out=()
    [[ " ${NEW_HOOKS[*]} " == *" $target "* ]] && return 0
    for h in "${NEW_HOOKS[@]}"; do
        out+=("$h")
        if [[ "$h" == "$after" ]]; then out+=("$target"); inserted=1; fi
    done
    [[ $inserted -eq 1 ]] || out+=("$target")
    NEW_HOOKS=("${out[@]}")
}

ensure_after systemd base
ensure_after sd-encrypt block

if [[ "${NEW_HOOKS[*]}" != "$HOOKS_CLEAN" ]]; then
    backup_numbered /etc/mkinitcpio.conf
    sed -i "s|^HOOKS=.*|HOOKS=(${NEW_HOOKS[*]})|" /etc/mkinitcpio.conf
fi

sed -i \
    -e "s|^PRESETS=('default' 'fallback')|PRESETS=('default')|" \
    -e 's|^fallback_image=|#fallback_image=|' \
    -e 's|^fallback_options=|#fallback_options=|' \
    /etc/mkinitcpio.d/linux.preset

rm -f /boot/initramfs-linux-fallback.img
mkinitcpio -P

# Token plugin do hook sd-encrypt thêm vào; thiếu thì TPM sẽ không mở khoá.
if [[ -e /boot/initramfs-linux.img ]]; then
    INITRD_LIST=$(lsinitcpio /boot/initramfs-linux.img 2>/dev/null || true)
    if [[ "$INITRD_LIST" != *libcryptsetup-token-systemd-tpm2* ]]; then
        echo "CẢNH BÁO: initramfs thiếu libcryptsetup-token-systemd-tpm2." >&2
        echo "Boot vẫn vào được bằng passphrase; kiểm tra lại HOOKS sd-encrypt." >&2
    fi
fi

echo
echo
echo "##################################################"
echo "###            CONFIGURE GRUB                  ###"
echo "##################################################"
echo
echo

# /boot là ESP (root-luks.sh mount như vậy) nên GRUB đọc kernel không cần LUKS.
grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=GRUB

echo
echo "==> Install theme for GRUB"
# LUKS: root (/) bị mã hoá nên GRUB (chạy trước lúc unlock) không đọc được /usr/share.
# Cài theme vào /boot/grub/themes (trên ESP, unencrypted) bằng -b.
rm -rf /tmp/grub2-themes
git clone https://github.com/vinceliuice/grub2-themes.git /tmp/grub2-themes
cd /tmp/grub2-themes
./install.sh -t tela -b
cd "$SCRIPT_DIR"

echo
echo "==> Update GRUB"

sed -i \
    -e "s|^GRUB_DEFAULT=.*|GRUB_DEFAULT=saved|" \
    -e "s|^GRUB_TIMEOUT=.*|GRUB_TIMEOUT=$TIMEOUT_GRUB|" \
    -e "s|^#GRUB_DISABLE_RECOVERY=.*|GRUB_DISABLE_RECOVERY=true|" \
    -e "s|^#GRUB_SAVEDEFAULT=.*|GRUB_SAVEDEFAULT=true|" \
    -e "s|^#GRUB_DISABLE_SUBMENU=.*|GRUB_DISABLE_SUBMENU=y|" \
    -e "s|^#GRUB_DISABLE_OS_PROBER=.*|GRUB_DISABLE_OS_PROBER=false|" \
    /etc/default/grub

wget -P /tmp https://raw.githubusercontent.com/Licons/archlinux/main/pictures/background.jpg
cp -fv /tmp/background.jpg /boot/grub/themes/tela/background.jpg
chmod -x /etc/grub.d/30_uefi-firmware
chmod -x /etc/grub.d/31_efi_bootnext
grub-mkconfig -o /boot/grub/grub.cfg

systemctl enable NetworkManager
systemctl enable systemd-timesyncd
systemctl enable fstrim.timer

# Tiện chạy lại sau khi boot nếu chưa dùng niri/4-config.sh.
if [[ -f "$SCRIPT_DIR/scripts/luks-tpm.sh" ]]; then
    install -Dm755 "$SCRIPT_DIR/scripts/luks-tpm.sh" /usr/local/bin/luks-tpm
fi

echo
echo "### Install ArchLinux (LUKS) completed!"
echo "### Sau khi reboot, gắn TPM (user thường, không sudo): luks-tpm"
