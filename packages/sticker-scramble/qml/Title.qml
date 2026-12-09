import QtQuick
import Nos.Ulings

// The title: the name, a few Ulings bouncing about, Play and Quit.
Item {
    id: t
    signal go()
    signal quit()
    property int choice: 0

    Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: Look.sky } GradientStop { position: 1; color: "#e9f7ff" } } }
    // Stickers drifting behind.
    Repeater {
        model: 14
        Image {
            required property int index
            source: Stickers.url(Stickers.all()[(index * 7) % 24])
            width: 70 + (index % 3) * 18; height: width
            x: ((index * 733) % 97) / 97 * (t.width - 100)
            y: ((index * 389) % 89) / 89 * (t.height - 100)
            rotation: (index * 37) % 50 - 25
            opacity: 0.55
        }
    }
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.08
        spacing: -16
        StickerTitle { anchors.horizontalCenter: parent.horizontalCenter; text: "Sticker"; fill: Look.seat[0]; size: 104; rotation: -3 }
        StickerTitle { anchors.horizontalCenter: parent.horizontalCenter; text: "Scramble"; fill: Look.seat[3]; size: 104; rotation: 2 }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.42
        Repeater {
            model: 4
            UlingView {
                id: v
                required property int index
                width: 220; height: 240
                turnable: false
                uling: Ulings.list.length > index ? Ulings.list[index] : Ulings.random()
                Timer { interval: 1800 + v.index * 700; repeat: true; running: true; onTriggered: v.action = ["hop", "wave", "spin", "hop"][(v.index + Math.floor(Math.random() * 4)) % 4] }
            }
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: parent.height * 0.08
        spacing: 24
        Button3 { text: "Play"; lit: t.choice === 0; tint: Look.space.sticker; onClicked: t.go() }
        Button3 { text: Sfx.musicOn ? "Music: on" : "Music: off"; lit: t.choice === 1; onClicked: Sfx.setMusic(!Sfx.musicOn) }
        Button3 { text: "Quit"; lit: t.choice === 2; onClicked: t.quit() }
    }
    Connections {
        target: Seats
        function onDevicePress(dev, b) {
            if (b === "left") { t.choice = (t.choice + 2) % 3; Sfx.play("tap"); }
            else if (b === "right") { t.choice = (t.choice + 1) % 3; Sfx.play("tap"); }
            else if (b === "a") { Sfx.play("open"); if (t.choice === 0) t.go(); else if (t.choice === 1) Sfx.setMusic(!Sfx.musicOn); else t.quit(); }
            else if (b === "b") t.quit();
        }
    }
}
