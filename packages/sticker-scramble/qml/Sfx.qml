pragma Singleton
import QtQuick
import QtCore

// The game's own music and sounds (made by tools/make-sounds.py). Qt Multimedia plays them; if it's missing,
// the game is quiet. Music and sounds can each be turned off in the pause menu, and that is remembered.
QtObject {
    id: sfx
    property string song: ""               // title, board, game, end, or "" for none
    property bool ducked: false            // music quieter, while paused
    readonly property bool musicOn: saved.music
    readonly property bool soundsOn: saved.sounds
    function setMusic(on) { saved.music = on; }
    function setSounds(on) { saved.sounds = on; }

    property Settings saved: Settings { category: "sound"; property bool music: true; property bool sounds: true }
    property var player: null
    property var effects: ({})
    function play(name) {
        if (!saved.sounds || !player) return;
        let e = effects[name];
        if (!e) {
            e = player.effect(name);
            if (!e) return;
            effects[name] = e;
        }
        e.play();
    }
    Component.onCompleted: {
        const c = Qt.createComponent("MusicPlayer.qml");
        if (c.status === Component.Ready) player = c.createObject(sfx, { sfx: sfx });
        else console.log("Sticker Scramble: no Qt Multimedia, so no sound.", c.errorString());
    }
}
