import QtQuick
import Nos.Core
import Toadstool

// What you can do with what you picked. Slides up when something is selected.
Rectangle {
    id: bar
    property var folder
    property var window
    readonly property bool shown: folder.selectedCount > 0 && window.renaming.toString() === ""
    width: row.width + 24
    height: 56
    radius: 28
    color: Theme.ink
    visible: opacity > 0
    opacity: shown ? 1 : 0
    transform: Translate { y: bar.shown ? 0 : 30; Behavior on y { NumberAnimation { duration: Theme.med; easing.type: Theme.spring } } }
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

    component Act: Press {
        id: act
        property string glyph
        property string text
        width: inner.width + 24
        height: 40
        ringRadius: 20
        lift: 1
        Accessible.name: text
        Rectangle {
            anchors.fill: parent
            radius: 20
            color: act.hovered || act.activeFocus ? Theme.a : "transparent"
            Row {
                id: inner
                anchors.centerIn: parent
                spacing: 7
                Glyph { anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; name: act.glyph; color: act.hovered || act.activeFocus ? Theme.onColor : Theme.card }
                Label { anchors.verticalCenter: parent.verticalCenter; text: act.text; font.pixelSize: 14; color: act.hovered || act.activeFocus ? Theme.onColor : Theme.card }
            }
        }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Rectangle { width: Math.max(32, n.width + 18); height: 32; radius: 16; anchors.verticalCenter: parent.verticalCenter; color: Theme.b; Label { id: n; anchors.centerIn: parent; text: bar.folder.selectedCount; color: Theme.onColor } }
        Act { visible: !bar.folder.isTrash; glyph: "copy"; text: "Copy"; onClicked: Engine.copyToClipboard(bar.folder.selectedUrls, false) }
        Act { visible: !bar.folder.isTrash; glyph: "cut"; text: "Cut"; onClicked: Engine.copyToClipboard(bar.folder.selectedUrls, true) }
        Act { visible: !bar.folder.isTrash && bar.folder.selectedCount === 1; glyph: "rename"; text: "Rename"; onClicked: bar.window.startRename() }
        Act { visible: bar.folder.isTrash; glyph: "undo"; text: "Put back"; onClicked: Engine.putBack(bar.folder.selectedUrls) }
        Act { glyph: "trash"; text: bar.folder.isTrash ? "Delete for good" : "Trash"; onClicked: bar.window.removeSelection() }
        Act { glyph: "info"; text: "Info"; onClicked: Engine.showInfo(bar.folder.selectedUrls) }
    }
}
