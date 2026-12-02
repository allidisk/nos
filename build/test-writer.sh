#!/usr/bin/env bash
# Checks nOS Writer: files come back out unchanged, then the real window types, saves, recovers and refuses (root, in nos-build).
set -euo pipefail
id tester &>/dev/null || useradd -m tester
out=/var/lib/nos/tt; rm -rf $out; mkdir -p $out
cp -r /mnt/d/nOS/packages/nos-writer $out/src
taskset -c 0-5 cmake -S $out/src -B $out/b -G Ninja -DTESTS=ON -DCMAKE_BUILD_TYPE=Release -Wno-author >/tmp/c.log 2>&1 || { tail -15 /tmp/c.log; exit 1; }
taskset -c 0-5 cmake --build $out/b -j6 >/tmp/c.log 2>&1 || { grep -E 'error|FAILED' -A4 /tmp/c.log | head -60; exit 1; }
grep -E 'warning:' /tmp/c.log | head -8 || true
$out/b/texttest
mkdir -p /usr/share/nos/writer/themes; python $out/src/data/themes.py /usr/share/nos/writer/themes
cp /mnt/d/nOS/packages/nos-shell/core/* /usr/lib/qt6/qml/Nos/Core/
taskset -c 0-5 cmake -S /mnt/d/nOS/packages/nos-shell/plugin -B $out/p -G Ninja -DCMAKE_BUILD_TYPE=Release -Wno-author >/dev/null 2>&1
taskset -c 0-5 cmake --build $out/p -j6 >/tmp/c.log 2>&1 || { grep -E 'error' -A4 /tmp/c.log | head -40; exit 1; }
cp $out/p/libnoscore.so /usr/lib/qt6/qml/Nos/Core/
chmod -R a+rX $out
cat > /tmp/txt.sh <<'IN'
mkdir -p ~/w; cd ~/w; printf 'int main() {\n    return 0;\n}\n' > a.cpp; printf 'one\r\ntwo\r\n' > win.txt; head -c 3000 /dev/urandom > junk.bin; head -c 7000000 /dev/zero | tr '\0' 'x' > big.txt
awk 'BEGIN{for(i=0;i<60000;i++)print "line " i " of a long text with some words in it"}' > long.txt; sha256sum a.cpp win.txt long.txt > sums
T=/var/lib/nos/tt/b/nos-writer
for i in $(seq 1 4000); do echo "int f$i(int a) { return a + $i; } // a comment with words"; done > code.cpp
$T a.cpp win.txt > /tmp/tx1.log 2>&1 & A=$!
sleep 5; $T code.cpp; echo "second left $?"; sleep 4; ps -o time= -p $A; $T long.txt; sleep 6; ps -o time= -p $A; $T junk.bin big.txt nothere.txt; sleep 1
sleep 1; ps -o rss=,time= -p $A; kill $A; wait $A; sha256sum -c sums
mkdir -p ~/.local/state/nos/writer; printf '{"path":"%s/a.cpp","name":"Untitled","code":0,"ends":0,"stamp":"x","text":"recovered"}' ~/w > ~/.local/state/nos/writer/q.json
timeout 5 $T > /tmp/tx2.log 2>&1; ls ~/.local/state/nos/writer; sha256sum -c sums
IN
chmod +x /tmp/txt.sh; rm -f /tmp/txt.out /tmp/tx*.log
runuser -u tester -- env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR=/tmp/tr XDG_CURRENT_DESKTOP=nOS HOME=/home/tester LIBGL_ALWAYS_SOFTWARE=1 sh -c '
  mkdir -p -m700 /tmp/tr; rm -rf ~/w ~/.local/state/nos/writer ~/.config/nos/writer.conf
  timeout 100 taskset -c 0-5 dbus-run-session kwin_wayland --virtual --width 1280 --height 800 --no-lockscreen --exit-with-session "sh -c \"sh /tmp/txt.sh > /tmp/txt.out 2>&1\"" 2>/dev/null' || true
pkill -u tester 2>/dev/null || true
cat /tmp/txt.out; for l in /tmp/tx*.log; do echo "--- $l"; cut -c1-220 $l | grep -vE 'portal|pw_context' | head -12; done
