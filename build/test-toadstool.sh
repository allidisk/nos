#!/usr/bin/env bash
# Runs Toadstool's file operations on real files under a headless KWin (root, in nos-build).
set -euo pipefail
id tester &>/dev/null || useradd -m tester
rm -rf /var/lib/nos/tt; mkdir -p /var/lib/nos/tt; cp -r /mnt/d/nOS/packages/toadstool /var/lib/nos/tt/src
cd /var/lib/nos/tt
taskset -c 0-5 cmake -S src -B b -G Ninja -DTESTS=ON -Wno-author >/tmp/c.log 2>&1 || { tail -5 /tmp/c.log; exit 1; }
taskset -c 0-5 cmake --build b -j6 2>&1 | grep -E 'error|FAILED' -A4 && exit 1
chmod -R a+rX /var/lib/nos/tt
runuser -u tester -- env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR=/tmp/tr HOME=/home/tester XDG_CURRENT_DESKTOP=nOS LIBGL_ALWAYS_SOFTWARE=1 sh -c '
  mkdir -p -m700 /tmp/tr
  timeout 150 taskset -c 0-5 dbus-run-session kwin_wayland --virtual --no-lockscreen --exit-with-session "sh -c \"timeout 140 /var/lib/nos/tt/b/operations > /tmp/ops.log 2>&1; echo exit \\$? >> /tmp/ops.log\"" 2>/dev/null' || true
cat /tmp/ops.log
