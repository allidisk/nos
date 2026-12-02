#!/usr/bin/env bash
# Runs the installer's NVIDIA step inside the image's own files, with no network. Run as root in nos-build.
set -euo pipefail
w=/var/lib/nos/nvtest; rm -rf $w; bsdtar -xOf "$(ls -t /mnt/d/nOS/out/nos-*.iso | head -1)" nos/x86_64/airootfs.sfs > /var/lib/nos/a.sfs
unsquashfs -no-progress -q -d $w /var/lib/nos/a.sfs > /dev/null; rm /var/lib/nos/a.sfs
mount --bind $w $w; trap "umount -R $w 2>/dev/null || true; rm -rf $w" EXIT
unshare -n arch-chroot $w bash -euc '
pacman-key --init >/dev/null 2>&1; pacman-key --populate >/dev/null 2>&1
pacman -U --noconfirm --needed /usr/share/nos/extra/*.pkg.tar.zst 2>&1 | tail -15
k=$(ls /usr/lib/modules); cp /usr/lib/modules/$k/vmlinuz /boot/vmlinuz-linux
modinfo -k $k nvidia | grep -E "^(version|vermagic|license)"
for m in nvidia nvidia_modeset nvidia_uvm nvidia_drm; do modinfo -k $k -F filename $m; done
pacman -Q nvidia-open nvidia-utils libva-nvidia-driver linux
pacman -Dk
printf "MODULES=(btrfs nvidia nvidia_modeset nvidia_uvm nvidia_drm)\nHOOKS=(base udev plymouth microcode modconf keyboard keymap consolefont block filesystems fsck)\nCOMPRESSION=zstd\n" > /tmp/m.conf
rm -f /etc/mkinitcpio.conf.d/*; mkinitcpio -c /tmp/m.conf -k $k -g /tmp/t.img 2>&1 | grep -iE "error|warn|success" | head; lsinitcpio /tmp/t.img | grep -iE "nvidia.*ko|gsp"; ls -lh /tmp/t.img'

