import QtQuick
import QtQuick3D
import Scramble

// Snack Stack: a snack slides back and forth over your stack. Press act to drop it. What hangs over the
// edge falls off, so the snacks get smaller. Miss the stack and you're done. The tallest stack wins.
Mini {
    id: g
    length: 30
    readonly property real slab: 30
    readonly property real gap: 250
    readonly property var cols: players.map((p, i) => (i - (players.length - 1) / 2) * gap)
    property var st: players.map(() => ({ h: 0, w: 150, cx: 0, sx: -130, dir: 1, speed: 200, done: false, tol: 0 }))
    property var got: players.map(() => 0)
    readonly property var snackColors: ["#ffb347", "#ff7a8a", "#8fd15b", "#ffd23f", "#c28f5c", "#7db8ff", "#f6f0e0"]

    Arena {
        id: arena; anchors.fill: parent; round: false; size: 1000; players: g.players
        floor: "#fff1d6"; edge: "#f0c98a"; camHeight: 560; camBack: 1180; camTilt: -17
        start: g.cols.map(x => ({ x: x - 0, z: 190, face: 0 }))
        Repeater3D {
            id: stacks
            model: g.players.length
            Node {
                id: col
                required property int index
                property alias pile: pile
                property alias slider: slider
                x: g.cols[index]
                y: 0
                Behavior on y { NumberAnimation { duration: 250 } }
                Model { y: 30; source: "#Cube"; scale: Qt.vector3d(1.7, 0.6, 1.7); materials: PrincipledMaterial { baseColor: Look.seat[g.players[col.index].seat]; roughness: 0.6 } }
                Node { id: pile }
                Model {
                    id: slider
                    property color tint: g.snackColors[0]
                    source: "#Cube"
                    materials: PrincipledMaterial { baseColor: slider.tint; roughness: 0.5 }
                }
            }
        }
    }
    Scores { values: g.got }
    Component { id: snackThing
        Model {
            id: sn
            property color tint: "white"
            source: "#Cube"
            materials: PrincipledMaterial { baseColor: sn.tint; roughness: 0.5 }
        }
    }
    function layerY(k) { return 60 + slab * (k + 0.5); }
    function show(i) {
        const s = st[i], c = stacks.objectAt(i);
        if (!c) return;
        c.slider.visible = !s.done;
        c.slider.x = s.sx;
        c.slider.y = layerY(s.h);
        c.slider.scale = Qt.vector3d(s.w / 100, slab / 100 * 0.95, 1.3);
        c.slider.tint = snackColors[s.h % snackColors.length];
        c.y = -Math.max(0, s.h - 7) * slab;
    }
    function drop(i) {
        const s = st[i];
        if (s.done) return;
        const off = s.sx - s.cx;
        const over = s.w - Math.abs(off);
        const c = stacks.objectAt(i);
        if (over <= 6) { s.done = true; Sfx.play("miss"); show(i); return; }
        if (Math.abs(off) < 5) { s.sx = s.cx; s.w = Math.min(150, s.w + 4); Sfx.play("point"); }
        else { s.cx = (s.cx + s.sx) / 2; s.w = over; Sfx.play("tap"); }
        snackThing.createObject(c.pile, { tint: snackColors[s.h % snackColors.length], x: s.cx, y: layerY(s.h),
                                          scale: Qt.vector3d(s.w / 100, slab / 100 * 0.95, 1.3) });
        ++s.h;
        const gg = got.slice(); gg[i] = s.h; got = gg;
        s.speed = Math.min(420, s.speed + 12);
        s.dir = Math.random() < 0.5 ? 1 : -1;
        s.sx = s.cx - s.dir * 140;
        s.tol = 0;
        hop(arena.token(i));
    }
    onPressed: (i, btn) => { if (btn === "a") drop(i); }
    Component.onCompleted: { for (let i = 0; i < players.length; ++i) show(i) }
    onTick: dt => {
        for (let i = 0; i < players.length; ++i) {
            const s = st[i];
            if (s.done) continue;
            s.sx += s.dir * s.speed * dt;
            if (s.sx > s.cx + 140) { s.sx = s.cx + 140; s.dir = -1; }
            if (s.sx < s.cx - 140) { s.sx = s.cx - 140; s.dir = 1; }
            if (players[i].cpu) {
                // How close it waits for, chosen once per snack.
                if (!s.tol) s.tol = 2 + Math.random() * [40, 18, 6][level(i)];
                if (Math.abs(s.sx - s.cx) < s.tol) drop(i);
            }
            show(i);
        }
        if (timeLeft <= 0 || st.every(s => s.done)) finish({ ranks: ranksFrom(got) });
    }
}
