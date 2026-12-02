#!/usr/bin/env bash
# Checks nOS Reader on made-up PDFs, then runs the real window (root, in nos-build).
set -euo pipefail
id tester &>/dev/null || useradd -m tester
pacman -S --noconfirm --needed qpdf >/dev/null 2>&1
out=/var/lib/nos/tr; rm -rf $out; mkdir -p $out/pdf
cp -r /mnt/d/nOS/packages/nos-reader $out/src
taskset -c 0-5 cmake -S $out/src -B $out/b -G Ninja -DTESTS=ON -DCMAKE_BUILD_TYPE=Release -Wno-author >/tmp/c.log 2>&1 || { tail -15 /tmp/c.log; exit 1; }
taskset -c 0-5 cmake --build $out/b -j6 >/tmp/c.log 2>&1 || { grep -E 'error|FAILED' -A4 /tmp/c.log | head -60; exit 1; }
grep -E 'warning:' /tmp/c.log | head -8 || true
python $out/src/test/make.py $out/pdf
qpdf --encrypt --user-password=secret --owner-password=own --bits=256 -- $out/pdf/book.pdf $out/pdf/locked.pdf
chmod -R a+rX $out; chmod 777 $out/pdf; chown -R tester $out/pdf
cp /mnt/d/nOS/packages/nos-shell/core/* /usr/lib/qt6/qml/Nos/Core/
cat > /tmp/rd.sh <<'IN'
for f in book long broken locked not; do timeout 6 /var/lib/nos/tr/b/nos-reader /var/lib/nos/tr/pdf/$f.pdf > /tmp/rd-$f.log 2>&1; echo "$f $?"; done
timeout 4 /var/lib/nos/tr/b/nos-reader > /tmp/rd-none.log 2>&1
IN
chmod +x /tmp/rd.sh; rm -f /tmp/rd*.log /tmp/rd.out
runuser -u tester -- sh -c "rm -f ~/.config/nos/reader.conf; timeout 90 $out/b/readertest $out/pdf 2>/tmp/rt.log" || tail -5 /tmp/rt.log
runuser -u tester -- env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR=/tmp/tr XDG_CURRENT_DESKTOP=nOS HOME=/home/tester LIBGL_ALWAYS_SOFTWARE=1 sh -c '
  mkdir -p -m700 /tmp/tr
  timeout 80 taskset -c 0-5 dbus-run-session kwin_wayland --virtual --width 1280 --height 800 --no-lockscreen --exit-with-session "sh -c \"sh /tmp/rd.sh > /tmp/rd.out 2>&1\"" 2>/dev/null' || true
pkill -u tester 2>/dev/null || true
cat /tmp/rd.out; for l in /tmp/rd-*.log; do echo "--- $l"; cut -c1-220 $l | grep -vE 'portal|pw_context' | head -8; done
