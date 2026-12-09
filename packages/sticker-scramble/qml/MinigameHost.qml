import QtQuick
import Nos.Ulings

// Runs one minigame: its rules and controls, a count down, the game, then who won and their stickers.
Item {
    id: host
    property string name
    signal done()
    property string phase: "rules"       // rules, count, play, prizes
    property var ready: []                // players (people) who have pressed Ready
    readonly property var people: Game.players.map((p, i) => i).filter(i => !Game.players[i].cpu)
    onPhaseChanged: Sfx.song = phase === "rules" ? "board" : phase === "play" ? "game" : ""
    Component.onCompleted: Sfx.song = "board"
    property int count: 3
    property var prizes: []
    property var given: []
    readonly property var info: Minigames.current ?? Minigames.byId(name)

    Loader {
        id: game
        anchors.fill: parent
        source: "games/" + host.name + ".qml"
        onLoaded: { item.teams = host.info.teams ?? []; }
    }
    Connections {
        target: game.item
        function onFinished(result) {
            if (Qt.application.arguments.includes("--stats")) console.log("RESULT " + host.name + " " + JSON.stringify(result) + " teams " + JSON.stringify(Minigames.current ? Minigames.current.teams : null) + " secs " + Math.round(game.item.elapsed));
            host.prizes = Minigames.prizes(host.info, result);
            host.given = host.prizes.map((n, i) => Game.give(i, n));
            Sfx.play("whistle");
            host.later(1400, () => { host.phase = "prizes"; Sfx.play("fanfare"); });
            host.phase = "over";
        }
    }
    function later(ms, f) { const t = Qt.createQmlObject('import QtQuick; import Scramble; Timer { running: !Game.paused }', host); t.interval = ms; t.triggered.connect(() => { t.destroy(); f(); }); }
    function go() {
        if (phase !== "rules") return;
        phase = "count";
        count = 3;
        Sfx.play("count");
        tick.start();
    }
    Timer {
        id: tick
        interval: 700; repeat: true
        onTriggered: {
            if (--host.count > 0) { Sfx.play("count"); return; }
            stop();
            host.phase = "play";
            Sfx.play("go");
            if (game.item) game.item.running = true;
        }
    }
    // The computer players never need to press to start: if only the computer plays, start by itself.
    Timer { running: host.phase === "rules" && !Game.paused && Game.players.every(p => p.cpu); interval: 2500; onTriggered: host.go() }
    // The pause menu stops the count down and the game itself.
    Connections {
        target: Game
        function onPausedChanged() {
            if (host.phase === "count") tick.running = !Game.paused;
            if (host.phase === "play" && game.item && !game.item.over) game.item.running = !Game.paused;
        }
    }
    function leave() { Game.round = Game.round + 1; Game.changed(); host.done(); }

    Connections {
        target: Seats
        function onPress(seat, btn) {
            if (Game.paused) return;
            if (host.phase === "rules" && btn === "a") {
                const i = Game.players.findIndex(p => p.seat === seat);
                if (i < 0 || host.ready.includes(i)) return;
                host.ready = host.ready.concat([i]);
                Sfx.play("join");
                if (host.people.every(k => host.ready.includes(k))) host.later(350, host.go);
            }
            else if (host.phase === "prizes" && btn === "a") host.leave();
        }
    }

    // The intro: the field in full view, the rules low down, who's on which side, and everyone's Ready.
    Rectangle {
        visible: host.phase === "rules"
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        height: parent.height * 0.62
        gradient: Gradient { GradientStop { position: 0; color: "#0026282e" } GradientStop { position: 0.45; color: "#9926282e" } GradientStop { position: 1; color: "#cc26282e" } }
    }
    Rectangle {
        visible: host.phase === "rules"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 34
        width: Math.min(1040, parent.width - 80); height: rulesCol.implicitHeight + 52
        radius: 32; color: Look.paper; border.width: 5; border.color: Look.ink
        Column {
            id: rulesCol
            x: 36; y: 26; width: parent.width - 72
            spacing: 12
            Row {
                spacing: 18
                Words { text: host.info.name; font.pixelSize: 50; font.weight: Font.Black }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: kindWords.implicitWidth + 28; height: 38; radius: 19; color: Look.ink
                    Words { id: kindWords; anchors.centerIn: parent; color: "white"; font.pixelSize: 18
                            text: ({ ffa: "Everyone for themselves", "2v2": "Two against two", "1v3": "One against three" })[host.info.kind] }
                }
            }
            // The sides, as name chips in each player's color, with a tick once they're ready.
            Row {
                spacing: 14
                Repeater {
                    model: host.info.kind === "ffa" ? [Game.players.map((p, i) => i)] : (host.info.teams ?? [])
                    Row {
                        id: side
                        required property var modelData
                        required property int index
                        spacing: 8
                        Words { visible: side.index > 0; anchors.verticalCenter: parent.verticalCenter; text: "against"; font.pixelSize: 20; color: Look.soft }
                        Repeater {
                            model: side.modelData
                            Rectangle {
                                required property int modelData
                                readonly property var p: Game.players[modelData]
                                readonly property bool ready: p.cpu || host.ready.includes(modelData)
                                width: chip.implicitWidth + 30 + (ready ? 30 : 0); height: 44; radius: 22
                                color: Look.seat[p.seat]; border.width: 3; border.color: Look.ink
                                Row {
                                    anchors.centerIn: parent; spacing: 8
                                    Words { id: chip; text: parent.parent.p.name; font.pixelSize: 21; font.weight: Font.Black; color: "white"; style: Text.Outline; styleColor: Look.ink }
                                    Words { visible: parent.parent.ready; text: "✓"; font.pixelSize: 22; font.weight: Font.Black; color: "white"; style: Text.Outline; styleColor: Look.ink }
                                }
                            }
                        }
                    }
                }
            }
            Words { width: parent.width; wrapMode: Text.Wrap; text: host.info.rules; font.pixelSize: 27 }
            Words { width: parent.width; wrapMode: Text.Wrap; text: "Move: stick, D-pad, arrows or W A S D.   Act: bottom button, Space or E."; font.pixelSize: 19; color: Look.soft }
            Words { visible: Game.lastRound; text: "Last round: stickers count double!"; font.pixelSize: 24; color: Look.seat[0] }
            Row {
                spacing: 16
                Button3 { text: "Ready!"; lit: true; tint: Look.space.sticker; onClicked: host.go() }
                Words { anchors.verticalCenter: parent.verticalCenter; visible: host.people.length > 1
                        text: host.ready.length + " of " + host.people.length + " ready: everyone presses act"; font.pixelSize: 20; color: Look.soft }
            }
        }
    }
    // Count down
    Words {
        visible: host.phase === "count" || host.phase === "over"
        anchors.centerIn: parent
        text: host.phase === "over" ? "Finish!" : host.count
        font.pixelSize: 160; font.weight: Font.Black; color: "white"; style: Text.Outline; styleColor: Look.ink
    }
    // Time left, for games against the clock
    Rectangle {
        visible: host.phase === "play" && game.item && game.item.length > 0 && !game.item.noClock
        anchors.horizontalCenter: parent.horizontalCenter
        y: 18; width: 120; height: 56; radius: 28; color: "white"; border.width: 3; border.color: Look.ink
        Words { anchors.centerIn: parent; text: game.item ? Math.ceil(game.item.timeLeft) : ""; font.pixelSize: 34; font.weight: Font.Black }
    }
    // Prizes
    Rectangle {
        visible: host.phase === "prizes"
        anchors.fill: parent
        color: "#b326282e"
        Column {
            anchors.centerIn: parent
            spacing: 18
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: host.info.name; font.pixelSize: 54; font.weight: Font.Black; color: "white" }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 18
                Repeater {
                    model: Game.players.length
                    Rectangle {
                        id: pc
                        required property int index
                        readonly property var p: Game.players[index]
                        width: 250; height: 330; radius: 24; color: Look.paper; border.width: 5; border.color: Look.seat[p.seat]
                        UlingView { anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 200; height: 170; turnable: false; uling: pc.p.uling
                                    action: (host.prizes[pc.index] ?? 0) > 0 ? "hop" : "" }
                        Words { anchors.horizontalCenter: parent.horizontalCenter; y: 182; text: pc.p.name; font.pixelSize: 22 }
                        Words { anchors.horizontalCenter: parent.horizontalCenter; y: 214; text: "+" + (host.prizes[pc.index] ?? 0); font.pixelSize: 40; font.weight: Font.Black; color: Look.seat[pc.p.seat] }
                        Flow {
                            x: 12; y: 268; width: parent.width - 24; spacing: 2
                            Repeater { model: host.given[pc.index] ?? []; Image { required property string modelData; source: Stickers.url(modelData); width: 44; height: 44; sourceSize: Qt.size(88, 88) } }
                        }
                    }
                }
            }
            Button3 { anchors.horizontalCenter: parent.horizontalCenter; text: "Back to the trail"; lit: true; tint: Look.space.sticker; onClicked: host.leave() }
        }
        Timer { running: host.phase === "prizes" && !Game.paused && Game.players.every(p => p.cpu); interval: 3000; onTriggered: host.leave() }
    }
}
