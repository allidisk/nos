import QtQuick
import Nos.Core
import Video

// The player.
Item {
    id: w
    property alias player: player
    property bool isFull: false
    readonly property string path: player.file
    property bool broken: false
    signal closed()
    signal fullWanted()
    signal menuWanted(var button, var items)
    signal said(string text)

    function take() { forceActiveFocus(); calm.poke(); }
    function play(path, fresh) {
        keep();
        broken = false;
        player.startAt(fresh ? 0 : Shelf.placeIn(path));
        player.file = path;
        take();
    }
    function keep() { if (player.loaded && player.file) Shelf.remember(player.file, player.ended ? player.duration : player.position, player.duration); }
    function leave() { keep(); player.stop(); closed(); }
    function go(by) { const n = Shelf.neighbor(player.file, by); if (n) play(n); else Sound.play("wall"); }
    function toggle() { player.paused = player.ended ? false : !player.paused; calm.poke(); }
    function nudge(s) { player.skip(s); hint.flash((s > 0 ? "+" : "") + s + " s"); calm.poke(); }
    function louder(by) { player.volume = player.volume + by; hint.flash("Volume " + Math.round(player.volume)); }
    function faster(v) { player.speed = v; hint.flash(v === 1 ? "Normal speed" : v + "x"); }
    function moreItems() {
        const on = (yes, t) => [yes ? "check" : "dots", t];
        return [
            ["camera", "Keep this frame as a picture", () => { const p = player.snapshot(); w.said(p ? "Saved in Pictures" : "That did not work."); }],
            [player.repeat ? "check" : "loop", player.repeat ? "Stop repeating" : "Repeat", () => player.repeat = !player.repeat],
            ["restart", "Start from the beginning", () => player.seekTo(0)],
            ["files", "Show in Toadstool", () => Shelf.showInFolder(player.file)]];
    }
    function wordItems() {
        const list = player.captions;
        const items = [[list.some(c => c.on) ? "words" : "check", "No captions", () => player.pickCaption(0)]];
        for (const c of list) items.push([c.on ? "check" : "words", c.name, () => player.pickCaption(c.id)]);
        if (!list.length) items.push(["info", "Drop a caption file here", () => {}]);
        if (player.sounds.length > 1) { items.push(null); for (const s of player.sounds) items.push([s.on ? "check" : "sound", s.name, () => player.pickSound(s.id)]); }
        return items;
    }
    Keys.onPressed: e => {
        const shift = e.modifiers & Qt.ShiftModifier;
        e.accepted = true;
        if (e.key === Qt.Key_Space || e.key === Qt.Key_K || e.key === Qt.Key_MediaPlay || e.key === Qt.Key_MediaTogglePlayPause || e.key === Qt.Key_MediaPause) w.toggle();
        else if (e.key === Qt.Key_Escape) { if (w.isFull) w.fullWanted(); else w.leave(); }
        else if (e.key === Qt.Key_Backspace) w.leave();
        else if (e.key === Qt.Key_F || e.key === Qt.Key_F11) w.fullWanted();
        else if (e.key === Qt.Key_Left) w.nudge(shift ? -60 : -10);
        else if (e.key === Qt.Key_Right) w.nudge(shift ? 60 : 10);
        else if (e.key === Qt.Key_Up) w.louder(5);
        else if (e.key === Qt.Key_Down) w.louder(-5);
        else if (e.key === Qt.Key_M) { player.muted = !player.muted; hint.flash(player.muted ? "Muted" : "Volume " + Math.round(player.volume)); }
        else if (e.key === Qt.Key_Period) { player.paused = true; player.frame(1); }
        else if (e.key === Qt.Key_Comma) { player.paused = true; player.frame(-1); }
        else if (e.key === Qt.Key_BracketRight) w.faster(Math.min(3, player.speed + 0.25));
        else if (e.key === Qt.Key_BracketLeft) w.faster(Math.max(0.25, player.speed - 0.25));
        else if (e.key === Qt.Key_N || e.key === Qt.Key_PageDown || e.key === Qt.Key_MediaNext) w.go(1);
        else if (e.key === Qt.Key_P || e.key === Qt.Key_PageUp || e.key === Qt.Key_MediaPrevious) w.go(-1);
        else if (e.key === Qt.Key_C) {
            const list = player.captions, i = list.findIndex(c => c.on);
            if (!list.length) { hint.flash("No captions"); return; }
            const next = i + 1 < list.length ? list[i + 1] : null;
            player.pickCaption(next ? next.id : 0);
            hint.flash(next ? next.name : "Captions off");
        }
        else if (e.key >= Qt.Key_0 && e.key <= Qt.Key_9 && player.duration > 0) player.seekTo(player.duration * (e.key - Qt.Key_0) / 10);
        else if (e.key === Qt.Key_Home) player.seekTo(0);
        else e.accepted = false;
        calm.poke();
    }
    Rectangle { anchors.fill: parent; color: "#101114" }
    Player {
        id: player
        anchors.fill: parent
        Component.onCompleted: volume = Number(Shelf.setting("volume", 80))
        onVolumeChanged: saveVolume.restart()
        onPausedChanged: if (paused) w.keep()
        onFailed: { w.broken = true; Sound.play("oops"); }
        onEndedChanged: {
            if (!ended || repeat || !loaded) return;
            w.keep();
            calm.poke();
        }
    }
    // Covers the last frame of whatever played before. The player itself must stay visible: hidden, it has nothing to draw on.
    Rectangle { anchors.fill: parent; visible: !player.loaded; color: "#101114" }
    // Keyboard media keys and the quick panel
    readonly property string told: [player.loaded, player.file, player.paused, player.ended, Math.round(player.duration)].join()
    onToldChanged: Desk.tell(player.loaded ? player.file : "", Shelf.title(player.file), !player.paused && !player.ended, player.duration, Shelf.neighbor(player.file, 1) !== "", Shelf.neighbor(player.file, -1) !== "")
    Connections { target: player; function onPositionChanged() { Desk.here(player.position); } }
    Connections {
        target: Desk
        function onPlayWanted(on) { player.paused = !on; }
        function onStepWanted(by) { w.go(by); }
        function onSkipWanted(s) { player.skip(s); }
        function onGoWanted(s) { player.seekTo(s); }
    }
    Timer { id: saveVolume; interval: 800; onTriggered: Shelf.setSetting("volume", player.volume) }
    Timer { interval: 10000; repeat: true; running: player.loaded && !player.paused; onTriggered: w.keep() }
    // A file with sound only
    Rectangle { visible: player.loaded && !player.hasPicture; anchors.centerIn: parent; width: 150; height: 150; radius: 44; color: "#cbb8ff"; Glyph { anchors.centerIn: parent; width: 78; height: 78; name: "note" } }
    Column {
        visible: w.broken
        anchors.centerIn: parent
        spacing: 12
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 88; height: 88; radius: 26; color: "#ffbf9b"; Glyph { anchors.centerIn: parent; width: 44; height: 44; name: "video" } }
        Label { anchors.horizontalCenter: parent.horizontalCenter; color: "#f3f4f6"; text: "This video can't be played"; font.pixelSize: 22; font.weight: Font.Black }
        Label { anchors.horizontalCenter: parent.horizontalCenter; color: "#a8adb9"; text: "It may be damaged, or still copying." }
    }
    MouseArea {
        id: surface
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.BackButton
        cursorShape: calm.quiet ? Qt.BlankCursor : Qt.ArrowCursor
        onPositionChanged: calm.poke()
        onPressed: w.forceActiveFocus()
        // A single click waits to see whether it becomes a double one.
        onClicked: m => { if (m.button === Qt.BackButton) w.leave(); else if (m.button === Qt.RightButton) w.menuWanted(Qt.point(m.x, m.y), w.moreItems()); else single.restart(); }
        onDoubleClicked: m => { if (m.button === Qt.LeftButton) { single.stop(); w.fullWanted(); } }
        onWheel: e => w.louder(e.angleDelta.y > 0 ? 5 : -5)
        Timer { id: single; interval: 220; onTriggered: w.toggle() }
    }
    Timer { id: calm; property bool quiet: false; function poke() { quiet = false; restart(); } interval: 2600; onTriggered: if (!player.paused && !player.ended && !w.broken && !bottom.over && w.visible) quiet = true }
    Connections { target: player; function onPausedChanged() { calm.poke(); } }

    Rectangle {
        id: hint
        property string text
        function flash(t) { text = t; opacity = 1; gone.restart(); }
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.2
        width: hintText.implicitWidth + 40
        height: 50
        radius: 25
        color: "#cc16181c"
        opacity: 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        Label { id: hintText; anchors.centerIn: parent; text: hint.text; color: "#ffffff"; font.pixelSize: 19 }
        Timer { id: gone; interval: 900; onTriggered: hint.opacity = 0 }
    }
    Item {
        id: over
        anchors.fill: parent
        opacity: calm.quiet ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.med } }
        Rectangle { width: parent.width; height: 90; gradient: Gradient { GradientStop { position: 0; color: "#b0101114" } GradientStop { position: 1; color: "#00101114" } } }
        GlyphButton { id: backButton; x: 16; y: 14; face: "#32353c"; mark: "#f3f4f6"; glyph: "back"; label: "All videos"; onClicked: w.leave() }
        Label { anchors { left: backButton.right; leftMargin: 14; right: parent.right; rightMargin: 20; verticalCenter: backButton.verticalCenter } text: Shelf.title(player.file); color: "#f3f4f6"; font.pixelSize: 18; elide: Text.ElideMiddle }
        Rectangle {
            id: bottom
            readonly property bool over: cover.hovered
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
            height: 112
            radius: Theme.rLarge
            color: "#e6202227"
            HoverHandler { id: cover }
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            Label { id: t1; x: 20; y: 16; width: 64; text: seek.time(seek.pending >= 0 ? seek.pending : player.position); color: "#f3f4f6" }
            Label { id: t2; anchors { right: parent.right; rightMargin: 20 } y: 16; width: 64; horizontalAlignment: Text.AlignRight; text: seek.time(player.duration); color: "#a8adb9" }
            SeekBar { id: seek; anchors { left: t1.right; right: t2.left; margins: 8 } y: 9; position: player.position; duration: player.duration; onSought: (s, exact) => { player.seekTo(s, exact); calm.poke(); } }
            component Dark: GlyphButton { face: hovered ? "#454952" : "transparent"; mark: "#f3f4f6"; tipAbove: true; activeFocusOnTab: true }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 48
                spacing: 8
                Dark { anchors.verticalCenter: parent.verticalCenter; glyph: "prevone"; label: "Previous video"; onClicked: w.go(-1) }
                Dark { anchors.verticalCenter: parent.verticalCenter; glyph: "behind"; label: "Back 10 seconds"; onClicked: w.nudge(-10) }
                GlyphButton { width: 54; height: 54; on: true; ringRadius: Theme.r; tipAbove: true; glyph: player.ended ? "restart" : player.paused ? "play" : "pause"; label: player.ended ? "Watch again" : player.paused ? "Play" : "Pause"; onClicked: w.toggle() }
                Dark { anchors.verticalCenter: parent.verticalCenter; glyph: "ahead"; label: "Ahead 10 seconds"; onClicked: w.nudge(10) }
                Dark { anchors.verticalCenter: parent.verticalCenter; glyph: "nextone"; label: "Next video"; onClicked: w.go(1) }
            }
            Row {
                x: 14
                y: 54
                spacing: 6
                Dark { glyph: player.muted || player.volume === 0 ? "mute" : "sound"; label: player.muted ? "Sound on" : "Mute"; onClicked: player.muted = !player.muted }
                SlideBar { visible: w.width > 760; width: 130; anchors.verticalCenter: parent.verticalCenter; name: "Volume"; value: player.muted ? 0 : player.volume / 100; onMoved: v => player.volume = v * 100 }
            }
            Row {
                anchors { right: parent.right; rightMargin: 14 }
                y: 54
                spacing: 4
                Dark { id: speedButton; glyph: "speed"; label: player.speed === 1 ? "Speed" : "Speed " + player.speed + "x"; on: player.speed !== 1; onClicked: w.menuWanted(speedButton, [0.5, 0.75, 1, 1.25, 1.5, 2].map(v => [player.speed === v ? "check" : "speed", v === 1 ? "Normal" : v + "x", () => w.faster(v)])) }
                Dark { id: wordsButton; glyph: "words"; label: "Captions and sound"; onClicked: w.menuWanted(wordsButton, w.wordItems()) }
                Dark { id: moreButton; glyph: "dots"; label: "More"; onClicked: w.menuWanted(moreButton, w.moreItems()) }
                Dark { glyph: w.isFull ? "unfull" : "full"; label: w.isFull ? "Leave full screen" : "Full screen"; onClicked: w.fullWanted() }
            }
        }
    }
}
