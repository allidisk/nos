import QtQuick
import Nos.Core

// Counting up.
Item {
    id: page
    readonly property var watch: Chime.state.watch ?? ({ on: false, held: 0, from: 0, laps: [] })
    readonly property var laps: watch.laps ?? []
    property real now: Date.now()
    readonly property real total: Math.max(0, watch.held + (watch.on ? now - watch.from : 0))
    onWatchChanged: now = Date.now()
    FrameAnimation { running: page.visible && page.watch.on; onTriggered: page.now = Date.now() }
    function take() { keys.forceActiveFocus(); }
    function toggle() { Chime.act("watch", { on: !watch.on }); Sound.play(watch.on ? "close" : "open"); }
    function other() {
        if (watch.on) { if (laps.length >= 999) { Sound.play("wall"); return; } Chime.act("lap"); Sound.play("tap"); }
        else if (total > 0) { Chime.act("clear"); Sound.play("close"); }
    }
    function words(ms) {
        const c = Math.floor(ms / 10), h = Math.floor(c / 360000), m = Math.floor(c / 6000) % 60, s = Math.floor(c / 100) % 60;
        return (h ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(s).padStart(2, "0") + "." + String(c % 100).padStart(2, "0");
    }
    function lap(i) { return laps[i] - (i ? laps[i - 1] : 0); }
    readonly property var marks: {
        if (laps.length < 2) return [-1, -1];
        let a = 0, b = 0;
        for (let i = 1; i < laps.length; i++) { if (lap(i) < lap(a)) a = i; if (lap(i) > lap(b)) b = i; }
        return [a, b];
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onSpacePressed: page.toggle()
        Keys.onPressed: e => { if (e.key === Qt.Key_L || e.key === Qt.Key_R) { page.other(); e.accepted = true; } }
    }
    Label { x: 26; y: 20; text: "Stopwatch"; font.pixelSize: 24; font.weight: Font.Black }
    readonly property bool split: laps.length > 0
    Item {
        id: face
        readonly property real size: Math.min(310, page.height - 290, page.width * (page.split ? 0.5 : 0.8))
        x: (page.split ? page.width * 0.56 : page.width) / 2 - size / 2
        y: 92
        width: size
        height: size
        Behavior on x { NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
        Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.card }
        Repeater {
            model: 60
            Item {
                required property int index
                anchors.fill: parent
                rotation: index * 6
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 16; width: 6; height: parent.index % 5 ? 6 : 14; radius: 3; color: page.total > 0 && (page.total / 1000) % 60 >= parent.index ? Theme.a : Theme.line }
            }
        }
        Item { anchors.fill: parent; rotation: (page.total / 1000 % 60) * 6; Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 26; height: 26; radius: 13; color: Theme.b; border.width: 4; border.color: Theme.card } }
        Label { anchors.centerIn: parent; text: page.words(page.total); font.pixelSize: page.total >= 3600000 ? face.size * 0.14 : face.size * 0.17; font.weight: Font.Black; font.features: ({ "tnum": 1 }) }
    }
    Row {
        id: buttons
        x: face.x + face.width / 2 - width / 2
        y: face.y + face.height + 34
        spacing: 12
        component Big: Press {
            id: big
            property string text
            property string glyph
            property bool strong
            width: 158
            height: 64
            opacity: enabled ? 1 : 0.4
            Accessible.name: text
            Rectangle {
                anchors.fill: parent
                radius: Theme.rLarge
                color: big.strong ? Theme.a : Theme.card
                Row { anchors.centerIn: parent; spacing: 10; Glyph { anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: big.glyph; color: big.strong ? Theme.onColor : Theme.ink } Label { text: big.text; font.pixelSize: 18; font.weight: Font.Black; color: big.strong ? Theme.onColor : Theme.ink } }
            }
        }
        Big { text: page.watch.on ? "Lap" : "Clear"; glyph: page.watch.on ? "flag" : "restart"; enabled: page.watch.on || page.total > 0; onClicked: { page.other(); page.take(); } }
        Big { text: page.watch.on ? "Stop" : page.total > 0 ? "Go on" : "Start"; glyph: page.watch.on ? "pause" : "play"; strong: true; onClicked: { page.toggle(); page.take(); } }
    }
    Label { anchors.horizontalCenter: buttons.horizontalCenter; y: buttons.y + 82; text: "Space starts and stops, L marks a lap"; color: Theme.soft; font.pixelSize: 13 }
    Rectangle {
        visible: page.split
        anchors { right: parent.right; rightMargin: 24; top: parent.top; topMargin: 24; bottom: parent.bottom; bottomMargin: 24 }
        width: page.width * 0.4
        radius: Theme.rLarge
        color: Theme.card
        ListView {
            id: list
            anchors { fill: parent; margins: 12 }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: page.laps.length
            delegate: Item {
                id: row
                required property int index
                readonly property int at: page.laps.length - 1 - index
                readonly property color mark: at === page.marks[0] ? "#b9e28a" : at === page.marks[1] ? "#ffbf9b" : "transparent"
                width: list.width
                height: 44
                Rectangle { anchors { fill: parent; topMargin: 2; bottomMargin: 2 } radius: Theme.r; color: row.mark }
                readonly property color pen: row.mark.a > 0 ? Theme.onColor : Theme.ink
                Label { x: 14; anchors.verticalCenter: parent.verticalCenter; text: row.at === page.marks[0] ? "Fastest" : row.at === page.marks[1] ? "Slowest" : "Lap " + (row.at + 1); color: row.pen }
                Label { anchors { right: parent.right; rightMargin: 116; verticalCenter: parent.verticalCenter } text: page.words(page.lap(row.at)); font.features: ({ "tnum": 1 }); color: row.pen }
                Label { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: page.words(page.laps[row.at]); font.features: ({ "tnum": 1 }); color: row.mark.a > 0 ? Theme.onColor : Theme.soft }
            }
        }
    }
}
