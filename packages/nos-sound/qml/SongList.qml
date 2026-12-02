import QtQuick
import Nos.Core
import Sounds

// Songs, one per line.
Item {
    id: page
    property int at: 0
    property bool keyed: false
    readonly property bool numbered: Music.view === "album"
    signal menuWanted(real x, real y, var song)
    signal trashWanted(string path)
    function take() { keys.forceActiveFocus(); }
    function time(s) { s = Math.round(s); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }
    function move(to) {
        keyed = true;
        to = Math.max(0, Math.min(Music.count - 1, to));
        if (to === at) { Sound.play("wall"); return; }
        at = to;
        list.positionViewAtIndex(at, ListView.Contain);
        Sound.play("tick");
    }
    Connections { target: Music; function onChanged() { if (page.at >= Music.count) page.at = Math.max(0, Music.count - 1); } }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            e.accepted = true;
            if (e.key === Qt.Key_Up) page.move(page.at - 1);
            else if (e.key === Qt.Key_Down) page.move(page.at + 1);
            else if (e.key === Qt.Key_PageUp) page.move(page.at - 8);
            else if (e.key === Qt.Key_PageDown) page.move(page.at + 8);
            else if (e.key === Qt.Key_Home) page.move(0);
            else if (e.key === Qt.Key_End) page.move(Music.count - 1);
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && Music.count) Music.playShown(page.at);
            else if (e.key === Qt.Key_Delete && page.keyed && Music.count) page.trashWanted(Music.path(page.at));
            else if (e.key === Qt.Key_Menu && Music.count) page.menuWanted(width / 2, height / 2, Music.song(page.at));
            else e.accepted = false;
        }
    }
    ListView {
        id: list
        anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
        clip: true
        topMargin: 4
        bottomMargin: 16
        boundsBehavior: Flickable.StopAtBounds
        model: Music.count
        reuseItems: true
        delegate: Press {
            id: row
            required property int index
            readonly property var song: Music.revision >= 0 ? Music.song(index) : ({})
            readonly property bool here: song.path !== undefined && song.path === Music.now.path
            width: list.width
            height: 60
            lift: 1
            ring: false
            quiet: true
            activeFocusOnTab: false
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            Accessible.name: song.title ?? ""
            onClicked: b => {
                page.take();
                page.at = index;
                page.keyed = false;
                if (b === Qt.RightButton) { const p = mapToItem(page, width / 2, height / 2); page.menuWanted(p.x, p.y, song); }
                else if (here) Music.toggle(); else Music.playShown(index);
            }
            Rectangle { anchors.fill: parent; anchors.topMargin: 2; anchors.bottomMargin: 2; radius: Theme.r; color: row.here ? Theme.a : row.hovered || menuButton.hovered || heartButton.hovered ? Theme.card : "transparent"; border.width: page.keyed && page.at === row.index ? 4 : 0; border.color: row.here ? Theme.b : Theme.a }
            Label { visible: page.numbered; x: 8; width: 30; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: row.song.track || ""; color: row.here ? Theme.onColor : Theme.soft }
            Cover { id: pic; x: page.numbered ? 50 : 10; anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; path: row.song.path ?? ""; seed: (row.song.album || row.song.path) ?? ""; sound: row.song.sound ?? false }
            Rectangle { visible: row.here; anchors.centerIn: pic; width: 28; height: 28; radius: 14; color: "#ffffff"; Glyph { anchors.centerIn: parent; width: 14; height: 14; name: Music.engine.playing ? "pause" : "play" } }
            readonly property real textX: pic.x + 58
            readonly property bool wide: width > 620
            Label { x: row.textX; y: row.wide ? 20 : 10; width: (row.wide ? row.width * 0.46 : row.width - 160) - 60; text: row.song.title ?? ""; color: row.here ? Theme.onColor : Theme.ink }
            Label { x: row.wide ? row.width * 0.46 + 16 : row.textX; y: row.wide ? 20 : 32; width: row.wide ? row.width * 0.2 : row.width - 220; text: row.song.artist ?? ""; color: row.here ? Theme.onColor : Theme.soft; font.pixelSize: row.wide ? 15 : 13 }
            Label { visible: row.wide && !page.numbered && !heartButton.visible; x: row.width * 0.67 + 16; y: 20; width: row.width * 0.33 - 152; text: row.song.album ?? ""; color: row.here ? Theme.onColor : Theme.soft }
            Row {
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 4
                GlyphButton { id: heartButton; width: 36; height: 36; activeFocusOnTab: false; visible: row.hovered || hovered || menuButton.hovered || (row.song.heart ?? false); glyph: row.song.heart ? "heartfull" : "heart"; label: ""; face: "transparent"; mark: row.here ? Theme.onColor : Theme.ink; onClicked: { Music.setHeart(row.song.path, !row.song.heart); Sound.play("tap"); } }
                GlyphButton { id: menuButton; width: 36; height: 36; activeFocusOnTab: false; visible: row.hovered || hovered || heartButton.hovered; glyph: "dots"; label: ""; face: "transparent"; mark: row.here ? Theme.onColor : Theme.ink; onClicked: { const p = mapToItem(page, 0, height); page.menuWanted(p.x - 230, p.y, row.song); } }
                Label { width: 46; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: row.song.duration > 0 ? page.time(row.song.duration) : ""; color: row.here ? Theme.onColor : Theme.soft }
            }
        }
    }
    Rectangle {
        visible: list.contentHeight > list.height
        anchors.right: parent.right
        anchors.rightMargin: 5
        width: 8
        radius: 4
        color: drag.pressed || drag.containsMouse ? Theme.a : Theme.line
        height: Math.max(40, list.visibleArea.heightRatio * (page.height - 16))
        y: 8 + (page.height - 16 - height) * Math.max(0, Math.min(1, list.visibleArea.yPosition / Math.max(0.0001, 1 - list.visibleArea.heightRatio)))
        MouseArea {
            id: drag
            anchors { fill: parent; leftMargin: -6; rightMargin: -5 }
            hoverEnabled: true
            property real grab: 0
            onPressed: m => grab = m.y
            onPositionChanged: m => { if (pressed) { const y = mapToItem(page, 0, m.y).y - grab - 8; list.contentY = list.originY - list.topMargin + Math.max(0, Math.min(1, y / (page.height - 16 - parent.height))) * (list.contentHeight + list.topMargin + list.bottomMargin - list.height); } }
        }
    }
    Column {
        visible: Music.ready && Music.count === 0
        anchors.centerIn: parent
        spacing: 12
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; radius: 27; color: Music.view === "hearts" ? "#ffd25e" : "#cbb8ff"; Glyph { anchors.centerIn: parent; width: 50; height: 50; name: Music.query ? "search" : Music.view === "hearts" ? "heartfull" : "note" } }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: Music.query ? "Nothing like that here" : Music.view === "hearts" ? "No favorites yet" : "No music yet"; font.pixelSize: 24; font.weight: Font.Black }
        Label { anchors.horizontalCenter: parent.horizontalCenter; visible: !Music.query; text: Music.view === "hearts" ? "Press the heart on a song you love." : "Put some in your Music folder, or drop a song here."; color: Theme.soft }
    }
}
