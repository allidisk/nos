#!/usr/bin/env bash
# Checks nOS Clock: the alarm rules against a pretend clock, then the real service and app under a headless KWin (root, in nos-build).
set -euo pipefail
id tester &>/dev/null || useradd -m tester
out=/var/lib/nos/tc; rm -rf $out; mkdir -p $out
cp -r /mnt/d/nOS/packages/nos-clock $out/src
taskset -c 0-5 cmake -S $out/src -B $out/b -G Ninja -DTESTS=ON -DCMAKE_BUILD_TYPE=Release -Wno-author >/tmp/c.log 2>&1 || { tail -15 /tmp/c.log; exit 1; }
taskset -c 0-5 cmake --build $out/b -j6 >/tmp/c.log 2>&1 || { grep -E 'error|FAILED' -A4 /tmp/c.log | head -60; exit 1; }
grep -E 'warning:' /tmp/c.log | head -5 || true
TZ=America/Toronto $out/b/clocktest
TZ=Asia/Tokyo $out/b/clocktest | grep -c FAILED || true   # only the summer time lines may differ
[[ "${1:-}" == rules ]] && exit 0
mkdir -p /usr/share/nos/clock $out/wav; python $out/src/sounds/make.py /usr/share/nos/clock; ls -la /usr/share/nos/clock | tail -8
cp /mnt/d/nOS/packages/nos-shell/core/* /usr/lib/qt6/qml/Nos/Core/
cmake -S /mnt/d/nOS/packages/nos-shell/plugin -B $out/p -G Ninja -DCMAKE_BUILD_TYPE=Release -Wno-author >/dev/null 2>&1
taskset -c 0-5 cmake --build $out/p -j6 >/tmp/c.log 2>&1 || { grep -E 'error' -A4 /tmp/c.log | head -40; exit 1; }
cp $out/p/libnoscore.so /usr/lib/qt6/qml/Nos/Core/
mkdir -p /usr/lib/nos; cp $out/b/clockd /usr/lib/nos/
printf '[D-BUS Service]\nName=org.nos.Clock\nExec=/usr/lib/nos/clockd\n' > /usr/share/dbus-1/services/org.nos.Clock.service
chmod -R a+rX $out
cat > /tmp/clk.sh <<'IN'
say() { busctl --user call org.nos.Clock /org/nos/Clock org.nos.Clock "$@" | cut -c1-900; }
say State
say Do ss timer '{"ms":2000,"name":"Egg"}'; sleep 3; say State; pgrep -a pw-play
say Do ss stop '{"id":"1"}'; sleep 1; pgrep -a pw-play || echo quiet
H=$(date -d '+1 minute' +%-H); M=$(date -d '+1 minute' +%-M); say Do ss alarm "{\"hour\":$H,\"minute\":$M,\"label\":\"Soon\"}"
for p in alarms timer stopwatch world; do timeout 5 /var/lib/nos/tc/b/nos-clock --page $p > /tmp/clk-$p.log 2>&1; done
sleep $((62 - $(date +%-S))); date +%T; say State; pgrep -a pw-play
say Do ss snooze '{"id":"2"}'; say State
pkill -x clockd; sleep 1; say State
IN
chmod +x /tmp/clk.sh; rm -f /tmp/clk.out /tmp/clk-*.log
runuser -u tester -- env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR=/tmp/tr XDG_CURRENT_DESKTOP=nOS HOME=/home/tester LIBGL_ALWAYS_SOFTWARE=1 sh -c '
  mkdir -p -m700 /tmp/tr; rm -f ~/.config/nos/clock.json
  timeout 150 taskset -c 0-5 dbus-run-session kwin_wayland --virtual --width 1280 --height 800 --no-lockscreen --exit-with-session "sh -c \"sh /tmp/clk.sh > /tmp/clk.out 2>&1\"" 2>/dev/null' || true
pkill -u tester 2>/dev/null || true
cat /tmp/clk.out; for p in alarms timer stopwatch world; do echo "--- $p"; cut -c1-220 /tmp/clk-$p.log | grep -vE 'portal|pw_context' | head -12; done
