import QtQuick
import QtQuick3D
import Scramble

// Ice Rink: everyone slides on a slippery round rink that melts smaller. Bump the others off; act gives a quick dash.
// The last one on wins; if time runs out, everyone still on shares first place.
Mini {
    id: g
    length: 40
    // The ice melts in from the edge as time goes on, so it gets crowded.
    readonly property real r: Math.max(200, 430 - Math.max(0, elapsed - 6) * 7.5)
    property var pos: players.map((p, i) => ({ x: Math.sin(i * Math.PI / 2 + 0.785) * 200, z: Math.cos(i * Math.PI / 2 + 0.785) * 200, vx: 0, vz: 0, dash: 0, out: false, fall: 0, think: 0, tx: 0, tz: 0 }))
    property var fallen: []              // in the order they fell
    readonly property var standing: pos.map((p, i) => i).filter(i => !pos[i].out)

    Arena { id: arena; anchors.fill: parent; size: g.r * 2; players: g.players; start: g.pos; floor: "#e6f7ff"; edge: "#a8dcf5"; theme: "snow" }
    Connections {
        target: Seats
        function onPress(seat, btn) {
            const i = g.players.findIndex(p => p.seat === seat && !p.cpu);
            if (btn === "a" && i >= 0 && g.running) g.dash(i);
        }
    }
    function dash(i) {
        const p = pos[i];
        if (p.out || p.dash > 0) return;
        let dx = p.vx, dz = p.vz;
        if (!players[i].cpu) { const a = axis(i); if (a.x || a.y) { dx = a.x; dz = a.y; } }
        const d = Math.hypot(dx, dz) || 1;
        p.vx += dx / d * 420; p.vz += dz / d * 420;
        p.dash = 1.6;
        Sfx.play("tap");
    }
    onTick: dt => {
        const n = players.length;
        for (let i = 0; i < n; ++i) {
            const p = pos[i];
            if (p.out) { p.fall += dt; arena.token(i).y = -p.fall * p.fall * 900; continue; }
            p.dash = Math.max(0, p.dash - dt);
            let ax = 0, az = 0;
            if (players[i].cpu) {
                // Push the nearest one outwards from behind; keep away from the edge; dash when lined up.
                p.think -= dt;
                if (p.think <= 0) {
                    p.think = [0.5, 0.25, 0.1][level(i)];
                    const others = standing.filter(j => j !== i);
                    let t = -1, bd = 1e9;
                    for (const j of others) { const d = Math.hypot(pos[j].x - p.x, pos[j].z - p.z); if (d < bd) { bd = d; t = j; } }
                    if (t >= 0) {
                        const q = pos[t], qd = Math.hypot(q.x, q.z) || 1;
                        p.tx = q.x - q.x / qd * 40; p.tz = q.z - q.z / qd * 40;
                        if (bd < 140 && Math.random() < [0.05, 0.15, 0.3][level(i)] && Math.hypot(p.x, p.z) < r * 0.6) dash(i);
                    }
                    const pd = Math.hypot(p.x, p.z);
                    if (pd > r * 0.62) { p.tx = -p.x * 0.3; p.tz = -p.z * 0.3; }
                }
                const dx = p.tx - p.x, dz = p.tz - p.z, d = Math.hypot(dx, dz) || 1;
                ax = dx / d * [0.6, 0.85, 1][level(i)]; az = dz / d * [0.6, 0.85, 1][level(i)];
            } else { const a = axis(i); ax = a.x; az = a.y; }
            p.vx += ax * 700 * dt; p.vz += az * 700 * dt;
            const damp = Math.pow(0.4, dt);              // ice: it keeps sliding
            p.vx *= damp; p.vz *= damp;
            p.x += p.vx * dt; p.z += p.vz * dt;
        }
        // Bumps: push apart and trade some speed.
        for (let i = 0; i < n; ++i) for (let j = i + 1; j < n; ++j) {
            const a = pos[i], b = pos[j];
            if (a.out || b.out) continue;
            const dx = b.x - a.x, dz = b.z - a.z, d = Math.hypot(dx, dz);
            if (d < 84 && d > 0.01) {
                const nx = dx / d, nz = dz / d, push = (84 - d) / 2;
                a.x -= nx * push; a.z -= nz * push; b.x += nx * push; b.z += nz * push;
                const rel = (a.vx - b.vx) * nx + (a.vz - b.vz) * nz;
                if (rel > 0) {
                    const k = rel * 1.05;
                    a.vx -= nx * k; a.vz -= nz * k; b.vx += nx * k; b.vz += nz * k;
                    Sfx.play("bump");
                }
            }
        }
        for (let i = 0; i < n; ++i) {
            const p = pos[i];
            if (p.out) continue;
            if (Math.hypot(p.x, p.z) > r + 10) { p.out = true; fallen = fallen.concat([i]); Sfx.play("miss"); pos = pos.slice(); }
            arena.place(i, p.x, p.z);
        }
        if (standing.length <= 1 || timeLeft <= 0) {
            // Still on: first place together. The fallen: the later they fell, the better.
            const ranks = new Array(n).fill(0);
            const on = standing.length;
            fallen.slice().reverse().forEach((i, k) => ranks[i] = on + k);
            finish({ ranks: ranks });
        }
    }
}
