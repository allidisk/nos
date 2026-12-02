import QtQuick
import Nos.Core

// Where we are in the video. Click or drag to go somewhere else.
Item {
    id: bar
    property real position: 0
    property real duration: 0
    property real pending: -1      // where the drag is
    signal sought(real seconds, bool exact)
    readonly property real part: duration > 0 ? Math.max(0, Math.min(1, (pending >= 0 ? pending : position) / duration)) : 0
    function time(s) {
        s = Math.max(0, Math.round(s));
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, pad = n => String(n).padStart(2, "0");
        return h > 0 ? h + ":" + pad(m) + ":" + pad(s % 60) : m + ":" + pad(s % 60);
    }
    height: 34
    activeFocusOnTab: false
    Accessible.role: Accessible.Slider
    Accessible.name: "Position"
    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: mouse.containsMouse || mouse.pressed ? 14 : 10
        radius: height / 2
        color: "#55ffffff"
        Behavior on height { NumberAnimation { duration: Theme.fast } }
        Rectangle { width: Math.max(height, bar.part * parent.width); height: parent.height; radius: height / 2; color: Theme.a }
    }
    Rectangle {
        x: bar.part * (bar.width - width)
        anchors.verticalCenter: parent.verticalCenter
        width: 22
        height: 22
        radius: 11
        color: "#ffffff"
        border.width: 5
        border.color: Theme.a
    }
    Rectangle {
        visible: mouse.containsMouse && bar.duration > 0
        x: Math.max(0, Math.min(bar.width - width, mouse.mouseX - width / 2))
        y: -34
        width: when.implicitWidth + 20
        height: 30
        radius: 10
        color: "#f3f4f6"
        Label { id: when; anchors.centerIn: parent; text: bar.time(mouse.mouseX / bar.width * bar.duration); color: "#26282e"; font.pixelSize: 13 }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function at(m) { return Math.max(0, Math.min(1, m.x / width)) * bar.duration; }
        onPressed: m => { bar.pending = at(m); bar.sought(bar.pending, false); }
        onPositionChanged: m => { if (pressed) { bar.pending = at(m); slow.start(); } }
        onReleased: m => { slow.stop(); bar.sought(at(m), true); settle.restart(); }
    }
    Timer { id: slow; interval: 90; onTriggered: if (bar.pending >= 0) bar.sought(bar.pending, false) }
    Timer { id: settle; interval: 250; onTriggered: bar.pending = -1 }
}
