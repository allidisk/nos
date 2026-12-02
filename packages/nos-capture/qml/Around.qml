import QtQuick
import Nos.Core
import Shots

// Marks the area being recorded, just outside it, and keeps the screen from locking meanwhile.
Window {
    id: w
    readonly property var it: Studio.filmed
    readonly property bool area: it.shape === "area"
    flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput
    color: "transparent"
    screen: Qt.application.screens.find(s => s.name === it.screen) ?? Qt.application.screens[0]
    width: area ? screen.width : 2
    height: area ? screen.height : 2
    visible: false
    Component.onCompleted: { Studio.place(w, area ? 15 : 5, 0, 0, 0); visible = true; Studio.keepAwake(w, true); }
    Component.onDestruction: Studio.keepAwake(w, false)
    Repeater {
        model: w.area ? 4 : 0
        Item {
            id: corner
            required property int index
            readonly property bool east: index % 2
            readonly property bool low: index > 1
            x: east ? w.it.x + w.it.width - 26 + 8 : w.it.x - 8
            y: low ? w.it.y + w.it.height - 26 + 8 : w.it.y - 8
            width: 26
            height: 26
            Rectangle { y: corner.low ? 20 : 0; width: 26; height: 6; radius: 3; color: "#ff7a66" }
            Rectangle { x: corner.east ? 20 : 0; width: 6; height: 26; radius: 3; color: "#ff7a66" }
        }
    }
}
