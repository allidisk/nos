#!/usr/bin/env bash
# Makes out/win.qcow2: a 120 GB disk laid out the way Windows does it, with free space at the end, for installer tests.
# Its "Windows" is the UEFI shell, so picking it in the boot menu shows something. Run as root in nos-build.
set -euo pipefail
pacman -S --noconfirm --needed qemu-img edk2-shell ntfsprogs gptfdisk dosfstools >/dev/null 2>&1
w=/var/lib/nos/fakewin; rm -rf $w; mkdir -p $w/m; truncate -s 120G $w/d.img
sgdisk -n 1:0:+100M -t 1:ef00 -c 1:"EFI system partition" -n 2:0:+16M -t 2:0c01 -c 2:"Microsoft reserved partition" -n 3:0:+60G -t 3:0700 -c 3:"Basic data partition" -n 4:0:+512M -t 4:2700 -c 4:"Recovery" $w/d.img >/dev/null
l=$(losetup -fP --show $w/d.img); sleep 1
mkfs.fat -F 32 -n SYSTEM ${l}p1 >/dev/null; mkntfs -Q -L Windows ${l}p3 >/dev/null 2>&1; mkntfs -Q ${l}p4 >/dev/null 2>&1
mount ${l}p1 $w/m; mkdir -p $w/m/EFI/Microsoft/Boot $w/m/EFI/Boot
cp /usr/share/edk2-shell/x64/Shell_Full.efi $w/m/EFI/Microsoft/Boot/bootmgfw.efi; cp /usr/share/edk2-shell/x64/Shell_Full.efi $w/m/EFI/Boot/bootx64.efi; umount $w/m
dd if=/dev/urandom of=${l}p2 bs=1M count=16 status=none; dd if=/dev/urandom of=${l}p3 bs=1M count=64 seek=4000 status=none; sync
for p in 1 2 3 4; do echo "p$p $(sha256sum < ${l}p$p)"; done > $w/before; losetup -d $l
rm -f /mnt/d/nOS/out/win.qcow2; qemu-img convert -O qcow2 $w/d.img /mnt/d/nOS/out/win.qcow2; cp $w/before /mnt/d/nOS/out/win.before; rm $w/d.img; ls -la /mnt/d/nOS/out/win.*
