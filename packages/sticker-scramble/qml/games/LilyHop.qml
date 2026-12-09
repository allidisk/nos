import QtQuick
import QtQuick3D
import Scramble

// Lily Hop: everyone stands on lily pads in a pond and hops from pad to pad. A pad sinks a moment after
// someone first lands on it, so keep hopping. Fall in and you're out; the last one dry wins.
Mini {
    id: g
    length: 45
    readonly property int cells: 7
    readonly property real gap: 115
    readonly property real sinkAfter: 2.3
    readonly property real hopTime: 0.28
    readonly property var startCells: [8, 12, 36, 40]
    // Each pad: seconds since someone first landed (-1 never), and whether it has gone under.
    property var padT: Array(cells * cells).fill(-1)
    property var sunk: Array(cells * cells).fill(false)
    property var pos: players.map((p, i) => ({ cell: startCells[i], from: startCells[i], to: startCells[i], t: 1, out: false, fall: 0, think: 0 }))
    property var fallen: []
    readonly property var standing: pos.map((p, i) => i).filter(i => !pos[i].out)
    readonly property var homes: players.map((p, i) => ({ x: cx(startCells[i]), z: cz(startCells[i]) }))

    function cx(c) { return (c % cells - (cells - 1) / 2) * gap; }
    function cz(c) { return (Math.floor(c / cells) - (cells - 1) / 2) * gap; }
    function next(c, dx, dz) {
        const x = c % cells + dx, z = Math.floor(c / cells) + dz;
        return x < 0 || z < 0 || x >= cells || z >= cells ? -1 : z * cells + x;
    }
    function free(c, who) { return c >= 0 && !sunk[c] && !pos.some((q, j) => j !== who && !q.out && (q.cell === c || q.to === c)); }
    function timeOn(c) { return padT[c] < 0 ? sinkAfter + 1 : sinkAfter - padT[c]; }    // time before it sinks
    function hopTo(i, c) {
        const p = pos[i];
        p.from = p.cell; p.to = c; p.t = 0;
        Sfx.play("step");
    }
    Component.onCompleted: { const t = padT.slice(); for (const c of startCells.slice(0, players.length)) t[c] = 0; padT = t; }

    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.cells * g.gap + 60; players: g.players; start: g.homes
        floor: "#5fb3e0"; edge: "#3f8fc0"
        Repeater3D {
            model: g.cells * g.cells
            Node {
                required property int index
                readonly property real t: g.padT[index]
                readonly property real sink: g.sunk[index] ? 1 : t < 0 ? 0 : Math.max(0, (t - (g.sinkAfter - 0.6)) / 0.6)
                x: g.cx(index); z: g.cz(index); y: 6 - 30 * sink
                visible: !g.sunk[index] || sink < 1
                Model { source: "#Cylinder"; scale: Qt.vector3d(0.92, 0.06, 0.92)
                        materials: PrincipledMaterial { baseColor: Qt.tint("#5cb85c", Qt.rgba(0.2, 0.16, 0.05, parent.sink * 0.7)); roughness: 0.7 } }
                Model { source: "#Sphere"; x: 22; z: -18; y: 5; scale: Qt.vector3d(0.16, 0.12, 0.16); visible: (parent.index * 7) % 5 === 0
                        materials: PrincipledMaterial { baseColor: "#ffb3d1" } }
            }
        }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter; y: 86
        text: g.standing.length + " still dry"
        font.pixelSize: 26; color: "white"; style: Text.Outline; styleColor: Look.ink
    }

    onTick: dt => {
        const n = players.length;
        // Pads count down once someone has landed, then go under.
        const t = padT.slice(), s = sunk.slice();
        for (let c = 0; c < t.length; ++c) if (t[c] >= 0 && !s[c]) { t[c] += dt; if (t[c] >= sinkAfter) s[c] = true; }
        padT = t; sunk = s;
        for (let i = 0; i < n; ++i) {
            const p = pos[i], tok = arena.token(i);
            if (p.out) { p.fall += dt; if (tok) tok.y = -p.fall * p.fall * 700; continue; }
            if (p.t < 1) {
                // In the air.
                p.t = Math.min(1, p.t + dt / hopTime);
                const x = cx(p.from) + (cx(p.to) - cx(p.from)) * p.t, z = cz(p.from) + (cz(p.to) - cz(p.from)) * p.t;
                arena.place(i, x, z);
                if (tok) tok.y = 8 + Math.sin(Math.PI * p.t) * 60;
                if (p.t >= 1) {
                    p.cell = p.to;
                    if (sunk[p.cell]) { p.out = true; fallen = fallen.concat([i]); Sfx.play("miss"); continue; }
                    if (padT[p.cell] < 0) { const k = padT.slice(); k[p.cell] = 0; padT = k; }
                }
                continue;
            }
            if (sunk[p.cell]) { p.out = true; fallen = fallen.concat([i]); Sfx.play("miss"); if (tok) { tok.figure.action = ""; tok.figure.action = "spin"; } continue; }
            if (tok) tok.y = 8;
            let dir = null;
            if (players[i].cpu) {
                p.think -= dt;
                if (p.think <= 0) {
                    p.think = byLevel(i, 0.45, 0.25, 0.12);
                    // Hop before the pad goes, to the neighbour with the most time and the most room after it.
                    if (timeOn(p.cell) < byLevel(i, 0.75, 0.95, 1.1) || (padT[p.cell] >= 0 && Math.random() < byLevel(i, 0.05, 0.15, 0.3))) {
                        let best = null, bestV = -1e9;
                        for (const [dx, dz] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
                            const c = next(p.cell, dx, dz);
                            if (!free(c, i)) continue;
                            let room = 0;
                            for (const [ex, ez] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const e = next(c, ex, ez); if (e >= 0 && e !== p.cell && free(e, i)) room += Math.min(2, timeOn(e)); }
                            const v = Math.min(2.6, timeOn(c)) * 2 + room * byLevel(i, 0.2, 0.6, 1) + Math.random() * byLevel(i, 2, 0.8, 0.2);
                            if (v > bestV) { bestV = v; best = [dx, dz]; }
                        }
                        dir = best;
                    }
                }
            } else {
                const a = axis(i);
                if (Math.abs(a.x) > 0.5 || Math.abs(a.y) > 0.5) dir = Math.abs(a.x) > Math.abs(a.y) ? [Math.sign(a.x), 0] : [0, Math.sign(a.y)];
            }
            if (dir) { const c = next(p.cell, dir[0], dir[1]); if (free(c, i)) hopTo(i, c); }
            else arena.place(i, cx(p.cell), cz(p.cell));
        }
        pos = pos.slice();
        if (standing.length <= (n > 1 ? 1 : 0) || timeLeft <= 0) {
            const ranks = new Array(n).fill(0), on = standing.length;
            fallen.slice().reverse().forEach((i, k) => ranks[i] = on + k);
            finish({ ranks: ranks });
        }
    }
}
