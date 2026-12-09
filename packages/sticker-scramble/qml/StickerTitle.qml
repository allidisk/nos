import QtQuick

// Words cut out like a sticker: a white edge, a dark line, then the color. Used for the game's name.
Item {
    id: st
    property string text
    property color fill
    property real size: 100
    width: face.implicitWidth + size * 0.4; height: face.implicitHeight
    Repeater {
        model: 32
        Words {
            required property int index
            readonly property real r: index < 16 ? st.size * 0.16 : st.size * 0.085
            readonly property real a: (index % 16) * Math.PI / 8
            x: st.size * 0.2 + Math.cos(a) * r; y: Math.sin(a) * r + (index < 16 ? st.size * 0.05 : 0)
            text: st.text; font.pixelSize: st.size; font.weight: Font.Black
            color: index < 16 ? "white" : Look.ink
        }
    }
    Words { id: face; x: st.size * 0.2; text: st.text; font.pixelSize: st.size; font.weight: Font.Black; color: st.fill }
}
