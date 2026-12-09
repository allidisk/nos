import QtQuick
import QtQuick3D
import Scramble

// Rope Pull: two teams of two on a rope. Your ring fills up; press act right as it's full to pull.
// Too soon or too late and the ring starts again. Pull together for extra. Drag the flag to your side.
Mini {
    id: g
    length: 30
    readonly property real limit: 210
    property real rope: 0                      // where the flag is: below 0 toward the first team
    property var fill: players.map(() => Math.random() * 0.5)
    property var aim: players.map(() => 0)
    property var lastPull: players.map(() => -9)
    property var said: players.map(() => "")
    property real clock: 0
    readonly property var teamColor: teams.length ? [Look.seat[players[teams[0][0]].seat], Look.seat[players[teams[1][0]].seat]] : ["#ff7a66", "#3fb8a8"]
    function spot(i) { const t = teamOf(i), k = teams[t].indexOf(i); return (t ? 1 : -1) * (150 + k * 110); }
    readonly property var starts: teams.length ? players.map((p, i) => ({ x: spot(i), z: 0, face: teamOf(i) ? -90 : 90 })) : []

    Arena {
        id: arena; anchors.fill: parent; round: false; size: 1000; players: g.players
        floor: "#dff2d0"; edge: "#a9d58f"; camHeight: 620; camBack: 980; camTilt: -30
        start: g.starts
        Model { source: "#Cube"; y: 8; scale: Qt.vector3d(0.08, 0.04, 3); materials: PrincipledMaterial { baseColor: "white" } }
        Model { source: "#Cube"; x: -g.limit; y: 8; scale: Qt.vector3d(0.12, 0.04, 3); materials: PrincipledMaterial { baseColor: g.teamColor[0] } }
        Model { source: "#Cube"; x: g.limit; y: 8; scale: Qt.vector3d(0.12, 0.04, 3); materials: PrincipledMaterial { baseColor: g.teamColor[1] } }
        Node {
            x: g.rope
            Model { source: "#Cylinder"; y: 62; eulerRotation.z: 90; scale: Qt.vector3d(0.12, 8, 0.12); materials: PrincipledMaterial { baseColor: "#c89a5a"; roughness: 0.9 } }
            Model { source: "#Cylinder"; y: 92; scale: Qt.vector3d(0.05, 0.6, 0.05); materials: PrincipledMaterial { baseColor: "#26282e" } }
            Model { source: "#Cube"; x: 18; y: 110; scale: Qt.vector3d(0.36, 0.24, 0.02); materials: PrincipledMaterial { baseColor: "#ffd23f" } }
        }
    }
    // Everyone's ring
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 30
        spacing: 26
        Repeater {
            model: g.teams.length ? [g.teams[0][1], g.teams[0][0], g.teams[1][0], g.teams[1][1]] : []
            Column {
                id: ring
                required property int modelData
                spacing: 6
                Item {
                    width: 120; height: 120
                    anchors.horizontalCenter: parent.horizontalCenter
                    Rectangle { anchors.fill: parent; radius: 60; color: "#66ffffff"; border.width: 5; border.color: Look.ink }
                    Rectangle {
                        anchors.centerIn: parent
                        readonly property real f: Math.min(1.15, g.fill[ring.modelData])
                        width: 110 * f; height: width; radius: width / 2
                        color: f >= 0.82 && f <= 1.08 ? "#ffd23f" : Look.seat[g.players[ring.modelData].seat]
                    }
                    Words { anchors.centerIn: parent; text: g.said[ring.modelData]; font.pixelSize: 20; color: "white"; style: Text.Outline; styleColor: Look.ink }
                }
                Words { anchors.horizontalCenter: parent.horizontalCenter; text: g.players[ring.modelData].name; font.pixelSize: 18; color: "white"; style: Text.Outline; styleColor: Look.ink }
            }
        }
    }
    function say(i, w) { const s = said.slice(); s[i] = w; said = s; }
    function pull(i) {
        const f = fill.slice(), v = f[i];
        f[i] = 0; fill = f;
        if (v < 0.82 || v > 1.08) { say(i, v < 0.82 ? "Too soon" : "Too late"); return; }
        const t = teamOf(i), mate = teams[t].find(j => j !== i);
        const together = clock - lastPull[mate] < 0.3;
        const l = lastPull.slice(); l[i] = clock; lastPull = l;
        const power = (1.2 - Math.abs(1 - v) * 3) * (together ? 1.6 : 1);
        rope += (t ? 1 : -1) * 16 * power;
        say(i, together ? "Together!" : "Pull!");
        if (together) say(mate, "Together!");
        hop(arena.token(i));
        Sfx.play("tap");
    }
    onPressed: (i, btn) => { if (btn === "a") pull(i); }
    onTick: dt => {
        clock += dt;
        let f = fill.slice();
        for (let i = 0; i < players.length; ++i) {
            f[i] += dt / 0.9;
            if (players[i].cpu) {
                if (!aim[i]) { const a = aim.slice(); a[i] = 0.95 + (Math.random() - 0.5) * 2 * [0.16, 0.09, 0.04][level(i)]; aim = a; }
                if (f[i] >= aim[i]) { fill = f; pull(i); f = fill.slice(); const a = aim.slice(); a[i] = 0; aim = a; }
            }
            if (f[i] > 1.25) { f[i] = 0; say(i, ""); }
        }
        fill = f;
        // A slow drift back to the middle, and everyone leaning with the rope.
        rope -= rope * 0.04 * dt;
        for (let i = 0; i < players.length; ++i) { const t = arena.token(i); if (t) t.x = spot(i) + rope; }
        if (rope <= -limit || rope >= limit) { finish({ winner: rope < 0 ? 0 : 1 }); return; }
        if (timeLeft <= 0) finish({ winner: Math.abs(rope) < 8 ? -1 : rope < 0 ? 0 : 1 });
    }
}
