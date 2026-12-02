import QtQuick
import Nos.Core
import Reading

// Nothing open yet: what was read lately.
Item {
    id: start
    signal picked(string path)
    signal openWanted()
    Label { x: 40; y: 40; text: "Read something"; font.pixelSize: 30; font.weight: Font.Black }
    GridView {
        id: grid
        anchors { fill: parent; leftMargin: 32; rightMargin: 32; topMargin: 104 }
        readonly property int columns: Math.max(1, Math.floor(width / 300))
        cellWidth: Math.floor(width / columns)
        cellHeight: 96
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: -1
        model: Book.recent
        delegate: Item {
            id: cell
            required property var modelData
            width: grid.cellWidth
            height: grid.cellHeight
            Press {
                anchors { fill: parent; margins: 8 }
                lift: 1.02
                Accessible.name: cell.modelData.name
                onClicked: start.picked(cell.modelData.path)
                Rectangle { anchors.fill: parent; radius: Theme.rLarge; color: Theme.card }
                Rectangle { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 52; height: 52; radius: 16; color: "#e3b7f0"; Glyph { anchors.centerIn: parent; width: 30; height: 30; name: "book" } }
                Label { x: 80; y: 18; width: parent.width - 94; text: cell.modelData.name; font.pixelSize: 16 }
                Label { x: 80; y: 43; width: parent.width - 94; text: cell.modelData.folder; color: Theme.soft; font.pixelSize: 13 }
            }
        }
    }
    Column {
        visible: Book.recent.length === 0
        anchors.centerIn: parent
        spacing: 12
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; radius: 27; color: "#e3b7f0"; Glyph { anchors.centerIn: parent; width: 50; height: 50; name: "book" } }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Nothing read yet"; font.pixelSize: 24; font.weight: Font.Black }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Open a PDF, or drop one here."; color: Theme.soft }
    }
}
