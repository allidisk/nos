import QtQuick
import Nos.Core

// One line of text to type.
Rectangle {
    id: f
    property alias text: input.text
    property alias maximumLength: input.maximumLength
    property string hint
    property string glyph
    property bool secret: false
    signal accepted()
    signal edited()
    function take() { input.forceActiveFocus(); }
    function pick(from, to) { input.select(from, to); }
    width: 300
    height: 46
    radius: Theme.r
    color: Theme.card
    border.width: input.activeFocus ? 3 : 0
    border.color: Theme.a
    Glyph { visible: f.glyph !== ""; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: f.glyph; color: Theme.soft }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: f.glyph ? 42 : 16; rightMargin: 14 }
        verticalAlignment: Text.AlignVCenter
        clip: true
        color: Theme.ink
        selectionColor: Theme.a
        selectedTextColor: Theme.onColor
        font { family: Theme.font; pixelSize: 16; weight: Font.Bold }
        echoMode: f.secret ? TextInput.Password : TextInput.Normal
        passwordCharacter: "●"
        inputMethodHints: f.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase : Qt.ImhNone
        activeFocusOnTab: true
        Accessible.name: f.hint
        Accessible.passwordEdit: f.secret
        onAccepted: f.accepted()
        onTextEdited: f.edited()
        Label { visible: !input.text; anchors.verticalCenter: parent.verticalCenter; color: Theme.soft; text: f.hint }
    }
}
