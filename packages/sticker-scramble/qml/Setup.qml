import QtQuick
import Nos.Ulings

// Who plays. Press act on any keyboard or controller to join; left and right pick your Uling; back leaves.
// The first person in also sets the rounds and how well the computer plays (down to reach them). Empty seats go to the computer.
Item {
    id: s
    signal back()
    signal go()

    // Each seat: { kind: "open" | "person", dev, pick }
    property var slots: [{ kind: "open" }, { kind: "open" }, { kind: "open" }, { kind: "open" }]
    property int rounds: 10
    property int level: 1
    property int row: 0                      // for the first person: 0 their seat, 1 rounds, 2 computer, 3 start
    // Ulings to choose from: "me" first, then the rest of the collection, then a few surprise ones.
    readonly property var choices: {
        const all = Ulings.list.slice();
        all.sort((a, b) => (b.id === Ulings.me) - (a.id === Ulings.me));
        for (let i = 0; i < Math.max(4, 8 - all.length); ++i) { const r = Ulings.random(); r.name = r.name || "Surprise"; all.push(r); }
        return all;
    }
    readonly property var picked: slots.filter(x => x.kind === "person").map(x => x.pick)
    readonly property int host: slots.findIndex(x => x.kind === "person")

    function setSlot(i, v) { const a = slots.slice(); a[i] = v; slots = a; }
    function freePick(from, dir) {
        for (let k = 1; k <= choices.length; ++k) {
            const p = ((from + dir * k) % choices.length + choices.length) % choices.length;
            if (!picked.includes(p)) return p;
        }
        return from;
    }
    function begin() {
        if (host < 0) return;
        const seated = [];
        const used = slots.filter(x => x.kind === "person").map(x => x.pick);
        for (let i = 0; i < 4; ++i) {
            if (slots[i].kind === "person") seated.push({ seat: i, cpu: false, uling: choices[slots[i].pick] });
            else {
                let p = choices.findIndex((c, j) => !used.includes(j));
                if (p < 0) p = 0;
                used.push(p);
                seated.push({ seat: i, cpu: true, level: s.level, uling: choices[p] });
            }
        }
        Game.start(seated, s.rounds);
        Sfx.play("open");
        s.go();
    }
    Component.onCompleted: Seats.clear()

    Rectangle { anchors.fill: parent; color: Look.paper }
    Words { x: 48; y: 32; text: "Who's playing?"; font.pixelSize: 54; font.weight: Font.Black }
    Words { x: 50; y: 104; text: "Press Space, E, or the bottom button on a controller to join."; color: Look.soft; font.pixelSize: 22 }

    Row {
        id: seatRow
        anchors.horizontalCenter: parent.horizontalCenter
        y: 160
        spacing: 22
        Repeater {
            model: 4
            Rectangle {
                id: card
                required property int index
                readonly property var slot: s.slots[index]
                readonly property bool person: slot.kind === "person"
                width: Math.min(270, (s.width - 160) / 4); height: 400
                radius: 28
                color: person ? Look.seat[index] : "#f1ede3"
                border.width: s.host === index && s.row === 0 ? 6 : 3
                border.color: Look.ink
                UlingView {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 20; width: parent.width - 20; height: 250
                    turnable: false
                    visible: card.person
                    uling: card.person ? s.choices[card.slot.pick] : ({})
                }
                Words {
                    visible: card.person
                    anchors.horizontalCenter: parent.horizontalCenter; y: 280
                    width: parent.width - 24; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    text: card.person ? (s.choices[card.slot.pick].name || "Uling") : ""
                    font.pixelSize: 28; font.weight: Font.Black; color: "white"; style: Text.Outline; styleColor: Look.ink
                }
                Words {
                    visible: card.person
                    anchors.horizontalCenter: parent.horizontalCenter; y: 326
                    text: "◀  " + (card.person ? ({ kb1: "Keyboard (arrows)", kb2: "Keyboard (W A S D)" })[card.slot.dev] ?? "Controller" : "") + "  ▶"
                    font.pixelSize: 17; color: "white"
                }
                Column {
                    visible: !card.person
                    anchors.centerIn: parent
                    spacing: 10
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: "Seat " + (card.index + 1); font.pixelSize: 30; font.weight: Font.Black; color: Look.seat[card.index] }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: "Press to join"; color: Look.soft }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: "or the computer plays"; color: Look.soft; font.pixelSize: 18 }
                }
            }
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: seatRow.y + 430
        spacing: 22
        Button3 { text: "Rounds: " + s.rounds; lit: s.row === 1; onClicked: s.rounds = [5, 10, 15, 20][([5, 10, 15, 20].indexOf(s.rounds) + 1) % 4] }
        Button3 { text: "Computer: " + ["Easy", "Normal", "Hard"][s.level]; lit: s.row === 2; onClicked: s.level = (s.level + 1) % 3 }
        Button3 { text: "Start"; tint: Look.space.sticker; lit: s.row === 3; opacity: s.host >= 0 ? 1 : 0.4; onClicked: s.begin() }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 28
        text: s.host >= 0 ? "Seat " + (s.host + 1) + ": down for rounds and the computer, then Start." : ""
        color: Look.soft; font.pixelSize: 20
    }

    Connections {
        target: Seats
        function onDevicePress(dev, b) {
            const mine = Seats.seatOf(dev);
            if (mine < 0) {
                if (b === "a") {
                    const free = s.slots.findIndex(x => x.kind === "open");
                    if (free < 0) return;
                    s.setSlot(free, { kind: "person", dev: dev, pick: s.freePick(-1, 1) });
                    Seats.setDevice(free, dev);
                    Sfx.play("join");
                } else if (b === "b" && s.host < 0) s.back();
                return;
            }
            const slot = s.slots[mine];
            if (mine === s.host && s.row > 0) {
                if (b === "up") s.row = s.row - 1;
                else if (b === "down") s.row = Math.min(3, s.row + 1);
                else if (s.row === 1 && (b === "left" || b === "right")) s.rounds = [5, 10, 15, 20][Math.max(0, Math.min(3, [5, 10, 15, 20].indexOf(s.rounds) + (b === "right" ? 1 : -1)))];
                else if (s.row === 2 && (b === "left" || b === "right")) s.level = Math.max(0, Math.min(2, s.level + (b === "right" ? 1 : -1)));
                else if (b === "a" || b === "start") { if (s.row === 3 || b === "start") s.begin(); else s.row = 3; }
                else if (b === "b") s.row = 0;
                Sfx.play("tap");
                return;
            }
            if (b === "left" || b === "right") { s.setSlot(mine, { kind: "person", dev: dev, pick: s.freePick(slot.pick, b === "right" ? 1 : -1) }); Sfx.play("tap"); }
            else if (b === "down" && mine === s.host) { s.row = 1; Sfx.play("tap"); }
            else if (b === "start") s.begin();
            else if (b === "a" && mine === s.host) { s.row = 3; Sfx.play("tap"); }   // a second press starts
            else if (b === "b") { s.setSlot(mine, { kind: "open" }); Seats.setDevice(mine, ""); Sfx.play("close"); }
        }
    }
}
