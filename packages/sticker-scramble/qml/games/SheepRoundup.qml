import QtQuick
import QtQuick3D
import Scramble

// Sheep Round-up: one against three. The one is the sheepdog, the three are sheep. Sheep run from the dog
// when it comes close; the dog has to steer them in through the pen's gate. Pen all three before time runs
// out and the dog wins; otherwise the sheep win.
Mini {
    id: g
    length: 40
    readonly property real half: 440
    readonly property var pen: ({ x: 0, z: -230 })
    readonly property real penR: 125
    readonly property real gapHalf: 0.95             // the gate's half-width, as an angle (radians), facing the field
    readonly property int dog: teams.length ? teams[0][0] : 0
    readonly property var gate: ({ x: pen.x, z: pen.z + penR })
    property var pos: []
    readonly property int penned: pos.filter((p, i) => i !== dog && p.penned).length
    readonly property var homes: players.map((p, i) => i === dog ? { x: 0, z: 380, face: 180 } : { x: (i % 3 - 1) * 230, z: 120, face: 0 })
    // Later, so the homes (which depend on the teams) are already up to date.
    onTeamsChanged: Qt.callLater(() => { if (teams.length) pos = homes.map(h => ({ x: h.x, z: h.z, vx: 0, vz: 0, penned: false, think: 0, wx: 0, wz: 0, tx: 0, tz: 0 })); })

    function inGate(x, z) { const a = Math.atan2(x - pen.x, z - pen.z); return Math.abs(a) < gapHalf; }   // 0 = towards +z, the field

    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.half * 2; players: g.players; start: g.homes
        floor: "#b7e08f"; edge: "#86c06a"
        Model { source: "#Cylinder"; x: g.pen.x; z: g.pen.z; y: 6; scale: Qt.vector3d(g.penR / 50, 0.02, g.penR / 50); materials: PrincipledMaterial { baseColor: "#d9c48a"; roughness: 0.9 } }
        Repeater3D {
            model: 22
            Model {
                required property int index
                readonly property real a: index / 22 * 2 * Math.PI
                visible: Math.abs(Math.atan2(Math.sin(a), Math.cos(a))) > g.gapHalf
                x: g.pen.x + Math.sin(a) * g.penR; z: g.pen.z + Math.cos(a) * g.penR; y: 30
                source: "#Cylinder"; scale: Qt.vector3d(0.16, 0.55, 0.16)
                materials: PrincipledMaterial { baseColor: "#a0703f" }
            }
        }
        Repeater3D {
            model: 2
            Model {
                required property int index
                readonly property real a: (index ? 1 : -1) * g.gapHalf
                x: g.pen.x + Math.sin(a) * g.penR; z: g.pen.z + Math.cos(a) * g.penR; y: 40
                source: "#Cylinder"; scale: Qt.vector3d(0.24, 0.8, 0.24)
                materials: PrincipledMaterial { baseColor: "#ffffff" }
            }
        }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter; y: 86
        text: g.players[g.dog].name + " is the sheepdog!   Penned: " + g.penned + " of 3"
        font.pixelSize: 26; color: "white"; style: Text.Outline; styleColor: Look.ink
    }
    onTick: dt => {
        if (!pos.length) return;
        const d0 = pos[dog];
        // The dog
        let tx = null, tz = null;
        if (players[dog].cpu) {
            d0.think -= dt;
            if (d0.think <= 0) {
                d0.think = byLevel(dog, 0.5, 0.3, 0.15);
                const loose = teams[1].filter(j => !pos[j].penned);
                if (loose.length) {
                    // The loose sheep nearest the gate; get behind it, as seen from the gate.
                    const j = loose.reduce((a, b) => Math.hypot(pos[a].x - gate.x, pos[a].z - gate.z) < Math.hypot(pos[b].x - gate.x, pos[b].z - gate.z) ? a : b);
                    const s = pos[j], gx = gate.x - s.x, gz = gate.z + 30 - s.z, gd = Math.hypot(gx, gz) || 1;
                    let bx = s.x - gx / gd * byLevel(dog, 150, 120, 105), bz = s.z - gz / gd * byLevel(dog, 150, 120, 105);
                    // Don't run through the sheep to get there: go round.
                    const ahead = (d0.x - s.x) * gx + (d0.z - s.z) * gz;
                    // Go round on the side the dog is already on, not across the sheep.
                    const sgn = ((d0.x - s.x) * gz - (d0.z - s.z) * gx) >= 0 ? 1 : -1;
                    if (ahead > 0 && Math.hypot(d0.x - s.x, d0.z - s.z) < 260) { bx = s.x + gz / gd * 200 * sgn; bz = s.z - gx / gd * 200 * sgn; }
                    d0.tx = bx; d0.tz = bz;
                }
            }
            tx = d0.tx; tz = d0.tz;
        }
        const m = steer(dog, d0, tx, tz);
        d0.x += m.x * 320 * dt; d0.z += m.z * 320 * dt;
        inBox(d0, half - 30, half - 30);
        { const dx = d0.x - pen.x, dz = d0.z - pen.z, d = Math.hypot(dx, dz); if (d < penR + 35) { d0.x = pen.x + dx / d * (penR + 35); d0.z = pen.z + dz / d * (penR + 35); } }
        arena.place(dog, d0.x, d0.z);
        // The sheep
        for (const j of teams[1]) {
            const s = pos[j];
            if (s.penned) {
                s.think -= dt;
                if (s.think <= 0) { s.think = 1.5; s.wx = pen.x + (Math.random() - 0.5) * 120; s.wz = pen.z - Math.random() * 70; }
                const dx = s.wx - s.x, dz = s.wz - s.z, d = Math.hypot(dx, dz);
                if (d > 8) { s.x += dx / d * 60 * dt; s.z += dz / d * 60 * dt; }
                arena.place(j, s.x, s.z);
                continue;
            }
            let ax = 0, az = 0;
            if (players[j].cpu) {
                s.think -= dt;
                if (s.think <= 0) {
                    s.think = byLevel(j, 0.45, 0.28, 0.15);
                    const dx = s.x - d0.x, dz = s.z - d0.z, dd = Math.hypot(dx, dz) || 1;
                    let wx = (Math.random() - 0.5) * 0.4, wz = (Math.random() - 0.5) * 0.4;
                    if (dd < byLevel(j, 180, 225, 270)) { wx += dx / dd; wz += dz / dd; }
                    // Keep away from the pen and out of the corners.
                    const px = s.x - pen.x, pz = s.z - pen.z, pd = Math.hypot(px, pz) || 1;
                    if (pd < 300) { wx += px / pd * byLevel(j, 0.1, 0.3, 0.5); wz += pz / pd * byLevel(j, 0.1, 0.3, 0.5); }
                    wx -= s.x / half * byLevel(j, 0.2, 0.5, 0.8); wz -= s.z / half * byLevel(j, 0.2, 0.5, 0.8);
                    const wd = Math.hypot(wx, wz) || 1;
                    s.wx = wx / wd; s.wz = wz / wd;
                }
                ax = s.wx * byLevel(j, 0.75, 0.9, 1); az = s.wz * byLevel(j, 0.75, 0.9, 1);
            } else { const a = steer(j, s, null, null); ax = a.x; az = a.z; }
            // The dog scares them along whether they like it or not.
            const dx = s.x - d0.x, dz = s.z - d0.z, dd = Math.hypot(dx, dz);
            if (dd < 150 && dd > 0.01) { s.vx += dx / dd * (150 - dd) * 14 * dt; s.vz += dz / dd * (150 - dd) * 14 * dt; }
            s.vx *= Math.pow(0.05, dt); s.vz *= Math.pow(0.05, dt);
            const ox = s.x, oz = s.z;
            s.x += (ax * 210 + s.vx) * dt; s.z += (az * 210 + s.vz) * dt;
            inBox(s, half - 30, half - 30);
            // The fence: in only through the gate.
            const was = Math.hypot(ox - pen.x, oz - pen.z), now = Math.hypot(s.x - pen.x, s.z - pen.z);
            if (now < penR + 25 && was >= penR + 25 - 1 && !inGate(s.x, s.z)) { const k = (penR + 25) / (now || 1); s.x = pen.x + (s.x - pen.x) * k; s.z = pen.z + (s.z - pen.z) * k; }
            else if (now < penR - 30) { s.penned = true; hop(arena.token(j)); Sfx.play("point"); }
            arena.place(j, s.x, s.z);
        }
        apart(pos.filter((p, i) => i === dog || !p.penned), 70);
        pos = pos.slice();
        if (penned >= 3) { finish({ winner: 0 }); return; }
        if (timeLeft <= 0) finish({ winner: 1 });
    }
}
