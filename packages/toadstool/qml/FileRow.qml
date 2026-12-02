import QtQuick
import Nos.Core
import Toadstool

// One file or folder in the list view.
Item {
    id: row
    property var window
    property var folder
    required property int index
    required property string name
    required property url url
    required property string kind
    required property bool isDir
    required property url thumb
    required property bool selected
    required property bool isHidden
    required property string sizeText
    required property string dateText
    readonly property bool renamingMe: window.renaming.toString() !== "" && window.renaming.toString() === url.toString()
    Accessible.role: Accessible.ListItem
    Accessible.name: name

    Rectangle {
        anchors.fill: parent
        radius: Theme.r
        color: drop.containsDrag ? Theme.b : row.selected ? Qt.alpha(Theme.a, 0.28) : mouse.containsMouse ? Theme.card : "transparent"
        border.width: row.index === row.window.currentRow ? 3 : 0
        border.color: Theme.a
        FilePicture { id: pic; x: 10; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; kind: row.kind; thumb: row.thumb; opacity: row.isHidden ? 0.5 : 1 }
        Label { visible: !row.renamingMe; x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 330; elide: Text.ElideMiddle; text: row.name }
        Label { anchors { right: date.left; rightMargin: 12; verticalCenter: parent.verticalCenter } width: 90; horizontalAlignment: Text.AlignRight; color: Theme.soft; font.pixelSize: 14; text: row.sizeText }
        Label { id: date; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } width: 150; horizontalAlignment: Text.AlignRight; color: Theme.soft; font.pixelSize: 14; text: row.dateText }
    }
    Item {
        id: ghost
        width: 36
        height: 36
        Drag.active: mouse.drag.active
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.proposedAction: Qt.MoveAction
        Drag.hotSpot: Qt.point(18, 18)
        Drag.mimeData: ({ "text/uri-list": row.folder.selectedUrls.map(u => u.toString()).join("\r\n") })
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: !row.renamingMe
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        drag.target: pressedButtons & Qt.LeftButton && !row.folder.isTrash ? ghost : null
        drag.threshold: 8
        onEntered: Sound.play("tick")
        onPressed: m => {
            row.window.renaming = "";
            row.window.press(row.index, m.modifiers);
            pic.grabToImage(r => ghost.Drag.imageSource = r.url);
            if (m.button === Qt.RightButton) { const p = mapToItem(null, m.x, m.y); row.window.openMenu(p.x, p.y, true); }
        }
        onClicked: m => { if (m.button === Qt.LeftButton && !(m.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) row.folder.select(row.index); }
        onDoubleClicked: m => { if (m.button === Qt.LeftButton) row.window.openRow(row.index); }
        onReleased: { ghost.x = 0; ghost.y = 0; }
    }
    DropArea {
        id: drop
        anchors.fill: parent
        enabled: row.isDir && !row.folder.isTrash && !row.selected
        onDropped: d => { if (d.hasUrls) { Engine.drop(d.urls, row.url, d.proposedAction === Qt.CopyAction); d.accept(); } }
    }
    Loader {
        active: row.renamingMe
        x: 54
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(160, parent.width - 330)
        height: 36
        sourceComponent: Rectangle {
            radius: 10
            color: Theme.card
            border.width: 3
            border.color: Theme.a
            TextInput {
                anchors { fill: parent; margins: 8 }
                verticalAlignment: Text.AlignVCenter
                clip: true
                text: row.name
                color: Theme.ink
                selectionColor: Theme.a
                selectedTextColor: Theme.onColor
                font { family: Theme.font; pixelSize: 15; weight: Font.Bold }
                property bool done: false
                function finish(ok) { if (done) return; done = true; const u = row.url, t = text; row.window.renaming = ""; row.window.focusView(); if (ok) Engine.rename(u, t); }
                Component.onCompleted: { forceActiveFocus(); const dot = row.isDir ? -1 : text.lastIndexOf("."); if (dot > 0) select(0, dot); else selectAll(); }
                onAccepted: finish(true)
                Keys.onEscapePressed: finish(false)
                onActiveFocusChanged: if (!activeFocus) finish(true)
            }
        }
    }
}
