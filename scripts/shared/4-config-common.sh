#!/usr/bin/env bash

echo "==> [BASE] Firewall defaults"
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow http
sudo ufw allow https
sudo ufw --force enable

echo "==> [BASE] Fish configuration"
mkdir -p "$HOME/.config/fish/functions"
cat > "$HOME/.config/fish/config.fish" <<'EOF'
# nemo-terminal không có biến môi trường riêng nên nhận diện qua tiến trình cha
if status is-interactive; and test (cat /proc/(string split ' ' -- (cat /proc/$fish_pid/stat))[4]/comm 2>/dev/null) != nemo
    fastfetch
end

set -g fish_greeting
set -gx PATH /usr/bin /usr/local/bin $HOME/.local/bin $HOME/.dotnet/tools $HOME/.opencode/bin
set -Ux SSL_CERT_DIR "$HOME/.aspnet/dev-certs/trust:/etc/ssl/certs"
set -x DOTNET_CLI_TELEMETRY_OPTOUT 1
set -x LC_ALL C.UTF-8
EOF

cat > "$HOME/.config/fish/functions/fish_prompt.fish" <<'EOF'
function fish_prompt
    set_color purple
    echo (pwd)
    set_color green
    echo -n '> '
    set_color normal
end
EOF

cat > "$HOME/.config/fish/functions/oufw.fish" <<'EOF'
function oufw
    xhost +SI:localuser:root
    gufw
    xhost -SI:localuser:root
end
EOF

echo "==> [BASE] Fcitx5"
mkdir -p "$HOME/.config/environment.d"
cat > "$HOME/.config/environment.d/50-fcitx5.conf" <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
INPUT_METHOD=fcitx
XMODIFIERS=@im=fcitx
SDL_IM_MODULE=fcitx
EOF

git lfs install --skip-repo

# ===========================

config_require_user() {
  [[ $EUID -eq 0 ]] && { echo "Run as normal user, not root."; exit 1; }
}

config_pam_gnome_keyring() {
  local pam=/etc/pam.d/greetd
  [[ -f $pam ]] || { echo "==> [BASE] Skip pam_gnome_keyring: $pam not found"; return 0; }
  if grep -q 'pam_gnome_keyring\.so' "$pam"; then
    echo "==> [BASE] pam_gnome_keyring already configured"
    return 0
  fi
  sudo cp -n "$pam" "${pam}.bak" 2>/dev/null || true
  sudo tee -a "$pam" >/dev/null <<'EOF'

# Tự động mở khoá keyring mặc định khi login (tránh hộp thoại mật khẩu)
auth       optional     pam_gnome_keyring.so
session    optional     pam_gnome_keyring.so
EOF
  echo "==> [BASE] Added pam_gnome_keyring to $pam"
}

config_pam_gnome_keyring

echo "==> [BASE] Done"

config_prompt_git() {
  read -p "Your git name: " GIT_NAME
  read -p "Your git email: " GIT_EMAIL
}

config_install_zrok() {
  local script_dir="$1"
  sudo tar -xzf "$script_dir/../files/zrok_1.1.4_linux_amd64.tar.gz" -C /usr/local/bin zrok
  sudo chmod +x /usr/local/bin/zrok
}

config_setup_git() {
  echo
  echo
  echo "##################################################"
  echo "###             CONFIGURE GIT                  ###"
  echo "##################################################"
  echo
  echo

  cat <<EOF > ~/.gitconfig
[user]
    name = $GIT_NAME
    email = $GIT_EMAIL
[credential]
    helper = store
[core]
    autocrlf = input
[filter "lfs"]
    smudge = git-lfs smudge -- %f
    process = git-lfs filter-process
    required = true
    clean = git-lfs clean -- %f
EOF

  # Không ghi đè: file có thể đã chứa token thật.
  [[ -e ~/.git-credentials ]] || cat <<EOF > ~/.git-credentials
https://Loyalstar:@dev.azure.com
https://licons:@github.com
EOF
}

