import QtQuick
import QtQuick3D
import Scramble

// Firefly Jar: a meadow at night, full of fireflies that blink on and off. Touch one while it glows to
// catch it; a dark one slips past. Most fireflies in your jar wins.
Mini {
    id: g
    length: 30
    readonly property real r: 420
    readonly property real speed: 340
    readonly property var homes: players.map((p, i) => ({ x: Math.sin(i * Math.PI / 2 + 0.785) * 220, z: Math.cos(i * Math.PI / 2 + 0.785) * 220 }))
    property var pos: homes.map(h => ({ x: h.x, z: h.z, think: 0, goal: null }))
    property var got: players.map(() => 0)
    property var flies: []                     // { x, z, vx, vz, phase, on, node }
    property real spawn: 0

    Arena { id: arena; anchors.fill: parent; size: g.r * 2; players: g.players; start: g.homes; floor: "#55784c"; edge: "#3a5534"; theme: "night"
        Node { id: swarm } }
    Scores { values: g.got }
    Component { id: flyThing
        Node {
            id: fly
            property bool on: true
            Model { source: "#Sphere"; scale: Qt.vector3d(0.32, 0.32, 0.32)
                    materials: PrincipledMaterial { baseColor: fly.on ? "#fff68a" : "#a3a678"; emissiveFactor: fly.on ? Qt.vector3d(1, 0.95, 0.4) : Qt.vector3d(0, 0, 0); lighting: PrincipledMaterial.NoLighting } }
            Model { source: "#Sphere"; visible: fly.on; scale: Qt.vector3d(0.85, 0.85, 0.85)
                    materials: PrincipledMaterial { baseColor: "#fff68a"; opacity: 0.5; alphaMode: PrincipledMaterial.Blend; lighting: PrincipledMaterial.NoLighting } }
            Model { source: "#Cylinder"; y: -44; visible: fly.on; scale: Qt.vector3d(1.1, 0.01, 1.1)
                    materials: PrincipledMaterial { baseColor: "#fff3a0"; opacity: 0.5; alphaMode: PrincipledMaterial.Blend; lighting: PrincipledMaterial.NoLighting } }
        }
    }
    function addFly() {
        const a = Math.random() * 2 * Math.PI, d = Math.sqrt(Math.random()) * (r - 60);
        const f = { x: Math.sin(a) * d, z: Math.cos(a) * d, vx: 0, vz: 0, phase: Math.random() * 2.2, on: true, node: flyThing.createObject(swarm) };
        f.node.y = 50;
        flies.push(f);
    }
    Component.onCompleted: { for (let k = 0; k < 10; ++k) addFly(); }

    onTick: dt => {
        spawn -= dt;
        if (spawn <= 0 && flies.length < 12) { addFly(); spawn = 0.8; }
        // Fireflies drift and blink: lit for 1.2 s, dark for 1 s.
        for (const f of flies) {
            f.phase = (f.phase + dt) % 2.2;
            f.on = f.phase < 1.2;
            f.vx += (Math.random() - 0.5) * 400 * dt; f.vz += (Math.random() - 0.5) * 400 * dt;
            f.vx *= Math.pow(0.5, dt); f.vz *= Math.pow(0.5, dt);
            f.x += f.vx * dt; f.z += f.vz * dt;
            inRound(f, r - 50);
            f.node.x = f.x; f.node.z = f.z; f.node.y = 50 + 10 * Math.sin(f.phase * 3); f.node.on = f.on;
        }
        const n = players.length;
        for (let i = 0; i < n; ++i) {
            const p = pos[i];
            let tx = null, tz = null;
            if (players[i].cpu) {
                p.think -= dt;
                if (p.think <= 0) {
                    p.think = byLevel(i, 0.5, 0.3, 0.15);
                    // Go for the nearest one that will be lit on arrival; easier players only see the lit ones.
                    let best = null, bestD = 1e9;
                    for (const f of flies) {
                        const d = Math.hypot(f.x - p.x, f.z - p.z), when = (f.phase + d / speed) % 2.2;
                        const ok = level(i) === 0 ? f.on : when < 1.1;
                        if (ok && d < bestD) { bestD = d; best = f; }
                    }
                    p.goal = best;
                }
                if (p.goal) { tx = p.goal.x; tz = p.goal.z; }
            }
            const m = steer(i, p, tx, tz);
            p.x += m.x * speed * dt; p.z += m.z * speed * dt;
            inRound(p, r - 40);
        }
        apart(pos, 70);
        for (let i = 0; i < n; ++i) arena.place(i, pos[i].x, pos[i].z);
        // Catch: touching a lit firefly.
        for (const f of flies.slice()) {
            if (!f.on) continue;
            const who = pos.findIndex(p => Math.hypot(p.x - f.x, p.z - f.z) < 62);
            if (who < 0) continue;
            const gg = got.slice(); ++gg[who]; got = gg;
            hop(arena.token(who));
            Sfx.play("point");
            for (const p of pos) if (p.goal === f) p.goal = null;
            f.node.destroy(); flies.splice(flies.indexOf(f), 1);
        }
        if (timeLeft <= 0) finish({ ranks: ranksFrom(got) });
    }
}
