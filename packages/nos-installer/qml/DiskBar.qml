import QtQuick
import Nos.Core
import Install

// A disk as a strip of what is on it. Pieces are { what, label, size, kind }.
Item {
    id: bar
    property var pieces: []
    property real total: 1
    readonly property var paint: ({ "Windows files": "#a9c8ff", "Windows files, locked": "#a9c8ff", "Windows recovery": "#c9ced8", "Windows, reserved": "#c9ced8", "Startup files": "#c9ced8", "Files": "#ffd25e",
        "Linux files": "#cbb8ff", "nOS": Theme.a, "nOS recovery": "#6fd3c5", "nOS start": "#6fd3c5" })
    height: 56
    Row {
        anchors.fill: parent
        spacing: 3
        Repeater {
            id: rep
            model: bar.pieces
            Rectangle {
                id: seg
                required property var modelData
                required property int index
                readonly property bool free: modelData.what === "Free"
                // Slivers stay wide enough to be seen
                width: Math.max(8, (bar.width - 3 * (rep.count - 1) - 8 * rep.count) * Math.min(1, modelData.size / bar.total) + 8)
                height: parent.height
                radius: 12
                color: free ? "transparent" : bar.paint[modelData.what] ?? "#ffbf9b"
                border.width: free ? 3 : 0
                border.color: Theme.line
                Label { visible: seg.width > 92; x: 12; y: 9; width: parent.width - 18; text: seg.modelData.label || seg.modelData.what; font.pixelSize: 14; color: seg.free ? Theme.soft : Theme.onColor }
                Label { visible: seg.width > 92; x: 12; y: 29; width: parent.width - 18; text: Helper.size(seg.modelData.size); font.pixelSize: 12; color: seg.free ? Theme.soft : Theme.onColor; opacity: 0.8 }
            }
        }
    }
}
