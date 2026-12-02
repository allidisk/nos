import QtQuick
import Quickshell
import Quickshell.Wayland
import Nos.Core

// One question, two answers.
PanelWindow {
    id: ask
    screen: Ui.screen
    visible: Ui.question !== null
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nos-ask"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "#881b1e28"
    onVisibleChanged: if (visible) Qt.callLater(() => no.forceActiveFocus())

    function answer(yes) {
        const q = Ui.question;
        Ui.question = null;
        Sfx.play(yes ? "tap" : "close");
        if (yes && q) Quickshell.execDetached(q.action);
    }
    component Answer: Press {
        id: ans
        property string text
        width: 220
        height: 60
        lift: 1
        ringRadius: 6
        Accessible.name: text
        Rectangle { anchors.fill: parent; anchors.margins: 2; radius: Theme.r; color: ans.hovered ? Theme.well : Theme.card; Label { anchors.centerIn: parent; text: ans.text; font.weight: Font.ExtraBold } }
    }
    Rectangle {
        anchors.centerIn: parent
        width: 440
        height: 190
        radius: Theme.rLarge
        color: Theme.card
        Keys.onEscapePressed: ask.answer(false)
        Keys.onLeftPressed: no.forceActiveFocus()
        Keys.onRightPressed: yes.forceActiveFocus()
        Column {
            y: 32
            width: parent.width
            spacing: 6
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 22; font.weight: Font.Black; text: Ui.question?.title ?? "" }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.soft; text: Ui.question?.text ?? "" }
        }
        Rectangle { y: 126; width: parent.width; height: 2; color: Theme.line }
        Row {
            y: 129
            Answer { id: no; text: "Not now"; onClicked: ask.answer(false) }
            Answer { id: yes; text: Ui.question?.yes ?? ""; onClicked: ask.answer(true) }
        }
    }
}
