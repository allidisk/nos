import QtQuick
import Nos.Core

Press {
    id: b
    property string text
    property string glyph
    property bool strong: false
    property color face: Theme.card
    width: inner.width + 40
    height: 46
    opacity: enabled ? 1 : 0.45
    Accessible.name: text
    Rectangle {
        anchors.fill: parent
        radius: Theme.r
        color: b.strong ? Theme.a : b.face
        Row {
            id: inner
            anchors.centerIn: parent
            spacing: 8
            Glyph { visible: b.glyph !== ""; width: 18; height: 18; anchors.verticalCenter: parent.verticalCenter; name: b.glyph; color: b.strong ? Theme.onColor : Theme.ink }
            Label { text: b.text; font.weight: Font.ExtraBold; color: b.strong ? Theme.onColor : Theme.ink }
        }
    }
}
