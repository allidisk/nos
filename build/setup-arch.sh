#!/usr/bin/env bash
# Prepares the nos-build WSL distro. Run once as root inside it.
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
[[ -d /run/WSL ]] || { echo "This is meant for the nos-build WSL distro." >&2; exit 1; }

if [[ ! -s /etc/pacman.d/gnupg/pubring.gpg && ! -s /etc/pacman.d/gnupg/pubring.kbx ]]; then
  pacman-key --init
  pacman-key --populate archlinux
fi

pacman -Sy --noconfirm --needed archlinux-keyring
pacman -Su --noconfirm
pacman -S --noconfirm --needed archiso git base-devel cmake ninja extra-cmake-modules plasma-wayland-protocols python qt6-wayland qt6-declarative kglobalaccel kio solid librsvg ttf-nunito flatpak appstream-qt qmltermwidget mpvqt libexif qt6-imageformats kimageformats libheif libavif libjxl libraw wayland-protocols rubberband ffmpeg pipewire layer-shell-qt wl-clipboard syntax-highlighting poppler-qt6 mpfr

mkdir -p /var/lib/nos
echo "Ready:"
pacman -Q archiso git base-devel cmake ninja extra-cmake-modules plasma-wayland-protocols python qt6-wayland qt6-declarative kglobalaccel kio solid
