import QtQuick
import Nos.Core
import Video

// What there is to watch.
Item {
    id: home
    signal opened(string path)
    signal menuWanted(real x, real y, var clip)
    readonly property int columns: Math.max(2, Math.floor((width - 48 + 16) / 246))
    readonly property real card: Math.floor((width - 48 + 16) / columns - 16)
    readonly property var going: Shelf.going.slice(0, columns)
    property int at: 0
    property bool keyed: false
    readonly property var order: going.concat(Shelf.clips)
    function take() { keys.forceActiveFocus(); }
    function time(s) {
        s = Math.round(s);
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
        return h > 0 ? h + ":" + String(m).padStart(2, "0") + ":" + String(s % 60).padStart(2, "0") : m + ":" + String(s % 60).padStart(2, "0");
    }
    function move(to) {
        keyed = true;
        to = Math.max(0, Math.min(order.length - 1, to));
        if (to === at) { Sound.play("wall"); return; }
        at = to;
        Sound.play("tick");
        const it = at < going.length ? goRow.itemAt(at) : all.itemAt(at - going.length);
        if (!it) return;
        const y = it.mapToItem(page, 0, 0).y;
        if (y < flick.contentY) flick.contentY = Math.max(0, y - 60); else if (y + it.height > flick.contentY + flick.height) flick.contentY = y + it.height - flick.height + 24;
    }
    function upDown(dir) {
        const g = going.length;
        if (dir > 0 && at < g) move(g + Math.min(at, Shelf.clips.length - 1));
        else if (dir < 0 && at >= g && at - g < columns) { if (g) move(Math.min(at - g, g - 1)); else Sound.play("wall"); }
        else move(at + dir * columns);
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            e.accepted = true;
            if (e.key === Qt.Key_Left) home.move(home.at - 1);
            else if (e.key === Qt.Key_Right) home.move(home.at + 1);
            else if (e.key === Qt.Key_Up) home.upDown(-1);
            else if (e.key === Qt.Key_Down) home.upDown(1);
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && home.order.length) home.opened(home.order[Math.min(home.at, home.order.length - 1)].path);
            else e.accepted = false;
        }
    }
    component Clip: Press {
        id: clip
        property var info
        property int place
        width: home.card
        height: width * 9 / 16 + 58
        lift: 1.02
        ring: false
        activeFocusOnTab: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        Accessible.name: info.title
        onClicked: b => { home.at = place; home.keyed = false; if (b === Qt.RightButton) { const p = mapToItem(home, width / 2, height / 2); home.menuWanted(p.x, p.y, info); } else home.opened(info.path); }
        Rectangle {
            id: frame
            width: parent.width
            height: width * 9 / 16
            radius: width * 0.065
            color: "#ffbf9b"
            Glyph { visible: shot.status !== Image.Ready; anchors.centerIn: parent; width: 44; height: 44; name: "video" }
            Image { id: shot; anchors.fill: parent; source: clip.info.picture; sourceSize: Qt.size(Math.round(home.card / 20) * 20, Math.round(home.card / 20) * 20 * 9 / 16); asynchronous: true }
            Rectangle { visible: clip.hovered; anchors.centerIn: parent; width: 56; height: 56; radius: 28; color: "#ffffff"; Glyph { anchors.centerIn: parent; width: 26; height: 26; name: "video" } }
            Rectangle { visible: clip.info.length > 0; anchors { right: parent.right; bottom: parent.bottom; margins: 10; bottomMargin: 10 + (clip.info.progress > 0 ? 10 : 0) } width: len.implicitWidth + 16; height: 24; radius: 8; color: "#cc16181c"; Label { id: len; anchors.centerIn: parent; color: "#ffffff"; font.pixelSize: 13; text: home.time(clip.info.length) } }
            Rectangle { visible: clip.info.seen && clip.info.progress === 0; anchors { left: parent.left; top: parent.top; margins: 10 } width: 26; height: 26; radius: 13; color: Theme.b; Glyph { anchors.centerIn: parent; width: 15; height: 15; name: "check" } }
            Rectangle { visible: clip.info.progress > 0; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 } height: 7; radius: 4; color: "#88ffffff"; Rectangle { width: Math.max(7, parent.width * clip.info.progress); height: 7; radius: 4; color: Theme.a } }
            Rectangle { visible: home.keyed && home.at === clip.place; anchors.fill: parent; anchors.margins: -6; radius: parent.radius + 6; color: "transparent"; border.width: 4; border.color: Theme.a }
        }
        Label { y: frame.height + 9; width: parent.width; text: clip.info.title }
        Label { y: frame.height + 30; width: parent.width; text: clip.info.folder; color: Theme.soft; font.pixelSize: 13 }
    }
    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: page.height + 40
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: page
            x: 24
            y: 18
            width: parent.width - 48
            spacing: 14
            Label { visible: home.going.length > 0; text: "Keep watching"; font.pixelSize: 24; font.weight: Font.Black }
            Row { visible: home.going.length > 0; spacing: 16; Repeater { id: goRow; model: home.going; Clip { required property var modelData; required property int index; info: modelData; place: index } } }
            Label { visible: Shelf.clips.length > 0; text: "All videos"; font.pixelSize: 24; font.weight: Font.Black }
            Grid { columns: home.columns; spacing: 16; Repeater { id: all; model: Shelf.clips; Clip { required property var modelData; required property int index; info: modelData; place: home.going.length + index } } }
        }
    }
    Column {
        visible: Shelf.ready && home.order.length === 0
        anchors.centerIn: parent
        spacing: 12
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; radius: 27; color: "#ffbf9b"; Glyph { anchors.centerIn: parent; width: 48; height: 48; name: "video" } }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Nothing to watch yet"; font.pixelSize: 24; font.weight: Font.Black }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Put videos in your Videos folder, or drop one here."; color: Theme.soft }
    }
}
