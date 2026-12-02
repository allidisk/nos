#!/usr/bin/env bash
# Puts each maker's graphics drivers from the image into the image's own files, with no network. Run as root in nos-build.
set -euo pipefail
w=/var/lib/nos/gfxtest; rm -rf $w; bsdtar -xOf "$(ls -t /mnt/d/nOS/out/nos-*.iso | head -1)" nos/x86_64/airootfs.sfs > /var/lib/nos/a.sfs
unsquashfs -no-progress -q -d $w /var/lib/nos/a.sfs > /dev/null; rm /var/lib/nos/a.sfs
mount --bind $w $w; trap "umount -R $w 2>/dev/null || true; rm -rf $w" EXIT
cat $w/usr/share/nos/extra/versions.json
unshare -n arch-chroot $w bash -euc '
pacman-key --init >/dev/null 2>&1; pacman-key --populate >/dev/null 2>&1
for m in amd intel nvidia; do
  echo "== $m"; pacman -U --noconfirm --needed /usr/share/nos/extra/$m/*.pkg.tar.zst 2>&1 | grep -E "^(error|warning: .*conflict)|installing" | grep -v "^$" | head -20
done
ls /usr/share/vulkan/icd.d/; ls /usr/lib/dri/ | grep -E "iHD|radeonsi_drv|nvidia" ; pacman -Q vulkan-radeon vulkan-intel intel-media-driver nvidia-open mesa
/usr/lib/nos/graphics | head -c 300; echo'
