import QtQuick
import QtQuick3D
import Scramble

// Paint Patch: two teams of two. Walk over the tiles to paint them your team's color. Most tiles wins.
Mini {
    id: g
    length: 30
    readonly property int n: 10
    readonly property real tile: 84
    readonly property real half: n * tile / 2
    readonly property real speed: 330
    property var owner: new Array(n * n).fill(-1)
    property var counts: [0, 0]
    property var pos: []
    readonly property var teamColor: teams.length ? [Look.seat[players[teams[0][0]].seat], Look.seat[players[teams[1][0]].seat]] : ["#ff7a66", "#3fb8a8"]
    onTeamsChanged: {
        if (!teams.length) return;
        const p = [];
        for (let i = 0; i < players.length; ++i) {
            const t = teamOf(i), k = teams[t].indexOf(i);
            p[i] = { x: (k ? 1 : -1) * 220, z: (t ? -1 : 1) * 300, think: 0, goal: null };
        }
        pos = p;
    }
    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.n * g.tile + 40; players: g.players
        floor: "#f4f1ea"; edge: "#d8d2c4"
        start: g.pos.map(p => ({ x: p.x, z: p.z }))
        Repeater3D {
            id: tiles
            model: g.n * g.n
            Model {
                id: tl
                required property int index
                property color tint: "#f8f5ee"
                x: -g.half + g.tile * (index % g.n + 0.5)
                z: -g.half + g.tile * (Math.floor(index / g.n) + 0.5)
                y: 8
                source: "#Cube"; scale: Qt.vector3d(g.tile / 100 * 0.92, 0.04, g.tile / 100 * 0.92)
                materials: PrincipledMaterial { baseColor: tl.tint; roughness: 0.8 }
                receivesShadows: true
            }
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 86; spacing: 14
        Repeater {
            model: 2
            Rectangle {
                required property int index
                width: 330; height: 54; radius: 27; color: g.teamColor[index]; border.width: 3; border.color: Look.ink
                Words { anchors.centerIn: parent; color: "white"; style: Text.Outline; styleColor: Look.ink; font.pixelSize: 19
                        text: g.teams.length ? g.teams[parent.index].map(i => g.players[i].name).join(" & ") + "  " + g.counts[parent.index] : "" }
            }
        }
    }
    function cellAt(x, z) {
        const cx = Math.floor((x + half) / tile), cz = Math.floor((z + half) / tile);
        return cx < 0 || cz < 0 || cx >= n || cz >= n ? -1 : cz * n + cx;
    }
    function paint(c, t) {
        if (c < 0 || owner[c] === t) return;
        const was = owner[c];
        owner[c] = t;
        const k = counts.slice(); ++k[t]; if (was >= 0) --k[was]; counts = k;
        tiles.objectAt(c).tint = teamColor[t];
    }
    onTick: dt => {
        for (let i = 0; i < players.length; ++i) {
            const p = pos[i], t = teamOf(i);
            let mx = 0, mz = 0;
            if (players[i].cpu) {
                p.think -= dt;
                if (p.think <= 0 || (p.goal !== null && owner[p.goal] === t)) {
                    p.think = [0.8, 0.4, 0.2][level(i)];
                    // The nearest tile not ours, keeping away from where the teammate is.
                    const mate = pos[teams[t].find(j => j !== i)];
                    let best = -1, bs = 1e9;
                    for (let c = 0; c < n * n; ++c) {
                        if (owner[c] === t) continue;
                        const x = -half + tile * (c % n + 0.5), z = -half + tile * (Math.floor(c / n) + 0.5);
                        const s = Math.hypot(x - p.x, z - p.z) - 0.5 * Math.hypot(x - mate.x, z - mate.z) + (owner[c] < 0 ? 0 : -20) + Math.random() * 40;
                        if (s < bs) { bs = s; best = c; }
                    }
                    p.goal = best >= 0 ? best : null;
                }
                if (p.goal !== null) {
                    const x = -half + tile * (p.goal % n + 0.5), z = -half + tile * (Math.floor(p.goal / n) + 0.5);
                    const dx = x - p.x, dz = z - p.z, d = Math.hypot(dx, dz) || 1, s = [0.65, 0.85, 1][level(i)];
                    if (d > 4) { mx = dx / d * s; mz = dz / d * s; }
                }
            } else { const a = axis(i); mx = a.x; mz = a.y; const d = Math.hypot(mx, mz); if (d > 1) { mx /= d; mz /= d; } }
            p.x = Math.max(-half + 20, Math.min(half - 20, p.x + mx * speed * dt));
            p.z = Math.max(-half + 20, Math.min(half - 20, p.z + mz * speed * dt));
            arena.place(i, p.x, p.z);
            paint(cellAt(p.x, p.z), t);
        }
        if (timeLeft <= 0) finish({ winner: counts[0] === counts[1] ? -1 : counts[0] > counts[1] ? 0 : 1 });
    }
}
