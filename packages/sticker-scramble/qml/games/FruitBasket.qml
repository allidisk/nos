import QtQuick
import QtQuick3D
import Nos.Ulings
import Scramble

// Fruit Basket: two against two. Stand by a tree and press act to shake fruit down, pick it up by walking
// over it (three at a time), and carry it to your team's basket. Most fruit in the basket wins.
Mini {
    id: g
    length: 35
    readonly property real half: 440
    readonly property real speed: 330
    readonly property var trees: [{ x: -150, z: -250 }, { x: 150, z: -250 }, { x: -150, z: 250 }, { x: 150, z: 250 }]
    readonly property var baskets: [{ x: -370, z: 0 }, { x: 370, z: 0 }]
    property var treeWait: [0, 0, 0, 0]
    property var shakeT: [0, 0, 0, 0]
    property var pos: []
    property var fruit: []                       // { x, z, fall (seconds until it lands), age, node }
    property var banked: [0, 0]
    readonly property var homes: players.map((p, i) => {
        const t = teams.length ? teamOf(i) : (i < 2 ? 0 : 1), k = teams.length ? teams[t].indexOf(i) : i % 2;
        return { x: baskets[t].x * 0.7, z: k ? 90 : -90 };
    })
    // Later, so the homes (which depend on the teams) are already up to date.
    onTeamsChanged: Qt.callLater(() => { if (teams.length) pos = homes.map(h => ({ x: h.x, z: h.z, carry: 0, think: 0, goal: null })); })

    function shake(i) {
        const p = pos[i];
        const k = trees.findIndex(t => Math.hypot(t.x - p.x, t.z - p.z) < 105);
        if (k < 0 || treeWait[k] > 0) return;
        const w = treeWait.slice(); w[k] = 1.6; treeWait = w;
        const s = shakeT.slice(); s[k] = 0.5; shakeT = s;
        for (let n = 0; n < 3; ++n) {
            const a = Math.random() * 2 * Math.PI, d = 70 + Math.random() * 80;
            const f = { x: trees[k].x + Math.sin(a) * d, z: trees[k].z + Math.cos(a) * d, fall: 0.35 + n * 0.12, age: 0, node: fruitThing.createObject(orchard) };
            f.node.x = f.x; f.node.z = f.z; f.node.y = 160;
            fruit.push(f);
        }
        Sfx.play("card");
    }
    onPressed: (i, btn) => { if (btn === "a") shake(i); }

    Arena {
        id: arena; anchors.fill: parent; round: false; size: g.half * 2; players: g.players; start: g.homes
        floor: "#b7e08f"; edge: "#86c06a"
        Node { id: orchard }
        Repeater3D {
            model: 4
            Node {
                id: tree
                required property int index
                x: g.trees[index].x; z: g.trees[index].z
                eulerRotation.z: g.shakeT[index] > 0 ? Math.sin(g.shakeT[index] * 50) * 6 : 0
                Model { source: "#Cylinder"; y: 50; scale: Qt.vector3d(0.3, 1.0, 0.3); materials: PrincipledMaterial { baseColor: "#9b6b43" } }
                Model { y: 140; geometry: UlingShape { size: Qt.vector3d(150, 120, 150); round: 1; detail: 24 }
                        materials: PrincipledMaterial { baseColor: g.treeWait[tree.index] > 0 ? "#5c9a55" : "#4fa65a"; roughness: 0.9 }
                        castsShadows: true }
                Repeater3D { model: 5; Model { required property int index; source: "#Sphere"; visible: g.treeWait[tree.index] <= 0
                        x: Math.sin(index * 1.3) * 60; z: Math.cos(index * 1.3) * 60; y: 120 + (index % 2) * 30; scale: Qt.vector3d(0.2, 0.2, 0.2)
                        materials: PrincipledMaterial { baseColor: "#ff5d4a" } } }
            }
        }
        Repeater3D {
            model: 2
            Node {
                id: basket
                required property int index
                x: g.baskets[index].x; z: g.baskets[index].z
                Model { source: "#Cylinder"; y: 30; scale: Qt.vector3d(1.3, 0.6, 1.3)
                        materials: PrincipledMaterial { baseColor: g.teams.length ? Look.seat[g.players[g.teams[basket.index][0]].seat] : "#c98b5a"; roughness: 0.8 } }
                Model { source: "#Cylinder"; y: 58; scale: Qt.vector3d(1.15, 0.06, 1.15); materials: PrincipledMaterial { baseColor: "#ff8a6a" } }
            }
        }
        // What each player carries, stacked over their head.
        Repeater3D {
            model: g.players.length
            Node {
                id: load
                required property int index
                readonly property var p: g.pos[index] ? Object.assign({}, g.pos[index]) : null
                x: p ? p.x : 0; z: p ? p.z : 0
                Repeater3D { model: load.p ? load.p.carry : 0
                    Model { required property int index; source: "#Sphere"; y: 130 + index * 26; scale: Qt.vector3d(0.24, 0.24, 0.24); materials: PrincipledMaterial { baseColor: "#ff5d4a" } } }
            }
        }
    }
    Component { id: fruitThing; Model { source: "#Sphere"; scale: Qt.vector3d(0.24, 0.24, 0.24); materials: PrincipledMaterial { baseColor: "#ff5d4a"; roughness: 0.5 } } }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 86; spacing: 14
        Repeater {
            model: 2
            Rectangle {
                required property int index
                width: 330; height: 54; radius: 27; color: g.teams.length ? Look.seat[g.players[g.teams[index][0]].seat] : Look.card; border.width: 3; border.color: Look.ink
                Words { anchors.centerIn: parent; color: "white"; style: Text.Outline; styleColor: Look.ink; font.pixelSize: 19
                        text: g.teams.length ? g.teams[parent.index].map(i => g.players[i].name).join(" & ") + "  " + g.banked[parent.index] : "" }
            }
        }
    }
    onTick: dt => {
        if (!pos.length) return;
        treeWait = treeWait.map(w => Math.max(0, w - dt));
        shakeT = shakeT.map(s => Math.max(0, s - dt));
        for (const f of fruit.slice()) {
            if (f.fall > 0) { f.fall -= dt; f.node.y = Math.max(14, 14 + f.fall * 380); continue; }
            f.age += dt;
            if (f.age > 10) { f.node.destroy(); fruit.splice(fruit.indexOf(f), 1); }
        }
        const n = players.length;
        for (let i = 0; i < n; ++i) {
            const p = pos[i], t = teamOf(i), b = baskets[t];
            let tx = null, tz = null;
            if (players[i].cpu) {
                p.think -= dt;
                if (p.think <= 0) {
                    p.think = byLevel(i, 0.55, 0.32, 0.18);
                    const ground = fruit.filter(f => f.fall <= 0 && !pos.some((q, j) => j !== i && teamOf(j) === t && q.goal === f));
                    const near = ground.length ? ground.reduce((a, c) => Math.hypot(c.x - p.x, c.z - p.z) < Math.hypot(a.x - p.x, a.z - p.z) ? c : a) : null;
                    const nd = near ? Math.hypot(near.x - p.x, near.z - p.z) : 1e9;
                    if (p.carry >= 3 || (p.carry > 0 && nd > byLevel(i, 160, 240, 300))) p.goal = b;
                    else if (near && nd < 650) p.goal = near;
                    else {
                        const tr = trees.map((x, k) => k).sort((a, c) => (treeWait[a] - treeWait[c]) * 400 + Math.hypot(trees[a].x - p.x, trees[a].z - p.z) - Math.hypot(trees[c].x - p.x, trees[c].z - p.z))[0];
                        p.goal = { x: trees[tr].x + (p.x > trees[tr].x ? 70 : -70), z: trees[tr].z, tree: true };
                    }
                    if (p.goal.tree && Math.random() < byLevel(i, 0.5, 0.8, 1)) shake(i);
                }
                if (p.goal) { tx = p.goal.x; tz = p.goal.z; }
            }
            const m = steer(i, p, tx, tz);
            const slow = 1 - p.carry * 0.08;
            p.x += m.x * speed * slow * dt; p.z += m.z * speed * slow * dt;
            inBox(p, half - 30, half - 30);
            // Trunks are solid.
            for (const tr of trees) { const dx = p.x - tr.x, dz = p.z - tr.z, d = Math.hypot(dx, dz); if (d < 45 && d > 0.01) { p.x = tr.x + dx / d * 45; p.z = tr.z + dz / d * 45; } }
            // Pick up and bank.
            for (const f of fruit.slice()) {
                if (f.fall > 0 || p.carry >= 3 || Math.hypot(f.x - p.x, f.z - p.z) > 55) continue;
                ++p.carry; f.node.destroy(); fruit.splice(fruit.indexOf(f), 1);
                for (const q of pos) if (q.goal === f) q.goal = null;
                Sfx.play("pop");
            }
            if (p.carry > 0 && Math.hypot(b.x - p.x, b.z - p.z) < 95) {
                const k = banked.slice(); k[t] += p.carry; banked = k; p.carry = 0; p.goal = null;
                hop(arena.token(i)); Sfx.play("point");
            }
        }
        apart(pos, 70);
        for (let i = 0; i < n; ++i) arena.place(i, pos[i].x, pos[i].z);
        pos = pos.slice();
        if (timeLeft <= 0) finish({ winner: banked[0] === banked[1] ? -1 : banked[0] > banked[1] ? 0 : 1 });
    }
}
