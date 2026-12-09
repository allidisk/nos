import QtQuick

// The pause menu, on the board and in minigames: Start (P, Tab or Escape on a keyboard) opens it. Anyone can
// work it. Everything stops underneath while it's open.
Rectangle {
    id: menu
    signal quit()
    property bool onBoard: true
    property bool canOpen: false
    property string page: "menu"           // menu, book, rules, sure
    property int pick: 0
    readonly property var items: (onBoard ? ["Resume", "Sticker books", "How to play", "Music", "Sounds", "Quit to the title"] : ["Resume", "How to play", "Music", "Sounds", "Quit to the title"])
    function label(what) { return what === "Music" ? "Music: " + (Sfx.musicOn ? "on" : "off") : what === "Sounds" ? "Sounds: " + (Sfx.soundsOn ? "on" : "off") : what; }
    visible: Game.paused
    color: "#b326282e"
    onVisibleChanged: { page = "menu"; pick = 0; }
    MouseArea { anchors.fill: parent }

    function choose(k) {
        const what = page === "sure" ? (k === 0 ? "Quit" : "Stay") : items[k];
        Sfx.play("tap");
        if (what === "Resume" || what === "Stay") { if (what === "Stay") { page = "menu"; pick = 0; } else Game.paused = false; }
        else if (what === "Sticker books") page = "book";
        else if (what === "How to play") page = "rules";
        else if (what === "Music") Sfx.setMusic(!Sfx.musicOn);
        else if (what === "Sounds") { Sfx.setSounds(!Sfx.soundsOn); Sfx.play("tap"); }
        else if (what === "Quit to the title") { page = "sure"; pick = 1; }
        else if (what === "Quit") { Game.paused = false; menu.quit(); }
    }
    Connections {
        target: Seats
        function onDevicePress(dev, b) {
            if (!menu.visible) { if (b === "start" && menu.canOpen) { Game.paused = true; Sfx.play("open"); } return; }
            if (menu.page === "book" || menu.page === "rules") { if (b === "a" || b === "b" || b === "start") { menu.page = "menu"; Sfx.play("tap"); } return; }
            const n = menu.page === "sure" ? 2 : menu.items.length;
            const across = menu.page === "sure";
            if (b === (across ? "left" : "up")) { menu.pick = (menu.pick + n - 1) % n; Sfx.play("tap"); }
            else if (b === (across ? "right" : "down")) { menu.pick = (menu.pick + 1) % n; Sfx.play("tap"); }
            else if (b === "a") menu.choose(menu.pick);
            else if (b === "b" || b === "start") { if (menu.page === "sure") { menu.page = "menu"; menu.pick = 0; } else Game.paused = false; Sfx.play("tap"); }
        }
    }

    // The menu
    Rectangle {
        visible: menu.page === "menu"
        anchors.centerIn: parent
        width: 460; height: col.implicitHeight + 64; radius: 32
        color: Look.paper; border.width: 5; border.color: Look.ink
        Column {
            id: col
            anchors.horizontalCenter: parent.horizontalCenter
            y: 32
            spacing: 14
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: "Paused"; font.pixelSize: 52; font.weight: Font.Black }
            Repeater {
                model: menu.items
                Button3 {
                    required property string modelData
                    required property int index
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 360
                    text: menu.label(modelData)
                    lit: menu.pick === index
                    tint: index === 0 ? Look.space.sticker : Look.card
                    onClicked: menu.choose(index)
                }
            }
        }
    }
    // Are you sure?
    Rectangle {
        visible: menu.page === "sure"
        anchors.centerIn: parent
        width: 620; height: sureCol.implicitHeight + 64; radius: 32
        color: Look.paper; border.width: 5; border.color: Look.ink
        Column {
            id: sureCol
            x: 36; y: 32; width: parent.width - 72
            spacing: 18
            Words { text: "Quit this game?"; font.pixelSize: 44; font.weight: Font.Black }
            Words { width: parent.width; wrapMode: Text.Wrap; text: "Everyone's stickers from this game will be lost."; font.pixelSize: 24; color: Look.soft }
            Row {
                spacing: 18
                Button3 { text: "Quit"; lit: menu.pick === 0; onClicked: menu.choose(0) }
                Button3 { text: "Keep playing"; lit: menu.pick === 1; tint: Look.space.sticker; onClicked: menu.choose(1) }
            }
        }
    }
    // How to play
    Rectangle {
        visible: menu.page === "rules"
        anchors.centerIn: parent
        width: Math.min(900, parent.width - 100); height: rulesCol.implicitHeight + 64; radius: 32
        color: Look.paper; border.width: 5; border.color: Look.ink
        MouseArea { anchors.fill: parent; onClicked: menu.page = "menu" }
        Column {
            id: rulesCol
            x: 40; y: 32; width: parent.width - 80
            spacing: 12
            Words { text: "How to play"; font.pixelSize: 44; font.weight: Font.Black }
            Repeater {
                model: [
                    "Fill your sticker book. Each sticker is 1 point, and a full set of four is 5 more.",
                    "On your turn, pick a card to move. Swap trades places with someone. Pinch moves 3 and takes a sticker from the first player you pass. Echo moves as far as the last card played.",
                    "Sticker spaces give stickers. A gust blows one away. Trade swaps one with the nearest player. Card gives a special card. Surprise could be anything.",
                    "After everyone moves there's a minigame. Winners get stickers, and in the last round they count double.",
                    "Move: stick, D-pad, arrows or W A S D. Act: bottom button, Space or E. Pause: Start, P, Tab or Escape."]
                Words { required property string modelData; width: rulesCol.width; wrapMode: Text.Wrap; text: modelData; font.pixelSize: 21 }
            }
            Words { text: "Press act to go back."; font.pixelSize: 18; color: Look.soft }
        }
    }
    Book { anchors.fill: parent; visible: menu.page === "book"; onClose: menu.page = "menu" }
}
