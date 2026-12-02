#!/usr/bin/env bash
# Says whether the Windows parts of out/win.qcow2 (or the disk file given) are still what make-fakewin.sh made. Run as root in nos-build.
set -euo pipefail
w=/var/lib/nos/fakewin; mkdir -p $w; qemu-img convert -O raw "${1:-/mnt/d/nOS/out/win.qcow2}" $w/c.img
l=$(losetup -rfP --show $w/c.img); sleep 1
for p in 1 2 3 4; do echo "p$p $(sha256sum < ${l}p$p)"; done > $w/after; lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL $l; losetup -d $l; rm $w/c.img
diff /mnt/d/nOS/out/win.before $w/after && echo "Windows parts unchanged"
