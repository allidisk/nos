#!/usr/bin/env bash
# Checks nOS Capture under a headless KWin: pictures, and videos of the screen, an area and a window (root, in nos-build).
set -euo pipefail
id tester &>/dev/null || useradd -m tester
out=/var/lib/nos/tp; rm -rf $out; mkdir -p $out
taskset -c 0-5 cmake -S /mnt/d/nOS/packages/nos-capture -B $out/b -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -Wno-author >/tmp/c.log 2>&1 || { tail -15 /tmp/c.log; exit 1; }
taskset -c 0-5 cmake --build $out/b -j6 >/tmp/c.log 2>&1 || { grep -E 'error|FAILED' -A4 /tmp/c.log | head -60; exit 1; }
grep -E 'warning:' /tmp/c.log | head -8 || true
cmake --install $out/b >/dev/null; cp /mnt/d/nOS/packages/nos-capture/data/*.desktop /usr/share/applications/; cp /mnt/d/nOS/packages/nos-capture/data/*.svg /usr/share/icons/hicolor/scalable/apps/
cp /mnt/d/nOS/packages/nos-shell/core/* /usr/lib/qt6/qml/Nos/Core/
taskset -c 0-5 cmake -S /mnt/d/nOS/packages/nos-shell/plugin -B $out/p -G Ninja -DCMAKE_BUILD_TYPE=Release -Wno-author >/dev/null 2>&1
taskset -c 0-5 cmake --build $out/p -j6 >/tmp/c.log 2>&1 || { grep -E 'error' -A4 /tmp/c.log | head -40; exit 1; }
cp $out/p/libnoscore.so /usr/lib/qt6/qml/Nos/Core/
chmod -R a+rX $out
cat > /tmp/cap.sh <<'IN'
say() { busctl --user call org.nos.Capture /org/nos/Capture org.nos.Capture "$@" 2>&1; }
pipewire >/tmp/pw.log 2>&1 & sleep 1; wireplumber >/tmp/wp.log 2>&1 & sleep 2
pw-cli create-node adapter '{ factory.name=support.null-audio-sink node.name=quiet media.class=Audio/Sink object.linger=true audio.position=[FL FR] }' >/dev/null 2>&1; sleep 1
tinker -e sh -c 'while :; do date +%N; sleep 0.1; done' >/dev/null 2>&1 & sleep 4
nos-capture --screen > /tmp/cp1.log 2>&1 & sleep 4; say State
nos-capture --window; sleep 3
say Do s pick; sleep 3; say State; say Do s cancelx; sleep 1
busctl --user call org.nos.Capture /org/nos/Capture org.nos.Capture State; pkill nos-capture; sleep 1
for kind in screen area window; do
  ffmpeg -v error -f lavfi -i sine=440:d=12 -f wav - | pw-play - & P=$!
  NOS_TEST_FILM=$kind timeout 25 nos-capture --video > /tmp/cp-$kind.log 2>&1 & sleep 5; say State; sleep 4; say Do s stop; sleep 3; say State; pkill nos-capture; wait $P; sleep 1
done
ls -la ~/Pictures/Captures ~/Videos/Captures
for f in ~/Videos/Captures/*.mp4; do ffprobe -v error -show_entries stream=codec_name,width,height,avg_frame_rate,duration,nb_frames -of csv=p=0 "$f"; ffmpeg -hide_banner -i "$f" -af volumedetect -vn -f null - 2>&1 | grep -E 'mean_volume'; done
for f in ~/Pictures/Captures/*.png; do ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$f"; done
IN
chmod +x /tmp/cap.sh; rm -f /tmp/cap.out /tmp/cp*.log
runuser -u tester -- env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR=/tmp/tr XDG_MENU_PREFIX=nos- XDG_CURRENT_DESKTOP=nOS HOME=/home/tester LIBGL_ALWAYS_SOFTWARE=1 sh -c '
  mkdir -p -m700 /tmp/tr; rm -rf ~/Pictures/Captures ~/Videos/Captures; kbuildsycoca6 >/dev/null 2>&1
  timeout 170 taskset -c 0-5 dbus-run-session kwin_wayland --virtual --width 1280 --height 800 --no-lockscreen --exit-with-session "sh -c \"sh /tmp/cap.sh > /tmp/cap.out 2>&1\"" 2>/tmp/kw.log' || true
pkill -u tester 2>/dev/null || true
cat /tmp/cap.out; for l in /tmp/cp*.log; do echo "--- $l"; cut -c1-220 $l | grep -vE 'portal|pw_context' | head -12; done; grep -iE 'permission|denied|capture|not allowed' /tmp/kw.log | head -5
mkdir -p /mnt/d/nOS/out/cap; cp /home/tester/Pictures/Captures/*.png /mnt/d/nOS/out/cap/ 2>/dev/null || true; for f in /home/tester/Videos/Captures/*.mp4; do ffmpeg -v error -y -sseof -1 -i "$f" -frames:v 1 "/mnt/d/nOS/out/cap/$(basename "$f" .mp4).jpg" || true; done
