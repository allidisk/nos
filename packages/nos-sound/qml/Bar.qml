import QtQuick
import Nos.Core
import Sounds

// What is playing, always at the bottom.
Rectangle {
    id: bar
    signal opened()
    readonly property var engine: Music.engine
    readonly property var now: Music.now
    readonly property bool any: now.path !== undefined
    function time(s) {
        s = Math.max(0, Math.floor(s));
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
        return h > 0 ? h + ":" + String(m).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0") : m + ":" + String(s % 60).padStart(2, "0");
    }
    height: 92
    color: Theme.card

    // Position along the top edge
    Item {
        id: seek
        property real pending: -1
        readonly property real part: bar.engine.duration > 0 ? Math.max(0, Math.min(1, (pending >= 0 ? pending : bar.engine.position) / bar.engine.duration)) : 0
        width: parent.width
        height: 14
        y: -6
        enabled: bar.any
        Accessible.role: Accessible.Slider
        Accessible.name: "Position"
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: mouse.containsMouse || mouse.pressed ? 10 : 6; color: Theme.line; Rectangle { width: seek.part * parent.width; height: parent.height; color: Theme.a } }
        Rectangle { visible: bar.any && (mouse.containsMouse || mouse.pressed); x: seek.part * (parent.width - 18); anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; radius: 9; color: Theme.card; border.width: 5; border.color: Theme.a }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            function at(m) { return Math.max(0, Math.min(1, m.x / width)) * bar.engine.duration; }
            onPressed: m => seek.pending = at(m)
            onPositionChanged: m => { if (pressed) seek.pending = at(m); }
            onReleased: m => { bar.engine.seek(at(m)); seek.pending = -1; }
        }
        Rectangle { visible: mouse.containsMouse && bar.engine.duration > 0; x: Math.max(4, Math.min(seek.width - width - 4, mouse.mouseX - width / 2)); y: -32; width: tip.implicitWidth + 20; height: 28; radius: 10; color: Theme.dark ? "#f3f4f6" : "#26282e"; Label { id: tip; anchors.centerIn: parent; text: bar.time(mouse.mouseX / seek.width * bar.engine.duration); font.pixelSize: 13; color: Theme.dark ? "#26282e" : "#ffffff" } }
    }
    Press {
        id: card
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(160, middle.x - 24)
        height: 64
        lift: 1.01
        enabled: bar.any
        Accessible.name: "Now playing"
        onClicked: bar.opened()
        Cover { id: pic; width: 64; height: 64; path: bar.now.path ?? ""; seed: (bar.now.album || bar.now.path) ?? ""; sound: bar.now.sound ?? false; opacity: bar.any ? 1 : 0.5 }
        Label { x: 78; y: 10; width: parent.width - 84; text: bar.any ? bar.now.title : "Nothing playing"; font.pixelSize: 16; font.weight: Font.ExtraBold; color: bar.any ? Theme.ink : Theme.soft }
        Label { x: 78; y: 34; width: parent.width - 84; text: bar.any ? (bar.now.artist || (bar.now.sound ? "Sound" : "")) : "Pick something"; color: Theme.soft; font.pixelSize: 13 }
    }
    Row {
        id: middle
        anchors.centerIn: parent
        spacing: 8
        GlyphButton { anchors.verticalCenter: parent.verticalCenter; tipAbove: true; glyph: "shuffle"; label: Music.shuffle ? "In order" : "Mix it up"; on: Music.shuffle; face: hovered ? Theme.well : "transparent"; onClicked: { Music.shuffle = !Music.shuffle; Sound.play("tap"); } }
        GlyphButton { anchors.verticalCenter: parent.verticalCenter; tipAbove: true; glyph: "prevone"; label: "Back"; enabled: bar.any; face: hovered ? Theme.well : "transparent"; onClicked: Music.previous() }
        GlyphButton { width: 58; height: 58; on: true; tipAbove: true; glyph: bar.engine.playing ? "pause" : "play"; label: bar.engine.playing ? "Pause" : "Play"; onClicked: Music.toggle() }
        GlyphButton { anchors.verticalCenter: parent.verticalCenter; tipAbove: true; glyph: "nextone"; label: "Next"; enabled: Music.hasNext; face: hovered ? Theme.well : "transparent"; onClicked: Music.next() }
        GlyphButton { anchors.verticalCenter: parent.verticalCenter; tipAbove: true; glyph: "loop"; label: ["Repeat", "Repeat this one", "Stop repeating"][Music.repeat]; on: Music.repeat > 0; face: hovered ? Theme.well : "transparent"; onClicked: { Music.repeat = Music.repeat + 1; Sound.play("tap"); }
            Rectangle { visible: Music.repeat === 2; anchors { right: parent.right; top: parent.top; margins: -4 } width: 18; height: 18; radius: 9; color: Theme.b; Label { anchors.centerIn: parent; text: "1"; font.pixelSize: 12; color: Theme.onColor } } }
    }
    Row {
        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
        spacing: 10
        Label { visible: bar.any && bar.width > 900; anchors.verticalCenter: parent.verticalCenter; text: bar.time(seek.pending >= 0 ? seek.pending : bar.engine.position) + " / " + bar.time(bar.engine.duration); color: Theme.soft; font.pixelSize: 13 }
        GlyphButton { anchors.verticalCenter: parent.verticalCenter; tipAbove: true; visible: bar.any; glyph: bar.now.heart ? "heartfull" : "heart"; label: bar.now.heart ? "Not a favorite" : "Favorite"; face: bar.now.heart ? "#ffd25e" : hovered ? Theme.well : "transparent"; mark: bar.now.heart ? Theme.onColor : Theme.ink; onClicked: { Music.setHeart(bar.now.path, !bar.now.heart); Sound.play("tap"); } }
        GlyphButton { anchors.verticalCenter: parent.verticalCenter; tipAbove: true; visible: bar.any; glyph: "wand"; label: "Play with it"; on: !bar.engine.plain; face: hovered ? Theme.well : "transparent"; onClicked: bar.opened() }
        Glyph { anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: bar.engine.volume === 0 ? "mute" : "sound"; color: Theme.ink }
        SlideBar { anchors.verticalCenter: parent.verticalCenter; width: 100; name: "Volume"; value: bar.engine.volume; onMoved: v => bar.engine.volume = v }
    }
}
