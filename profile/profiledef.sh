#!/usr/bin/env bash
# shellcheck disable=SC2034
iso_name="nos"
iso_label="NOS_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="nOS project"
iso_application="nOS live image"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="nos"
bootmodes=(@BOOTMODES@)
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/etc/gshadow"]="0:0:400"
  ["/etc/sudoers.d"]="0:0:750"
  ["/etc/sudoers.d/10-live-player"]="0:0:440"
  ["/usr/local/bin/livecd-sound"]="0:0:755"
  ["/usr/local/bin/nos-live-report"]="0:0:755"
)
