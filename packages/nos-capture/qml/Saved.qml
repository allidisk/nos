import QtQuick
import Nos.Core
import Shots

// What was just made, for a few seconds.
Window {
    id: w
    flags: Qt.FramelessWindowHint
    color: "transparent"
    width: 400
    height: 168
    visible: false
    readonly property var it: Studio.saved
    Component.onCompleted: { Studio.place(w, 2 | 8, 0, 108, 8); visible = true; }
    Timer { interval: 7000; running: !over.hovered; onTriggered: Studio.dismissSaved() }
    HoverHandler { id: over }
    Rectangle { x: 8; y: 13; width: 384; height: 148; radius: Theme.rLarge; color: Theme.shade }
    Rectangle {
        x: 8
        y: 8
        width: 384
        height: 148
        radius: Theme.rLarge
        color: Theme.card
        NumberAnimation on y { from: Theme.med ? 40 : 8; to: 8; duration: Theme.med; easing.type: Theme.spring }
        Press {
            x: 14
            y: 14
            width: 120
            height: 120
            lift: 1.03
            Accessible.name: "Open"
            onClicked: { Studio.openFile(w.it.path); Sound.play("open"); Studio.dismissSaved(); }
            Rectangle {
                anchors.fill: parent
                radius: Theme.r
                color: Theme.well
                Image { id: pic; anchors { fill: parent; margins: 6 } source: w.it.thumb ?? ""; cache: false; sourceSize: Qt.size(360, 360); fillMode: Image.PreserveAspectFit; asynchronous: true }
                Glyph { visible: pic.status !== Image.Ready; anchors.centerIn: parent; width: 40; height: 40; name: w.it.video ? "video" : "picture"; color: Theme.soft }
                Rectangle { visible: !!w.it.video; anchors.centerIn: parent; width: 40; height: 40; radius: 20; color: "#ffffff"; Glyph { anchors.centerIn: parent; width: 18; height: 18; name: "play" } }
            }
        }
        Label { x: 152; y: 22; width: 180; text: w.it.video ? "Video saved" : w.it.copied ? "Saved and copied" : "Picture saved"; font.pixelSize: 18; font.weight: Font.Black }
        Label { x: 152; y: 48; width: 220; text: w.it.video ? "In Videos, Captures" : "In Pictures, Captures"; color: Theme.soft; font.pixelSize: 13 }
        GlyphButton { x: 342; y: 10; width: 32; height: 32; glyph: "x"; label: ""; face: "transparent"; mark: Theme.soft; Accessible.name: "Close"; onClicked: { Sound.play("close"); Studio.dismissSaved(); } }
        Row {
            x: 152
            y: 86
            spacing: 8
            GlyphButton { visible: !w.it.video; width: 48; height: 48; face: Theme.well; glyph: "rename"; label: "Edit"; tipAbove: true; onClicked: { Studio.editFile(w.it.path); Sound.play("open"); Studio.dismissSaved(); } }
            GlyphButton { width: 48; height: 48; face: Theme.well; glyph: "copy"; label: "Copy"; tipAbove: true; onClicked: { Studio.copyFile(w.it.path); Sound.play("tap"); Studio.dismissSaved(); } }
            GlyphButton { width: 48; height: 48; face: Theme.well; glyph: "files"; label: "Show in Toadstool"; tipAbove: true; onClicked: { Studio.showFile(w.it.path); Sound.play("open"); Studio.dismissSaved(); } }
            GlyphButton { width: 48; height: 48; face: Theme.well; glyph: "trash"; label: "Trash"; tipAbove: true; onClicked: { if (Studio.trash(w.it.path)) Sound.play("close"); else Sound.play("oops"); } }
        }
    }
}
