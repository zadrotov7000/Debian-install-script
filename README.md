# Debian Setup Manager

**Your system. Your choice.**

An interactive post-installation utility for Debian 13 (Trixie), designed for minimal installations with only **standard system utilities** selected in the Debian installer.

> **Preview / experimental:** This release includes the full planned menu structure and installation adapters. It has not been tested end-to-end on a clean Debian VM. Some upstream components require manual review; the tool reports these explicitly rather than silently mixing incompatible repositories.

## Getting started

Requirements: Debian 13 amd64, systemd, internet access, an ordinary user with sudo privileges, and Python 3.

If sudo is not installed or configured, log in to the root account using `su -`, install the prerequisites, and grant your own account membership in the sudo group:
```bash
apt update
apt install sudo git python3
usermod -aG sudo YOUR_USERNAME
exit
```
Log out and back in after changing group membership. If sudo already works:
```bash
sudo apt update
sudo apt install git python3
```

Clone and review the installer:
```bash
git clone https://github.com/zadrotov7000/Debian-install-script.git
cd Debian-install-script
bash install.sh --check
bash install.sh --dry-run
bash install.sh
```

Do not launch the installer as root. The program collects your choices, shows a plan, then requests approval and uses sudo only for privileged operations.

## Features

- Debian APT main, contrib, non-free, non-free-firmware, security, updates, backports and i386.
- Pacstall, Flatpak and Flathub.
- One numeric desktop / WM / DM menu with multi-select, e.g. `1 5 10` selects KDE Plasma, Niri and SDDM.
- KDE Plasma, GNOME, XFCE, Budgie, Niri, Hyprland, MangoWM, Sway and i3.
- SDDM, GDM, LightDM and greetd + tuigreet.
- Contextual shell and login theme menus, including Deyra Shell, Noctalia, DMS and 12 SDDM/LightDM theme choices.
- 42 application entries grouped by category, including eight selectable file managers, seven terminals, five kernel choices, GPU detection, graphics firmware, microcode, Wi-Fi firmware, audio, Bluetooth, printing, performance tools and SSD TRIM.
- File managers: Dolphin, Nautilus, Thunar, Nemo, PCManFM, PCManFM-Qt, Caja and Ranger. Desktop environments and third-party shells may also install their own default file manager.
- Automatic or custom ZRAM and disk swap, Bash/Zsh/Fish, terminal customization, and bootloader review.
- Debian-inspired colored terminal menus, progress bar, confirmation screen, live package output, failure summary and log.

## Auto swap policy

| RAM | ZRAM | Additional disk swap |
|---|---:|---:|
| Up to 2 GiB | 1 GiB | 4 GiB |
| Up to 4 GiB | 2 GiB | 4 GiB |
| Up to 8 GiB | 4 GiB | 4 GiB |
| Up to 16 GiB | 4 GiB | 4 GiB |
| Above 16 GiB | 8 GiB | 2 GiB |

Existing disk swap is preserved. New swapfiles are only created on ext4/XFS with sufficient free space. ZRAM uses ZSTD and higher priority. This policy does not configure hibernation.

## Safety and limitations

- The installer refuses APT transactions that remove installed packages. Upstream installers have their own behavior and require separate confirmation.
- No repartitioning, formatting or automatic bootloader migration. Existing GRUB can be refreshed; systemd-boot and rEFInd migration require manual review.
- Retains Debian's stock kernel when adding third-party kernels; NVIDIA driver compatibility and Secure Boot still need review.
- Backs up selected system configurations under `/var/backups/debian-setup/` and user configuration under `~/.local/state/debian-setup/`. This is not a full system or personal-file backup.
- Existing third-party APT sources are preserved. No automatic Sid/Ubuntu repository mixing. Signing keys from third parties require explicit trust.
- Deyra Shell currently supports Niri, Hyprland and MangoWM; only one Deyra configuration is selected per run to avoid conflicts.
- MangoWM and Niri require compatible available packages. If unavailable, the installer reports failure rather than forcing an incompatible build.
- Caelestia, end-4, LightDM web themes, Catppuccin release archive, Riffy, bootloader migrations and some session integration are manual-review entries, not fully automatic installs.
- Some SDDM themes are experimental: the installer checks for QML files and metadata; test before enabling. SilentSDDM uses its upstream installer with confirmation.
- Noctalia and DMS packages are installed from upstream repositories, but compositor autostart/session configuration is not fully automated. Ghostty and other package choices depend on availability.
- `--dry-run` displays the plan without installing packages. `--check` validates shell/Python syntax; it does not prove installation success.
- A failed package is listed at the end. Critical setup failures stop subsequent operations. No automatic reboot.

Stage logs: `~/.local/state/debian-setup/` (start time and exit status for each job). Interactive package managers and editors use the terminal directly, so their full output is not captured in this log. APT retains its own logs under `/var/log/apt/`.

## Upstream sources

See [SOURCES.md](SOURCES.md) for official project links and installation routes.

## Repository layout

```text
install.sh       Interactive menus and install plan
lib/common.sh    TUI, backups, APT / Flatpak / Pacstall
lib/repos.py     Debian repository configuration
lib/system.sh   Drivers, kernels, swap and boot checks
lib/desktop.sh  Desktop, shell, theme integration
SOURCES.md      Upstream source catalog
```

## GRUB themes

If GRUB is already installed, the installer offers Tela, Vimix, Stylish, WhiteSur, four Catppuccin variants, Minegrub and Fallout. Select 0 to keep existing settings. Themes are installed as graphical assets under `/boot/grub/themes`; a dedicated GRUB drop-in is used and the candidate configuration is checked before activation. No bootloader reinstallation is performed. Theme appearance and firmware resolution compatibility still require testing on real hardware. The four vinceliuice themes are generated at 1080p with automatic GRUB graphics mode; Minegrub is static.
