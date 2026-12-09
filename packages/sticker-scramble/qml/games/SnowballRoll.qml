import QtQuick
import QtQuick3D
import Scramble

// Snowball Roll: everyone pushes a snowball round the snow. It grows as it rolls, and the bigger it gets the
// slower you go. Bump into someone and the harder push knocks a chunk off their ball. Biggest ball wins.
Mini {
    id: g
    length: 35
    readonly property real r: 430
    readonly property var homes: players.map((p, i) => ({ x: Math.sin(i * Math.PI / 2 + 0.785) * 210, z: Math.cos(i * Math.PI / 2 + 0.785) * 210 }))
    property var pos: homes.map(h => ({ x: h.x, z: h.z,
                                                 size: 30, hx: 0, hz: 1, vx: 0, vz: 0, wait: 0, think: 0, tx: h.x, tz: h.z, roll: 0, prey: -1 }))
    readonly property var sizes: pos.map(p => Math.round(p.size))

    Arena { id: arena; anchors.fill: parent; size: g.r * 2; players: g.players; start: g.homes; floor: "#a9d3ea"; edge: "#7fb6d6"; theme: "snow"
        Repeater3D {
            model: g.players.length
            Model {
                required property int index
                readonly property var p: g.pos[index] ? Object.assign({}, g.pos[index]) : null
                x: p.x + p.hx * (p.size + 34); z: p.z + p.hz * (p.size + 34); y: p.size
                source: "#Sphere"; scale: Qt.vector3d(p.size / 50, p.size / 50, p.size / 50)
                eulerRotation: Qt.vector3d(p.roll * p.hz, 0, -p.roll * p.hx)
                materials: PrincipledMaterial { baseColor: "#ffffff"; roughness: 0.75; specularAmount: 0.6 }
                castsShadows: true
            }
        }
    }
    Scores { values: g.sizes; unit: " cm" }

    onTick: dt => {
        const n = players.length;
        for (let i = 0; i < n; ++i) {
            const p = pos[i];
            p.wait = Math.max(0, p.wait - dt);
            let tx = null, tz = null;
            if (players[i].cpu) {
                p.think -= dt;
                // Keep rolling to the spot it picked until it gets there (or gives up on it), like a person would.
                const there = Math.hypot(p.tx - p.x, p.tz - p.z) < 50;
                if (p.think <= 0 || there) {
                    p.think = byLevel(i, 3, 2.5, 2) + Math.random();
                    p.prey = -1;
                    // Mostly roll wide, calm loops; now and then go after a smaller ball nearby.
                    const prey = pos.map((q, j) => j).filter(j => j !== i && pos[j].size < p.size - 8 && Math.hypot(pos[j].x - p.x, pos[j].z - p.z) < 280);
                    if (prey.length && Math.random() < byLevel(i, 0.1, 0.2, 0.3)) { p.prey = prey[0]; p.think = 1.5; }
                    else { const a = Math.atan2(p.x, p.z) + 0.9 + Math.random() * 0.4; const d = 150 + Math.random() * 190; p.tx = Math.sin(a) * d; p.tz = Math.cos(a) * d; }
                }
                if (p.prey >= 0) { p.tx = pos[p.prey].x; p.tz = pos[p.prey].z; }
                // Back off for a moment after a bump instead of piling straight back in.
                if (p.wait > 0) p.prey = -1;
                tx = p.tx; tz = p.tz;
            }
            const m = p.wait > 0 ? { x: 0, z: 0 } : steer(i, p, tx, tz);
            const pace = 330 * Math.max(0.45, 1 - (p.size - 30) / 150);
            p.vx += (m.x * pace - p.vx) * Math.min(1, dt * 6);
            p.vz += (m.z * pace - p.vz) * Math.min(1, dt * 6);
            p.x += p.vx * dt; p.z += p.vz * dt;
            const sp = Math.hypot(p.vx, p.vz);
            if (sp > 30) { p.hx = p.vx / sp; p.hz = p.vz / sp; }
            // The ball grows as it rolls on, a little less the bigger it is.
            p.size = Math.min(110, p.size + sp * dt * 0.035 * (60 / (p.size + 30)));
            p.roll += sp * dt * 90 / (Math.PI * p.size);
            inRound(p, r - 40);
        }
        // Bumps: when two meet, the one pushing harder knocks snow off the other's ball.
        for (let i = 0; i < n; ++i) for (let j = i + 1; j < n; ++j) {
            const a = pos[i], b = pos[j];
            const dx = b.x - a.x, dz = b.z - a.z, d = Math.hypot(dx, dz);
            const reach = (a.size + b.size) * 0.55 + 70;
            if (d > reach || d < 0.01) continue;
            const nx = dx / d, nz = dz / d;
            const ka = a.vx * nx + a.vz * nz, kb = -(b.vx * nx + b.vz * nz);   // how hard each pushes at the other
            if (a.wait <= 0 && b.wait <= 0 && Math.max(ka, kb) > 80) {
                const loser = ka >= kb ? b : a, li = ka >= kb ? j : i;
                const chip = Math.min(loser.size - 20, 6 + loser.size * 0.18);
                loser.size -= Math.max(0, chip);
                loser.wait = 0.7;
                const t = arena.token(li); if (t) { t.figure.action = ""; t.figure.action = "spin"; }
                Sfx.play("bump");
                // One knock-back per bump, not one every frame they touch.
                a.vx -= nx * 160; a.vz -= nz * 160; b.vx += nx * 160; b.vz += nz * 160;
            }
            const push = (reach - d) / 2;
            a.x -= nx * push; a.z -= nz * push; b.x += nx * push; b.z += nz * push;
        }
        for (let i = 0; i < n; ++i) arena.place(i, pos[i].x, pos[i].z);
        pos = pos.slice();
        if (timeLeft <= 0) finish({ ranks: ranksFrom(sizes) });
    }
}
