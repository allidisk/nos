import QtQuick
import Nos.Core

// A setting that is on or off. The whole row is the button.
Press {
    id: row
    property string text
    property string hint
    property bool on: false
    signal toggled(bool on)
    width: parent ? parent.width : 400
    height: Math.max(58, words.height + 20)
    lift: 1
    Accessible.role: Accessible.CheckBox
    Accessible.name: text
    Accessible.checked: on
    onClicked: { Sound.play("tap"); toggled(!on); }
    Rectangle { anchors.fill: parent; radius: Theme.r; color: row.hovered ? Theme.card : "transparent"; border.width: 0 }
    Column {
        id: words
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 110
        Label { width: parent.width; text: row.text; font.pixelSize: 16 }
        Label { width: parent.width; visible: text !== ""; text: row.hint; color: Theme.soft; font.pixelSize: 14; font.weight: Font.DemiBold; wrapMode: Text.Wrap }
    }
    Rectangle {
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: 60
        height: 34
        radius: 17
        color: row.on ? Theme.a : Theme.line
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Rectangle { x: row.on ? 30 : 4; y: 4; width: 26; height: 26; radius: 13; color: "#ffffff"; Behavior on x { NumberAnimation { duration: Theme.med; easing.type: Theme.spring } } }
    }
}
