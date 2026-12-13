#!/usr/bin/env bash
# Debian Setup Manager / Debian 13
set -uo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DRY=0
case "${1:-}" in
 --dry-run) DRY=1 ;;
 --check)
  for f in "$ROOT/install.sh" "$ROOT"/lib/*.sh; do bash -n "$f" || exit 1; done
  python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$ROOT/lib/repos.py" || exit 1
  echo 'Syntax checks passed.'; exit 0 ;;
 --help|-h) echo 'Usage: bash install.sh [--dry-run | --check]'; exit 0 ;;
 '') ;;
 *) echo 'Unknown argument.' >&2; exit 2 ;;
esac
[[ -t 0 ]] || { echo 'Run in an interactive terminal.'; exit 2; }
((EUID!=0)) || { echo 'Run as a normal user, not root.'; exit 1; }
. /etc/os-release
[[ ${ID:-} == debian && ${VERSION_CODENAME:-} == trixie && $(dpkg --print-architecture) == amd64 ]] ||
 { echo 'Supported target: Debian 13 Trixie amd64.'; exit 1; }
for cmd in sudo python3; do
 command -v "$cmd" >/dev/null || { echo "Install $cmd and configure sudo access first (see README)."; exit 1; }
done
for f in "$ROOT"/lib/*.sh; do bash -n "$f" || { echo "Invalid installer module: $f" >&2; exit 1; }; done
source "$ROOT/lib/common.sh" || exit 1
source "$ROOT/lib/system.sh" || exit 1
source "$ROOT/lib/desktop.sh" || exit 1
source "$ROOT/lib/grub-theme.sh" || exit 1
header 'Your system. Your choice.'
echo 'Collecting choices before modifying the system.'
echo 'Existing filesystems, user files and boot partitions will not be reformatted.'
add 'Backup configuration' backup
add 'APT repositories + i386' repositories
add 'Base packages + Flatpak / Flathub' base
add 'Pacstall (upstream confirmation)' pac_setup
add 'Upgrade installed packages' system_update
while :; do
 choose 13 0 'Desktop, WM & login manager' '
 DESKTOP ENVIRONMENTS
 [1] KDE Plasma    [2] GNOME    [3] XFCE    [4] Budgie
 WINDOW MANAGERS
 [5] Niri    [6] Hyprland    [7] MangoWM    [8] Sway    [9] i3
 DISPLAY MANAGERS
 [10] SDDM    [11] GDM    [12] LightDM    [13] greetd + tuigreet'
 dm=0; count=0
 for n in "${pick[@]}"; do if ((n>=10)); then dm=$n; ((count+=1)); fi; done
 ((count<=1)) && break
 echo 'Only one display manager can be selected.'
done
desktop=("${pick[@]}"); wms=()
for n in "${desktop[@]}"; do
 case "$n" in
  1) add 'KDE Plasma' 'apt_i kde-plasma-desktop' ;;
  2) add 'GNOME' 'apt_i gnome-core' ;;
  3) add 'XFCE' 'apt_i xfce4 xfce4-goodies' ;;
  4) add 'Budgie' 'apt_i budgie-desktop' ;;
  5) wms+=(niri) ;; 6) wms+=(hyprland) ;; 7) wms+=(mango) ;;
  8) wms+=(sway) ;; 9) wms+=(i3) ;;
 esac
done
if ((${#wms[@]})); then add 'Shared WM dependencies' wm_base; fi
for w in "${wms[@]}"; do add "$w" "wm $w"; done
deyra_selected=0
for w in "${wms[@]}"; do
 sn=(); sa=()
 case "$w" in
  niri|hyprland|mango) if (( ! deyra_selected )); then sn+=('Deyra Shell'); sa+=(deyra); fi ;;
 esac
 if [[ $w != i3 ]]; then
  sn+=('Noctalia Shell' 'DankMaterialShell'); sa+=(noctalia dms)
 fi
 if [[ $w == hyprland ]]; then
  sn+=('Caelestia (manual review)' 'end-4 (manual review)'); sa+=(caelestia end4)
 fi
 if (( ! ${#sn[@]} )); then echo "$w: vanilla; no compatible ready-made shell in catalog."; continue; fi
 menu=
 for ((i=0;i<${#sn[@]};i++)); do printf -v line ' [%d] %s\n' "$((i+1))" "${sn[i]}"; menu+="$line"; done
 choose "${#sn[@]}" 1 "Shell for $w" "$menu"
 n=${pick[0]}
 if ((n)); then
  add "$w / ${sn[n-1]}" "shell_install $w ${sa[n-1]}"
  if [[ ${sa[n-1]} == deyra ]]; then deyra_selected=1; fi
 fi
done
case "$dm" in
 10) add 'SDDM' 'set_dm sddm'
 choose 6 1 'SDDM themes' '
 [1] SilentSDDM
 [2] Astronaut
 [3] Where is my SDDM
 [4] Catppuccin (release review)
 [5] Pixie
 [6] Asuka'
 case "${pick[0]}" in
 1) add 'SilentSDDM' 'sddm_theme silent https://github.com/uiriansan/SilentSDDM.git' ;;
 2) add 'Astronaut' 'sddm_theme astronaut https://github.com/Keyitdev/sddm-astronaut-theme.git' ;;
 3) add 'Where is my SDDM' 'sddm_theme where https://github.com/stepanzubkov/where-is-my-sddm-theme.git' ;;
 4) add 'Catppuccin' 'sddm_theme catppuccin https://github.com/catppuccin/sddm' ;;
 5) add 'Pixie' 'sddm_theme pixie https://github.com/xCaptaiN09/pixie-sddm.git' ;;
 6) add 'Asuka' 'sddm_theme asuka https://github.com/firma2021/asuka_sddm_theme.git' ;;
 esac ;;
 11) add 'GDM' 'set_dm gdm3' ;;
 12) add 'LightDM' 'set_dm lightdm'
 choose 6 1 'LightDM themes (manual compatibility review)' '
 [1] Shikai
 [2] Glorious
 [3] Evo
 [4] Aether
 [5] Litarvan
 [6] Corporate Glassmorphism'
 case "${pick[0]}" in
 1) add 'Shikai' 'lightdm_theme Shikai https://github.com/TheWisker/Shikai' ;;
 2) add 'Glorious' 'lightdm_theme Glorious https://github.com/eromatiya/lightdm-webkit2-theme-glorious' ;;
 3) add 'Evo' 'lightdm_theme Evo https://github.com/AlphaNecron/lightdm-evo' ;;
 4) add 'Aether' 'lightdm_theme Aether https://github.com/NoiSek/Aether' ;;
 5) add 'Litarvan' 'lightdm_theme Litarvan https://github.com/Litarvan/lightdm-webkit-theme-litarvan' ;;
 6) add 'Corporate Glassmorphism' 'lightdm_theme Corporate https://github.com/Awethon/lightdm-web-corporate-glassmorphism' ;;
 esac ;;
 13) add 'greetd + tuigreet' 'set_dm greetd' ;;
 0) echo 'No explicit display manager selected. DE package dependencies may still install one.' ;;
esac
choose 42 0 'Applications' '
 BROWSERS
 [1] Firefox               [2] Chromium
 [3] Brave                 [4] Google Chrome

 GAMING
 [5] Steam                 [6] Lutris
 [7] Heroic Games Launcher [8] PortProton
 [9] ProtonUp-Qt           [10] Sober
 [11] Eclipse

 DEVELOPMENT
 [12] VS Code              [13] VSCodium
 [14] Geany                [15] Neovim

 COMMUNICATION
 [16] Discord              [17] Vesktop
 [18] Telegram

 AUDIO & VIDEO
 [19] OBS Studio           [20] VLC
 [21] Spotify              [23] Kdenlive
 [31] Riffy (source pending)

 GRAPHICS & DESIGN
 [22] GIMP                 [32] Krita
 [33] Inkscape             [34] Blender

 SYSTEM UTILITIES
 [24] Fastfetch            [25] Btop
 [26] Flatseal             [27] Mission Center
 [28] GParted              [29] Synaptic

 OFFICE
 [30] LibreOffice

 FILE MANAGERS
 [35] Dolphin              [36] Nautilus
 [37] Thunar               [38] Nemo
 [39] PCManFM              [40] PCManFM-Qt
 [41] Caja                 [42] Ranger (terminal)'
for n in "${pick[@]}"; do
 case "$n" in
  1) add 'Firefox' 'apt_i firefox-esr' ;;
  2) add 'Chromium' 'apt_i chromium' ;;
  3) add 'Brave' 'flat com.brave.Browser' ;;
  4) add 'Google Chrome' 'flat com.google.Chrome' ;;
  5) add 'Steam' 'apt_i steam-installer' ;;
  6) add 'Lutris' 'apt_i lutris' ;;
  7) add 'Heroic Games Launcher' 'flat com.heroicgameslauncher.hgl' ;;
  8) add 'PortProton' 'flat ru.linux_gaming.PortProton' ;;
  9) add 'ProtonUp-Qt' 'flat net.davidotek.pupgui2' ;;
  10) add 'Sober' 'flat org.vinegarhq.Sober' ;;
  11) add 'Eclipse' 'flatpak install --user -y https://kuenec.github.io/Eclipse/io.github.kuenec.Eclipse.flatpakref' ;;
  12) add 'VS Code' 'flat com.visualstudio.code' ;;
  13) add 'VSCodium' 'flat com.vscodium.codium' ;;
  14) add 'Geany' 'apt_i geany' ;;
  15) add 'Neovim' 'apt_i neovim' ;;
  16) add 'Discord' 'flat com.discordapp.Discord' ;;
  17) add 'Vesktop' 'flat dev.vencord.Vesktop' ;;
  18) add 'Telegram' 'flat org.telegram.desktop' ;;
  19) add 'OBS Studio' 'flat com.obsproject.Studio' ;;
  20) add 'VLC' 'apt_i vlc' ;;
  21) add 'Spotify' 'flat com.spotify.Client' ;;
  22) add 'GIMP' 'apt_i gimp' ;;
  23) add 'Kdenlive' 'flat org.kde.kdenlive' ;;
  24) add 'Fastfetch' 'apt_i fastfetch' ;;
  25) add 'Btop' 'apt_i btop' ;;
  26) add 'Flatseal' 'flat com.github.tchx84.Flatseal' ;;
  27) add 'Mission Center' 'flat io.missioncenter.MissionCenter' ;;
  28) add 'GParted' 'apt_i gparted' ;;
  29) add 'Synaptic' 'apt_i synaptic' ;;
  30) add 'LibreOffice' 'apt_i libreoffice' ;;
  31) add 'Riffy (source pending)' 'manual '\''Exact Riffy Linux project has not been identified; no download attempted.'\''' ;;
  32) add 'Krita' 'apt_i krita' ;;
  33) add 'Inkscape' 'apt_i inkscape' ;;
  34) add 'Blender' 'apt_i blender' ;;
  35) add 'Dolphin' 'apt_i dolphin' ;;
  36) add 'Nautilus' 'apt_i nautilus' ;;
  37) add 'Thunar' 'apt_i thunar' ;;
  38) add 'Nemo' 'apt_i nemo' ;;
  39) add 'PCManFM' 'apt_i pcmanfm' ;;
  40) add 'PCManFM-Qt' 'apt_i pcmanfm-qt' ;;
  41) add 'Caja' 'apt_i caja' ;;
  42) add 'Ranger' 'apt_i ranger' ;;
 esac
done
choose 7 0 'Terminals' ' [1] Kitty
 [2] Ghostty
 [3] Alacritty
 [4] Foot
 [5] Konsole
 [6] WezTerm
 [7] Tilix'
for n in "${pick[@]}"; do
 case "$n" in
  1) add 'Kitty' 'apt_i kitty' ;;
  2) add 'Ghostty' 'apt_first ghostty || manual '\''https://ghostty.org/docs/install/binary'\''' ;;
  3) add 'Alacritty' 'apt_i alacritty' ;;
  4) add 'Foot' 'apt_i foot' ;;
  5) add 'Konsole' 'apt_i konsole' ;;
  6) add 'WezTerm' 'apt_first wezterm || flat org.wezfurlong.wezterm' ;;
  7) add 'Tilix' 'apt_i tilix' ;;
 esac
done
choose 5 0 'Kernels' ' [1] Debian Stock
 [2] Debian Backports
 [3] Liquorix
 [4] XanMod LTS
 [5] XanMod Mainline'
for n in "${pick[@]}"; do
 case "$n" in
  1) add 'Debian Stock' 'kernel stock' ;;
  2) add 'Debian Backports' 'kernel backports' ;;
  3) add 'Liquorix' 'kernel liquorix' ;;
  4) add 'XanMod LTS' 'kernel xanmod-lts' ;;
  5) add 'XanMod Mainline' 'kernel xanmod-main' ;;
 esac
done
choose 15 0 'Drivers & optimization' ' [1] Auto-detect graphics
 [2] Intel
 [3] AMD
 [4] NVIDIA
 [5] Mesa + Vulkan
 [6] ZRAM (auto size)
 [7] GameMode
 [8] MangoHud
 [9] Power Profiles
 [10] CPU microcode
 [11] PipeWire + WirePlumber
 [12] Bluetooth
 [13] Printer support
 [14] Wi-Fi firmware
 [15] SSD TRIM'
for n in "${pick[@]}"; do
 case "$n" in
  1) add 'Auto-detect graphics' 'gpu_auto' ;;
  2) add 'Intel' 'intel' ;;
  3) add 'AMD' 'amd' ;;
  4) add 'NVIDIA' 'nvidia' ;;
  5) add 'Mesa + Vulkan' 'mesa' ;;
  6) add 'ZRAM (auto size)' 'swap_sizes && zram "$Z"' ;;
  7) add 'GameMode' 'apt_i gamemode' ;;
  8) add 'MangoHud' 'apt_i mangohud' ;;
  9) add 'Power Profiles' 'apt_i power-profiles-daemon' ;;
  10) add 'CPU microcode' 'microcode' ;;
  11) add 'PipeWire + WirePlumber' 'pipewire_setup' ;;
  12) add 'Bluetooth' 'bluetooth_setup' ;;
  13) add 'Printer support' 'apt_i cups system-config-printer' ;;
  14) add 'Wi-Fi firmware' 'wifi' ;;
  15) add 'SSD TRIM' 'trim' ;;
 esac
done

choose 5 1 'Swap configuration' '
 [1] Auto (ZRAM + disk swap)
 [2] ZRAM only
 [3] Disk swapfile only
 [4] ZRAM + swapfile
 [5] Custom size'
swap_sizes
case "${pick[0]}" in
 1|4) add "ZRAM ($Z MiB)" "zram $Z"; add "Disk swap ($S GiB)" "disk_swap $S" ;;
 2) add "ZRAM ($Z MiB)" "zram $Z" ;;
 3) add "Disk swap ($S GiB)" "disk_swap $S" ;;
 5)
  while :; do
   read -r -p 'ZRAM MiB (0-65536, 0 to keep): ' cz || exit 1
   read -r -p 'Disk swap GiB (0-128, 0 to keep): ' cs || exit 1
   if [[ $cz =~ ^(0|[1-9][0-9]{0,4})$ && $cs =~ ^(0|[1-9][0-9]{0,2})$ ]] && ((cz<=65536 && cs<=128)); then break; fi
   echo 'Invalid size.'
  done
  if ((cz)); then add "ZRAM ($cz MiB)" "zram $cz"; fi
  if ((cs)); then add "Disk swap ($cs GiB)" "disk_swap $cs"; fi ;;
esac
choose 3 1 'Login shell' ' [1] Bash
 [2] Zsh
 [3] Fish'
for n in "${pick[@]}"; do
 case "$n" in
  1) add 'Bash' 'login_shell bash' ;;
  2) add 'Zsh' 'login_shell zsh' ;;
  3) add 'Fish' 'login_shell fish' ;;
 esac
done
choose 3 0 'Terminal customization' ' [1] Starship
 [2] Oh My Zsh
 [3] Fastfetch'
for n in "${pick[@]}"; do
 case "$n" in
  1) add 'Starship' 'starship_setup' ;;
  2) add 'Oh My Zsh' 'ohmyzsh' ;;
  3) add 'Fastfetch' 'apt_i fastfetch' ;;
 esac
done
choose 3 1 'Bootloader' ' [1] GRUB (refresh existing)
 [2] systemd-boot (manual review)
 [3] rEFInd (manual review)'
for n in "${pick[@]}"; do
 case "$n" in
  1) add 'GRUB (refresh existing)' 'bootloader grub' ;;
  2) add 'systemd-boot (manual review)' 'bootloader systemd-boot' ;;
  3) add 'rEFInd (manual review)' 'bootloader refind' ;;
 esac
done

if command -v update-grub >/dev/null && [[ -d /boot/grub ]]; then
 choose 10 1 'GRUB theme' '
 [1] Tela
 [2] Vimix
 [3] Stylish
 [4] WhiteSur
 [5] Catppuccin Latte
 [6] Catppuccin Frappe
 [7] Catppuccin Macchiato
 [8] Catppuccin Mocha
 [9] Minegrub
 [10] Fallout'
 case "${pick[0]}" in
  1) add 'GRUB / Tela' 'grub_theme tela' ;;
  2) add 'GRUB / Vimix' 'grub_theme vimix' ;;
  3) add 'GRUB / Stylish' 'grub_theme stylish' ;;
  4) add 'GRUB / WhiteSur' 'grub_theme whitesur' ;;
  5) add 'GRUB / Catppuccin Latte' 'grub_theme latte' ;;
  6) add 'GRUB / Catppuccin Frappe' 'grub_theme frappe' ;;
  7) add 'GRUB / Catppuccin Macchiato' 'grub_theme macchiato' ;;
  8) add 'GRUB / Catppuccin Mocha' 'grub_theme mocha' ;;
  9) add 'GRUB / Minegrub' 'grub_theme minegrub' ;;
 10) add 'GRUB / Fallout' 'grub_theme fallout' ;;
 esac
fi

add 'Verify initramfs, DKMS and existing GRUB' verify_system
header 'Review installation plan'
run_jobs
