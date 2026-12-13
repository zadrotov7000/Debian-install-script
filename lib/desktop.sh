#!/usr/bin/env bash
# Catalog of upstream installers and desktop integrations.
dux_repo() {
 local name=dux-repo baseurl=https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_13/
 local keyurl=https://download.opensuse.org/repositories/home:duxlabs-dev:dux-repo/Debian_13/Release.key
 local file managed="/etc/apt/sources.list.d/$name.list"
 # Reuse an existing upstream source rather than creating duplicate Signed-By entries.
 for file in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
  [[ -f $file && $file != "$managed" ]] || continue
  if grep -Eq '^[[:space:]]*(deb[[:space:]]|URIs:[[:space:]]).*download\.opensuse\.org/repositories/home:/*duxlabs-dev:/*dux-repo/Debian_13/' "$file"; then
   if [[ -f $managed ]]; then
    echo "Duplicate Dux sources: $file and $managed. Review before continuing."
    return 1
   fi
   echo "Reusing existing Dux source: $file"
   sudo apt-get update --error-on=any
   return $?
  fi
 done
 # The official key URL uses the colon-only OBS path. The source URL uses slashes.
 # Restrict to amd64: this installer enables i386 for gaming, but Dux is native-only here.
 repo_key "$name" "$keyurl" "deb [arch=amd64 signed-by=/etc/apt/keyrings/$name.gpg] $baseurl /" || {
  echo 'Dux repository key setup failed or was declined.'; return 1;
 }
 sudo apt-get update --error-on=any || {
  echo 'APT index refresh failed. Check the errors above.'; return 1;
 }
}
wm() {
 case "$1" in
 niri) if command -v niri >/dev/null; then return 0; fi
  # Prefer binary packages; compilation is an explicit fallback.
  if apt_candidate niri && apt_i niri && command -v niri >/dev/null; then return 0; fi
  echo 'Trying the official Dux Labs binary package repository for Debian 13.'
  if dux_repo; then
   apt-cache policy niri niri-git
   if apt_candidate niri && apt_i niri && command -v niri >/dev/null; then return 0; fi
   if apt_candidate niri-git && yesno 'Try prebuilt Niri development package (niri-git) instead'; then
    if apt_i niri-git && command -v niri >/dev/null; then return 0; fi
   fi
  fi
  apt-cache policy niri niri-git
  echo 'No usable Niri binary installed. Review the APT errors above.'
  echo 'Pacstall may compile Niri from source and take a long time.'
  if command -v pacstall >/dev/null && yesno 'Fall back to building Niri with Pacstall'; then
   pacstall -I niri && command -v niri >/dev/null
  else
   manual 'Niri binary unavailable; Pacstall fallback skipped.'
  fi ;;
 hyprland) apt_i -t trixie-backports hyprland || apt_first hyprland ;;
 mango) if command -v mango >/dev/null; then return 0; fi
  apt_first mangowm mangowc || { dux_repo && apt_first mangowm mangowc; } ||
  manual 'No compatible Mango package found. Upstream: https://github.com/mangowm/mango/blob/main/docs/installation.md' ;;
 sway) apt_i sway ;;
 i3) apt_i i3 xorg ;;
 esac
}
wm_base() { apt_i xwayland xdg-desktop-portal xdg-desktop-portal-gtk polkitd dbus-user-session foot thunar network-manager; }
set_dm() {
 local p=$1
 if [[ $p == greetd ]]; then
  apt_i greetd && apt_first tuigreet greetd-tuigreet || return 1
  manual 'greetd installed. Review /etc/greetd/config.toml before switching the login manager.'; return 1
 fi
 printf '%s shared/default-x-display-manager select %s\n' "$p" "$p" | sudo debconf-set-selections || return 1
 apt_i "$p" && sudo dpkg-reconfigure -f noninteractive "$p"
}
# Fresh installs have not yet started a compositor session. Seed a full,
# version-compatible Niri config without starting the graphical session.
ensure_niri_config() (
 local target="${XDG_CONFIG_HOME:-$HOME/.config}/niri/config.kdl"
 local version tag candidate source
 command -v niri >/dev/null || return 1
 if [[ -s $target ]]; then return 0; fi
 if [[ -e $target || -L $target ]]; then
  manual "Existing empty or linked Niri config: $target; not overwriting."
  return 1
 fi
 mkdir -p -- "$(dirname -- "$target")" || return 1
 candidate=$(mktemp "$(dirname -- "$target")/.setup-default.XXXXXXXX") || return 1
 trap 'rm -f -- "$candidate"' EXIT
 # Prefer the distro's complete config, if provided.
 for source in /etc/niri/config.kdl /usr/share/doc/niri/default-config.kdl /usr/share/doc/niri/examples/config.kdl /usr/share/niri/default-config.kdl /usr/share/examples/niri/default-config.kdl; do
  [[ -s $source ]] || continue
  cp -- "$source" "$candidate" || continue
  if grep -Eq '^[[:space:]]*binds[[:space:]]*\{' "$candidate" &&
     grep -Eq '^[[:space:]]*input[[:space:]]*\{' "$candidate" &&
     niri validate --config "$candidate"; then
   chmod 644 "$candidate" && ln -- "$candidate" "$target" || return 1
   echo "Prepared Niri config from $source"
   return 0
  fi
 done
 version=$(niri --version) || return 1
 if [[ $version =~ ([0-9]+\.[0-9]+(\.[0-9]+)?) ]]; then
  tag="v${BASH_REMATCH[1]}"
 else
  manual "Cannot determine matching Niri release: $version"; return 1
 fi
 echo "Downloading official Niri $tag default config"
 fetch "https://raw.githubusercontent.com/niri-wm/niri/$tag/resources/default-config.kdl" "$candidate" || return 1
 grep -Eq '^[[:space:]]*binds[[:space:]]*\{' "$candidate" &&
 grep -Eq '^[[:space:]]*input[[:space:]]*\{' "$candidate" &&
 niri validate --config "$candidate" || {
  echo 'Default config failed validation; existing configuration untouched.'; return 1;
 }
 chmod 644 "$candidate" && ln -- "$candidate" "$target" || return 1
 echo "Prepared Niri config: $target"
)
deyra() {
 local t rc
 case "$1" in niri|hyprland|mango) ;; *) return 1 ;; esac
 if [[ $1 == niri ]]; then ensure_niri_config || return 1; fi
 t=$(mktemp -d) || return 1
 git clone --depth 1 https://github.com/zadrotov7000/Deyra-shell.git "$t/deyra" || return 1
 git -C "$t/deyra" rev-parse HEAD
 if ! yesno "Run Deyra Shell upstream installer for $1"; then rm -rf "$t"; return 1; fi
 (cd "$t/deyra" && bash install.sh --install-deps "--$1")
 rc=$?; rm -rf "$t"; return "$rc"
}
noctalia() {
 local t rc
 if apt_candidate noctalia; then apt_i noctalia; return $?; fi
 yesno 'Trust Noctalia official repository key package' || return 1
 t=$(mktemp -d) || return 1
 fetch https://pkg.noctalia.dev/deb/nickh-archive-keyring.deb "$t/key.deb" &&
 fetch https://pkg.noctalia.dev/deb/noctalia-trixie.sources "$t/noctalia.sources" &&
 sudo dpkg -i "$t/key.deb" &&
 sudo install -m 644 "$t/noctalia.sources" /etc/apt/sources.list.d/noctalia-trixie.sources &&
 sudo apt-get update && apt_i noctalia
 rc=$?; rm -rf "$t"; return "$rc"
}
dms() {
 local baseurl=https://download.opensuse.org/repositories/home:/duxlabs-dev:/dms/Debian_13/
 dux_repo &&
 repo_key dms "${baseurl}Release.key" "deb [signed-by=/etc/apt/keyrings/dms.gpg] $baseurl /" &&
 sudo apt-get update && apt_i dms || return 1
 echo 'Run dms setup in the selected compositor to configure its session.'
}
shell_install() {
 local w=$1 s=$2 exe=$1
 [[ $w != i3 ]] || return 1
 command -v "$exe" >/dev/null || { echo "Compositor $w is not installed."; return 1; }
 case "$s" in
 deyra) deyra "$w" ;;
 noctalia) noctalia && echo 'See https://docs.noctalia.dev/noctalia/getting-started/installation/ for compositor autostart.' ;;
 dms) dms ;;
 caelestia) manual 'Caelestia: https://github.com/caelestia-dots/caelestia (no verified Trixie installer)' ;;
 end4) manual 'end-4: https://github.com/end-4/dots-hyprland (no verified Trixie installer)' ;;
 esac
}
sddm_theme() {
 local id=$1 url=$2 t src name
 command -v sddm >/dev/null || return 1
 case "$id" in
 silent)
  t=$(mktemp -d) || return 1
  git clone --depth 1 "$url" "$t/theme" || return 1
  if ! yesno 'Run upstream SilentSDDM installer (may change login configuration)'; then rm -rf "$t"; return 1; fi
  (cd "$t/theme" && bash install.sh); local rc=$?; rm -rf "$t"; return "$rc" ;;
 catppuccin) manual "Release archive needed: $url/releases"; return 1 ;;
 esac
 apt_i qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-effects qml6-module-qtquick-virtualkeyboard qml6-module-qtmultimedia qml6-module-qt5compat-graphicaleffects libqt6svg6 libxcb-cursor0 || return 1
 t=$(mktemp -d) || return 1
 git clone --depth 1 "$url" "$t/theme" || return 1
 src=$(find "$t/theme" -maxdepth 4 -type f -name Main.qml -printf '%h\n' | head -n1)
 [[ -n $src && -f $src/metadata.desktop ]] || { manual "Theme layout requires review: $url"; rm -rf "$t"; return 1; }
 name="debian-setup-$id"
 [[ ! -e /usr/share/sddm/themes/$name ]] || { echo 'Theme already installed.'; rm -rf "$t"; return 0; }
 sudo install -d "/usr/share/sddm/themes/$name" &&
 sudo cp -a "$src/." "/usr/share/sddm/themes/$name/" || return 1
 if [[ -d $src/Fonts ]]; then
  sudo install -d "/usr/local/share/fonts/$name" &&
  sudo cp -a "$src/Fonts/." "/usr/local/share/fonts/$name/" &&
  sudo fc-cache -f || return 1
 fi
 rm -rf "$t"
 echo "Theme installed at /usr/share/sddm/themes/$name"
 echo "Test in a graphical session: sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/$name"
 echo "Existing login theme remains active until you confirm."
 if yesno 'Activate theme now (only if tested and trusted)'; then
  sudo install -d /etc/sddm.conf.d &&
  printf '[Theme]\nCurrent=%s\n' "$name" | sudo tee /etc/sddm.conf.d/90-debian-setup-theme.conf >/dev/null
 fi
}
lightdm_theme() {
 local id=$1 url=$2
 manual "$id requires a compatible Web Greeter build for Debian 13. Theme: $url ; Greeter: https://github.com/JezerM/web-greeter"
}
login_shell() {
 local sh=$1
 apt_i "$sh" || return 1
 local bin; bin=$(command -v "$sh") || return 1
 grep -Fxq "$bin" /etc/shells || return 1
 if yesno "Set $sh as your login shell"; then sudo chsh -s "$bin" "$USER"; fi
}
starship_setup() {
 apt_i starship || return 1
 echo 'Initialize Starship in the shell startup file; existing prompt settings preserved.'
}
ohmyzsh() {
 command -v zsh >/dev/null || apt_i zsh || return 1
 if [[ -e $HOME/.oh-my-zsh ]]; then echo 'Oh My Zsh already present.'; return 0; fi
 yesno 'Install Oh My Zsh without changing the existing zshrc' || return 1
 git clone --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"
 echo 'Oh My Zsh cloned; existing .zshrc unchanged.'
}
