import QtQuick

// Everyone's sticker book: each set of four, with how many of each sticker they have.
Rectangle {
    id: book
    signal close()
    color: "#cc26282e"
    MouseArea { anchors.fill: parent; onClicked: book.close() }
    Row {
        anchors.centerIn: parent
        spacing: 18
        Repeater {
            model: Game.players.length
            Rectangle {
                id: page
                required property int index
                readonly property var p: Game.players[index]
                width: Math.min(300, (book.width - 120) / 4); height: col.implicitHeight + 36
                radius: 24; color: Look.paper; border.width: 5; border.color: Look.seat[p.seat]
                Column {
                    id: col
                    x: 16; y: 18; width: parent.width - 32
                    spacing: 8
                    Words { width: parent.width; elide: Text.ElideRight; text: page.p.name; font.pixelSize: 24; font.weight: Font.Black; color: Look.seat[page.p.seat] }
                    Words { text: Game.score(page.index) + " points · " + Game.sets(page.index) + " full sets"; font.pixelSize: 16; color: Look.soft }
                    Repeater {
                        model: Stickers.sets
                        Row {
                            id: setRow
                            required property var modelData
                            spacing: 4
                            Repeater {
                                model: 4
                                Item {
                                    id: slot
                                    required property int index
                                    readonly property string sid: setRow.modelData.id + "." + index
                                    readonly property int have: (Game.revision, page.p.stickers.filter(x => x === sid).length)
                                    width: (col.width - 12) / 4; height: width
                                    Rectangle { anchors.fill: parent; anchors.margins: 3; radius: 10; color: "#ece6d8"; visible: slot.have === 0 }
                                    Image { anchors.fill: parent; source: Stickers.url(slot.sid); sourceSize: Qt.size(120, 120); opacity: slot.have ? 1 : 0.0 }
                                    Words { visible: slot.have > 1; anchors.right: parent.right; anchors.bottom: parent.bottom; text: "×" + slot.have; font.pixelSize: 16; font.weight: Font.Black; style: Text.Outline; styleColor: "white" }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Words { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 24; text: "Each sticker is 1 point. A full set of four is 5 more."; color: "white"; font.pixelSize: 20 }
}
