import QtQuick
import Nos.Ulings

// The end: everyone on a step by their place, their points, stickers falling, and play again.
Item {
    id: e
    signal again()
    signal home()
    readonly property var order: Game.standings()
    readonly property real k: Math.min(width / 1280, height / 800)
    property int choice: 0
    Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: Look.sky } GradientStop { position: 1; color: Look.paper } } }

    // Stickers from everyone's books, falling and turning.
    Repeater {
        model: 28
        Image {
            id: drop
            required property int index
            readonly property var mine: Game.players[e.order[index % e.order.length]].stickers
            source: Stickers.url(mine.length ? mine[index % mine.length] : "fruit.0")
            width: (44 + (index * 37) % 40) * e.k; height: width
            sourceSize: Qt.size(160, 160)
            x: ((index * 733) % 97) / 97 * (e.width - width)
            opacity: 0.9
            NumberAnimation on y { from: -120 - (index * 211) % 700; to: e.height + 40; duration: 7000 + (index * 523) % 5000; loops: Animation.Infinite }
            NumberAnimation on rotation { from: -30; to: 30 + (index % 3) * 120; duration: 3000 + (index * 311) % 3000; loops: Animation.Infinite }
        }
    }

    StickerTitle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 28 * e.k
        text: Game.players[e.order[0]].name + " wins!"
        fill: Look.seat[Game.players[e.order[0]].seat]
        size: 88 * e.k
        rotation: -2
        SequentialAnimation on scale { loops: Animation.Infinite
            NumberAnimation { to: 1.05; duration: 700; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine } }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: buttons.top; anchors.bottomMargin: 34 * e.k
        spacing: 22 * e.k
        // Second, first, third, fourth
        Repeater {
            model: [1, 0, 2, 3].filter(n => n < e.order.length)
            Column {
                id: step
                anchors.bottom: parent.bottom
                required property int modelData
                readonly property int who: e.order[modelData]
                readonly property var p: Game.players[who]
                spacing: -10 * e.k
                UlingView {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 270 * e.k; height: 290 * e.k; turnable: false; uling: step.p.uling
                    Timer { running: true; interval: step.modelData === 0 ? 1500 : 3200 + step.modelData * 700; repeat: true
                            onTriggered: parent.action = step.modelData === 0 ? ["hop", "wave", "spin"][Math.floor(Math.random() * 3)] : (step.modelData === 3 ? "" : "wave") }
                }
                Rectangle {
                    width: 270 * e.k; height: [260, 210, 175, 150][step.modelData] * e.k; radius: 20 * e.k
                    color: Look.seat[step.p.seat]; border.width: 5; border.color: Look.ink
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 12 * e.k
                        spacing: 2
                        Words { anchors.horizontalCenter: parent.horizontalCenter; text: ["1st", "2nd", "3rd", "4th"][step.modelData]; font.pixelSize: 44 * e.k; font.weight: Font.Black; color: "white"; style: Text.Outline; styleColor: Look.ink }
                        Words { anchors.horizontalCenter: parent.horizontalCenter; text: step.p.name; font.pixelSize: 26 * e.k; font.weight: Font.Black; color: Look.ink }
                        Words { anchors.horizontalCenter: parent.horizontalCenter; text: Game.score(step.who) + " points"; font.pixelSize: 21 * e.k; color: Look.ink }
                        Words { anchors.horizontalCenter: parent.horizontalCenter; visible: step.modelData < 2
                                text: step.p.stickers.length + " stickers · " + Game.sets(step.who) + (Game.sets(step.who) === 1 ? " full set" : " full sets"); font.pixelSize: 18 * e.k; color: Look.ink }
                    }
                }
            }
        }
    }
    Row {
        id: buttons
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 36 * e.k
        spacing: 24
        Button3 { text: "Play again"; lit: e.choice === 0; tint: Look.space.sticker; onClicked: e.again() }
        Button3 { text: "Title"; lit: e.choice === 1; onClicked: e.home() }
    }
    Connections {
        target: Seats
        function onDevicePress(dev, b) {
            if (b === "left" || b === "right") { e.choice = 1 - e.choice; Sfx.play("tap"); }
            else if (b === "a") { if (e.choice === 0) e.again(); else e.home(); }
        }
    }
    Component.onCompleted: Sfx.play("win")
    Timer { running: true; interval: 3200; onTriggered: Sfx.song = "end" }
}
