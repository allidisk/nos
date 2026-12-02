import QtQuick
import Nos.Core

// A clock with hands.
Item {
    id: d
    property int hour
    property int minute
    property int second: 0
    property bool seconds: true
    property color face: Theme.card
    property color mark: Theme.ink
    Rectangle { anchors.fill: parent; radius: width / 2; color: d.face }
    Repeater {
        model: 12
        Item {
            required property int index
            anchors.fill: parent
            rotation: index * 30
            Rectangle {
                readonly property bool main: parent.index % 3 === 0
                anchors.horizontalCenter: parent.horizontalCenter
                y: d.height * 0.07
                width: Math.max(2, d.width * (main ? 0.045 : 0.03))
                height: main ? width * 2 : width
                radius: width / 2
                color: d.mark
                opacity: main ? 1 : 0.4
            }
        }
    }
    component Hand: Item {
        property real turn
        property real reach
        property real thick
        property color paint
        anchors.fill: parent
        rotation: turn
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: d.height * (0.5 - parent.reach); width: Math.max(2, d.width * parent.thick); height: d.height * parent.reach + width / 2; radius: width / 2; color: parent.paint; antialiasing: true }
    }
    Hand { turn: (d.hour % 12 + d.minute / 60) * 30; reach: 0.24; thick: 0.065; paint: d.mark }
    Hand { turn: (d.minute + d.second / 60) * 6; reach: 0.35; thick: 0.05; paint: Theme.a }
    Hand { visible: d.seconds; turn: d.second * 6; reach: 0.39; thick: 0.02; paint: Theme.b }
    Rectangle { anchors.centerIn: parent; width: d.width * 0.1; height: width; radius: width / 2; color: d.mark }
}
