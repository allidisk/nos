#!/usr/bin/env bash
# Builds one package and takes a screenshot-free smoke run of Photos and Video under a headless KWin (root, in nos-build).
set -euo pipefail
id tester &>/dev/null || useradd -m tester
out=/var/lib/nos/tm; rm -rf $out; mkdir -p $out
# The newest Nos.Core drawings and controls
taskset -c 0-5 pacman -U --noconfirm --overwrite '/usr/lib/qt6/qml/Nos/*' /var/lib/nos/repo/nos-shell-*.zst >/dev/null 2>&1 || true
for p in nos-photos nos-video; do
  cp -r /mnt/d/nOS/packages/$p $out/$p
  taskset -c 0-5 cmake -S $out/$p -B $out/b-$p -G Ninja -Wno-author >/tmp/c.log 2>&1 || { tail -15 /tmp/c.log; exit 1; }
  taskset -c 0-5 cmake --build $out/b-$p -j6 >/tmp/c.log 2>&1 || { grep -E 'error|FAILED' -A4 /tmp/c.log | head -60; exit 1; }
done
cp /mnt/d/nOS/packages/nos-shell/core/* /usr/lib/qt6/qml/Nos/Core/
chmod -R a+rX $out
cat > /tmp/media.sh <<'IN'
mkdir -p ~/Pictures/Trip ~/Videos
cd ~/Pictures
for c in red green blue orange purple; do [ -f $c.jpg ] || ffmpeg -v error -y -f lavfi -i "gradients=s=1600x1000:c0=$c:c1=white:d=1:r=1" -frames:v 1 $c.jpg; done
[ -f Trip/tall.png ] || ffmpeg -v error -y -f lavfi -i "testsrc2=s=600x1000:d=1:r=1" -frames:v 1 Trip/tall.png
[ -f move.gif ] || ffmpeg -v error -y -f lavfi -i "testsrc=s=200x150:d=2:r=5" move.gif
echo broken > broken.jpg
ffmpeg -v error -y -f lavfi -i "testsrc2=s=1280x720:d=90:r=30" -c:v libx264 -preset ultrafast -pix_fmt yuv420p ~/Videos/one.mp4
cp -n ~/Videos/one.mp4 ~/Videos/two.mp4
printf '#EXTM3U\n#EXTINF:5,\nhttp://127.0.0.1:9/x.ts\n' > ~/Videos/sneaky.mp4
printf '1\n00:00:00,000 --> 00:00:30,000\nHello there\n' > ~/Videos/one.srt
B=/var/lib/nos/tm
timeout 6 $B/b-nos-photos/nos-photos > /tmp/ph1.log 2>&1
timeout 6 $B/b-nos-photos/nos-photos ~/Pictures/red.jpg > /tmp/ph2.log 2>&1
timeout 6 $B/b-nos-photos/nos-photos ~/Pictures/broken.jpg > /tmp/ph3.log 2>&1
timeout 12 $B/b-nos-video/nos-video > /tmp/vi1.log 2>&1
timeout 13 $B/b-nos-video/nos-video ~/Videos/one.mp4 > /tmp/vi2.log 2>&1
timeout 6 $B/b-nos-video/nos-video ~/Videos/sneaky.mp4 > /tmp/vi3.log 2>&1
ls -la ~/.cache/thumbnails/x-large | wc -l; cat ~/.local/share/nos/video-places.json
IN
chmod +x /tmp/media.sh
rm -f /tmp/media.out
runuser -u tester -- env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR=/tmp/tr XDG_CURRENT_DESKTOP=nOS HOME=/home/tester LIBGL_ALWAYS_SOFTWARE=1 sh -c '
  mkdir -p -m700 /tmp/tr; rm -rf ~/.cache/thumbnails ~/.local/share/nos/video-places.json
  timeout 150 taskset -c 0-5 dbus-run-session kwin_wayland --virtual --width 1280 --height 800 --no-lockscreen --exit-with-session "sh -c \"sh /tmp/media.sh > /tmp/media.out 2>&1\"" 2>/dev/null' || true
for l in ph1 ph2 ph3 vi1 vi2 vi3; do echo "--- $l"; cut -c1-220 /tmp/$l.log | grep -v portal | head -14; done
echo "--- out"; cat /tmp/media.out
