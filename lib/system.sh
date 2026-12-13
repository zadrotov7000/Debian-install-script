#!/usr/bin/env bash
# Hardware, kernel and system configuration.
repo_key() {
 local name=$1 url=$2 line=$3 t
 t=$(mktemp) || return 1
 fetch "$url" "$t" || { rm -f "$t"; return 1; }
 gpg --show-keys --with-fingerprint "$t" || return 1
 yesno "Trust this signing key for $name" || { rm -f "$t"; return 1; }
 sudo install -d /etc/apt/keyrings &&
 sudo gpg --batch --yes --dearmor -o "/etc/apt/keyrings/$name.gpg" "$t" &&
 sudo chmod 644 "/etc/apt/keyrings/$name.gpg" &&
 printf '%s\n' "$line" | sudo tee "/etc/apt/sources.list.d/$name.list" >/dev/null
 local rc=$?; rm -f "$t"; return "$rc"
}
kernel() {
 local f v=x64v1 flag ok=1 pkg
 case "$1" in
 stock) apt_i linux-image-amd64 linux-headers-amd64 ;;
 backports) apt_i -t trixie-backports linux-image-amd64 linux-headers-amd64 ;;
 liquorix) apt_i linux-image-amd64 linux-headers-amd64 && upstream https://liquorix.net/install-liquorix.sh sudo bash ;;
 xanmod-lts|xanmod-main)
  apt_i linux-image-amd64 linux-headers-amd64 || return 1
  f=$(awk '/^flags/ {print;exit}' /proc/cpuinfo)
  for flag in cx16 lahf_lm popcnt pni ssse3 sse4_1 sse4_2; do grep -qw "$flag" <<< "$f" || ok=0; done
  ((ok)) && v=x64v2
  if [[ $1 == xanmod-main && $v == x64v1 ]]; then manual 'CPU does not meet x86-64-v2 requirement'; return 1; fi
  repo_key xanmod https://dl.xanmod.org/archive.key 'deb [signed-by=/etc/apt/keyrings/xanmod.gpg] https://deb.xanmod.org trixie main' || return 1
  sudo apt-get update || return 1
  if [[ $1 == xanmod-lts ]]; then pkg="linux-xanmod-lts-$v"; else pkg="linux-xanmod-$v"; fi
  apt_i "$pkg" ;;
 esac
}
mesa() { apt_i libgl1-mesa-dri mesa-vulkan-drivers mesa-utils vulkan-tools libgl1-mesa-dri:i386 mesa-vulkan-drivers:i386; }
intel() { apt_i firmware-intel-graphics intel-media-va-driver && mesa; }
amd() { apt_i firmware-amd-graphics mesa-va-drivers && mesa; }
nvidia() {
 apt_i nvidia-detect dkms linux-headers-amd64 || return 1
 nvidia-detect || true
 echo 'Confirm the recommended driver and Secure Boot compatibility; stock kernel is recommended.'
 yesno 'Install Debian nvidia-driver' && apt_i nvidia-driver
}
gpu_auto() {
 local hw rc=0
 hw=$(lspci -nn | grep -Ei 'VGA|3D controller|Display controller') || return 1
 echo "$hw"
 if grep -qi '8086:' <<< "$hw"; then intel || rc=1; fi
 if grep -qi '1002:' <<< "$hw"; then amd || rc=1; fi
 if grep -qi '10de:' <<< "$hw"; then nvidia || rc=1; fi
 return "$rc"
}
microcode() {
 if grep -q GenuineIntel /proc/cpuinfo; then apt_i intel-microcode
 elif grep -q AuthenticAMD /proc/cpuinfo; then apt_i amd64-microcode
 else manual 'Unknown CPU vendor'; fi
}
wifi() {
 local hw; hw="$(lspci -nn; lsusb)"
 local -a p=()
 grep -Ei 'Network controller.*Intel|Wireless.*Intel' <<< "$hw" >/dev/null && p+=(firmware-iwlwifi)
 grep -Ei Realtek <<< "$hw" >/dev/null && p+=(firmware-realtek)
 grep -Ei Broadcom <<< "$hw" >/dev/null && p+=(firmware-brcm80211)
 grep -Ei 'MediaTek|Ralink' <<< "$hw" >/dev/null && p+=(firmware-mediatek)
 grep -Ei 'Qualcomm|Atheros' <<< "$hw" >/dev/null && p+=(firmware-atheros)
 ((${#p[@]})) || { echo 'No supported Wi-Fi vendor detected.'; return 1; }
 apt_i "${p[@]}"
}
zram() {
 local m=$1
 if dpkg-query -W -f='${db:Status-Abbrev}' systemd-zram-generator 2>/dev/null | grep -q '^ii'; then
  manual 'Existing systemd-zram-generator detected. Keeping its configuration.'; return 1
 fi
 apt_i zram-tools || return 1
 printf 'ALGO=zstd\nSIZE=%s\nPRIORITY=100\n' "$m" | sudo tee /etc/default/zramswap >/dev/null &&
 sudo systemctl enable zramswap.service || return 1
 echo 'ZRAM settings apply after reboot; existing active swap not stopped.'
}
disk_swap() {
 local gib=$1 free fs active path=/swapfile-debian-setup
 active=$(sudo swapon --noheadings --show=NAME) || return 1
 if grep -qE '^[[:space:]]*[^[:space:]]+' <<< "$active" && grep -qvE '^[[:space:]]*/dev/zram|^[[:space:]]* echo 'Existing disk swap kept.'; return 0; fi
 if awk '!/^#/ && $3=="swap" {found=1} END{exit !found}' /etc/fstab; then echo 'Existing fstab swap kept.'; return 0; fi
 [[ ! -e $path && ! -L $path ]] || { echo 'Existing path not overwritten.'; return 1; }
 fs=$(findmnt -no FSTYPE /)
 [[ $fs == ext4 || $fs == xfs ]] || { manual 'Swapfile supports ext4/XFS only'; return 1; }
 free=$(df --output=avail -B1G / | tail -1)
 ((free>=gib+3)) || { echo 'Not enough free space (3 GiB reserve).'; return 1; }
 sudo install -m 600 /dev/null "$path" &&
 sudo dd if=/dev/zero of="$path" bs=1M count=$((gib*1024)) status=progress &&
 sudo mkswap "$path" && sudo swapon -p 10 "$path" || return 1
 printf '%s none swap sw,pri=10 0 0\n' "$path" | sudo tee -a /etc/fstab >/dev/null
}
swap_sizes() {
 if ((RAM<=2)); then Z=1024; S=4
 elif ((RAM<=4)); then Z=2048; S=4
 elif ((RAM<=8)); then Z=4096; S=4
 elif ((RAM<=16)); then Z=4096; S=4
 else Z=8192; S=2; fi
}
trim() { sudo systemctl enable --now fstrim.timer; }
pipewire_setup() { apt_i pipewire-audio wireplumber; }
bluetooth_setup() { apt_i bluez blueman && sudo systemctl enable bluetooth.service; }
bootloader() {
 case "$1" in
 grub) if command -v update-grub >/dev/null; then sudo update-grub; else manual 'GRUB not installed: identify the correct disk and ESP first'; fi ;;
 systemd-boot|refind) manual "Migration to $1 requires manual review of the ESP and existing OS boot entries. No boot changes made." ;;
 esac
}
verify_system() {
 local rc=0 k
 if command -v dkms >/dev/null; then
  dkms status
  for k in /lib/modules/*; do
   [[ -d $k/build ]] || continue
   sudo dkms autoinstall -k "${k##*/}" || rc=1
  done
 fi
 sudo update-initramfs -u -k all || rc=1
 if command -v update-grub >/dev/null; then sudo update-grub || rc=1; fi
 return "$rc"
}
 <<< "$active"; then echo 'Existing disk swap kept.'; return 0; fi
 if awk '!/^#/ && $3=="swap" {found=1} END{exit !found}' /etc/fstab; then echo 'Existing fstab swap kept.'; return 0; fi
 [[ ! -e $path && ! -L $path ]] || { echo 'Existing path not overwritten.'; return 1; }
 fs=$(findmnt -no FSTYPE /)
 [[ $fs == ext4 || $fs == xfs ]] || { manual 'Swapfile supports ext4/XFS only'; return 1; }
 free=$(df --output=avail -B1G / | tail -1)
 ((free>=gib+3)) || { echo 'Not enough free space (3 GiB reserve).'; return 1; }
 sudo install -m 600 /dev/null "$path" &&
 sudo dd if=/dev/zero of="$path" bs=1M count=$((gib*1024)) status=progress &&
 sudo mkswap "$path" && sudo swapon -p 10 "$path" || return 1
 printf '%s none swap sw,pri=10 0 0\n' "$path" | sudo tee -a /etc/fstab >/dev/null
}
swap_sizes() {
 if ((RAM<=2)); then Z=1024; S=4
 elif ((RAM<=4)); then Z=2048; S=4
 elif ((RAM<=8)); then Z=4096; S=4
 elif ((RAM<=16)); then Z=4096; S=4
 else Z=8192; S=2; fi
}
trim() { sudo systemctl enable --now fstrim.timer; }
pipewire_setup() { apt_i pipewire-audio wireplumber; }
bluetooth_setup() { apt_i bluez blueman && sudo systemctl enable bluetooth.service; }
bootloader() {
 case "$1" in
 grub) if command -v update-grub >/dev/null; then sudo update-grub; else manual 'GRUB not installed: identify the correct disk and ESP first'; fi ;;
 systemd-boot|refind) manual "Migration to $1 requires manual review of the ESP and existing OS boot entries. No boot changes made." ;;
 esac
}
verify_system() {
 local rc=0 k
 if command -v dkms >/dev/null; then
  dkms status
  for k in /lib/modules/*; do
   [[ -d $k/build ]] || continue
   sudo dkms autoinstall -k "${k##*/}" || rc=1
  done
 fi
 sudo update-initramfs -u -k all || rc=1
 if command -v update-grub >/dev/null; then sudo update-grub || rc=1; fi
 return "$rc"
}
