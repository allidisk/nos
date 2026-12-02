import QtQuick
import Nos.Core
import Nos.System
import Quickshell

Column {
    spacing: 26
    Row {
        spacing: 10
        Repeater {
            model: [["n", 18, Theme.a], ["O", 32, Theme.b], ["S", 18, Theme.ink]]
            Rectangle { required property var modelData; required property int index; width: 64; height: 64; radius: modelData[1]; color: modelData[2]; Label { anchors.centerIn: parent; text: parent.modelData[0]; font.pixelSize: 38; font.weight: Font.Black; color: parent.index === 2 ? Theme.card : Theme.onColor } }
        }
    }
    Column {
        width: parent.width
        spacing: 8
        Repeater {
            model: About.rows()
            Rectangle {
                required property var modelData
                width: parent.width
                height: 48
                radius: Theme.r
                color: Theme.card
                Label { x: 16; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.name; color: Theme.soft }
                Label { x: 170; width: parent.width - 186; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.value }
            }
        }
    }
    PillButton { text: "Updates and snapshots"; glyph: "loop"; onClicked: { Sound.play("tap"); Quickshell.execDetached(["nos-smart-update"]); } }
    Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; font.pixelSize: 14; text: "An independent project with original art and sound. Built on Arch Linux, KDE's KWin and many other open projects." }
}
