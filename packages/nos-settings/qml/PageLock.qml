import QtQuick
import Quickshell
import Nos.Core
import Nos.System

Column {
    spacing: 26
    Section {
        title: "Lock when nobody is here"
        Flow {
            width: parent.width
            spacing: 10
            Repeater {
                model: [[1, "1 minute"], [5, "5 minutes"], [10, "10 minutes"], [30, "30 minutes"], [0, "Never"]]
                PillButton { required property var modelData; text: modelData[1]; strong: Lock.minutes === modelData[0]; onClicked: { Lock.minutes = modelData[0]; Sound.play("tap"); } }
            }
        }
    }
    Section {
        SwitchRow { text: "Lock after sleeping"; on: Lock.onSleep; onToggled: v => Lock.onSleep = v }
        PillButton { glyph: "lock"; text: "Lock now"; onClicked: Quickshell.execDetached(["loginctl", "lock-session"]) }
    }
}
