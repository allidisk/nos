import QtQuick
import Nos.Core
import Sounds

// Recordings: the big button, and what it made.
Item {
    id: page
    signal menuWanted(real x, real y, var song)
    signal trashWanted(string path)
    signal playWanted(int index)
    signal said(string text)
    property string naming: ""
    readonly property var mic: Music.recorder
    function take() { keys.forceActiveFocus(); }
    function time(s) { s = Math.floor(s); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }
    function record() {
        if (mic.recording) {
            const p = mic.stop();
            Sound.play("close");
            page.said(p ? "Sound saved" : "Nothing was recorded.");
            return;
        }
        if (Music.engine.playing) Music.engine.setPlaying(false);
        if (!mic.start()) { Sound.play("oops"); page.said("There is no microphone to record from."); }
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => { if (e.key === Qt.Key_R && !e.modifiers) { page.record(); e.accepted = true; } }
    }
    Rectangle {
        id: top
        x: 24
        y: 8
        width: parent.width - 48
        height: 132
        radius: Theme.rLarge
        color: page.mic.recording ? "#ffa9bd" : Theme.card
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Press {
            id: big
            x: 22
            anchors.verticalCenter: parent.verticalCenter
            width: 88
            height: 88
            ringRadius: 44
            Accessible.name: page.mic.recording ? "Stop recording" : "Record"
            onClicked: page.record()
            Rectangle { anchors.centerIn: parent; width: 88 + (page.mic.recording ? Math.min(1, page.mic.level * 1.6) * 26 : 0); height: width; radius: width / 2; color: "#ff7a66"; opacity: page.mic.recording ? 0.45 : 0; Behavior on width { NumberAnimation { duration: 70 } } }
            Rectangle { anchors.fill: parent; radius: 44; color: "#ff7a66"; Rectangle { visible: page.mic.recording; anchors.centerIn: parent; width: 32; height: 32; radius: 9; color: "#16181c" } Glyph { visible: !page.mic.recording; anchors.centerIn: parent; width: 44; height: 44; name: "mic" } }
        }
        Label { x: 134; y: 34; text: page.mic.recording ? page.time(page.mic.seconds) : "Record a sound"; font.pixelSize: 28; font.weight: Font.Black; color: page.mic.recording ? Theme.onColor : Theme.ink }
        Label { x: 134; y: 74; width: parent.width - 150; text: page.mic.recording ? "Recording. Press again to stop." : "Press the button, make a noise, then play with it."; color: page.mic.recording ? Theme.onColor : Theme.soft }
    }
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: top.bottom; topMargin: 16; bottom: parent.bottom; leftMargin: 24; rightMargin: 24 }
        clip: true
        spacing: 10
        bottomMargin: 16
        boundsBehavior: Flickable.StopAtBounds
        model: Music.count
        delegate: Press {
            id: row
            required property int index
            readonly property var song: Music.revision >= 0 ? Music.song(index) : ({})
            readonly property bool here: song.path !== undefined && song.path === Music.now.path
            readonly property bool naming: song.path !== undefined && page.naming === song.path
            width: list.width
            height: 68
            lift: 1
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            Accessible.name: song.title ?? ""
            onClicked: b => { if (naming) return; if (b === Qt.RightButton) { const p = mapToItem(page, width / 2, height / 2); page.menuWanted(p.x, p.y, song); } else if (here) Music.toggle(); else page.playWanted(index); }
            Rectangle { anchors.fill: parent; radius: Theme.r; color: row.here ? Theme.a : Theme.card }
            Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 46; height: 46; radius: 23; color: row.here ? "#ffffff" : "#ffd25e"; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: row.here && Music.engine.playing ? "pause" : "play" } }
            Label { visible: !row.naming; x: 74; y: 13; width: parent.width - 260; text: row.song.title ?? ""; font.pixelSize: 17; color: row.here ? Theme.onColor : Theme.ink }
            FieldBox {
                visible: row.naming
                x: 68
                y: 8
                height: 40
                width: Math.min(360, parent.width - 260)
                color: Theme.well
                hint: "Name"
                maximumLength: 60
                onVisibleChanged: if (visible) { text = row.song.title ?? ""; Qt.callLater(take); }
                onAccepted: { if (text.trim() && !Music.rename(row.song.path, text)) page.said("That name is taken, or can't be used."); page.naming = ""; page.take(); }
                Keys.onEscapePressed: { page.naming = ""; page.take(); }
                // The row behind would take these as a press.
                Keys.onReturnPressed: e => e.accepted = true
                Keys.onEnterPressed: e => e.accepted = true
            }
            Label { x: 74; y: 38; text: page.time(row.song.duration ?? 0) + "   " + Qt.formatDateTime(row.song.when, "MMMM d, h:mm AP"); color: row.here ? Theme.onColor : Theme.soft; font.pixelSize: 13; visible: !row.naming }
            Row {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 6
                GlyphButton { face: row.here ? "#40ffffff" : Theme.well; mark: row.here ? Theme.onColor : Theme.ink; glyph: "rename"; label: "Rename"; onClicked: page.naming = row.song.path }
                GlyphButton { face: row.here ? "#40ffffff" : Theme.well; mark: row.here ? Theme.onColor : Theme.ink; glyph: "trash"; label: "Move to the trash"; onClicked: page.trashWanted(row.song.path) }
            }
        }
    }
    Label { visible: Music.ready && Music.count === 0; anchors.horizontalCenter: parent.horizontalCenter; y: top.y + top.height + 90; text: Music.query ? "Nothing like that here" : "Your sounds show up here."; color: Theme.soft }
}
