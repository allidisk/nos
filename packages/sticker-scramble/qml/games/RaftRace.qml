import QtQuick
import QtQuick3D
import Scramble

// Raft Race: two against two, each pair on a raft down its own lane. Press act to paddle; taking turns with
// your partner goes much faster than one of you pressing twice. Steer round the rocks: hitting one stops you.
// First raft to the finish wins.
Mini {
    id: g
    length: 45
    readonly property real half: 450
    readonly property real raftZ: 250
    readonly property real course: 9500
    readonly property var lanes: [-220, 220]
    // The same rocks in both lanes, so it's fair: { d (distance down the course), off (to the side) }
    readonly property var rocks: { const out = []; let d = 700; while (d < course - 200) { out.push({ d: d, off: (Math.random() - 0.5) * 200 }); d += 280 + Math.random() * 220; } return out; }
    property var rafts: [{ x: 0, d: 0, v: 0, stun: 0, last: -1, hit: [] }, { x: 0, d: 0, v: 0, stun: 0, last: -1, hit: [] }]
    property var cool: players.map(() => 0)
    property var cpuWait: players.map(() => 0.5)
    property int winner: -1
    readonly property var homes: players.map((p, i) => {
        const t = teams.length ? teamOf(i) : (i < 2 ? 0 : 1), k = teams.length ? teams[t].indexOf(i) : i % 2;
        return { x: lanes[t] + (k ? 45 : -45), z: raftZ, face: 180 };
    })

    function paddle(i) {
        const t = teamOf(i), r = rafts[t];
        if (cool[i] > 0 || r.stun > 0) return;
        const c = cool.slice(); c[i] = 0.16; cool = c;
        r.v = Math.min(560, r.v + (r.last !== i ? 78 : 26));
        r.last = i;
        hop(arena.token(i));
        Sfx.play("step");
    }
    onPressed: (i, btn) => { if (btn === "a") paddle(i); }

    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.half * 2; players: g.players; start: g.homes
        floor: "#5fb3e0"; edge: "#3f8fc0"; theme: "beach"
        // The log between the lanes
        Model { source: "#Cylinder"; y: 14; eulerRotation.x: 90; scale: Qt.vector3d(0.3, g.half * 2 / 100, 0.3); materials: PrincipledMaterial { baseColor: "#9b6b43" } }
        Repeater3D {
            model: 2
            Node {
                id: lane
                required property int index
                readonly property var r: Object.assign({}, g.rafts[index])
                x: g.lanes[index]
                // Ripples sliding past, so you can see you're moving.
                Repeater3D {
                    model: 14
                    Model {
                        required property int index
                        source: "#Cube"; y: 6
                        x: ((index * 53) % 220) - 110
                        z: ((index * 140 + lane.r.d) % 980) - 490
                        scale: Qt.vector3d(0.4, 0.01, 0.04)
                        materials: PrincipledMaterial { baseColor: "#bfe6ff"; lighting: PrincipledMaterial.NoLighting }
                    }
                }
                Repeater3D {
                    model: g.rocks.length
                    Model {
                        required property int index
                        readonly property real z0: g.raftZ - (g.rocks[index].d - lane.r.d)
                        visible: z0 > -g.half - 20 && z0 < g.half + 20
                        x: g.rocks[index].off; z: z0; y: 14
                        source: "#Sphere"; scale: Qt.vector3d(0.9, 0.45, 0.8)
                        materials: PrincipledMaterial { baseColor: "#8e949e"; roughness: 0.9 }
                    }
                }
                // The finish
                Model { readonly property real z0: g.raftZ - (g.course - lane.r.d); visible: z0 > -g.half; z: z0; y: 8
                        source: "#Cube"; scale: Qt.vector3d(2.4, 0.04, 0.2); materials: PrincipledMaterial { baseColor: "#ffd23f" } }
                // The raft
                Model { x: lane.r.x; z: g.raftZ; y: 6; source: "#Cube"; scale: Qt.vector3d(1.6, 0.14, 1.0)
                        materials: PrincipledMaterial { baseColor: lane.r.stun > 0 ? "#c98b5a" : "#b07a4c"; roughness: 0.9 } }
            }
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 86; spacing: 18
        Repeater {
            model: 2
            Rectangle {
                id: bar
                required property int index
                readonly property var team: g.teams.length ? g.teams[index] : []
                width: 340; height: 54; radius: 27; color: "white"; border.width: 3; border.color: Look.ink
                Rectangle { x: 4; y: 4; height: parent.height - 8; radius: 23; width: (parent.width - 8) * Math.min(1, g.rafts[bar.index].d / g.course)
                            color: bar.team.length ? Look.seat[g.players[bar.team[0]].seat] : Look.card }
                Words { anchors.centerIn: parent; font.pixelSize: 19; color: Look.ink
                        text: bar.team.map(i => g.players[i].name).join(" & ") }
            }
        }
    }
    onTick: dt => {
        cool = cool.map(c => Math.max(0, c - dt));
        const n = players.length;
        // Computer paddlers: take turns with their partner.
        for (let i = 0; i < n; ++i) {
            if (!players[i].cpu) continue;
            const t = teamOf(i), r = rafts[t];
            const w = cpuWait.slice(); w[i] -= dt;
            if (w[i] <= 0) {
                // Wait for the partner's stroke, but not for ever.
                if (r.last !== i || w[i] < -0.7) { paddle(i); w[i] = byLevel(i, 0.36, 0.28, 0.21) * (0.85 + Math.random() * 0.3); }
            }
            cpuWait = w;
        }
        for (let t = 0; t < 2; ++t) {
            const r = rafts[t];
            r.stun = Math.max(0, r.stun - dt);
            // Steering: the partners' sticks together, or the computer's eye on the next rock.
            let steer = 0, k = 0;
            for (const i of teams[t]) {
                if (!players[i].cpu) { steer += axis(i).x; ++k; continue; }
                const look = byLevel(i, 300, 480, 650);
                const next = rocks.find(o => o.d > r.d + 20 && o.d < r.d + look && !r.hit.includes(o));
                const want = next ? Math.max(-115, Math.min(115, next.off > 0 ? next.off - 130 : next.off + 130)) : 0;
                steer += Math.max(-1, Math.min(1, (want - r.x) / 50)) * byLevel(i, 0.6, 0.85, 1); ++k;
            }
            r.x = Math.max(-115, Math.min(115, r.x + (k ? steer / k : 0) * 240 * dt));
            r.v *= Math.pow(0.6, dt);
            if (r.stun <= 0) r.d += r.v * dt;
            // Rocks
            for (const o of rocks) {
                if (r.hit.includes(o) || Math.abs(o.d - r.d) > 30 || Math.abs(o.off - r.x) > 85) continue;
                r.hit.push(o); r.v = 0; r.stun = 0.8;
                for (const i of teams[t]) { const tok = arena.token(i); if (tok) { tok.figure.action = ""; tok.figure.action = "spin"; } }
                Sfx.play("bump");
            }
            for (const i of teams[t]) arena.place(i, lanes[t] + r.x + (teams[t].indexOf(i) ? 45 : -45), raftZ);
            for (const i of teams[t]) { const tok = arena.token(i); if (tok) tok.facing = 180; }
            if (r.d >= course && winner < 0) winner = t;
        }
        rafts = rafts.slice();
        if (winner >= 0) { finish({ winner: winner }); return; }
        if (timeLeft <= 0) finish({ winner: Math.abs(rafts[0].d - rafts[1].d) < 40 ? -1 : rafts[0].d > rafts[1].d ? 0 : 1 });
    }
}
