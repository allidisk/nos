import QtQuick
import Nos.Core
import SmartUpdate

// Started from a snapshot: keep it, or go back to how things were.
Rectangle {
    readonly property var tried: System.snapshots.find(s => s.id === System.trying)
    visible: System.trying !== ""
    width: parent ? parent.width : 600
    height: visible ? col.height + 44 : 0
    radius: Theme.rLarge
    color: Theme.b
    Column {
        id: col
        x: 22
        y: 22
        width: parent.width - 44
        spacing: 12
        Label { width: parent.width; text: "You are trying a snapshot"; color: Theme.onColor; font.pixelSize: 21; font.weight: Font.Black }
        Label { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 5; color: Theme.onColor; text: (parent.parent.tried ? "It is nOS from: " + System.when(parent.parent.tried.at) + ". " : "") + "Your files are the ones you have now, and they are saved as always. Other changes are forgotten when you restart." }
        Row {
            spacing: 10
            PillButton { enabled: System.busy === ""; text: System.busy === "keep" ? "Going back" : "Keep this one"; glyph: "check"; onClicked: { Sound.play("tap"); System.act("keep", System.trying); } }
            PillButton { enabled: System.busy === ""; text: "Restart without keeping"; glyph: "restart"; onClicked: { Sound.play("tap"); System.restart(); } }
        }
    }
}
