import QtQuick
import QtQuick3D
import Scramble

// Bubble Pop: bubbles in everyone's colors drift about. Run into bubbles of your own color to pop them.
Mini {
    id: g
    length: 30
    readonly property real r: 420
    readonly property real speed: 340
    property var pos: players.map((p, i) => ({ x: Math.sin(i * Math.PI / 2 + 0.785) * 220, z: Math.cos(i * Math.PI / 2 + 0.785) * 220, think: 0, goal: null }))
    property var got: players.map(() => 0)
    property var bubbles: []
    Arena { id: arena; anchors.fill: parent; size: g.r * 2; players: g.players; start: g.pos; floor: "#fde9f2"; edge: "#f6bcd5"; theme: "beach"
        Node { id: air } }
    Scores { values: g.got }
    Component { id: bubbleThing
        Model {
            id: bub
            property color tint: "white"
            source: "#Sphere"; scale: Qt.vector3d(0.7, 0.7, 0.7)
            materials: PrincipledMaterial { baseColor: bub.tint; roughness: 0.1; opacity: 0.75; alphaMode: PrincipledMaterial.Blend }
        }
    }
    function add() {
        const owner = Math.floor(Math.random() * players.length);
        const a = Math.random() * 2 * Math.PI, d = Math.sqrt(Math.random()) * (r - 60);
        const b = { owner: owner, x: Math.sin(a) * d, z: Math.cos(a) * d, vx: (Math.random() - 0.5) * 60, vz: (Math.random() - 0.5) * 60, t: Math.random() * 6 };
        b.node = bubbleThing.createObject(air, { tint: color(owner), x: b.x, z: b.z, y: 60 });
        bubbles.push(b);
    }
    Component.onCompleted: { for (let i = 0; i < 14; ++i) add() }
    onTick: dt => {
        const n = players.length;
        for (const b of bubbles) {
            b.t += dt;
            b.x += b.vx * dt; b.z += b.vz * dt;
            const d = Math.hypot(b.x, b.z);
            if (d > r - 50) { b.vx = -b.vx; b.vz = -b.vz; b.x *= (r - 50) / d; b.z *= (r - 50) / d; }
            b.node.x = b.x; b.node.z = b.z; b.node.y = 60 + Math.sin(b.t * 2) * 12;
        }
        for (let i = 0; i < n; ++i) {
            const p = pos[i];
            let mx = 0, mz = 0;
            if (players[i].cpu) {
                p.think -= dt;
                if (p.think <= 0) {
                    p.think = [0.7, 0.35, 0.15][level(i)];
                    let best = null, bd = 1e9;
                    for (const b of bubbles) if (b.owner === i) { const d = Math.hypot(b.x - p.x, b.z - p.z); if (d < bd) { bd = d; best = b; } }
                    p.goal = best;
                }
                if (p.goal) { const dx = p.goal.x - p.x, dz = p.goal.z - p.z, d = Math.hypot(dx, dz) || 1; const s = [0.6, 0.85, 1][level(i)]; mx = dx / d * s; mz = dz / d * s; }
            } else { const a = axis(i); mx = a.x; mz = a.y; const d = Math.hypot(mx, mz); if (d > 1) { mx /= d; mz /= d; } }
            p.x += mx * speed * dt; p.z += mz * speed * dt;
            const d = Math.hypot(p.x, p.z);
            if (d > r - 40) { p.x *= (r - 40) / d; p.z *= (r - 40) / d; }
            arena.place(i, p.x, p.z);
            for (const b of bubbles.slice()) {
                const bd = Math.hypot(b.x - p.x, b.z - p.z);
                if (bd > 70) continue;
                if (b.owner === i) {
                    const gg = got.slice(); gg[i]++; got = gg;
                    Sfx.play("pop");
                    b.node.destroy(); bubbles.splice(bubbles.indexOf(b), 1);
                    if (p.goal === b) p.goal = null;
                    arena.token(i).figure.action = ""; arena.token(i).figure.action = "hop";
                    Sfx.play("tap");
                    add();
                } else { b.vx += (b.x - p.x) / (bd || 1) * 120; b.vz += (b.z - p.z) / (bd || 1) * 120; }
            }
        }
        for (const b of bubbles) { const s = Math.hypot(b.vx, b.vz); if (s > 120) { b.vx *= 120 / s; b.vz *= 120 / s; } }
        if (timeLeft <= 0) finish({ ranks: ranksFrom(got) });
    }
}
