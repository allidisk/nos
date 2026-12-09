import QtQuick
import QtQuick3D
import Scramble

// Spotlight: one against three. The one sweeps a light over the yard. The three try to cross to the
// far side, but anyone caught moving in the light goes back to the start. If two get across, the three win.
Mini {
    id: g
    length: 35
    readonly property real half: 450
    readonly property real home: 380          // where the three start (z)
    readonly property real goal: -360         // and the line they cross
    readonly property real lightR: 160
    readonly property real walk: 115
    property real lx: 0
    property real lz: 0
    property var runners: []                  // { i, x, z, safe, caught, think, go }
    property real think: 0
    property var chase: null
    readonly property int solo: teams.length ? teams[0][0] : 0
    readonly property int across: runners.filter(r => r.safe).length
    onTeamsChanged: if (teams.length) runners = teams[1].map((i, k) => ({ i: i, x: [-220, 0, 220][k], z: home, safe: false, caught: 0, think: 0, go: true, wait: 0 }))
    readonly property var starts: teams.length ? players.map((p, i) => i === solo ? { x: 0, z: -half + 10, face: 0 } : { x: runners.find(r => r.i === i)?.x ?? 0, z: home, face: 180 }) : []

    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.half * 2; players: g.players
        floor: "#3c4a66"; edge: "#2a3448"; theme: "night"
        start: g.starts
        Model { source: "#Cube"; z: g.goal; y: 8; scale: Qt.vector3d(g.half * 2 / 100, 0.04, 0.12); materials: PrincipledMaterial { baseColor: "#ffd23f" } }
        Model { source: "#Cube"; z: g.home + 40; y: 8; scale: Qt.vector3d(g.half * 2 / 100, 0.04, 0.08); materials: PrincipledMaterial { baseColor: "#8fa0c0" } }
        Model {
            x: g.lx; z: g.lz; y: 10
            source: "#Cylinder"; scale: Qt.vector3d(g.lightR / 50, 0.02, g.lightR / 50)
            materials: PrincipledMaterial { baseColor: "#fff3a6"; emissiveFactor: Qt.vector3d(0.9, 0.85, 0.5); opacity: 0.8; alphaMode: PrincipledMaterial.Blend; lighting: PrincipledMaterial.NoLighting }
        }
        PointLight { x: g.lx; z: g.lz; y: 260; color: "#fff3c0"; brightness: 3; quadraticFade: 0.0004 }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter; y: 86
        text: g.players[g.solo].name + " has the light!   Across: " + g.across + " of 2"
        font.pixelSize: 26; color: "white"; style: Text.Outline; styleColor: Look.ink
    }
    function lit(r) { return Math.hypot(r.x - lx, r.z - lz) < lightR + 20; }
    onTick: dt => {
        // The light
        let mx = 0, mz = 0;
        if (players[solo].cpu) {
            think -= dt;
            if (think <= 0) {
                think = [0.5, 0.3, 0.15][level(solo)];
                // Go after whoever is moving and nearest the line; someone standing still can wait.
                const live = runners.filter(r => !r.safe), lx0 = lx, lz0 = lz;
                const worth = r => 1.6 * (home - r.z) + (r.moving ? 350 : 0) - 0.4 * Math.hypot(r.x - lx0, r.z - lz0);
                chase = live.length ? live.reduce((a, b) => (worth(b) > worth(a) ? b : a)) : null;
            }
            if (chase) { const dx = chase.x - lx, dz = chase.z - 40 - lz, d = Math.hypot(dx, dz) || 1, s = [0.6, 0.8, 0.95][level(solo)]; if (d > 10) { mx = dx / d * s; mz = dz / d * s; } }
        } else { const a = axis(solo); mx = a.x; mz = a.y; const d = Math.hypot(mx, mz); if (d > 1) { mx /= d; mz /= d; } }
        lx = Math.max(-half + 40, Math.min(half - 40, lx + mx * 900 * dt));
        lz = Math.max(-half + 40, Math.min(half - 40, lz + mz * 900 * dt));
        // The three
        for (const r of runners) {
            if (r.safe) continue;
            let ax = 0, az = 0;
            if (r.wait > 0) r.wait -= dt;
            else if (players[r.i].cpu) {
                r.think -= dt;
                if (r.think <= 0) {
                    r.think = [0.35, 0.2, 0.1][level(r.i)];
                    const d = Math.hypot(r.x - lx, r.z - lz);
                    r.go = d > lightR + [50, 80, 110][level(r.i)];
                }
                if (r.go) {
                    // Forward, leaning away from the light.
                    const dx = r.x - lx, dz = r.z - lz, d = Math.hypot(dx, dz) || 1;
                    ax = dx / d * 0.5; az = -1;
                    const l = Math.hypot(ax, az); ax /= l; az /= l;
                }
            } else { const a = axis(r.i); ax = a.x; az = a.y; const d = Math.hypot(ax, az); if (d > 1) { ax /= d; az /= d; } }
            const moving = Math.hypot(ax, az) > 0.2;
            r.moving = moving;
            if (moving && lit(r)) {
                r.caught += dt;
                if (r.caught > 0.08) {
                    r.caught = 0; r.z = home; r.wait = 0.8;
                    const t = arena.token(r.i); t.figure.action = ""; t.figure.action = "spin";
                    Sfx.play("miss");
                    continue;
                }
            } else r.caught = 0;
            r.x = Math.max(-half + 30, Math.min(half - 30, r.x + ax * walk * dt));
            r.z = Math.max(-half + 30, Math.min(home + 30, r.z + az * walk * dt));
            arena.place(r.i, r.x, r.z);
            if (r.z <= goal) { r.safe = true; hop(arena.token(r.i)); Sfx.play("point"); runners = runners.slice(); }
        }
        arena.place(solo, Math.max(-half + 40, Math.min(half - 40, lx * 0.4)), -half + 10);
        arena.token(solo).facing = 0;
        if (across >= 2) { finish({ winner: 1 }); return; }
        if (timeLeft <= 0) finish({ winner: 0 });
    }
}
