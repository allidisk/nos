import QtQuick
import QtQuick3D
import Nos.Ulings
import Scramble

// Hat Rain: hats fall from the sky. Stand under one as it lands to catch it. Gold hats are worth three.
Mini {
    id: g
    length: 30
    readonly property real r: 400              // the floor's radius
    readonly property real speed: 360
    property var pos: players.map((p, i) => ({ x: Math.sin(i * Math.PI / 2 + 0.8) * 200, z: Math.cos(i * Math.PI / 2 + 0.8) * 200, think: 0, goal: null }))
    property var got: players.map(() => 0)
    property var hats: []                      // { id, x, z, y, v, gold, color, node }
    property real spawn: 0
    property int nextId: 0
    readonly property var colors: ["#ff7a66", "#7db8ff", "#8fd15b", "#e08cff", "#ffa64d", "#5fd0c0"]

    Arena { id: arena; anchors.fill: parent; size: g.r * 2; players: g.players; start: g.pos; floor: "#bfe59a"; edge: "#8cc56a"
        Node { id: sky } }
    Scores { values: g.got }
    Component { id: hatThing
        Node {
            id: hat
            property bool gold: false
            property color tint: "white"
            property real drop: 1                    // how high, 0 to 1, for the shadow
            Model { y: 18; geometry: UlingShape { size: Qt.vector3d(70, 46, 70); round: 1; flat: 0.9; detail: 20 }
                    materials: PrincipledMaterial { baseColor: hat.gold ? "#ffd84a" : hat.tint; roughness: hat.gold ? 0.2 : 0.7; specularAmount: hat.gold ? 1 : 0.5 } }
            Model { y: 46; source: "#Sphere"; scale: Qt.vector3d(0.22, 0.22, 0.22); materials: PrincipledMaterial { baseColor: "white" } }
        }
    }
    Component { id: shadowThing
        Model { source: "#Cylinder"; y: 7; scale: Qt.vector3d(0.7, 0.01, 0.7); opacity: 0.35; materials: PrincipledMaterial { baseColor: "#26282e" } }
    }

    function addHat() {
        const a = Math.random() * 2 * Math.PI, d = Math.sqrt(Math.random()) * (r - 60);
        const gold = Math.random() < 0.12;
        const node = hatThing.createObject(sky, { gold: gold, tint: colors[Math.floor(Math.random() * colors.length)] });
        const shadow = shadowThing.createObject(sky);
        const h = { id: nextId++, x: Math.sin(a) * d, z: Math.cos(a) * d, y: 620, v: 260 + Math.random() * 120, gold: gold, node: node, shadow: shadow };
        node.x = h.x; node.z = h.z; node.y = h.y; shadow.x = h.x; shadow.z = h.z;
        hats.push(h);
    }
    function removeHat(h) { h.node.destroy(); h.shadow.destroy(); hats.splice(hats.indexOf(h), 1); }

    onTick: dt => {
        spawn -= dt;
        if (spawn <= 0) { addHat(); spawn = 0.45 + Math.random() * 0.35; }
        const n = players.length;
        for (let i = 0; i < n; ++i) {
            const p = pos[i];
            let mx = 0, mz = 0;
            if (players[i].cpu) {
                // Head for the hat that will land soonest within reach; easier players think slower and wobble.
                p.think -= dt;
                if (p.think <= 0) {
                    p.think = [0.6, 0.3, 0.12][level(i)];
                    let best = null, bestT = 1e9;
                    for (const h of hats) {
                        // Leave it to someone nearer.
                        if (pos.some((q, j) => j !== i && Math.hypot(h.x - q.x, h.z - q.z) < Math.hypot(h.x - p.x, h.z - p.z) - 30)) continue;
                        const land = h.y / h.v, dist = Math.hypot(h.x - p.x, h.z - p.z), need = dist / (speed * [0.6, 0.85, 1][level(i)]);
                        const t = need <= land ? land - (h.gold ? 0.6 : 0) : 1e9;
                        if (t < bestT) { bestT = t; best = h; }
                    }
                    p.goal = best ? { x: best.x + (Math.random() - 0.5) * [90, 40, 10][level(i)], z: best.z + (Math.random() - 0.5) * [90, 40, 10][level(i)] } : null;
                }
                if (p.goal) { const dx = p.goal.x - p.x, dz = p.goal.z - p.z, d = Math.hypot(dx, dz); if (d > 8) { mx = dx / d; mz = dz / d; } }
                const s = [0.6, 0.85, 1][level(i)];
                mx *= s; mz *= s;
            } else { const a = axis(i); mx = a.x; mz = a.y; const d = Math.hypot(mx, mz); if (d > 1) { mx /= d; mz /= d; } }
            p.x += mx * speed * dt; p.z += mz * speed * dt;
            const d = Math.hypot(p.x, p.z);
            if (d > r - 40) { p.x *= (r - 40) / d; p.z *= (r - 40) / d; }
        }
        // Don't stand inside each other.
        for (let i = 0; i < n; ++i) for (let j = i + 1; j < n; ++j) {
            const a = pos[i], b = pos[j], dx = b.x - a.x, dz = b.z - a.z, d = Math.hypot(dx, dz);
            if (d < 70 && d > 0.01) { const push = (70 - d) / 2; a.x -= dx / d * push; a.z -= dz / d * push; b.x += dx / d * push; b.z += dz / d * push; }
        }
        for (let i = 0; i < n; ++i) arena.place(i, pos[i].x, pos[i].z);
        for (const h of hats.slice()) {
            h.y -= h.v * dt;
            h.node.y = Math.max(0, h.y);
            h.shadow.scale = Qt.vector3d(0.3 + 0.5 * (1 - h.y / 620), 0.01, 0.3 + 0.5 * (1 - h.y / 620));
            if (h.y < 110 && h.y > 0) {
                const who = pos.findIndex(p => Math.hypot(p.x - h.x, p.z - h.z) < 58);
                if (who >= 0) {
                    const add = h.gold ? 3 : 1;
                    const gg = got.slice(); gg[who] += add; got = gg;
                    arena.token(who).figure.action = ""; arena.token(who).figure.action = "hop";
                    Sfx.play(h.gold ? "two" : "pop");
                    removeHat(h);
                    continue;
                }
            }
            if (h.y <= -30) removeHat(h);
        }
        if (timeLeft <= 0) finish({ ranks: ranksFrom(got) });
    }
}
