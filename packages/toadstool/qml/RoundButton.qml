import QtQuick
import Nos.Core

Press {
    id: b
    property string glyph
    property string label
    property bool on: false
    width: 40
    height: 40
    ringRadius: 14
    opacity: enabled ? 1 : 0.35
    Accessible.name: label
    Rectangle {
        anchors.fill: parent
        radius: 14
        color: b.on ? Theme.a : Theme.card
        Glyph { anchors.centerIn: parent; width: 20; height: 20; name: b.glyph; color: b.on ? Theme.onColor : Theme.ink }
    }
}
