import QtQuick
import QtQuick3D
import Scramble

// Snowball Fort: two against two, each team on its own half with a wall of snow blocks behind it. Press act
// to throw a snowball straight ahead. Two hits knock a block down; a hit on a player freezes them for a
// moment, so you can stand in the way to save a block. Knock down their whole wall, or have more left at
// the end, to win.
Mini {
    id: g
    length: 40
    readonly property real half: 440
    readonly property real wallZ: 385
    readonly property var blockX: [-280, -140, 0, 140, 280]
    property var hp: [[2, 2, 2, 2, 2], [2, 2, 2, 2, 2]]
    property var pos: []
    property var balls: []                      // { x, z, dir, team, node }
    readonly property var wallLeft: hp.map(w => w.reduce((a, b) => a + b, 0))
    readonly property var homes: players.map((p, i) => {
        const t = teams.length ? teamOf(i) : (i < 2 ? 0 : 1), k = teams.length ? teams[t].indexOf(i) : i % 2;
        return { x: k ? 140 : -140, z: t === 0 ? 220 : -220, face: t === 0 ? 180 : 0 };
    })
    // Later, so the homes (which depend on the teams) are already up to date.
    onTeamsChanged: Qt.callLater(() => { if (teams.length) pos = homes.map(h => ({ x: h.x, z: h.z, cool: 0.5, stun: 0, think: 0, tx: h.x, aim: -1 })); })
    function side(t) { return t === 0 ? 1 : -1; }      // the first team is on the near half (z > 0)

    function toss(i) {
        const p = pos[i], t = teamOf(i);
        if (p.cool > 0 || p.stun > 0) return;
        p.cool = 0.75;
        const b = { x: p.x, z: p.z - side(t) * 40, dir: -side(t), team: t, node: ballThing.createObject(field) };
        b.node.x = b.x; b.node.z = b.z; b.node.y = 50;
        balls.push(b);
        Sfx.play("play");
    }
    onPressed: (i, btn) => { if (btn === "a") toss(i); }

    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.half * 2; players: g.players; start: g.homes
        floor: "#eef8ff"; edge: "#a9d3ea"; theme: "snow"
        Node { id: field }
        Model { source: "#Cube"; y: 6; scale: Qt.vector3d(g.half * 2 / 100, 0.02, 0.06); materials: PrincipledMaterial { baseColor: "#7fb6d6" } }
        Repeater3D {
            model: 10
            Model {
                required property int index
                readonly property int team: index < 5 ? 0 : 1
                readonly property int k: index % 5
                readonly property int life: g.hp[team][k]
                visible: life > 0
                x: g.blockX[k]; z: (team === 0 ? 1 : -1) * g.wallZ; y: life === 2 ? 40 : 26
                source: "#Cube"; scale: Qt.vector3d(1.15, life === 2 ? 0.8 : 0.52, 0.55)
                materials: PrincipledMaterial { baseColor: life === 2 ? "#ffffff" : "#dbe9f2"; roughness: 0.85 }
                castsShadows: true
            }
        }
    }
    Component { id: ballThing; Model { source: "#Sphere"; scale: Qt.vector3d(0.3, 0.3, 0.3); materials: PrincipledMaterial { baseColor: "white"; roughness: 0.6 } } }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 86; spacing: 14
        Repeater {
            model: 2
            Rectangle {
                required property int index
                width: 330; height: 54; radius: 27; color: g.teams.length ? Look.seat[g.players[g.teams[index][0]].seat] : Look.card; border.width: 3; border.color: Look.ink
                Words { anchors.centerIn: parent; color: "white"; style: Text.Outline; styleColor: Look.ink; font.pixelSize: 19
                        text: g.teams.length ? g.teams[parent.index].map(i => g.players[i].name).join(" & ") + "   wall " + g.hp[parent.index].filter(h => h > 0).length + " of 5" : "" }
            }
        }
    }
    onTick: dt => {
        if (!pos.length) return;
        const n = players.length;
        for (let i = 0; i < n; ++i) {
            const p = pos[i], t = teamOf(i), foe = 1 - t;
            p.cool = Math.max(0, p.cool - dt);
            const was = p.stun > 0;
            p.stun = Math.max(0, p.stun - dt);
            let tx = null, tz = null;
            if (players[i].cpu) {
                p.think -= dt;
                if (p.think <= 0) {
                    p.think = byLevel(i, 0.5, 0.3, 0.16);
                    // Go for their weakest block that nobody's standing in front of.
                    const standing = teams[foe].map(j => pos[j].x);
                    const open = blockX.map((x, k) => k).filter(k => hp[foe][k] > 0).sort((a, b) =>
                        (hp[foe][a] - hp[foe][b]) * 2 + (standing.some(x => Math.abs(x - blockX[a]) < 60) ? 3 : 0) - (standing.some(x => Math.abs(x - blockX[b]) < 60) ? 3 : 0)
                        + (Math.abs(blockX[a] - p.x) - Math.abs(blockX[b] - p.x)) / 400);
                    p.aim = open.length ? open[0] : -1;
                    p.tx = p.aim >= 0 ? blockX[p.aim] + (Math.random() - 0.5) * byLevel(i, 50, 25, 8) : p.x;
                    // Duck out of the way of a snowball coming at you.
                    const coming = balls.find(b => b.team === foe && Math.abs(b.x - p.x) < 55 && (b.z - p.z) * side(t) < 0 && Math.abs(b.z - p.z) < 300);
                    if (coming && Math.random() < byLevel(i, 0.2, 0.45, 0.7)) p.tx = p.x + (p.x > coming.x ? 110 : -110);
                }
                tx = p.tx; tz = homes[i].z;
                if (p.aim >= 0 && Math.abs(p.x - blockX[p.aim]) < 30 && p.cool <= 0 && Math.random() < byLevel(i, 0.04, 0.1, 0.2)) toss(i);
            }
            if (p.stun <= 0) {
                const m = steer(i, p, tx, tz);
                p.x += m.x * 320 * dt; p.z += m.z * 320 * dt;
            }
            p.x = Math.max(-half + 30, Math.min(half - 30, p.x));
            p.z = side(t) > 0 ? Math.max(70, Math.min(wallZ - 70, p.z)) : Math.min(-70, Math.max(-wallZ + 70, p.z));
            if (was && p.stun <= 0) { const tok = arena.token(i); if (tok) tok.figure.action = ""; }
        }
        apart(pos, 70);
        for (let i = 0; i < n; ++i) { arena.place(i, pos[i].x, pos[i].z); const tok = arena.token(i); if (tok) tok.facing = teamOf(i) === 0 ? 180 : 0; }
        // Snowballs
        for (const b of balls.slice()) {
            b.z += b.dir * 650 * dt;
            b.node.z = b.z; b.node.y = 50 + 25 * Math.sin(Math.min(1, Math.abs(b.z) / wallZ) * Math.PI);
            const foe = 1 - b.team;
            let gone = false;
            for (const j of teams[foe]) {
                const q = pos[j];
                if (Math.abs(q.x - b.x) < 45 && Math.abs(q.z - b.z) < 35) {
                    q.stun = 1.2; gone = true;
                    const tok = arena.token(j); if (tok) { tok.figure.action = ""; tok.figure.action = "spin"; }
                    Sfx.play("bump"); break;
                }
            }
            if (!gone && Math.abs(b.z) >= wallZ - 20) {
                const k = blockX.findIndex(x => Math.abs(x - b.x) < 62);
                if (k >= 0 && hp[foe][k] > 0) {
                    const h = hp.map(w => w.slice()); --h[foe][k]; hp = h; gone = true;
                    Sfx.play(h[foe][k] === 0 ? "miss" : "pop");
                }
            }
            if (gone || Math.abs(b.z) > half + 40) { b.node.destroy(); balls.splice(balls.indexOf(b), 1); }
        }
        pos = pos.slice();
        if (wallLeft[0] === 0 || wallLeft[1] === 0) { finish({ winner: wallLeft[0] === 0 ? 1 : 0 }); return; }
        if (timeLeft <= 0) finish({ winner: wallLeft[0] === wallLeft[1] ? -1 : wallLeft[0] > wallLeft[1] ? 0 : 1 });
    }
}
