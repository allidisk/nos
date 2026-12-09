import QtQuick

// A big, friendly button. "lit" shows it is the one a controller or the keys would press.
Rectangle {
    id: b
    property string text
    property bool lit: false
    property color tint: Look.card
    signal clicked()
    implicitWidth: Math.max(180, label.implicitWidth + 56)
    implicitHeight: 64
    radius: 32
    color: lit ? Look.ink : tint
    border.width: 4
    border.color: Look.ink
    scale: area.pressed ? 0.96 : lit ? 1.05 : 1
    Behavior on scale { NumberAnimation { duration: 120 } }
    Words { id: label; anchors.centerIn: parent; text: b.text; font.pixelSize: 26; font.weight: Font.Black; color: b.lit ? "white" : Look.ink }
    MouseArea { id: area; anchors.fill: parent; onClicked: { Sfx.play("tap"); b.clicked(); } }
}
