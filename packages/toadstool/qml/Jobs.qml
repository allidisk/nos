import QtQuick
import Nos.Core
import Toadstool

// Work in progress. Quick jobs finish before this appears.
Column {
    id: jobs
    spacing: 8
    z: 40
    Repeater {
        model: Engine.jobs
        Rectangle {
            id: card
            required property var modelData
            property bool due: false
            visible: due
            width: 290
            height: 70
            radius: Theme.r
            color: Theme.ink
            Timer { interval: 500; running: true; onTriggered: card.due = true }
            Label { x: 16; y: 12; width: parent.width - 64; color: Theme.card; text: card.modelData?.text ?? "" }
            Rectangle {
                x: 16
                y: 44
                width: parent.width - 64
                height: 10
                radius: 5
                color: Qt.alpha(Theme.card, 0.25)
                Rectangle { width: Math.max(10, parent.width * (card.modelData?.percent ?? 0) / 100); height: 10; radius: 5; color: Theme.a; Behavior on width { NumberAnimation { duration: Theme.fast } } }
            }
            Press {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                width: 30
                height: 30
                ringRadius: 15
                Accessible.name: "Stop"
                onClicked: { Sound.play("close"); card.modelData.cancel(); }
                Glyph { anchors.centerIn: parent; width: 15; height: 15; name: "x"; color: Theme.card }
            }
        }
    }
}
