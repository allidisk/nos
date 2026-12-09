import QtQuick

// A strip of each player's score along the top of a minigame.
Row {
    id: sc
    property var values: []
    property var players: Game.players
    property string unit: ""
    anchors.horizontalCenter: parent.horizontalCenter
    y: 86
    spacing: 14
    Repeater {
        model: sc.players.length
        Rectangle {
            required property int index
            width: 170; height: 54; radius: 27
            color: Look.seat[sc.players[index].seat]; border.width: 3; border.color: Look.ink
            Words { anchors.centerIn: parent; width: parent.width - 20; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    text: sc.players[parent.index].name + "  " + (sc.values[parent.index] ?? 0) + sc.unit; color: "white"; font.pixelSize: 19; style: Text.Outline; styleColor: Look.ink }
        }
    }
}
