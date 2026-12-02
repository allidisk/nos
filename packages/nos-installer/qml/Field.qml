import QtQuick
import Nos.Core

// A question with a box to answer it in.
Column {
    id: f
    property string label
    property string note
    property bool wrong: false
    property alias text: box.text
    property alias secret: box.secret
    property alias hint: box.hint
    property alias maximumLength: box.maximumLength
    signal edited()
    signal accepted()
    function take() { box.take(); }
    width: 320
    spacing: 6
    Label { text: f.label; font.pixelSize: 14; color: Theme.soft; leftPadding: 4 }
    FieldBox { id: box; width: parent.width; border.width: f.wrong ? 3 : activeFocusInside ? 3 : 0; border.color: f.wrong ? Theme.stop : Theme.a; readonly property bool activeFocusInside: f.activeFocus; onEdited: f.edited(); onAccepted: f.accepted() }
    Label { visible: f.note !== ""; width: parent.width; wrapMode: Text.Wrap; text: f.note; font.pixelSize: 13; color: Theme.soft; leftPadding: 4 }
}
