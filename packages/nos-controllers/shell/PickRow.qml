import QtQuick
import Nos.Core

// One choice in a list.
Press {
    id: r
    property string text
    property string detail
    property string glyph
    property bool on: false
    width: parent ? parent.width : 400
    height: 52
    lift: 1
    Accessible.role: Accessible.RadioButton
    Accessible.name: text
    Accessible.checked: on
    Rectangle {
        anchors.fill: parent
        radius: Theme.r
        color: r.on ? Theme.a : r.hovered ? Theme.card : Theme.well
        Glyph { id: g; visible: r.glyph !== ""; x: 16; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; name: r.glyph; color: r.on ? Theme.onColor : Theme.ink }
        Label { x: r.glyph ? 48 : 16; width: parent.width - x - 170; anchors.verticalCenter: parent.verticalCenter; text: r.text; color: r.on ? Theme.onColor : Theme.ink }
        Label { anchors { right: parent.right; rightMargin: r.on ? 46 : 16; verticalCenter: parent.verticalCenter } text: r.detail; color: r.on ? Theme.onColor : Theme.soft; font.pixelSize: 14 }
        Glyph { visible: r.on; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } width: 20; height: 20; name: "check" }
    }
}
