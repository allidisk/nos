import QtQuick
import Nos.Core

// A menu. Items are [glyph, text, action]; null draws a line.
Item {
    id: menu
    property var items: []
    signal closed()
    anchors.fill: parent
    visible: false
    z: 50
    // With above, y is where the bottom of the menu goes.
    function open(x, y, list, above) {
        items = list;
        box.x = Math.max(8, Math.min(width - box.width - 8, x));
        box.y = Math.max(8, Math.min(height - box.height - 8, above ? y - box.height : y));
        visible = true;
        intro.restart();
        Sound.play("tap");
        rows.itemAt(0)?.forceActiveFocus();
    }
    function close() { if (!visible) return; visible = false; closed(); }
    function step(by) {
        let i = 0;
        while (i < rows.count && !rows.itemAt(i).activeFocus) i++;
        for (let k = 0; k < rows.count; k++) {
            i = (i + by + rows.count) % rows.count;
            if (rows.itemAt(i).modelData) { rows.itemAt(i).forceActiveFocus(); return; }
        }
    }
    Keys.onEscapePressed: close()
    Keys.onDownPressed: step(1)
    Keys.onUpPressed: step(-1)
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: menu.close(); onWheel: w => w.accepted = true }
    Rectangle {
        id: box
        width: 270
        // Known before the rows exist, so the menu opens in the right place.
        height: 16 + menu.items.reduce((h, i) => h + (i ? 40 : 14), 0)
        radius: Theme.r
        color: Theme.card
        border.width: 2
        border.color: Theme.line
        NumberAnimation { id: intro; target: box; property: "scale"; from: Theme.med ? 0.88 : 1; to: 1; duration: Theme.fast; easing.type: Theme.spring }
        Column {
            id: col
            x: 8
            y: 8
            width: parent.width - 16
            Repeater {
                id: rows
                model: menu.items
                Press {
                    id: it
                    required property var modelData
                    width: col.width
                    height: modelData ? 40 : 14
                    enabled: !!modelData
                    lift: 1
                    ring: false
                    Accessible.name: modelData?.[1] ?? ""
                    onClicked: { const run = modelData[2]; menu.close(); run(); }
                    Rectangle { visible: !it.modelData; anchors.centerIn: parent; width: parent.width - 16; height: 2; color: Theme.line }
                    Rectangle { visible: !!it.modelData; anchors.fill: parent; radius: Theme.rSmall; color: it.hovered || it.activeFocus ? Theme.well : "transparent" }
                    Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: it.modelData?.[0] ?? ""; color: Theme.ink }
                    Label { x: 40; width: parent.width - 48; anchors.verticalCenter: parent.verticalCenter; text: it.modelData?.[1] ?? "" }
                }
            }
        }
    }
}
