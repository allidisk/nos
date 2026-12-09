import QtQuick
import QtQuick3D
import Scramble

// Beach Ball: two teams of two push a big ball. Get it into the other team's goal. The first team
// defends the near goal and pushes toward the far one; the second team the other way round.
Mini {
    id: g
    length: 40
    readonly property real half: 440
    readonly property real mouth: 230          // half the goal's width
    readonly property real speed: 320
    readonly property real ballR: 62
    property var pos: []
    property var ball: ({ x: 0, z: 0, vx: 0, vz: 0, wait: 0 })
    property var goals: [0, 0]
    readonly property var teamColor: teams.length ? [Look.seat[players[teams[0][0]].seat], Look.seat[players[teams[1][0]].seat]] : ["#ff7a66", "#3fb8a8"]
    function attackZ(t) { return t === 0 ? -half : half; }
    function kickoff() {
        const p = [];
        for (let i = 0; i < players.length; ++i) {
            const t = teamOf(i), k = teams[t].indexOf(i);
            p[i] = { x: (k ? 1 : -1) * 160, z: (t ? -1 : 1) * 260, think: 0 };
        }
        pos = p;
        ball = { x: 0, z: 0, vx: 0, vz: 0, wait: 0 };
    }
    onTeamsChanged: if (teams.length) kickoff()
    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.half * 2; players: g.players
        floor: "#ffe9b8"; edge: "#e8c57a"; theme: "beach"
        start: g.pos.map(p => ({ x: p.x, z: p.z }))
        // Goals: posts and a stripe of the defending team's color.
        Repeater3D {
            model: 2
            Node {
                id: goalEnd
                required property int index
                z: index === 0 ? g.half : -g.half
                Model { source: "#Cube"; y: 8; scale: Qt.vector3d(g.mouth * 2 / 100, 0.04, 0.4); materials: PrincipledMaterial { baseColor: g.teamColor[goalEnd.index] } }
                Model { source: "#Cylinder"; x: -g.mouth; y: 60; scale: Qt.vector3d(0.25, 1.2, 0.25); materials: PrincipledMaterial { baseColor: "white" } }
                Model { source: "#Cylinder"; x: g.mouth; y: 60; scale: Qt.vector3d(0.25, 1.2, 0.25); materials: PrincipledMaterial { baseColor: "white" } }
                Model { source: "#Cube"; y: 120; scale: Qt.vector3d(g.mouth * 2 / 100 + 0.25, 0.2, 0.2); materials: PrincipledMaterial { baseColor: "white" } }
            }
        }
        Node {
            id: ballNode
            y: g.ballR
            Model {
                id: ballModel
                source: "#Sphere"; scale: Qt.vector3d(g.ballR / 50, g.ballR / 50, g.ballR / 50)
                materials: PrincipledMaterial { baseColor: "#ffffff"; roughness: 0.35 }
            }
            Model { source: "#Sphere"; scale: Qt.vector3d(g.ballR / 50 * 1.01, g.ballR / 50 * 0.35, g.ballR / 50 * 1.01); eulerRotation: ballModel.eulerRotation
                    materials: PrincipledMaterial { baseColor: "#ff7a66"; roughness: 0.35 } }
            Model { source: "#Sphere"; scale: Qt.vector3d(g.ballR / 50 * 0.35, g.ballR / 50 * 1.01, g.ballR / 50 * 1.01); eulerRotation: ballModel.eulerRotation
                    materials: PrincipledMaterial { baseColor: "#3f8fd8"; roughness: 0.35 } }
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
                        text: g.teams.length ? g.teams[parent.index].map(i => g.players[i].name).join(" & ") + "  " + g.goals[parent.index] : "" }
            }
        }
    }
    onTick: dt => {
        const b = ball;
        ballNode.x = b.x; ballNode.z = b.z;
        const n = players.length;
        for (let i = 0; i < n; ++i) {
            const p = pos[i], t = teamOf(i);
            let mx = 0, mz = 0;
            if (players[i].cpu) {
                const mate = teams[t].find(j => j !== i);
                const mine = Math.hypot(b.x - p.x, b.z - p.z), theirs = Math.hypot(b.x - pos[mate].x, b.z - pos[mate].z);
                const gz = attackZ(t);
                let tx, tz;
                if (mine <= theirs + 30) {
                    // Get behind the ball, then push it at the goal.
                    const dx = 0 - b.x, dz = gz - b.z, d = Math.hypot(dx, dz) || 1;
                    const bx = b.x - dx / d * (ballR + 40), bz = b.z - dz / d * (ballR + 40);
                    const lined = ((b.x - p.x) * dx + (b.z - p.z) * dz) / d > mine * 0.8;
                    tx = lined ? b.x : bx; tz = lined ? b.z : bz;
                } else { tx = b.x * 0.5; tz = (b.z - gz) * 0.5 + (-gz) * 0.4; }
                const dx = tx - p.x, dz = tz - p.z, d = Math.hypot(dx, dz) || 1, s = [0.6, 0.8, 0.95][level(i)];
                if (d > 6) { mx = dx / d * s; mz = dz / d * s; }
            } else { const a = axis(i); mx = a.x; mz = a.y; const d = Math.hypot(mx, mz); if (d > 1) { mx /= d; mz /= d; } }
            p.x = Math.max(-half + 30, Math.min(half - 30, p.x + mx * speed * dt));
            p.z = Math.max(-half + 30, Math.min(half - 30, p.z + mz * speed * dt));
            p.mx = mx; p.mz = mz;
            // Touching the ball pushes it.
            const dx = b.x - p.x, dz = b.z - p.z, d = Math.hypot(dx, dz);
            if (b.wait <= 0 && d < ballR + 38 && d > 0.01) {
                const nx = dx / d, nz = dz / d;
                b.x = p.x + nx * (ballR + 38); b.z = p.z + nz * (ballR + 38);
                const push = Math.max(0, mx * nx + mz * nz) * speed + 120;
                b.vx += nx * push * 0.75; b.vz += nz * push * 0.75;
            }
        }
        for (let i = 0; i < n; ++i) for (let j = i + 1; j < n; ++j) {
            const a = pos[i], c = pos[j], dx = c.x - a.x, dz = c.z - a.z, d = Math.hypot(dx, dz);
            if (d < 72 && d > 0.01) { const k = (72 - d) / 2; a.x -= dx / d * k; a.z -= dz / d * k; c.x += dx / d * k; c.z += dz / d * k; }
        }
        for (let i = 0; i < n; ++i) arena.place(i, pos[i].x, pos[i].z);
        if (b.wait > 0) { b.wait -= dt; if (b.wait <= 0) kickoff(); ball = b; return; }
        const sp = Math.hypot(b.vx, b.vz);
        if (sp > 760) { b.vx *= 760 / sp; b.vz *= 760 / sp; }
        b.x += b.vx * dt; b.z += b.vz * dt;
        b.vx *= Math.pow(0.62, dt); b.vz *= Math.pow(0.62, dt);
        ballModel.eulerRotation = Qt.vector3d(ballModel.eulerRotation.x + b.vz * dt * 0.9, 0, ballModel.eulerRotation.z - b.vx * dt * 0.9);
        if (Math.abs(b.x) > half - ballR) { b.x = Math.sign(b.x) * (half - ballR); b.vx = -b.vx * 0.8; }
        if (Math.abs(b.z) > half - ballR) {
            if (Math.abs(b.x) < mouth - 20) {
                const scorer = b.z < 0 ? 0 : 1;            // the far goal is the first team's to score in
                const k = goals.slice(); ++k[scorer]; goals = k;
                Sfx.play("point");
                for (const i of teams[scorer]) hop(arena.token(i));
                b.wait = 1.2; b.vx = b.vz = 0;
            } else { b.z = Math.sign(b.z) * (half - ballR); b.vz = -b.vz * 0.8; }
        }
        ball = b;
        if (timeLeft <= 0) finish({ winner: goals[0] === goals[1] ? -1 : goals[0] > goals[1] ? 0 : 1 });
    }
}
