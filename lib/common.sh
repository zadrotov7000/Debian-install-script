#!/usr/bin/env bash
# Common runtime. Loaded by install.sh.
set -uo pipefail
export LC_ALL=C.UTF-8
# Debian's normal-user PATH may omit administrative commands.
export PATH="$PATH:/usr/sbin:/sbin"
STATE="$HOME/.local/state/debian-setup"
LOG="$STATE/$(date +%Y%m%d-%H%M%S).log"
RAM=$(awk '/MemTotal/ {printf "%d", ($2+1048575)/1048576}' /proc/meminfo)
CPU=$(awk -F: '/model name/ {sub(/^ +/,"",$2);print $2;exit}' /proc/cpuinfo)
R= G= Y= N=
if [[ -t 1 && -z ${NO_COLOR:-} ]]; then R=$'\e[38;2;215;10;83m'; G=$'\e[32m'; Y=$'\e[33m'; N=$'\e[0m'; fi
declare -a labels=() jobs=() failed=()
add() { labels+=("$1"); jobs+=("$2"); }
header() {
 printf '\n%s╭────────────────────────────────────────────────────────╮\n│ DEBIAN SETUP  ·  %s\n│ by zadrotov7000\n╰────────────────────────────────────────────────────────╯%s\n' "$R" "$1" "$N"
 printf '  Debian 13 · amd64 · %s GiB RAM · %s\n\n' "$RAM" "$CPU"
}
choose() {
 local max=$1 single=$2 title=$3 menu=$4 input n valid
 while :; do
  header "$title"; printf '%s\n [0] Skip / keep current\n' "$menu"
  read -r -p ' Select options: ' input || exit 1
  read -ra pick <<< "${input:-0}"
  local -A seen=()
  valid=1
  for n in "${pick[@]}"; do
   if [[ ! $n =~ ^(0|[1-9][0-9]?)$ ]] || ((n>max)); then valid=0; break; fi
   seen[$n]=1
  done
  if ((valid)) && (( ${#seen[@]} > 0 )) && ! { [[ -n ${seen[0]+x} ]] && ((${#seen[@]}>1)); } && ! { ((single && ${#seen[@]}>1)); }; then
   pick=()
   for ((n=0;n<=max;n++)); do [[ -n ${seen[$n]+x} ]] && pick+=("$n"); done
   return 0
  fi
  echo 'Invalid selection.'
 done
}
yesno() { local a; read -r -p "$1 [y/N]: " a || return 1; [[ $a == y || $a == Y || $a == yes ]]; }
apt_i() {
 local preview; preview=$(sudo apt-get -s install "$@" 2>&1) || { echo "$preview"; return 1; }
 if grep -q '^Remv ' <<< "$preview"; then echo "$preview"; echo 'Refusing package removals.'; return 1; fi
 sudo apt-get install -y --no-remove "$@"
}
apt_candidate() { apt-cache policy "$1" | awk '/^[[:space:]]*Candidate:/ {if ($2 != "(none)" && NF >= 2) found=1} END {exit !found}'; }
apt_first() { local p; for p in "$@"; do if apt_candidate "$p"; then apt_i "$p"; return $?; fi; done; return 1; }
flat() { flatpak remote-info --user flathub "$1" >/dev/null && flatpak install --user -y flathub "$1"; }
pac() { command -v pacstall >/dev/null && yesno "Install community package $1 via Pacstall" && pacstall -I "$1"; }
manual() { echo "Manual review required: $*"; return 1; }
fetch() { curl --fail --location --proto '=https' --tlsv1.2 --retry 2 -o "$2" "$1"; }
upstream() {
 local url=$1 t rc; shift
 t=$(mktemp) || return 1
 fetch "$url" "$t" || { rm -f "$t"; return 1; }
 echo "Upstream executable: $url"
 if yesno 'Inspect script first'; then less "$t"; fi
 if ! yesno 'Trust and execute this upstream installer'; then rm -f "$t"; return 1; fi
 "$@" "$t"; rc=$?; rm -f "$t"; return "$rc"
}
backup() {
 local b="/var/backups/debian-setup/$(date +%Y%m%d-%H%M%S)" p
 sudo install -d -m 700 "$b" || return 1
 for p in /etc/apt /etc/fstab /etc/default/grub /etc/default/grub.d /etc/default/zramswap /etc/sddm.conf /etc/sddm.conf.d /etc/lightdm /etc/greetd /etc/X11/default-display-manager; do
  if [[ -e $p ]]; then sudo cp -a --parents "$p" "$b" || return 1; fi
 done
 if [[ -d $HOME/.config ]]; then
  mkdir -m 700 "$STATE/config-backup-$(basename "$b")" &&
  cp -a "$HOME/.config" "$STATE/config-backup-$(basename "$b")/" || return 1
 fi
 echo "System backup: $b"
}
repositories() {
 # Preserve existing sources. Extend official Trixie entries and add missing suites.
 sudo python3 "$ROOT/lib/repos.py" && sudo dpkg --add-architecture i386 && sudo apt-get update
}
base() {
 apt_i ca-certificates curl wget git gpg less flatpak pciutils usbutils dbus-user-session || return 1
 flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
}
pac_setup() { command -v pacstall >/dev/null || upstream https://pacstall.dev/q/install sudo bash; }
system_update() { sudo apt-get upgrade -y --no-remove; }
# Preserve stdin, stdout and stderr as terminal streams for editors, debconf
# and upstream installers. A tee pipeline breaks terminal detection.
run_terminal_job() {
 local saved='' rc
 if [[ -t 0 ]]; then saved=$(stty -g <&0 2>/dev/null) || saved=''; fi
 if (eval "$1"); then rc=0; else rc=$?; fi
 if [[ -n $saved ]]; then stty "$saved" <&0 2>/dev/null || true; fi
 return "$rc"
}
run_jobs() {
 local i total=${#jobs[@]} pct bar j rc
 mkdir -p "$STATE" || return 1
 for ((i=0;i<total;i++)); do printf '  %2d. %s\n' "$((i+1))" "${labels[i]}"; done
 ((DRY)) && { echo 'Dry run: no packages or system settings changed.'; return 0; }
 yesno 'Start installation' || return 0
 sudo -v || return 1
 for ((i=0;i<total;i++)); do
  pct=$((i*100/total)); bar=
  for ((j=0;j<20;j++)); do if ((j<pct/5)); then bar+=█; else bar+=░; fi; done
  printf '\n%s[%s] %d%%  %s%s\n' "$R" "$bar" "$pct" "${labels[i]}" "$N"
  # Job strings come only from the fixed menu catalog, never from free-form input.
  printf '%s START %s\n' "$(date -Is)" "${labels[i]}" >> "$LOG"
  if run_terminal_job "${jobs[i]}"; then rc=0; else rc=$?; fi
  printf '%s EXIT %d %s\n' "$(date -Is)" "$rc" "${labels[i]}" >> "$LOG"
  if ((rc)); then
   failed+=("${labels[i]}"); printf '%s! Failed or deferred%s\n' "$Y" "$N"
   if ((i<3)); then echo 'Critical setup failed. Stopping.'; break; fi
  else printf '%s✓ Completed%s\n' "$G" "$N"; fi
 done
 if ((${#failed[@]})); then printf '\nFailed/deferred:\n'; printf ' - %s\n' "${failed[@]}"; echo "Log: $LOG"; return 1; fi
 echo "Completed. Log: $LOG"
}
