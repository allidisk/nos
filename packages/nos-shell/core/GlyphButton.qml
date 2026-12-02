import QtQuick
import Nos.Core

// A square button with one drawing, and a name that shows on hover.
Press {
    id: b
    property string glyph
    property string label
    property bool on: false
    property color face: Theme.card
    property color mark: Theme.ink
    property bool tipAbove: false
    width: 42
    height: 42
    opacity: enabled ? 1 : 0.35
    Accessible.name: label
    z: tip.visible ? 10 : 0
    Rectangle {
        anchors.fill: parent
        radius: Theme.r
        color: b.on ? Theme.a : b.face
        Glyph { anchors.centerIn: parent; width: Math.round(b.width * 0.48); height: width; name: b.glyph; color: b.on ? Theme.onColor : b.mark }
    }
    Rectangle {
        id: tip
        visible: b.hovered && b.label !== "" && wait.done
        // Kept inside the window, so a button in the corner can still be read.
        readonly property real at: visible ? b.mapToItem(null, 0, 0).x : 0
        x: Math.max(6 - at, Math.min((b.Window.window?.width ?? 9999) - at - width - 6, (b.width - width) / 2))
        y: b.tipAbove ? -height - 8 : b.height + 8
        width: words.implicitWidth + 22
        height: 30
        radius: 10
        color: Theme.dark ? "#f3f4f6" : "#26282e"
        Label { id: words; anchors.centerIn: parent; text: b.label; font.pixelSize: 13; color: Theme.dark ? "#26282e" : "#ffffff" }
    }
    Timer { id: wait; property bool done: false; interval: 450; running: b.hovered; onTriggered: done = true; onRunningChanged: if (running) done = false }
}
