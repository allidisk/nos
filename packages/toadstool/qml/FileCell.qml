import QtQuick
import Nos.Core
import Toadstool

// One file or folder in the tile view.
Item {
    id: cell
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
    readonly property bool renamingMe: window.renaming.toString() !== "" && window.renaming.toString() === url.toString()
    readonly property bool dropHere: drop.containsDrag

    Accessible.role: Accessible.ListItem
    Accessible.name: name

    Rectangle {
        id: plate
        anchors.fill: parent
        anchors.margins: 5
        radius: Theme.r
        color: cell.dropHere ? Theme.b : cell.selected ? Qt.alpha(Theme.a, 0.28) : mouse.containsMouse ? Theme.card : "transparent"
        border.width: cell.index === cell.window.currentRow ? 3 : 0
        border.color: Theme.a
        Behavior on color { ColorAnimation { duration: Theme.fast } }

        FilePicture {
            id: pic
            anchors.horizontalCenter: parent.horizontalCenter
            y: 14
            width: 78
            height: 78
            kind: cell.kind
            thumb: cell.thumb
            opacity: cell.isHidden ? 0.5 : 1
            scale: mouse.pressed ? 0.94 : (mouse.containsMouse || cell.dropHere) ? 1.06 : 1
            Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Theme.spring } }
        }
        Label {
            visible: !cell.renamingMe
            anchors { left: parent.left; right: parent.right; top: pic.bottom; margins: 8 }
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            lineHeight: 0.95
            color: cell.dropHere ? Theme.onColor : Theme.ink
            text: cell.name
            font.pixelSize: 14
        }
    }
    // Dragging out
    Item {
        id: ghost
        width: 78
        height: 78
        Drag.active: mouse.drag.active
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.proposedAction: Qt.MoveAction
        Drag.hotSpot: Qt.point(39, 39)
        Drag.mimeData: ({ "text/uri-list": cell.folder.selectedUrls.map(u => u.toString()).join("\r\n") })
    }
    MouseArea {
        id: mouse
        anchors.fill: plate
        enabled: !cell.renamingMe
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        drag.target: pressedButtons & Qt.LeftButton && !cell.folder.isTrash ? ghost : null
        drag.threshold: 8
        onEntered: Sound.play("tick")
        onPressed: m => {
            cell.window.renaming = "";
            cell.window.press(cell.index, m.modifiers);
            pic.grabToImage(r => ghost.Drag.imageSource = r.url);
            if (m.button === Qt.RightButton) { const p = mapToItem(null, m.x, m.y); cell.window.openMenu(p.x, p.y, true); }
        }
        onClicked: m => { if (m.button === Qt.LeftButton && !(m.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) cell.folder.select(cell.index); }
        onDoubleClicked: m => { if (m.button === Qt.LeftButton) cell.window.openRow(cell.index); }
        onReleased: { ghost.x = 0; ghost.y = 0; }
    }
    DropArea {
        id: drop
        anchors.fill: plate
        enabled: cell.isDir && !cell.folder.isTrash && !cell.selected
        onDropped: d => { if (d.hasUrls) { Engine.drop(d.urls, cell.url, d.proposedAction === Qt.CopyAction); d.accept(); } }
    }
    Loader {
        active: cell.renamingMe
        x: 9
        y: 100
        width: parent.width - 18
        height: 34
        sourceComponent: RenameBox {}
    }
    component RenameBox: Rectangle {
        radius: 10
        color: Theme.card
        border.width: 3
        border.color: Theme.a
        TextInput {
            id: edit
            anchors { fill: parent; margins: 8 }
            verticalAlignment: Text.AlignVCenter
            clip: true
            text: cell.name
            color: Theme.ink
            selectionColor: Theme.a
            selectedTextColor: Theme.onColor
            font { family: Theme.font; pixelSize: 14; weight: Font.Bold }
            property bool done: false
            function finish(ok) { if (done) return; done = true; const u = cell.url, t = text; cell.window.renaming = ""; cell.window.focusView(); if (ok) Engine.rename(u, t); }
            Component.onCompleted: { forceActiveFocus(); const dot = cell.isDir ? -1 : text.lastIndexOf("."); if (dot > 0) select(0, dot); else selectAll(); }
            onAccepted: finish(true)
            Keys.onEscapePressed: finish(false)
            onActiveFocusChanged: if (!activeFocus) finish(true)
        }
    }
}