config_dns() {
  sudo nmcli connection modify "Wired connection 1" \
    ipv4.ignore-auto-dns yes \
    ipv4.dns "1.1.1.1 1.0.0.1" \
    || echo "==> Skip DNS: no 'Wired connection 1' (wifi-only?)"  # set -e: không để mất bước theme/chsh/GPU/reboot phía sau
}

config_theme_and_shell() {
  local script_dir="$1"
  local icons_path="$HOME/.icons"
  local themes_path="$HOME/.themes"
  local kvantum_path="/usr/share/Kvantum"

  mkdir -p "$icons_path"
  tar -xvf "$script_dir/../files/Layan-white-cursors.tar.xz" -C "$icons_path"

  mkdir -p "$themes_path"
  tar -xvf "$script_dir/../files/Layan-Dark.tar.xz" -C "$themes_path"

  sudo mkdir -p "$kvantum_path"
  sudo tar -xvf "$script_dir/../files/Layan-Kvantum.tar.xz" -C "$kvantum_path"

  chsh -s /usr/bin/fish "$USER"
}

config_copy_icon() {
  local script_dir="$1"
  mkdir -p ~/Pictures/Icons
  # Logo launcher mặc định trỏ tới ~/Pictures/Icons/duck.png (đổi trong settings).
  if [[ -f "$script_dir/../pictures/duck.png" ]]; then
    cp -f "$script_dir/../pictures/duck.png" ~/Pictures/Icons/
  fi
}

config_gpu_tpm_reboot() {
  local script_dir="$1"
  read -p "GPU (n/nvidia | on/old-nvidia | i/intel | a/amd | v|virtualbox | o/others): " GPU

  case $GPU in
      n|nvidia)
          # nvidia-dkms đã bị bỏ khỏi repo; bản open chỉ hỗ trợ Turing (GTX 16xx/RTX 20) trở lên.
          sudo pacman -S --noconfirm --needed \
              nvidia-open-dkms nvidia-settings \
              nvidia-utils opencl-nvidia \
              lib32-nvidia-utils lib32-opencl-nvidia
          ;;
      on|old-nvidia)
          echo
          echo
          echo "##################################################"
          echo "###                SETUP YAY                   ###"
          echo "##################################################"
          echo
          echo

          rm -rf /tmp/yay
          git clone https://aur.archlinux.org/yay /tmp/yay
          (cd /tmp/yay && makepkg -si --noconfirm)

          echo
          echo
          echo "##################################################"
          echo "###              INSTALL NVIDIA                ###"
          echo "##################################################"
          echo
          echo

          yay -S --noconfirm \
              nvidia-580xx-dkms nvidia-580xx-settings \
              nvidia-580xx-utils opencl-nvidia-580xx \
              lib32-nvidia-580xx-utils lib32-opencl-nvidia-580xx
          ;;
      i|intel)
          # Compositor Wayland: xf86-video-* là driver X11, không dùng tới.
          sudo pacman -S --noconfirm --needed mesa vulkan-intel libva-intel-driver intel-media-driver
          ;;
      a|amd)
          sudo pacman -S --noconfirm --needed mesa vulkan-radeon
          ;;
      v|virtualbox)
          sudo pacman -S --noconfirm --needed virtualbox-guest-utils
          sudo systemctl enable vboxservice.service
          ;;
      *)
          echo "Nothing for you."
          ;;
  esac

  echo
  echo
  echo "##################################################"
  echo "###          LUKS: TPM AUTO-UNLOCK             ###"
  echo "##################################################"
  echo
  echo

  # Tự bỏ qua nếu / không nằm trên LUKS hoặc máy không có TPM 2.0.
  # Không để lỗi TPM chặn bước reboot: passphrase LUKS vẫn mở khoá được.
  if [[ -f "$script_dir/../scripts/luks-tpm.sh" ]]; then
      bash "$script_dir/../scripts/luks-tpm.sh" \
          || echo "==> Gắn TPM chưa xong; vẫn reboot bình thường (dùng passphrase LUKS)."
  else
      echo "Không thấy scripts/luks-tpm.sh; bỏ qua TPM."
  fi

  reboot
}
