import QtQuick
import Nos.Core

// Where a password goes. Shakes when it was wrong.
Rectangle {
    id: f
    property alias text: input.text
    property alias focused: input.activeFocus
    property bool secret: true
    property string hint: "Password"
    signal accepted(string text)
    signal escaped()
    function take() { input.forceActiveFocus(); }
    function wrong() { input.text = ""; if (Theme.med) shake.restart(); take(); }
    width: 300
    height: 54
    radius: 27
    color: Theme.card
    border.width: input.activeFocus ? 4 : 0
    border.color: Theme.a
    opacity: enabled ? 1 : 0.6
    SequentialAnimation {
        id: shake
        loops: 2
        NumberAnimation { target: move; property: "x"; to: 10; duration: 50 }
        NumberAnimation { target: move; property: "x"; to: -10; duration: 90 }
        NumberAnimation { target: move; property: "x"; to: 0; duration: 50 }
    }
    transform: Translate { id: move }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 24; rightMargin: 60 }
        verticalAlignment: Text.AlignVCenter
        clip: true
        color: Theme.ink
        selectionColor: Theme.a
        selectedTextColor: Theme.onColor
        font { family: Theme.font; pixelSize: 18; weight: Font.Bold }
        echoMode: f.secret ? TextInput.Password : TextInput.Normal
        passwordCharacter: "●"
        passwordMaskDelay: 0
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        Accessible.name: f.hint
        Accessible.passwordEdit: f.secret
        onAccepted: f.accepted(text)
        Keys.onEscapePressed: f.escaped()
        Label { visible: !input.text; anchors.verticalCenter: parent.verticalCenter; color: Theme.soft; font.pixelSize: 16; text: f.hint }
    }
    Press {
        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
        width: 40
        height: 40
        ringRadius: 20
        Accessible.name: "Continue"
        onClicked: f.accepted(input.text)
        Rectangle { anchors.fill: parent; radius: 20; color: Theme.a; Glyph { anchors.centerIn: parent; width: 18; height: 18; name: "forward" } }
    }
}
