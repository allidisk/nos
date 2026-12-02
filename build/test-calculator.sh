#!/usr/bin/env bash
# Checks nOS Calculator's math, then runs the real window (root, in nos-build).
set -euo pipefail
id tester &>/dev/null || useradd -m tester
out=/var/lib/nos/tq; rm -rf $out; mkdir -p $out
cp -r /mnt/d/nOS/packages/nos-calculator $out/src
taskset -c 0-5 cmake -S $out/src -B $out/b -G Ninja -DTESTS=ON -DCMAKE_BUILD_TYPE=Release -Wno-author >/tmp/c.log 2>&1 || { tail -15 /tmp/c.log; exit 1; }
taskset -c 0-5 cmake --build $out/b -j6 >/tmp/c.log 2>&1 || { grep -E 'error|FAILED' -A4 /tmp/c.log | head -60; exit 1; }
grep -E 'warning:' /tmp/c.log | head -8 || true
$out/b/sumstest
[[ "${1:-}" == math ]] && exit 0
cp /mnt/d/nOS/packages/nos-shell/core/* /usr/lib/qt6/qml/Nos/Core/
chmod -R a+rX $out
cat > /tmp/ca.sh <<'IN'
for p in sums convert bases; do mkdir -p ~/.config/nos; printf "[General]
view=$p
" > ~/.config/nos/calculator.conf; timeout 5 /var/lib/nos/tq/b/nos-calculator > /tmp/ca-$p.log 2>&1; echo "$p $?"; done
IN
chmod +x /tmp/ca.sh; rm -f /tmp/ca*.log /tmp/ca.out
runuser -u tester -- env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR=/tmp/tr XDG_CURRENT_DESKTOP=nOS HOME=/home/tester LIBGL_ALWAYS_SOFTWARE=1 sh -c '
  mkdir -p -m700 /tmp/tr
  timeout 60 taskset -c 0-5 dbus-run-session kwin_wayland --virtual --width 1280 --height 800 --no-lockscreen --exit-with-session "sh -c \"sh /tmp/ca.sh > /tmp/ca.out 2>&1\"" 2>/dev/null' || true
pkill -u tester 2>/dev/null || true
cat /tmp/ca.out; for l in /tmp/ca-*.log; do echo "--- $l"; cut -c1-220 $l | grep -vE 'portal|pw_context' | head -8 || true; done
