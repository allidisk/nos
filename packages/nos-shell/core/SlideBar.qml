import QtQuick
import Nos.Core

// A value from 0 to 1.
Item {
    id: s
    property real value: 0
    property real step: 0.05
    property string name
    signal moved(real value)
    signal released()
    height: 34
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: name
    readonly property real pos: Math.max(0, Math.min(1, value))
    Keys.onLeftPressed: { s.moved(Math.max(0, pos - step)); Sound.play("tick"); }
    Keys.onRightPressed: { s.moved(Math.min(1, pos + step)); Sound.play("tick"); }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 16
        radius: 8
        color: Theme.line
        Rectangle { width: 16 + s.pos * (parent.width - 16); height: 16; radius: 8; color: Theme.a }
    }
    Rectangle {
        x: s.pos * (parent.width - 32)
        anchors.verticalCenter: parent.verticalCenter
        width: 32
        height: 32
        radius: 16
        color: Theme.card
        border.width: 5
        border.color: s.activeFocus ? Theme.a : Theme.ink
    }
    MouseArea {
        anchors.fill: parent
        function set(m) { s.moved(Math.max(0, Math.min(1, (m.x - 16) / (width - 32)))); }
        onPressed: m => { s.forceActiveFocus(); set(m); }
        onPositionChanged: m => set(m)
        onReleased: { Sound.play("tap"); s.released(); }
    }
}
