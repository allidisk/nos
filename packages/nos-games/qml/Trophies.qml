import QtQuick
import Nos.Core
import Shelf

// What can be earned in one game, and what was. The game itself keeps count; this only shows it.
Rectangle {
    id: page
    property var game: null
    property var list: []
    anchors.fill: parent
    visible: false
    color: Qt.rgba(0, 0, 0, 0.35)
    z: 35
    function open(g) { game = g; list = Library.achievements(g.id); visible = true; rows.positionViewAtBeginning(); rows.forceActiveFocus(); Sound.play("open"); }
    function close() { visible = false; Sound.play("close"); }
    // Earned while this was open.
    Connections { target: Library; function onChanged() { if (page.visible) page.list = Library.achievements(page.game.id); } }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: page.close() }
    Rectangle {
        anchors.centerIn: parent
        width: 620
        height: Math.min(parent.height - 60, 640)
        radius: Theme.rLarge
        color: Theme.card
        MouseArea { anchors.fill: parent; hoverEnabled: true }
        Column {
            id: head
            anchors { left: parent.left; right: shut.left; top: parent.top; leftMargin: 28; rightMargin: 12; topMargin: 24 }
            spacing: 2
            Label { width: parent.width; elide: Text.ElideRight; text: page.game?.name ?? ""; font.pixelSize: 22; font.weight: Font.Black }
            Label { color: Theme.soft; text: page.list.filter(a => a.unlocked).length + " of " + page.list.length + " achievements" }
        }
        GlyphButton { id: shut; anchors { right: parent.right; top: parent.top; margins: 20 } glyph: "x"; label: "Close"; onClicked: page.close() }
        Rectangle {
            id: bar
            anchors { left: parent.left; right: parent.right; top: head.bottom; leftMargin: 28; rightMargin: 28; topMargin: 14 }
            height: 12
            radius: 6
            color: Theme.well
            Rectangle { height: parent.height; radius: 6; color: Theme.a; visible: width > 0; width: page.list.length ? parent.width * page.list.filter(a => a.unlocked).length / page.list.length : 0 }
        }
        ListView {
            id: rows
            anchors { left: parent.left; right: parent.right; top: bar.bottom; bottom: parent.bottom; leftMargin: 28; rightMargin: 28; topMargin: 16; bottomMargin: 20 }
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds
            model: page.list
            Keys.onEscapePressed: page.close()
            Keys.onUpPressed: flick(0, 900)
            Keys.onDownPressed: flick(0, -900)
            delegate: Rectangle {
                id: row
                required property var modelData
                width: rows.width
                height: Math.max(76, words.height + 24)
                radius: Theme.r
                color: Theme.well
                Rectangle {
                    id: tile
                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    width: 52
                    height: 52
                    radius: 14
                    color: row.modelData.unlocked ? Theme.b : Theme.line
                    opacity: row.modelData.unlocked ? 1 : 0.6
                    Glyph { visible: pic.status !== Image.Ready; anchors.centerIn: parent; width: 26; height: 26; name: row.modelData.unlocked ? "check" : "lock"; color: Theme.onColor }
                    Image { id: pic; anchors { fill: parent; margins: 3 } source: row.modelData.icon; sourceSize: Qt.size(128, 128); fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false; mipmap: true }
                }
                Column {
                    id: words
                    anchors { left: tile.right; leftMargin: 14; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    opacity: row.modelData.unlocked ? 1 : 0.75
                    Label { width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: row.modelData.name; font.pixelSize: 16; font.weight: Font.Black }
                    Label { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: row.modelData.description; color: Theme.soft; font.pixelSize: 13 }
                    Label { visible: text !== ""; text: row.modelData.when !== "" ? "Unlocked " + row.modelData.when : row.modelData.goal > 0 ? row.modelData.progress + " of " + row.modelData.goal : ""; color: Theme.soft; font.pixelSize: 13 }
                }
            }
        }
    }
}
