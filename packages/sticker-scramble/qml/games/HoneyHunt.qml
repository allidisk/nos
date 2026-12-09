import QtQuick
import QtQuick3D
import Nos.Ulings
import Scramble

// Honey Hunt: one against three. The one is a bee guarding honey pots by the hive. The three sneak up, take
// honey from a pot (just walk into it) and carry it home to the near edge. The bee tags anyone it catches:
// they drop their honey back in its pot and sit still a moment. Bank 6 honey and the three win; hold them
// off until time runs out and the bee wins.
Mini {
    id: g
    length: 35
    readonly property real half: 440
    readonly property real homeZ: 330
    readonly property int need: 7
    readonly property var pots: [{ x: -300, z: -230 }, { x: -150, z: -310 }, { x: 0, z: -250 }, { x: 150, z: -310 }, { x: 300, z: -230 }]
    property var honey: [3, 3, 3, 3, 3]
    readonly property int bee: teams.length ? teams[0][0] : 0
    property var pos: []
    property int banked: 0
    readonly property var homes: players.map((p, i) => i === bee ? { x: 0, z: -120, face: 0 } : { x: (i % 3 - 1) * 200, z: 390, face: 180 })
    // Later, so the homes (which depend on the teams) are already up to date.
    onTeamsChanged: Qt.callLater(() => { if (teams.length) pos = homes.map(h => ({ x: h.x, z: h.z, carry: -1, stun: 0, safe: 0, think: 0, goal: null, tx: h.x, tz: h.z })); })

    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.half * 2; players: g.players; start: g.homes
        floor: "#c8e6a0"; edge: "#94c870"
        // Home: the near edge
        Model { source: "#Cube"; z: (g.homeZ + g.half) / 2; y: 6; scale: Qt.vector3d(g.half * 2 / 100, 0.02, (g.half - g.homeZ) / 100); materials: PrincipledMaterial { baseColor: "#ffe9a0" } }
        // The hive
        Model { x: 0; z: -400; y: 70; geometry: UlingShape { size: Qt.vector3d(130, 150, 110); round: 0.9; taper: 0.1; detail: 24 }
                materials: PrincipledMaterial { baseColor: "#f2b134"; roughness: 0.7 } }
        Repeater3D {
            model: g.pots.length
            Node {
                required property int index
                x: g.pots[index].x; z: g.pots[index].z
                Model { y: 28; source: "#Cylinder"; scale: Qt.vector3d(0.6, 0.55, 0.6); materials: PrincipledMaterial { baseColor: "#c98b5a"; roughness: 0.8 } }
                Model { y: 52 - (3 - g.honey[parent.index]) * 12; visible: g.honey[parent.index] > 0; source: "#Cylinder"; scale: Qt.vector3d(0.52, 0.06, 0.52)
                        materials: PrincipledMaterial { baseColor: "#ffb21f"; roughness: 0.2 } }
            }
        }
        // Honey being carried
        Repeater3D {
            model: g.players.length
            Model {
                required property int index
                readonly property var p: g.pos[index] ? Object.assign({}, g.pos[index]) : null
                visible: !!p && p.carry >= 0
                x: p ? p.x : 0; z: p ? p.z : 0; y: 140
                source: "#Sphere"; scale: Qt.vector3d(0.32, 0.28, 0.32)
                materials: PrincipledMaterial { baseColor: "#ffb21f"; roughness: 0.2 }
            }
        }
        // The bee's wings
        Node {
            x: g.pos.length ? g.pos[g.bee].x : 0; z: g.pos.length ? g.pos[g.bee].z : 0; y: 130
            Repeater3D { model: 2
                Model { required property int index; x: index ? 45 : -45; source: "#Sphere"
                        eulerRotation.z: (index ? -1 : 1) * (20 + 25 * Math.sin(g.elapsed * 60))
                        scale: Qt.vector3d(0.6, 0.08, 0.35)
                        materials: PrincipledMaterial { baseColor: "#e8f6ff"; opacity: 0.7; alphaMode: PrincipledMaterial.Blend } } }
        }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter; y: 86
        text: g.players[g.bee].name + " is the bee!   Honey home: " + g.banked + " of " + g.need
        font.pixelSize: 26; color: "white"; style: Text.Outline; styleColor: Look.ink
    }
    onTick: dt => {
        if (!pos.length) return;
        const b = pos[bee];
        // The bee
        let tx = null, tz = null;
        if (players[bee].cpu) {
            b.think -= dt;
            if (b.think <= 0) {
                b.think = byLevel(bee, 0.45, 0.28, 0.15);
                const runners = teams[1].filter(j => pos[j].stun <= 0 && pos[j].safe <= 0);
                const carriers = runners.filter(j => pos[j].carry >= 0);
                const worth = j => Math.hypot(pos[j].x - b.x, pos[j].z - b.z) - (pos[j].carry >= 0 ? 250 + pos[j].z * 0.4 : 0);
                const j = runners.length ? runners.reduce((a, c) => worth(c) < worth(a) ? c : a) : -1;
                if (j >= 0) { b.tx = pos[j].x; b.tz = pos[j].z; }
                else { b.tx = 0; b.tz = -150; }
            }
            tx = b.tx; tz = b.tz;
        }
        const m = steer(bee, b, tx, tz);
        b.x += m.x * 400 * dt; b.z += m.z * 400 * dt;
        inBox(b, half - 30, homeZ - 20);              // bees don't go into the runners' home
        arena.place(bee, b.x, b.z);
        { const t = arena.token(bee); if (t) t.y = 40 + 8 * Math.sin(elapsed * 6); }
        // The three
        for (const j of teams[1]) {
            const q = pos[j];
            q.stun = Math.max(0, q.stun - dt);
            q.safe = Math.max(0, q.safe - dt);
            let tx2 = null, tz2 = null;
            if (players[j].cpu) {
                q.think -= dt;
                if (q.think <= 0) {
                    q.think = byLevel(j, 0.5, 0.3, 0.16);
                    if (q.carry >= 0) { q.tx = q.x * 0.7; q.tz = homeZ + 60; }
                    else {
                        // The pot with honey that's furthest from the bee, not too far away.
                        const k = pots.map((p, n) => n).filter(n => honey[n] > 0)
                            .sort((a, c) => (Math.hypot(pots[c].x - b.x, pots[c].z - b.z) - Math.hypot(pots[c].x - q.x, pots[c].z - q.z) * 0.4)
                                          - (Math.hypot(pots[a].x - b.x, pots[a].z - b.z) - Math.hypot(pots[a].x - q.x, pots[a].z - q.z) * 0.4))[0];
                        if (k !== undefined) { q.tx = pots[k].x; q.tz = pots[k].z; }
                    }
                    // Steer clear of the bee.
                    const dx = q.x - b.x, dz = q.z - b.z, d = Math.hypot(dx, dz) || 1, wary = byLevel(j, 150, 220, 290);
                    if (d < wary && q.safe <= 0) { q.tx = q.x + dx / d * 200; q.tz = q.z + dz / d * 200 + (q.carry >= 0 ? 120 : 0); }
                }
                tx2 = q.tx; tz2 = q.tz;
            }
            if (q.stun <= 0) {
                const n = steer(j, q, tx2, tz2);
                const pace = q.carry >= 0 ? 230 : 290;
                q.x += n.x * pace * dt; q.z += n.z * pace * dt;
            }
            inBox(q, half - 30, half - 30);
            // Take honey, bring it home.
            if (q.carry < 0 && q.stun <= 0) {
                const k = pots.findIndex((p, n) => honey[n] > 0 && Math.hypot(p.x - q.x, p.z - q.z) < 70);
                if (k >= 0) { const h = honey.slice(); --h[k]; honey = h; q.carry = k; Sfx.play("pop"); }
            }
            if (q.carry >= 0 && q.z > homeZ) { q.carry = -1; ++banked; hop(arena.token(j)); Sfx.play("point"); }
            // Caught by the bee.
            if (q.stun <= 0 && q.safe <= 0 && Math.hypot(q.x - b.x, q.z - b.z) < 66) {
                if (q.carry >= 0) { const h = honey.slice(); ++h[q.carry]; honey = h; q.carry = -1; }
                q.stun = 1.6; q.safe = 2.4;
                const t = arena.token(j); if (t) { t.figure.action = ""; t.figure.action = "spin"; }
                Sfx.play("pinch");
            }
            arena.place(j, q.x, q.z);
        }
        for (const p of pots) for (const j of teams[1]) { const q = pos[j], dx = q.x - p.x, dz = q.z - p.z, d = Math.hypot(dx, dz); if (d < 40 && d > 0.01) { q.x = p.x + dx / d * 40; q.z = p.z + dz / d * 40; } }
        apart(teams[1].map(j => pos[j]), 70);
        pos = pos.slice();
        if (banked >= need) { finish({ winner: 1 }); return; }
        if (timeLeft <= 0 || honey.every(h => h === 0) && teams[1].every(j => pos[j].carry < 0)) finish({ winner: banked >= need ? 1 : 0 });
    }
}
