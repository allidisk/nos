import QtQuick
import Nos.Core

// A context menu. Items are [glyph, text, action].
Item {
    id: menu
    property var items: []
    anchors.fill: parent
    visible: false
    z: 50
    function open(x, y, list) {
        items = list;
        box.x = Math.max(8, Math.min(width - box.width - 8, x));
        box.y = Math.max(8, Math.min(height - box.height - 8, y));
        visible = true;
        intro.restart();
    }
    function close() { visible = false; }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: menu.close(); onWheel: w => w.accepted = true }
    Rectangle {
        id: box
        width: 226
        height: col.height + 16
        radius: Theme.r
        color: Theme.card
        border.width: 2
        border.color: Theme.line
        transformOrigin: Item.TopLeft
        NumberAnimation { id: intro; target: box; property: "scale"; from: Theme.med ? 0.85 : 1; to: 1; duration: Theme.fast; easing.type: Theme.spring }
        Column {
            id: col
            x: 8
            y: 8
            width: parent.width - 16
            Repeater {
                model: menu.items
                Press {
                    id: it
                    required property var modelData
                    width: col.width
                    height: 40
                    lift: 1
                    ringRadius: 8
                    Accessible.name: modelData[1]
                    onClicked: { const run = modelData[2]; menu.close(); run(); }
                    Rectangle { anchors.fill: parent; radius: Theme.rSmall; color: it.hovered || it.activeFocus ? Theme.well : "transparent" }
                    Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: it.modelData[0]; color: Theme.ink }
                    Label { x: 40; width: parent.width - 48; anchors.verticalCenter: parent.verticalCenter; text: it.modelData[1] }
                }
            }
        }
    }
}
