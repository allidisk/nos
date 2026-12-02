#!/usr/bin/env bash
# Quick check: builds the shell and runs it under a headless KWin in WSL (run as root in nos-build).
set -e
taskset -c 0-5 bash /mnt/d/nOS/build/build-packages.sh >/tmp/bp.log 2>&1 || { tail -20 /tmp/bp.log; exit 1; }
pacman -S --noconfirm --needed libnotify pipewire limine efibootmgr fakeroot fwupd flatpak pciutils rsync ntfsprogs exfatprogs dosfstools parted arch-install-scripts btrfs-progs procps-ng mkinitcpio >/dev/null 2>&1; id tester >/dev/null 2>&1 || useradd -m tester
taskset -c 0-5 pacman -U --noconfirm --overwrite '/usr/lib/qt6/qml/Nos/*,/usr/share/nos/clock/*,/usr/lib/nos/clockd,/usr/bin/nos-capture,/usr/bin/nos-writer,/usr/share/nos/writer/*,/usr/share/applications/org.nos.Capture.desktop,/usr/share/icons/hicolor/scalable/apps/org.nos.Capture.svg,/usr/share/dbus-1/services/org.nos.Clock.service' /var/lib/nos/repo/nos-shell-*.zst /var/lib/nos/repo/toadstool-*.zst /var/lib/nos/repo/nos-settings-*.zst /var/lib/nos/repo/nos-market-*.zst /var/lib/nos/repo/tinker-*.zst /var/lib/nos/repo/nos-photos-*.zst /var/lib/nos/repo/nos-video-*.zst /var/lib/nos/repo/nos-sound-*.zst /var/lib/nos/repo/nos-clock-*.zst /var/lib/nos/repo/nos-capture-*.zst /var/lib/nos/repo/nos-writer-*.zst /var/lib/nos/repo/nos-reader-*.zst /var/lib/nos/repo/nos-calculator-*.zst /var/lib/nos/repo/nos-updates-*.zst /var/lib/nos/repo/nos-smart-update-*.zst /var/lib/nos/repo/nos-backup-*.zst /var/lib/nos/repo/nos-installer-*.zst /var/lib/nos/repo/nos-keyring-*.zst /var/lib/nos/repo/nos-boot-*.zst >/tmp/pu.log 2>&1 || { tail -5 /tmp/pu.log; exit 1; }
cat > /tmp/inner.sh <<'IN'
/usr/bin/quickshell --path /usr/share/nos/shell > /tmp/qs.log 2>&1 &
sleep 6; qs() { /usr/bin/quickshell --path /usr/share/nos/shell ipc call shell "$@"; }
foot -e sh -c 'sleep 30' >/dev/null 2>&1 & sleep 2
qs status; qs home; sleep 1; qs status; qs home; qs quick; sleep 1; qs status; qs quick
command -v notify-send >/dev/null && notify-send "Hello" "A test"; sleep 1; qs status
mkdir -p ~/t/Sub; echo hi > ~/t/a.txt; toadstool ~/t > /tmp/ts.log 2>&1 & sleep 4; qs status; for p in you look screen sound network input time lock about; do NOS_SETTINGS_PAGE=$p timeout 4 quickshell --path /usr/share/nos/settings > /tmp/set-$p.log 2>&1; done; tinker -e sh -c "echo hi; sleep 20" > /tmp/bl.log 2>&1 & sleep 5; qs status; timeout 12 nos-smart-update > /tmp/ms.log 2>&1; timeout 8 nos-backup >> /tmp/ms.log 2>&1; timeout 8 nos-repair >> /tmp/ms.log 2>&1; timeout 20 nos-market > /tmp/mk.log 2>&1; kill %1; exit 0
IN
chmod +x /tmp/inner.sh; rm -f /tmp/qs.log
runuser -u tester -- env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR=/tmp/tr XDG_MENU_PREFIX=nos- XDG_CURRENT_DESKTOP=nOS HOME=/home/tester LIBGL_ALWAYS_SOFTWARE=1 sh -c 'mkdir -p -m700 /tmp/tr; kbuildsycoca6 >/dev/null 2>&1; timeout 170 taskset -c 0-5 dbus-run-session kwin_wayland --virtual --width 1280 --height 800 --no-lockscreen --exit-with-session "sh /tmp/inner.sh" 2>/tmp/kw.log' || true
pkill -u tester 2>/dev/null || true
echo "--- shell log"; sed 's/\x1b\[[0-9;]*m//g' /tmp/qs.log | grep -vE 'built against|must be' | cut -c1-220 | head -40
echo "--- toadstool log"; sed "s/[[0-9;]*m//g" /tmp/ts.log | cut -c1-220 | head -30
for p in you look screen sound network input time lock about; do sed "s/\x1b\[[0-9;]*m//g" /tmp/set-$p.log | grep -E "ERROR|TypeError|ReferenceError|Unable|not a type|Cannot|WARN scene|Binding loop" | grep -vE "pipewire|network: Network will|portal" | sed "s/^/settings $p: /"; done
cat /tmp/ms.log | cut -c1-200 | grep -vE "portal|pw_context" || true; echo "--- market"; cut -c1-200 /tmp/mk.log | grep -vE "portal|pw_context" | head -15; ls -la /home/tester/.local/share/flatpak/appstream/flathub/x86_64/ 2>/dev/null | tail -3
echo "--- tinker"; cut -c1-200 /tmp/bl.log | grep -vE "portal|pw_context" | head -12
echo "--- kwin"; grep -iE 'nos|decor|denied|interface' /tmp/kw.log | head -5
