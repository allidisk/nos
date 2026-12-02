import QtQuick
import Nos.Core

Column {
    spacing: 26
    Section {
        title: "Your pair"
        hint: "These colors follow you everywhere."
        Flow {
            width: parent.width
            spacing: 10
            Repeater {
                model: Theme.duos
                Press {
                    id: duo
                    required property var modelData
                    required property int index
                    width: 92
                    height: 94
                    ringRadius: 24
                    Accessible.name: modelData[0]
                    onClicked: { Settings.duo = index; Sound.play("open"); }
                    DuoPill { width: 92; height: 56; pair: duo.modelData }
                    Rectangle { visible: Settings.duo === duo.index; anchors.horizontalCenter: parent.horizontalCenter; y: 60; width: 26; height: 5; radius: 3; color: Theme.ink }
                    Label { y: 70; width: 92; horizontalAlignment: Text.AlignHCenter; text: duo.modelData[0]; font.pixelSize: 14; color: Settings.duo === duo.index ? Theme.ink : Theme.soft }
                }
            }
        }
    }
    Section {
        SwitchRow { text: "Dark mode"; hint: "Easier on your eyes at night."; on: Settings.dark; onToggled: v => Settings.dark = v }
        SwitchRow { text: "Motion"; hint: "Bounces and slides. Turn it off if movement bothers you."; on: Settings.motion; onToggled: v => Settings.motion = v }
    }
    Section {
        title: "Theme"
        Flow {
            width: parent.width
            spacing: 16
            Repeater {
                model: [["Crisp", "In use", Theme.a], ["Slate", "Later", "#7fc4e8"], ["Drift", "Later", "#dfe9f0"], ["Indigo", "Later", "#8f86d9"]]
                Rectangle {
                    id: th
                    required property var modelData
                    required property int index
                    width: 138
                    height: 132
                    radius: Theme.r
                    color: Theme.card
                    opacity: index ? 0.6 : 1
                    Rectangle { x: 12; y: 12; width: 114; height: 62; radius: Theme.rSmall; color: th.modelData[2] }
                    Label { x: 14; y: 80; text: th.modelData[0] }
                    Label { x: 14; y: 101; text: th.modelData[1]; color: Theme.soft; font.pixelSize: 13 }
                }
            }
        }
    }
}
