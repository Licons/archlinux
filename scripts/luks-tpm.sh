#!/bin/bash
set -Eeuo pipefail

# Gắn TPM 2.0 vào LUKS root để tự mở khoá khi boot (Arch + mkinitcpio).
# Máy chạy 24/7, restart rồi remote vào: hỏi passphrase lúc boot là kẹt
# (initramfs chưa có mạng/Tailscale). Passphrase LUKS vẫn giữ làm dự phòng;
# script chỉ thêm một keyslot TPM, không xoá keyslot nào.
#
# Chạy sau khi đã cài và boot vào hệ thống, bằng user thường có sudo:
#   bash scripts/luks-tpm.sh
#
# PCR 7 (trạng thái Secure Boot): update kernel không ảnh hưởng;
# update BIOS, bật/tắt Secure Boot, reset TPM ⇒ lại hỏi passphrase.

[[ $EUID -eq 0 ]] && { echo "Run as normal user, not root."; exit 1; }

MKCONF=/etc/mkinitcpio.conf
CRYPTTAB=/etc/crypttab

# cp --backup=numbered file file báo "same file" nên tự đánh số trước.
backup_numbered() {
  local f=$1 n=1
  while sudo test -e "$f.~$n~"; do n=$((n+1)); done
  sudo cp -p "$f" "$f.~$n~"
}

echo "==> LUKS: TPM 2.0 tự mở khoá ổ khi boot"

if [[ ! -f "$MKCONF" ]]; then
  echo "Không thấy $MKCONF (không dùng mkinitcpio?); script này chỉ hỗ trợ mkinitcpio."
  exit 1
fi

# Tìm ổ LUKS chứa /, kể cả khi / nằm trên LVM bên trong LUKS.
ROOT_SRC=$(findmnt -nvo SOURCE /)
LUKS_DEV=$(lsblk -nslpo NAME,TYPE,FSTYPE "$ROOT_SRC" | awk '$3=="crypto_LUKS"{print $1; exit}')
MAP_NAME=$(lsblk -nslpo NAME,TYPE "$ROOT_SRC" | awk '$2=="crypt"{print $1; exit}')
MAP_NAME=${MAP_NAME##*/}

if [[ -z "$LUKS_DEV" ]]; then
  echo "/ không nằm trên LUKS; bỏ qua."
  exit 0
fi

if [[ -z "$MAP_NAME" ]]; then
  echo "Không xác định được tên mapping của $LUKS_DEV; không tự sửa crypttab." >&2
  exit 1
fi

if [[ ! -e /dev/tpmrm0 ]]; then
  echo "Không có TPM 2.0; boot vẫn hỏi passphrase LUKS."
  exit 0
fi

DUMP=$(sudo cryptsetup luksDump "$LUKS_DEV")
VERSION=$(awk '/^Version:/{print $2}' <<<"$DUMP")
if [[ "$VERSION" != "2" ]]; then
  echo "Ổ $LUKS_DEV là LUKS${VERSION:-?}; TPM token của systemd cần LUKS2."
  echo "Nâng cấp (backup trước): sudo cryptsetup convert --type luks2 $LUKS_DEV"
  exit 0
fi

echo "==> Cài cryptsetup + tpm2-tools"
sudo pacman -S --needed --noconfirm cryptsetup tpm2-tools

# Không pipe sang grep -q: grep thoát sớm ⇒ lệnh trước nhận SIGPIPE (141),
# pipefail coi cả dòng là lỗi. So khớp trên output đã đọc hết.
if [[ "$DUMP" != *systemd-tpm2* ]]; then
  echo "Nhập passphrase LUKS đang có để gắn TPM:"
  sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 "$LUKS_DEV"
else
  echo "TPM đã được gắn vào $LUKS_DEV; bỏ qua enroll."
fi

# --- initramfs ---------------------------------------------------------------
# TPM2 token chỉ dùng được với hook systemd + sd-encrypt. encrypt (busybox)
# không hỗ trợ token/crypttab nên đổi luôn nếu hệ thống còn dùng nó.
HOOKS_LINE=$(sudo sed -n 's/^HOOKS=//p' "$MKCONF" | tail -n1)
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
    keymap)             add_hook sd-vconsole ;;  # thay keymap + consolefont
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
  echo "==> Cập nhật HOOKS: ${NEW_HOOKS[*]}"
  backup_numbered "$MKCONF"
  sudo sed -i "s|^HOOKS=.*|HOOKS=(${NEW_HOOKS[*]})|" "$MKCONF"
else
  echo "HOOKS đã đúng (systemd + sd-encrypt)."
fi

# --- crypttab ----------------------------------------------------------------
# Thêm tpm2-device=auto + x-initrd.attach cho dòng ứng với ổ root để sd-encrypt
# copy dòng này vào initramfs. Dòng đã có thì chỉ bổ sung option còn thiếu.
[[ -e "$CRYPTTAB" ]] || sudo install -m 600 /dev/null "$CRYPTTAB"
LUKS_UUID=$(sudo cryptsetup luksUUID "$LUKS_DEV")
CRYPTTAB_NEW=$(mktemp)
sudo awk -v u="$LUKS_UUID" -v d="$LUKS_DEV" -v n="$MAP_NAME" 'BEGIN{OFS="\t"; found=0}
  $1 !~ /^#/ && (index($2,u) || $2==d) {
    if ($3 == "") $3 = "none"
    if ($4 !~ /tpm2-device=/) $4 = ($4 == "" ? "tpm2-device=auto" : $4 ",tpm2-device=auto")
    if ($4 !~ /x-initrd\.attach/) $4 = $4 ",x-initrd.attach"
    found=1
  }
  { print }
  END {
    if (!found) print n, "UUID=" u, "none", "tpm2-device=auto,x-initrd.attach"
  }' "$CRYPTTAB" > "$CRYPTTAB_NEW"

if ! sudo cmp -s "$CRYPTTAB_NEW" "$CRYPTTAB"; then
  sudo cp --backup=numbered "$CRYPTTAB_NEW" "$CRYPTTAB"
  sudo chmod 600 "$CRYPTTAB"
fi
rm -f "$CRYPTTAB_NEW"

# --- dựng lại initramfs + kiểm tra ------------------------------------------
echo "==> Dựng lại initramfs"
sudo mkinitcpio -P

HAS_TPM=0
for img in /boot/initramfs-*.img; do
  [[ -e "$img" ]] || continue
  LIST=$(sudo lsinitcpio "$img" 2>/dev/null || true)
  if [[ "$LIST" == *libcryptsetup-token-systemd-tpm2* || "$LIST" == *tpm_tis* || "$LIST" == *tpm_crb* ]]; then
    HAS_TPM=1
  fi
done
if [[ $HAS_TPM -eq 0 ]]; then
  echo "CẢNH BÁO: không thấy module/plugin TPM trong initramfs; boot có thể vẫn hỏi passphrase." >&2
  echo "Kiểm tra: sudo lsinitcpio /boot/initramfs-linux.img | grep -i tpm" >&2
  exit 1
fi

echo "Gắn TPM xong. Reboot thử ngay tại máy: phải vào thẳng greeter, không hỏi passphrase."
echo "Passphrase LUKS vẫn dùng được khi TPM không mở được (đổi BIOS/Secure Boot/reset TPM)."
