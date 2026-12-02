#!/usr/bin/env bash
# Builds an ISO. Run as root inside the nos-build WSL distro.
#   build-iso.sh [edition]          default: standard (see editions/)
#   build-iso.sh /path/to/profile   any plain archiso profile, unchanged
# NOS_KERNEL overrides the edition's kernel package. NOS_JOBS sets the thread count (default 6).
# Work happens on the Linux disk: /mnt/d cannot hold Linux ownership, devices and links.
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
target="${1:-standard}"
out="$root/out"
work=/var/lib/nos/work
stage=/var/lib/nos/profile
iso_tmp=/var/lib/nos/iso
stock=/usr/share/archiso/configs/releng

jobs="${NOS_JOBS:-6}"
(( jobs >= 1 && jobs <= $(nproc) )) || { echo "NOS_JOBS must be 1 to $(nproc)" >&2; exit 1; }
# Leave the desktop responsive: pin this script and everything it starts, at low priority.
taskset -cp "0-$((jobs - 1))" $$ >/dev/null
renice -n 19 -p $$ >/dev/null

# An interrupted build can leave mounts behind. Deleting through one would be destructive, so refuse.
if grep -qF " $work/" /proc/self/mounts; then
  echo "Mounts are still active under $work. Run 'wsl --shutdown' in Windows, then retry." >&2
  exit 1
fi
rm -rf --one-file-system "$work" "$stage" "$iso_tmp"
mkdir -p "$work" "$stage" "$iso_tmp" "$out"

# Reads a list file without comments and blank lines.
list() { sed -E 's/[[:space:]]*#.*//; /^[[:space:]]*$/d' "$1"; }

if [[ "$target" == /* ]]; then
  [[ -f "$target/profiledef.sh" ]] || { echo "No profiledef.sh in: $target" >&2; exit 1; }
  cp -a "$target/." "$stage/"
else
  edition="$root/editions/$target.conf"
  [[ -f "$edition" ]] || { echo "No such edition: $target" >&2; exit 1; }
  # shellcheck source=/dev/null
  source "$edition"
  KERNEL="${NOS_KERNEL:-$KERNEL}"
  echo "Edition: $EDITION, kernel: $KERNEL, boot: $BOOTMODES"

  bash "$root/build/build-packages.sh"

  # Reuse these unmodified from the installed archiso instead of keeping copies.
  (cd "$stock" && cp -a --parents \
    airootfs/etc/pacman.d/hooks \
    airootfs/etc/systemd/system/pacman-init.service \
    airootfs/etc/systemd/system/etc-pacman.d-gnupg.mount \
    airootfs/etc/systemd/system/livecd-talk.service \
    airootfs/etc/systemd/system/livecd-alsa-unmuter.service \
    airootfs/usr/local/bin/livecd-sound \
    airootfs/usr/local/share/livecd-sound \
    pacman.conf "$stage/")
  cp -r "$root/profile/." "$stage/"

  printf '\n# nOS live\n[nos]\nSigLevel = Optional TrustAll\nServer = file:///var/lib/nos/repo\n' >> "$stage/pacman.conf"
  while read -r tgt unit; do
    dest="$stage/airootfs/etc/systemd/system/$tgt.wants"
    mkdir -p "$dest"
    if [[ -f "$stage/airootfs/etc/systemd/system/$unit" ]]; then ln -s "../$unit" "$dest/$unit"
    else ln -s "/usr/lib/systemd/system/$unit" "$dest/$unit"; fi
  done < <(list "$stage/services.txt")
  while read -r link dest; do
    mkdir -p "$(dirname "$stage/airootfs$link")"
    ln -s "$dest" "$stage/airootfs$link"
  done < <(list "$stage/links.txt")
  rm "$stage/services.txt" "$stage/links.txt"

  grep -rlE '@(KERNEL|EDITION|BOOTMODES)@' "$stage" --exclude-dir=airootfs |
    xargs sed -i "s|@KERNEL@|$KERNEL|g; s|@EDITION@|$EDITION|g; s|@BOOTMODES@|$BOOTMODES|g"

  # What an installed nOS keeps: our own packages, so pacman can put them back
  mkdir -p "$stage/airootfs/var/lib/nos/repo" "$stage/airootfs/usr/share/nos/extra"
  cp /var/lib/nos/repo/* "$stage/airootfs/var/lib/nos/repo/"
  # And the graphics drivers, for the installer and Recovery: per maker, whatever each needs beyond what the image already has.
  # (The sets are the same as in /usr/lib/nos/graphics.)
  db=/var/lib/nos/extra-db; rm -rf "$db"; mkdir -p "$db"
  pac() { pacman --config "$stage/pacman.conf" --dbpath "$db" --cachedir /var/cache/pacman/pkg --noconfirm "$@"; }
  pac -Sy >/dev/null
  all="$(list "$stage/packages.x86_64")"
  pac -Sp --print-format '%n' $all | sort -u > "$db/have"
  declare -A sets=([nvidia]="nvidia-open nvidia-utils egl-wayland libva-nvidia-driver" [amd]="vulkan-radeon" [intel]="vulkan-intel intel-media-driver")
  for maker in "${!sets[@]}"; do
    pac -Sp --print-format '%n' $all ${sets[$maker]} | sort -u > "$db/want"
    extra="$(comm -13 "$db/have" "$db/want")"
    echo "Driver packages, $maker:" $extra
    pac -Swdd $extra >/dev/null
    mkdir -p "$stage/airootfs/usr/share/nos/extra/$maker"
    for n in $extra; do
      f="$(pac -Sddp --print-format '%f' "$n")"
      cp "/var/cache/pacman/pkg/$f" "$stage/airootfs/usr/share/nos/extra/$maker/"
      cp "/var/cache/pacman/pkg/$f.sig" "$stage/airootfs/usr/share/nos/extra/$maker/" 2>/dev/null || true
    done
  done
  # Which kernel and Mesa they were made for: Recovery only uses them on a system that has the same.
  printf '{"linux": "%s", "mesa": "%s"}\n' "$(pac -Sp --print-format '%v' linux)" "$(pac -Sp --print-format '%v' mesa)" > "$stage/airootfs/usr/share/nos/extra/versions.json"
fi

# mksquashfs 4.7.5 can corrupt its own xz output while checking for duplicate files (a thread race, reported
# upstream as squashfs-tools #361/#362), so skip that check. zstd also builds much faster than xz.
# Remove this override once a fixed squashfs-tools ships.
echo "airootfs_image_tool_options=(-comp zstd -Xcompression-level 15 -b 1M -no-duplicates)" >> "$stage/profiledef.sh"

mkarchiso -v -w "$work" -o "$iso_tmp" "$stage"

cp -v "$iso_tmp"/*.iso "$out/"
# What is inside, for check-updates.ps1. Only for our own image.
[[ "$target" == /* ]] || cp "$work/iso/nos/pkglist.x86_64.txt" "$out/packages.txt"
(cd "$iso_tmp" && sha256sum ./*.iso) | tee "$out/SHA256SUMS"
[[ -n "${NOS_KEEP_WORK:-}" ]] || rm -rf --one-file-system "$work"
