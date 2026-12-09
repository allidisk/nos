import QtQuick
import QtQuick3D
import Scramble

// Sticker Snap: everyone has a sticker to look out for. A big card flips through stickers; press act the
// moment yours shows. First in gets 2 points, anyone else in time 1. Press on the wrong one and you lose a
// point and wait a moment. Most points wins.
Mini {
    id: g
    length: 35
    readonly property var homes: players.map((p, i) => ({ x: (i - (players.length - 1) / 2) * 190, z: 140, face: 0 }))
    property var points: players.map(() => 0)
    property var target: []                    // each player's sticker to look for
    property string showing: ""
    property real flipLeft: 1.2
    property bool claimed: false               // someone already got 2 on this card
    property var scored: []                    // who has scored on this card
    property var locked: players.map(() => 0)
    property var cpuAt: players.map(() => -1)  // when each computer will press, in seconds from the flip
    property real sinceFlip: 0
    property var flash: players.map(() => "")  // "hit" or "miss", briefly, for each player's card

    function freshTarget(not) {
        const all = Stickers.all().filter(s => !not.includes(s));
        return all[Math.floor(Math.random() * all.length)];
    }
    Component.onCompleted: { const t = []; for (let i = 0; i < players.length; ++i) t.push(freshTarget(t)); target = t; showing = freshTarget(t); }

    function flip() {
        // Most cards are nobody's; now and then one is someone's.
        const mine = Math.random() < 0.42;
        showing = mine ? target[Math.floor(Math.random() * target.length)] : freshTarget(target.concat([showing]));
        flipLeft = Math.max(0.75, 1.35 - elapsed * 0.012) + Math.random() * 0.3;
        claimed = false; scored = []; sinceFlip = 0;
        flipAnim.restart();
        Sfx.play("card");
        cpuAt = players.map((p, i) => {
            if (!p.cpu) return -1;
            if (showing === target[i]) return byLevel(i, 0.62, 0.45, 0.32) + Math.random() * 0.25;
            return Math.random() < byLevel(i, 0.06, 0.03, 0.01) ? Math.random() * 0.6 : -1;
        });
    }
    function snap(i) {
        if (locked[i] > 0 || scored.includes(i)) return;
        const f = flash.slice();
        if (showing === target[i]) {
            const p = points.slice(); p[i] += claimed ? 1 : 2; points = p;
            claimed = true; scored = scored.concat([i]);
            hop(arena.token(i));
            f[i] = "hit"; Sfx.play("point");
            const t = target.slice(); t[i] = freshTarget(t.concat([showing])); target = t;
        } else {
            const p = points.slice(); p[i] = Math.max(0, p[i] - 1); points = p;
            const l = locked.slice(); l[i] = 1; locked = l;
            const tok = arena.token(i); if (tok) { tok.figure.action = ""; tok.figure.action = "spin"; }
            f[i] = "miss"; Sfx.play("miss");
        }
        flash = f;
        clearFlash.restart();
    }
    Timer { id: clearFlash; interval: 600; onTriggered: g.flash = g.players.map(() => "") }
    onPressed: (i, btn) => { if (btn === "a") snap(i); }

    Arena { id: arena; anchors.fill: parent; round: false; size: 860; players: g.players; start: g.homes; camHeight: 900; camBack: 980; camTilt: -40 }
    Scores { values: g.points }
    // The big card in the middle.
    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.2
        width: 230; height: 230; radius: 34
        color: "white"; border.width: 6; border.color: Look.ink
        Image { anchors.centerIn: parent; width: 180; height: 180; source: g.showing ? Stickers.url(g.showing) : ""; sourceSize: Qt.size(360, 360) }
        SequentialAnimation { id: flipAnim
            NumberAnimation { target: card; property: "scale"; from: 0.6; to: 1.08; duration: 110 }
            NumberAnimation { target: card; property: "scale"; to: 1; duration: 90 } }
    }
    // Each player's sticker to look for, under their name.
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 30
        spacing: 24
        Repeater {
            model: g.players.length
            Rectangle {
                required property int index
                width: 170; height: 190; radius: 24
                color: g.flash[index] === "hit" ? "#e8ffd9" : g.flash[index] === "miss" ? "#ffe0dc" : "white"
                border.width: 5; border.color: Look.seat[g.players[index].seat]
                opacity: g.locked[index] > 0 ? 0.5 : 1
                Words { anchors.horizontalCenter: parent.horizontalCenter; y: 8; text: g.players[parent.index].name; font.pixelSize: 20; font.weight: Font.Black; color: Look.seat[g.players[parent.index].seat] }
                Image { anchors.horizontalCenter: parent.horizontalCenter; y: 40; width: 120; height: 120; source: g.target[parent.index] ? Stickers.url(g.target[parent.index]) : ""; sourceSize: Qt.size(240, 240) }
                Words { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; text: "look for"; font.pixelSize: 14; color: Look.soft }
            }
        }
    }
    onTick: dt => {
        sinceFlip += dt;
        flipLeft -= dt;
        if (locked.some(l => l > 0)) locked = locked.map(l => Math.max(0, l - dt));
        for (let i = 0; i < players.length; ++i) if (cpuAt[i] >= 0 && sinceFlip >= cpuAt[i]) { const c = cpuAt.slice(); c[i] = -1; cpuAt = c; snap(i); }
        if (flipLeft <= 0) flip();
        if (timeLeft <= 0) finish({ ranks: ranksFrom(points) });
    }
}
