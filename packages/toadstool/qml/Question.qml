import QtQuick
import Nos.Core
import Toadstool

// Any question from the engine, in one friendly card.
Item {
    id: q
    readonly property var data_: Engine.question
    readonly property var buttons: data_.buttons ?? []
    signal closed()
    visible: buttons.length > 0
    z: 100
    onVisibleChanged: { if (visible) { all.on = false; Qt.callLater(() => choices.itemAt(0)?.forceActiveFocus()); intro.restart(); } else closed(); }
    function answer(id) { Sound.play(id === "cancel" || id === "skip" ? "close" : "tap"); Engine.answer(id, all.on); Qt.callLater(() => { if (q.visible) choices.itemAt(0)?.forceActiveFocus(); }); }

    Rectangle { anchors.fill: parent; color: "#881b1e28"; MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: w => w.accepted = true } }
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(Math.max(440, choicesRow.implicitWidth), q.width - 40)
        height: col.height + 52 + 62
        radius: Theme.rLarge
        color: Theme.card
        NumberAnimation { id: intro; target: card; property: "scale"; from: Theme.med ? 0.85 : 1; to: 1; duration: Theme.med; easing.type: Theme.spring }
        Keys.onEscapePressed: q.answer(q.buttons[0].id)
        Column {
            id: col
            x: 28
            y: 28
            width: parent.width - 56
            spacing: 8
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 3; font.pixelSize: 21; font.weight: Font.Black; text: q.data_.title ?? "" }
            Label { width: parent.width; visible: text !== ""; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 9; color: Theme.soft; text: q.data_.text ?? "" }
            Press {
                id: all
                property bool on: false
                visible: q.data_.all ?? false
                anchors.horizontalCenter: parent.horizontalCenter
                width: 220
                height: 38
                lift: 1
                Accessible.name: "Do this for all of them"
                Accessible.checked: on
                onClicked: { on = !on; Sound.play("tap"); }
                Rectangle { x: 0; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 24; radius: 8; color: all.on ? Theme.a : Theme.well; Glyph { visible: all.on; anchors.centerIn: parent; width: 16; height: 16; name: "check" } }
                Label { x: 34; anchors.verticalCenter: parent.verticalCenter; text: "Do this for all of them" }
            }
        }
        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 61 } height: 2; color: Theme.line }
        Row {
            id: choicesRow
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 60
            Repeater {
                id: choices
                model: q.buttons
                Press {
                    id: c
                    required property var modelData
                    required property int index
                    width: card.width / q.buttons.length
                    height: 60
                    lift: 1
                    ringRadius: 6
                    Accessible.name: modelData.text
                    onClicked: q.answer(modelData.id)
                    Keys.onLeftPressed: choices.itemAt(Math.max(0, index - 1)).forceActiveFocus()
                    Keys.onRightPressed: choices.itemAt(Math.min(choices.count - 1, index + 1)).forceActiveFocus()
                    Rectangle { anchors.fill: parent; anchors.margins: 6; radius: Theme.r; color: c.hovered ? Theme.well : Theme.card }
                    Label { anchors.centerIn: parent; text: c.modelData.text; font.weight: Font.ExtraBold }
                }
            }
        }
    }
}
