import QtQuick
import Nos.Core

// One kind of update: a tile, a title, a line under it, and room for more.
Rectangle {
    id: c
    property string title
    property string line
    property string glyph
    property color tile: Theme.a
    property alias action: slot.data
    default property alias inner: holder.data
    width: parent ? parent.width : 600
    height: holder.y + holder.height + (holder.height > 0 ? 20 : 4)
    radius: Theme.rLarge
    color: Theme.card
    Rectangle { x: 20; y: 20; width: 46; height: 46; radius: 15; color: c.tile; Glyph { anchors.centerIn: parent; width: 24; height: 24; name: c.glyph } }
    Column {
        id: head
        x: 80
        y: 20
        width: parent.width - 80 - slot.childrenRect.width - 36
        spacing: 2
        Label { width: parent.width; text: c.title; font.pixelSize: 18; font.weight: Font.Black; elide: Text.ElideRight }
        Label { width: parent.width; text: c.line; color: Theme.soft; wrapMode: Text.Wrap; maximumLineCount: 3; font.pixelSize: 14 }
    }
    Item { id: slot; anchors { right: parent.right; rightMargin: 20 } y: 20; width: childrenRect.width; height: 46 }
    Column { id: holder; x: 80; y: Math.max(76, head.y + head.height + 12); width: parent.width - 100; spacing: 8 }
}
