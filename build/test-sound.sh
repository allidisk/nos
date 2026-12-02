#!/usr/bin/env bash
# Checks nOS Sound: the engine on generated tones, then the app against a silent PipeWire under a headless KWin (root, in nos-build).
set -euo pipefail
id tester &>/dev/null || useradd -m tester
out=/var/lib/nos/ts; rm -rf $out; mkdir -p $out
cp -r /mnt/d/nOS/packages/nos-sound $out/src
taskset -c 0-5 cmake -S $out/src -B $out/b -G Ninja -DTESTS=ON -DCMAKE_BUILD_TYPE=Release -Wno-author >/tmp/c.log 2>&1 || { tail -15 /tmp/c.log; exit 1; }
taskset -c 0-5 cmake --build $out/b -j6 >/tmp/c.log 2>&1 || { grep -E 'error|FAILED' -A4 /tmp/c.log | head -70; exit 1; }
grep -E 'warning:' /tmp/c.log | grep nos/ts | head -5 || true
cp /mnt/d/nOS/packages/nos-shell/core/* /usr/lib/qt6/qml/Nos/Core/
cd $out
for e in wav flac mp3 ogg m4a opus; do ffmpeg -v error -y -f lavfi -i "sine=440:d=10:r=44100,volume=3" -ac 2 -metadata title="Tone $e" -metadata artist="The Tones" -metadata album="Test" t.$e; done
./b/soundtest t.wav t.flac t.mp3 t.ogg t.m4a t.opus | grep -vE '^ok' || true
chmod -R a+rX $out
cat > /tmp/snd.sh <<'IN'
mkdir -p ~/Music/Sounds; cp /var/lib/nos/ts/t.* ~/Music/; ffmpeg -v error -i ~/Music/t.wav -t 2 -map_metadata -1 ~/Music/Sounds/one.wav; echo bad > ~/Music/broken.mp3
printf '#EXTM3U\nhttp://127.0.0.1:9/x\n' > ~/Music/sneaky.mp3
pipewire > /tmp/pw.log 2>&1 & sleep 1; wireplumber > /tmp/wp.log 2>&1 & sleep 2
pw-cli create-node adapter '{ factory.name=support.null-audio-sink node.name=quiet media.class=Audio/Sink object.linger=true audio.position=[FL FR] }' >/dev/null 2>&1; sleep 1
P="org.mpris.MediaPlayer2.nossound /org/mpris/MediaPlayer2"
get() { busctl --user get-property $P org.mpris.MediaPlayer2.Player $1; }
/var/lib/nos/ts/b/nos-sound ~/Music/t.flac > /tmp/so.log 2>&1 & A=$!
sleep 5; get PlaybackStatus; get Position; get Metadata | cut -c1-200
/var/lib/nos/ts/b/nos-sound ~/Music/t.ogg; echo "second copy left: $?"; sleep 2; get Metadata | grep -o 'Tone [a-z0-9]*'
busctl --user call $P org.mpris.MediaPlayer2.Player Next; sleep 2; get Metadata | grep -o 'Tone [a-z0-9]*'; get PlaybackStatus
sleep 11; echo "after running on: $(get Metadata | grep -o 'Tone [a-z0-9]*') $(get PlaybackStatus)"
busctl --user call $P org.mpris.MediaPlayer2.Player Pause; sleep 1; get PlaybackStatus; get Position; sleep 1; get Position
busctl --user call $P org.mpris.MediaPlayer2.Player OpenUri s file://$HOME/Music/Sounds/one.wav; sleep 3; get PlaybackStatus; get Position; get Metadata | grep -o "one"
busctl --user call $P org.mpris.MediaPlayer2.Player Play; sleep 1; get PlaybackStatus; get Position; sleep 3; get PlaybackStatus; get Position
kill $A; wait $A; echo "left with $?"
IN
chmod +x /tmp/snd.sh; rm -f /tmp/snd.out
runuser -u tester -- env -u WAYLAND_DISPLAY -u DISPLAY XDG_RUNTIME_DIR=/tmp/tr XDG_CURRENT_DESKTOP=nOS HOME=/home/tester LIBGL_ALWAYS_SOFTWARE=1 sh -c '
  mkdir -p -m700 /tmp/tr; rm -rf ~/Music ~/.cache/nos/music
  timeout 100 taskset -c 0-5 dbus-run-session kwin_wayland --virtual --width 1280 --height 800 --no-lockscreen --exit-with-session "sh -c \"sh /tmp/snd.sh > /tmp/snd.out 2>&1\"" 2>/dev/null' || true
pkill -u tester 2>/dev/null || true
cat /tmp/snd.out; echo "--- app log"; cut -c1-220 /tmp/so.log | grep -v portal | head -20
