import QtQuick
import QtQuick3D
import Scramble

// Echo Beat: a tune of arrows plays. Then everyone plays it back with the stick, D-pad or arrow keys.
// A wrong arrow, or running out of time, and you're out. Each round the tune is one longer.
Mini {
    id: g
    noClock: true
    length: 999
    readonly property var dirs: ["up", "right", "down", "left"]
    property var tune: []
    property int lit: -1                  // which arrow of the tune is showing
    onLitChanged: if (stage === "show" && lit >= 0 && lit < tune.length) Sfx.play("note-" + tune[lit])
    property string stage: "wait"         // wait, show, play
    property real t: 0
    property var prog: players.map(() => 0)
    property var out: players.map(() => false)
    property var survived: players.map(() => 0)
    property var cpuWait: players.map(() => 0)
    readonly property var cols: players.map((p, i) => (i - (players.length - 1) / 2) * 230)

    Arena {
        id: arena; anchors.fill: parent; round: false; size: 1000; players: g.players
        floor: "#efe6ff"; edge: "#c9b6f5"; camHeight: 420; camBack: 1000; camTilt: -14
        start: g.cols.map(x => ({ x: x, z: 120, face: 0 }))
    }
    function arrowUrl(color) {
        return "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><path d="M50 8 L90 52 H64 V92 H36 V52 H10 Z" fill="' + color + '" stroke="#26282e" stroke-width="6" stroke-linejoin="round"/></svg>');
    }
    // The tune, across the top
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 40
        spacing: 10
        Repeater {
            model: g.tune.length
            Item {
                required property int index
                width: 84; height: 84
                Image {
                    anchors.centerIn: parent
                    width: g.lit === parent.index ? 84 : 52; height: width
                    Behavior on width { NumberAnimation { duration: 90 } }
                    source: g.arrowUrl(g.stage === "show" && g.lit < parent.index ? "#ffffff00" : (g.lit === parent.index ? "#ffd23f" : "#ffffff"))
                    sourceSize: Qt.size(168, 168)
                    rotation: g.dirs.indexOf(g.tune[parent.index]) * 90
                    opacity: g.stage === "play" ? 0.0 : 1
                }
            }
        }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter; y: 140
        text: g.stage === "show" ? "Watch…" : g.stage === "play" ? "Your turn! Play it back." : ""
        font.pixelSize: 34; color: "white"; style: Text.Outline; styleColor: Look.ink
    }
    // Everyone's progress
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 30
        spacing: 16
        Repeater {
            model: g.players.length
            Rectangle {
                required property int index
                width: 220; height: 90; radius: 24
                color: g.out[index] ? "#c9c9cf" : Look.seat[g.players[index].seat]; border.width: 3; border.color: Look.ink
                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: g.players[parent.parent.index].name + (g.out[parent.parent.index] ? " · out" : ""); color: "white"; font.pixelSize: 20; style: Text.Outline; styleColor: Look.ink }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 5
                        Repeater {
                            model: g.tune.length
                            Rectangle { required property int index; width: 14; height: 14; radius: 7; border.width: 2; border.color: Look.ink
                                        color: index < g.prog[parent.parent.parent.index] ? "white" : "transparent" }
                        }
                    }
                }
            }
        }
    }
    function newTune() {
        tune = tune.concat([dirs[Math.floor(Math.random() * 4)]]).concat(tune.length === 0 ? [dirs[Math.floor(Math.random() * 4)], dirs[Math.floor(Math.random() * 4)]] : []);
        prog = players.map(() => 0);
        stage = "show"; lit = -1; t = 0;
    }
    function play(i, d) {
        if (stage !== "play" || out[i] || prog[i] >= tune.length) return;
        const p = prog.slice();
        if (tune[p[i]] === d) { ++p[i]; prog = p; hop(arena.token(i)); if (!players[i].cpu) Sfx.play("note-" + d); }
        else knockOut(i);
    }
    function knockOut(i) {
        const o = out.slice(); o[i] = true; out = o;
        const t = arena.token(i); if (t) { t.figure.action = ""; t.figure.action = "spin"; }
        Sfx.play("miss");
    }
    onPressed: (i, btn) => { if (dirs.includes(btn)) play(i, btn); }
    onRunningChanged: if (running && stage === "wait") newTune()
    onTick: dt => {
        t += dt;
        if (stage === "show") {
            const k = Math.floor(t / 0.65);
            lit = k < tune.length ? k : -1;
            if (k >= tune.length + 1) { stage = "play"; t = 0; lit = -1; }
            return;
        }
        if (stage === "wait") { if (t > 1.2) newTune(); return; }
        if (stage !== "play") return;
        const n = players.length;
        for (let i = 0; i < n; ++i) {
            if (!players[i].cpu || out[i] || prog[i] >= tune.length) continue;
            const w = cpuWait.slice(); w[i] -= dt; cpuWait = w;
            if (w[i] > 0) continue;
            w[i] = 0.3 + Math.random() * 0.35; cpuWait = w;
            const sure = [0.93, 0.965, 0.99][level(i)] - 0.012 * tune.length;
            play(i, Math.random() < sure ? tune[prog[i]] : dirs[(dirs.indexOf(tune[prog[i]]) + 1) % 4]);
        }
        const left = players.map((p, i) => i).filter(i => !out[i]);
        const allDone = left.every(i => prog[i] >= tune.length);
        if (t > 2 + tune.length * 0.9) for (const i of left) if (prog[i] < tune.length) knockOut(i);
        if (allDone || t > 2 + tune.length * 0.9) {
            const still = players.map((p, i) => i).filter(i => !out[i]);
            const s = survived.slice(); for (const i of still) ++s[i]; survived = s;
            if (still.length <= 1 || tune.length >= 12) { finish({ ranks: ranksFrom(survived) }); return; }
            stage = "wait";
            t = 0;
            Sfx.play("turn");

        }
    }
}
