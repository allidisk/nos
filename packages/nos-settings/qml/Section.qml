import QtQuick
import Nos.Core

// A titled group of settings.
Column {
    id: s
    property string title
    property string hint
    default property alias content: inner.data
    width: parent ? parent.width : 500
    spacing: 10
    Label { visible: s.title !== ""; text: s.title; font.pixelSize: 18; font.weight: Font.Black }
    Label { visible: s.hint !== ""; width: parent.width; text: s.hint; color: Theme.soft; wrapMode: Text.Wrap }
    Column { id: inner; width: parent.width; spacing: 10 }
}
