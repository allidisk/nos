import QtQuick
import org.kde.kwin.decoration
import Nos.Core

DecorationButton {
    id: b
    property string kind
    width: 34
    height: 32
    visible: enabled
    Rectangle {
        anchors.fill: parent
        radius: 11
        color: !b.hovered ? Theme.well : (b.kind === "close" ? Theme.stop : Theme.b)
        scale: b.pressed ? 0.9 : (b.hovered ? 1.08 : 1)
        readonly property color pen: b.hovered ? Theme.onColor : Theme.ink

        Rectangle { visible: b.kind === "min"; anchors.centerIn: parent; anchors.verticalCenterOffset: 4; width: 12; height: 3; radius: 2; color: parent.pen }
        Rectangle { visible: b.kind === "max"; anchors.centerIn: parent; width: 12; height: 12; radius: 4; color: "transparent"; border.width: 2; border.color: parent.pen }
        Rectangle { visible: b.kind === "close"; anchors.centerIn: parent; width: 14; height: 3; radius: 2; rotation: 45; antialiasing: true; color: parent.pen }
        Rectangle { visible: b.kind === "close"; anchors.centerIn: parent; width: 14; height: 3; radius: 2; rotation: -45; antialiasing: true; color: parent.pen }
    }
}
