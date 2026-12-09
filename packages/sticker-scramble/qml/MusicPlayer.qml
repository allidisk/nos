import QtQuick
import QtMultimedia

// Plays Sfx's songs, fading from one to the next, and makes its sound effects. Kept apart from Sfx so the game
// still runs (quietly) when Qt Multimedia isn't there.
QtObject {
    id: mp
    property var sfx
    readonly property string want: sfx && sfx.musicOn ? sfx.song : ""
    property string playing: ""
    property real level: 0                 // fades between songs
    onWantChanged: if (want !== playing) { fadeIn.stop(); fadeOut.restart(); }

    function effect(name) {
        return Qt.createQmlObject('import QtMultimedia; SoundEffect { volume: 0.7; source: "' + Qt.resolvedUrl("sounds/" + name + ".wav") + '" }', mp);
    }
    property MediaPlayer music: MediaPlayer {
        loops: MediaPlayer.Infinite
        audioOutput: AudioOutput { volume: 0.45 * mp.level * (mp.sfx && mp.sfx.ducked ? 0.35 : 1) }
    }
    property NumberAnimation fadeOut: NumberAnimation {
        target: mp; property: "level"; to: 0; duration: mp.playing ? 450 : 1
        onFinished: {
            mp.music.stop();
            mp.playing = mp.want;
            if (!mp.playing) return;
            mp.music.source = Qt.resolvedUrl("sounds/music-" + mp.playing + ".ogg");
            mp.music.play();
            mp.fadeIn.restart();
        }
    }
    property NumberAnimation fadeIn: NumberAnimation { target: mp; property: "level"; to: 1; duration: 600 }
}
