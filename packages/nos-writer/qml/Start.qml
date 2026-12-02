import QtQuick
import Nos.Core
import Writing

// What was open lately, beside an empty page. Typing makes it go away.
Item {
    id: start
    signal picked(string path)
    Column {
        anchors { right: parent.right; rightMargin: 34 }
        y: 30
        width: 320
        spacing: 6
        Label { text: "Lately"; color: Theme.soft; leftPadding: 14; bottomPadding: 4 }
        Repeater {
            model: Shelf.recent.slice(0, Math.max(1, Math.floor((start.height - 80) / 62)))
            Press {
                id: it
                required property var modelData
                width: 320
                height: 56
                lift: 1.01
                activeFocusOnTab: false
                Accessible.name: modelData.name
                onClicked: start.picked(modelData.path)
                Rectangle { anchors.fill: parent; radius: Theme.r; color: it.hovered ? Theme.line : Theme.well }
                Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; radius: 11; color: "#e9d5a6"; Glyph { anchors.centerIn: parent; width: 20; height: 20; name: "doc" } }
                Label { x: 58; y: 9; width: parent.width - 70; text: it.modelData.name }
                Label { x: 58; y: 30; width: parent.width - 70; text: it.modelData.folder; color: Theme.soft; font.pixelSize: 13 }
            }
        }
    }
}
