import QtQuick
import QtQuick3D
import Nos.Ulings
import Scramble

// Hide and Seek: one against three. The seeker counts while the three hide in the bushes. Inside a bush
// you can't be seen, but the bush rustles when you move. The seeker presses act by a bush to look in, or
// tags anyone caught out in the open. Find all three before time runs out to win; otherwise the three win.
Mini {
    id: g
    length: 34
    readonly property real half: 440
    readonly property real countTime: 6
    // Twelve bushes in a loose grid.
    readonly property var bushes: [{ x: -330, z: -280 }, { x: -110, z: -300 }, { x: 110, z: -270 }, { x: 330, z: -290 },
                                   { x: -320, z: 10 }, { x: -100, z: -20 }, { x: 120, z: 20 }, { x: 340, z: -10 },
                                   { x: -340, z: 300 }, { x: -120, z: 280 }, { x: 100, z: 310 }, { x: 320, z: 290 }]
    readonly property real bushR: 78
    readonly property int seeker: teams.length ? teams[0][0] : 0
    property var pos: []
    property var rustle: bushes.map(() => 0)        // how hard each bush is shaking now
    property var hunch: bushes.map(() => 0)         // the computer seeker's guess about each bush
    property real look: 0                           // the seeker's wait between looks
    property var lookAt: -1                         // the bush being looked into, briefly
    property int foundCount: 0
    readonly property bool counting: elapsed < countTime
    readonly property var homes: players.map((p, i) => i === seeker ? { x: 0, z: -400, face: 180 } : { x: (i % 3 - 1) * 140, z: 400, face: 180 })
    // Later, so the homes (which depend on the teams) are already up to date.
    onTeamsChanged: Qt.callLater(() => { if (teams.length) pos = homes.map(h => ({ x: h.x, z: h.z, bush: -1, found: false, think: 0, goal: null, moving: false })); })

    function bushAt(p) { return bushes.findIndex(b => Math.hypot(b.x - p.x, b.z - p.z) < bushR - 10); }
    function found(j) {
        const q = pos[j];
        if (q.found) return;
        q.found = true; q.bush = -1; ++foundCount;
        q.x = -400 + foundCount * 70; q.z = 420;
        const tok = arena.token(j); if (tok) { tok.visible = true; tok.figure.action = ""; tok.figure.action = "spin"; }
        Sfx.play("pinch");
    }
    function peek() {
        if (counting || look > 0) return;
        const s = pos[seeker];
        const k = bushes.findIndex(b => Math.hypot(b.x - s.x, b.z - s.z) < bushR + 50);
        if (k < 0) return;
        look = 1.3; lookAt = k; lookClear.restart();      // looking in takes a moment, standing still
        hunch[k] = -2;
        let any = false;
        for (const j of teams[1]) if (!pos[j].found && pos[j].bush === k) { found(j); any = true; }
        if (!any) Sfx.play("miss");
    }
    Timer { id: lookClear; interval: 1000; onTriggered: g.lookAt = -1 }
    onPressed: (i, btn) => { if (btn === "a" && i === seeker) peek(); }

    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.half * 2; players: g.players; start: g.homes
        floor: "#a6d98a"; edge: "#7cbf62"
        Repeater3D {
            model: g.bushes.length
            Node {
                required property int index
                x: g.bushes[index].x; z: g.bushes[index].z
                eulerRotation.z: Math.sin(g.elapsed * 40 + index) * 7 * g.rustle[index]
                scale: g.lookAt === index ? Qt.vector3d(1.08, 0.9, 1.08) : Qt.vector3d(1, 1, 1)
                Model { y: 60; geometry: UlingShape { size: Qt.vector3d(g.bushR * 2.1, 135, g.bushR * 2.1); round: 1; flat: 0.8; detail: 24 }
                        materials: PrincipledMaterial { baseColor: "#3f9a4a"; roughness: 0.95 }
                        castsShadows: true }
                Model { x: -30; z: 30; y: 100; geometry: UlingShape { size: Qt.vector3d(90, 80, 90); round: 1; detail: 16 }
                        materials: PrincipledMaterial { baseColor: "#4fae58"; roughness: 0.95 } }
            }
        }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter; y: 86
        text: g.counting ? g.players[g.seeker].name + " is counting... " + Math.ceil(g.countTime - g.elapsed) + "   Hide!"
                         : g.players[g.seeker].name + " is seeking!   Found: " + g.foundCount + " of 3"
        font.pixelSize: 26; color: "white"; style: Text.Outline; styleColor: Look.ink
    }
    onTick: dt => {
        if (!pos.length) return;
        look = Math.max(0, look - dt);
        const r = rustle.map(x => Math.max(0, x - dt * 2.5));
        const h = hunch;                                  // changed in place, so a look into a bush (peek) sticks
        for (let k = 0; k < h.length; ++k) h[k] *= Math.pow(0.85, dt);
        const s = pos[seeker];
        // The three
        for (const j of teams[1]) {
            const q = pos[j];
            if (q.found) { arena.place(j, q.x, q.z); continue; }
            let tx = null, tz = null;
            if (players[j].cpu) {
                q.think -= dt;
                if (q.think <= 0) {
                    // Settled in a bush: sit tight, and only now and then lose your nerve.
                    q.think = q.bush >= 0 && q.bush === q.goal ? 1.6 : byLevel(j, 0.6, 0.35, 0.2);
                    const sd = k => Math.hypot(bushes[k].x - s.x, bushes[k].z - s.z);
                    const taken = k => teams[1].some(o => o !== j && !pos[o].found && (pos[o].bush === k || pos[o].goal === k));
                    // Stay put unless the seeker comes close; then slip away to a bush far from them.
                    const close = q.bush >= 0 && !counting && sd(q.bush) < byLevel(j, 0, 150, 190) && Math.random() < byLevel(j, 0, 0.12, 0.25);
                    if (q.goal === null || close) {
                        const pick = bushes.map((b, k) => k).filter(k => k !== q.bush && !taken(k))
                            .map(k => ({ k: k, v: sd(k) * 0.4 - Math.hypot(bushes[k].x - q.x, bushes[k].z - q.z) * 0.3 + Math.random() * 600 })).sort((a, b) => b.v - a.v).map(e => e.k)[0];   // far from the seeker, but not always the same bushes
                        if (pick !== undefined) q.goal = pick;
                    } else if (q.bush >= 0 && q.bush === q.goal && !counting && sd(q.bush) > 380 && Math.random() < byLevel(j, 0, 0.12, 0.22)) {
                        // Sneak into a bush the seeker has just looked in, while they're busy elsewhere.
                        const near = bushes.map((b, k) => k).filter(k => k !== q.bush && !taken(k) && hunch[k] < -1 && sd(k) > 300
                                                                    && Math.hypot(bushes[k].x - q.x, bushes[k].z - q.z) < 300);
                        if (near.length) q.goal = near[0];
                    }
                }
                if (q.goal !== null) { tx = bushes[q.goal].x; tz = bushes[q.goal].z; }
            }
            const m = steer(j, q, tx, tz);
            q.moving = Math.hypot(m.x, m.z) > 0.15;
            const pace = q.bush >= 0 ? 160 : 290;
            q.x += m.x * pace * dt; q.z += m.z * pace * dt;
            inBox(q, half - 30, half - 30);
            const was = q.bush;
            q.bush = bushAt(q);
            if (q.bush >= 0 && (q.moving || q.bush !== was)) r[q.bush] = Math.min(1, r[q.bush] + dt * 6);
            // The seeker saw them go in.
            if (was < 0 && q.bush >= 0 && !counting && players[seeker].cpu && Math.hypot(q.x - s.x, q.z - s.z) < 450 && Math.random() < byLevel(seeker, 0.15, 0.35, 0.55)) h[q.bush] += 3;
            const tok = arena.token(j); if (tok) tok.visible = q.bush < 0;
            arena.place(j, q.x, q.z);
            // Out in the open and touched: tagged.
            if (!counting && q.bush < 0 && Math.hypot(q.x - s.x, q.z - s.z) < 72) found(j);
        }
        // The seeker
        if (!counting) {
            let tx = null, tz = null;
            if (players[seeker].cpu) {
                // Rustling is only heard close by.
                for (let k = 0; k < bushes.length; ++k) if (Math.hypot(bushes[k].x - s.x, bushes[k].z - s.z) < byLevel(seeker, 220, 300, 380)) h[k] += r[k] * dt * byLevel(seeker, 1.5, 3, 5);
                const open = teams[1].filter(j => !pos[j].found && pos[j].bush < 0);
                const chase = open.find(j => Math.hypot(pos[j].x - s.x, pos[j].z - s.z) < byLevel(seeker, 180, 260, 340));
                if (chase !== undefined) { tx = pos[chase].x; tz = pos[chase].z; }
                else {
                    // The bush it suspects most, nearer ones first when it's not sure.
                    let best = 0, bestV = -1e9;
                    for (let k = 0; k < bushes.length; ++k) { const v = h[k] - Math.hypot(bushes[k].x - s.x, bushes[k].z - s.z) / 500; if (v > bestV) { bestV = v; best = k; } }
                    tx = bushes[best].x; tz = bushes[best].z + 90;
                    if (Math.hypot(bushes[best].x - s.x, bushes[best].z - s.z) < bushR + 45) peek();
                }
            }
            const m = look > 0.25 ? { x: 0, z: 0 } : steer(seeker, s, tx, tz);
            s.x += m.x * 360 * dt; s.z += m.z * 360 * dt;
            inBox(s, half - 30, half - 30);
            for (const b of bushes) { const dx = s.x - b.x, dz = s.z - b.z, d = Math.hypot(dx, dz); if (d < bushR && d > 0.01) { s.x = b.x + dx / d * bushR; s.z = b.z + dz / d * bushR; } }
        }
        arena.place(seeker, s.x, s.z);
        rustle = r; hunch = h.slice();
        pos = pos.slice();
        if (foundCount >= 3) { finish({ winner: 0 }); return; }
        if (timeLeft <= 0) finish({ winner: 1 });
    }
}
