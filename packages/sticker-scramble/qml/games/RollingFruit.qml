import QtQuick
import QtQuick3D
import Scramble

// Rolling Fruit: one against three. The one at the top moves between five lanes and rolls fruit down
// with act. The three dodge left and right. Hit all three and the one wins; if anyone's left, the three win.
Mini {
    id: g
    length: 25
    readonly property var lanes: [-320, -160, 0, 160, 320]
    readonly property real rowTop: -400
    readonly property real fruitR: 52
    readonly property var rows: [110, 210, 310]
    property int lane: 2
    property real soloX: 0
    property real cool: 0
    property real think: 0
    property var runners: []           // { i, x, z, hit, think, goal }
    property var fruit: []
    readonly property int solo: teams.length ? teams[0][0] : 0
    readonly property var fruitColors: ["#ff5b4f", "#ffa23a", "#9ed14b", "#c25bd8", "#ffd23f"]
    onTeamsChanged: if (teams.length) runners = teams[1].map((i, k) => ({ i: i, x: [-240, 0, 240][k], z: rows[k], hit: false, think: 0, goal: [-240, 0, 240][k] }))
    readonly property var starts: teams.length ? players.map((p, i) => i === solo ? { x: 0, z: rowTop - 30, face: 0 } : { x: runners.find(r => r.i === i)?.x ?? 0, z: runners.find(r => r.i === i)?.z ?? 0, face: 180 }) : []

    Arena {
        id: arena; anchors.fill: parent; round: false; size: 900; players: g.players
        floor: "#e3f1d8"; edge: "#b4d79c"
        start: g.starts
        Node { id: orchard }
        Repeater3D {
            model: 4
            Model { required property int index; source: "#Cube"; x: -240 + index * 160; y: 8; scale: Qt.vector3d(0.04, 0.03, 8.6); materials: PrincipledMaterial { baseColor: "#c8dfb6" } }
        }
    }
    Component { id: fruitThing
        Model { id: fr; property color tint: "red"; source: "#Sphere"; y: g.fruitR; scale: Qt.vector3d(g.fruitR / 50, g.fruitR / 50, g.fruitR / 50)
                materials: PrincipledMaterial { baseColor: fr.tint; roughness: 0.4 } }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter; y: 86
        text: g.players[g.solo].name + " is rolling!   Still dodging: " + g.runners.filter(r => !r.hit).length
        font.pixelSize: 26; color: "white"; style: Text.Outline; styleColor: Look.ink
    }
    function roll() {
        if (cool > 0) return;
        cool = 0.75;
        const f = { x: lanes[lane], z: rowTop, node: fruitThing.createObject(orchard, { tint: fruitColors[Math.floor(Math.random() * 5)] }) };
        f.node.x = f.x; f.node.z = f.z;
        fruit.push(f);
        Sfx.play("tap");
    }
    onPressed: (i, btn) => {
        if (i !== solo) return;
        if (btn === "left") lane = Math.max(0, lane - 1);
        else if (btn === "right") lane = Math.min(4, lane + 1);
        else if (btn === "a") roll();
    }
    function laneDanger(x, z) {
        // How soon a fruit reaches someone standing at x, z (seconds), or a big number.
        let soon = 99;
        for (const f of fruit) if (Math.abs(f.x - x) < fruitR + 40 && f.z < z) soon = Math.min(soon, (z - f.z) / 440);
        return soon;
    }
    onTick: dt => {
        cool = Math.max(0, cool - dt);
        // The one rolling
        if (players[solo].cpu) {
            think -= dt;
            if (think <= 0) {
                think = [0.5, 0.3, 0.15][level(solo)];
                const live = runners.filter(r => !r.hit);
                if (live.length) {
                    const r = live[Math.floor(Math.random() * live.length)];
                    let best = 0;
                    lanes.forEach((x, k) => { if (Math.abs(x - r.x) < Math.abs(lanes[best] - r.x)) best = k; });
                    lane = best;
                }
            }
            if (Math.abs(soloX - lanes[lane]) < 10 && Math.random() < [0.02, 0.05, 0.09][level(solo)]) roll();
        }
        soloX += Math.sign(lanes[lane] - soloX) * Math.min(Math.abs(lanes[lane] - soloX), 900 * dt);
        arena.place(solo, soloX, rowTop - 30);
        arena.token(solo).facing = 0;
        // The three dodging
        for (const r of runners) {
            if (r.hit) continue;
            let mx = 0;
            if (players[r.i].cpu) {
                r.think -= dt;
                if (r.think <= 0) {
                    r.think = [0.45, 0.25, 0.12][level(r.i)];
                    if (laneDanger(r.goal, r.z) < [0.5, 0.8, 1.1][level(r.i)]) {
                        // Move to the nearest place nothing is coming down.
                        let best = r.goal, bd = 1e9;
                        for (let x = -380; x <= 380; x += 40) {
                            if (laneDanger(x, r.z) < 1.3) continue;
                            const d = Math.abs(x - r.x);
                            if (d < bd) { bd = d; best = x; }
                        }
                        r.goal = best;
                    } else if (Math.random() < 0.15) r.goal = Math.max(-380, Math.min(380, r.x + (Math.random() - 0.5) * 300));
                }
                const d = r.goal - r.x;
                if (Math.abs(d) > 6) mx = Math.sign(d) * [0.6, 0.85, 1][level(r.i)];
            } else mx = Math.max(-1, Math.min(1, axis(r.i).x));
            r.x = Math.max(-400, Math.min(400, r.x + mx * 330 * dt));
            arena.place(r.i, r.x, r.z);
            arena.token(r.i).facing = 180;
        }
        // The fruit
        for (const f of fruit.slice()) {
            f.z += 440 * dt;
            f.node.z = f.z;
            f.node.eulerRotation.x += 440 * dt / fruitR * 57.3;
            for (const r of runners) {
                if (r.hit || Math.abs(f.x - r.x) > fruitR + 30 || Math.abs(f.z - r.z) > 40) continue;
                r.hit = true;
                const t = arena.token(r.i); t.figure.action = ""; t.figure.action = "spin"; t.y = -400;
                Sfx.play("bump");
                runners = runners.slice();
            }
            if (f.z > 520) { f.node.destroy(); fruit.splice(fruit.indexOf(f), 1); }
        }
        if (runners.length && runners.every(r => r.hit)) { finish({ winner: 0 }); return; }
        if (timeLeft <= 0) finish({ winner: 1 });
    }
}
