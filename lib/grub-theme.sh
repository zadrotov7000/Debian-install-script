#!/usr/bin/env bash
# Install visual assets only; never reinstall GRUB or modify its boot entries.
grub_theme() (
 local id=$1 url src t dest cfg old rc=0
 command -v update-grub >/dev/null && command -v grub-script-check >/dev/null &&
 [[ -d /boot/grub && -f /etc/default/grub ]] || { manual 'Existing GRUB installation required'; return 1; }
 case "$id" in
  tela|vimix|stylish|whitesur) url=https://github.com/vinceliuice/grub2-themes.git ;;
  latte|frappe|macchiato|mocha) url=https://github.com/catppuccin/grub.git ;;
  minegrub) url=https://github.com/Lxtharia/minegrub-theme.git ;;
  fallout) url=https://github.com/shvchk/fallout-grub-theme.git ;;
  *) return 2 ;;
 esac
 t=$(mktemp -d) || return 1
 trap 'rm -rf -- "$t"' EXIT
 git clone --depth 1 "$url" "$t/repo" || return 1
 case "$id" in
  tela|vimix|stylish|whitesur)
   mkdir "$t/generated" || return 1
   yesno "Run upstream theme generator as your normal user ($url)" || return 1
   (cd "$t/repo" && bash install.sh -t "$id" -s 1080p -g "$t/generated") || return 1
   src="$t/generated/$id" ;;
  latte|frappe|macchiato|mocha) src="$t/repo/src/catppuccin-$id-grub-theme" ;;
  minegrub) src="$t/repo/minegrub" ;;
  fallout) src="$t/repo" ;;
 esac
 [[ -f $src/theme.txt && ! -L $src/theme.txt ]] || { echo 'Upstream theme layout changed; no boot configuration modified.'; return 1; }
 # Copy only regular graphical assets, not upstream shell scripts or services.
 python3 - "$src" "$t/assets" <<'PY' || return 1
from pathlib import Path
import shutil, sys
src, out = map(Path, sys.argv[1:])
allowed = {'.png','.jpg','.jpeg','.tga','.pf2','.txt','.bmp'}
for p in src.rglob('*'):
    if p.is_symlink() or not p.is_file(): continue
    rel = p.relative_to(src)
    if any(part.startswith('.') for part in rel.parts): continue
    if p.suffix.lower() not in allowed: continue
    dst = out / rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(p,dst)
if not (out/'theme.txt').is_file(): raise SystemExit(1)
PY
 dest="/boot/grub/themes/debian-setup-$id-$(date +%Y%m%d%H%M%S)-$$"
 cfg=/etc/default/grub.d/99-debian-setup-theme.cfg
 if sudo test -L "$cfg"; then echo 'Refusing to overwrite symlink'; return 1; fi
 sudo install -d -m 755 "$dest" /etc/default/grub.d || return 1
 sudo cp -R "$t/assets/." "$dest/" || return 1
 old=0
 if sudo test -f "$cfg"; then sudo cp -a "$cfg" "$t/previous.cfg" || return 1; old=1; fi
 printf 'GRUB_THEME="%s/theme.txt"\nGRUB_TERMINAL_OUTPUT=gfxterm\nGRUB_GFXMODE=auto\nGRUB_TIMEOUT_STYLE=menu\n' "$dest" > "$t/new.cfg"
 # Build and syntax-check a candidate before updating the active menu.
 sudo install -m 644 "$t/new.cfg" "$cfg" || return 1
 if ! sudo grub-mkconfig -o "$t/grub.cfg" || ! sudo grub-script-check "$t/grub.cfg" || ! sudo grep -Fq "debian-setup-$id-" "$t/grub.cfg" || ! sudo update-grub; then
  echo 'Theme activation failed; restoring previous settings.'
  if ((old)); then sudo cp -a "$t/previous.cfg" "$cfg"; else sudo rm -f "$cfg"; fi
  sudo update-grub || echo 'WARNING: GRUB regeneration failed; review before reboot.'
  return 1
 fi
 echo "Theme installed: $dest"
 echo 'To restore previous theme settings, restore the backed-up /etc/default/grub.d configuration or remove the Debian Setup theme drop-in and run sudo update-grub.'
)
