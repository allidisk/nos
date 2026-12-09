import QtQuick
import QtQuick3D
import Nos.Ulings

// The world round a play area, so it never sits alone in an empty sea: land with trees, bushes, flowers
// and rocks, birds overhead (fireflies at night), waves and boats on the sea. Themes: meadow, beach, snow, night.
// For a minigame it makes its own land round the floor. For the board (land: false) it fills in the island,
// keeping to where free(x, z) says there's room.
Node {
    id: sc
    property string theme: "meadow"
    property real floorSize: 900
    property bool round: true
    property bool land: true
    property real spanX: floorSize / 2 + 640       // how far out the land goes
    property real spanZ: floorSize / 2 + 640
    property var free: null                        // for the board: (x, z) => true where things may go
    property int seed: 7
    property var counts: ({ tree: 12, bush: 10, small: 36, rock: 8, odd: 6 })
    readonly property real landR: Math.max(spanX, spanZ)

    readonly property bool night: theme === "night"
    readonly property color ground: ({ meadow: "#9bd46a", beach: "#f3dca2", snow: "#f2f7fb", night: "#3f6a4c" })[theme] ?? "#9bd46a"
    readonly property color leaf: ({ meadow: "#4fa65a", beach: "#4caf6a", snow: "#2f7a55", night: "#2f5f48" })[theme] ?? "#4fa65a"
    readonly property var flowerColors: night ? ["#7d7fb8", "#9b8fc8", "#6f9fc0"] : ["#ff7a8a", "#ffd23f", "#ffffff", "#b388ff", "#ff9f43", "#7db8ff"]

    property int s: seed * 7919 + 13
    function rnd() { s = (s * 1103515245 + 12345) & 0x7fffffff; return s / 0x7fffffff; }
    function onFloor(x, z, pad) {
        const h = floorSize / 2 + pad;
        return round ? Math.hypot(x, z) < h : Math.abs(x) < h && Math.abs(z) < h;
    }
    function spot(tall) {
        for (let k = 0; k < 60; ++k) {
            const a = rnd() * 2 * Math.PI, d = Math.sqrt(rnd());
            const x = Math.sin(a) * d * spanX, z = Math.cos(a) * d * spanZ;
            if (free ? !free(x, z) : onFloor(x, z, 70)) continue;
            // Tall things stay behind and beside the floor, never between it and the camera.
            if (tall && !free && z > floorSize * 0.2 && Math.abs(x) < floorSize / 2 + 200) continue;
            return { x: x, z: z };
        }
        return null;
    }
    property var items: []
    Component.onCompleted: {
        const out = [];
        const add = (k, n, tall) => { for (let i = 0; i < n; ++i) { const p = spot(tall); if (p) out.push({ k: k, x: p.x, z: p.z, r: rnd() * 360, sz: 0.8 + rnd() * 0.5, c: rnd() }); } };
        const tree = theme === "beach" ? "palm" : theme === "snow" ? "pine" : "tree";
        const odd = ({ meadow: "mushroom", beach: "umbrella", snow: "snowman", night: "lantern" })[theme];
        const small = ({ meadow: "flower", beach: "shell", snow: "mound", night: "flower" })[theme];
        add(tree, counts.tree, true);
        add("bush", theme === "snow" ? 0 : counts.bush, true);
        add(small, counts.small, false);
        add("rock", counts.rock, false);
        add(odd, counts.odd, true);
        items = out;
    }

    // The land, and a rim of sand where it meets the sea.
    Model { visible: sc.land; source: "#Cylinder"; y: -36; scale: Qt.vector3d(sc.landR / 50 + 1.2, 0.4, sc.landR / 50 + 1.2); materials: PrincipledMaterial { baseColor: sc.theme === "snow" ? "#dfe9f1" : "#f3dca2"; roughness: 0.9 } }
    Model { visible: sc.land; source: "#Cylinder"; y: -28; scale: Qt.vector3d(sc.landR / 50, 0.4, sc.landR / 50); materials: PrincipledMaterial { baseColor: sc.ground; roughness: 0.9 } receivesShadows: true }

    Repeater3D {
        model: sc.items
        Node {
            id: thing
            required property var modelData
            x: modelData.x; z: modelData.z; y: sc.land ? -8 : 0
            eulerRotation.y: modelData.r
            scale: Qt.vector3d(modelData.sz, modelData.sz, modelData.sz)
            Loader3D {
                sourceComponent: ({ tree: treeC, palm: palmC, pine: pineC, bush: bushC, flower: flowerC, shell: shellC, mound: moundC,
                                    rock: rockC, mushroom: mushroomC, umbrella: umbrellaC, snowman: snowmanC, lantern: lanternC })[thing.modelData.k]
                onLoaded: item.c = thing.modelData.c
            }
        }
    }

    component Solid: Model {
        property color color: "white"
        property real rough: 0.8
        property bool glow: false
        materials: PrincipledMaterial { baseColor: color; roughness: rough; lighting: glow ? PrincipledMaterial.NoLighting : PrincipledMaterial.FragmentLighting }
    }
    // A gentle sway for anything tall.
    component Sway: Node {
        property real c: 0
        SequentialAnimation on eulerRotation.z {
            loops: Animation.Infinite
            PauseAnimation { duration: 600 * c }
            NumberAnimation { to: 2.5; duration: 1800 + 900 * c; easing.type: Easing.InOutSine }
            NumberAnimation { to: -2.5; duration: 1800 + 900 * c; easing.type: Easing.InOutSine }
        }
    }
    Component { id: treeC
        Sway {
            Solid { source: "#Cylinder"; y: 30; scale: Qt.vector3d(0.22, 0.6, 0.22); color: "#9b6b43" }
            Model { y: 80; castsShadows: true; geometry: UlingShape { size: Qt.vector3d(110, 120, 110); round: 0.9; taper: -0.2; point: 0.3; detail: 20 }
                    materials: PrincipledMaterial { baseColor: sc.leaf; roughness: 0.9 } }
        }
    }
    Component { id: pineC
        Sway {
            Solid { source: "#Cylinder"; y: 20; scale: Qt.vector3d(0.18, 0.4, 0.18); color: "#8a5d3b" }
            Solid { source: "#Cone"; y: 40; scale: Qt.vector3d(1.1, 0.8, 1.1); color: sc.leaf }
            Solid { source: "#Cone"; y: 80; scale: Qt.vector3d(0.85, 0.7, 0.85); color: sc.leaf }
            Solid { source: "#Cone"; y: 115; scale: Qt.vector3d(0.6, 0.6, 0.6); color: sc.leaf }
            Solid { visible: sc.theme === "snow"; source: "#Cone"; y: 140; scale: Qt.vector3d(0.32, 0.3, 0.32); color: "white" }
        }
    }
    Component { id: palmC
        Sway {
            Repeater3D { model: 5; Solid { required property int index; source: "#Cylinder"; x: index * index * 1.6; y: 15 + index * 30; scale: Qt.vector3d(0.2 - index * 0.012, 0.32, 0.2 - index * 0.012); color: "#b98a5a" } }
            Node {
                x: 26; y: 160
                Repeater3D { model: 6
                    Node { required property int index; eulerRotation.y: index * 60
                        Solid { x: 45; eulerRotation.z: -18; source: "#Sphere"; scale: Qt.vector3d(1.1, 0.07, 0.32); color: "#3fa45a" } } }
                Solid { source: "#Sphere"; y: -8; x: 8; scale: Qt.vector3d(0.16, 0.16, 0.16); color: "#7a5230" }
                Solid { source: "#Sphere"; y: -8; x: -6; z: 6; scale: Qt.vector3d(0.16, 0.16, 0.16); color: "#7a5230" }
            }
        }
    }
    Component { id: bushC
        Node {
            property real c: 0
            Solid { source: "#Sphere"; y: 20; scale: Qt.vector3d(0.6, 0.5, 0.6); color: Qt.darker(sc.leaf, 0.9) }
            Solid { source: "#Sphere"; x: 26; y: 14; scale: Qt.vector3d(0.45, 0.38, 0.45); color: sc.leaf }
            Solid { source: "#Sphere"; x: -22; z: 10; y: 14; scale: Qt.vector3d(0.42, 0.36, 0.42); color: Qt.lighter(sc.leaf, 1.08) }
            Solid { visible: c > 0.6 && !sc.night; source: "#Sphere"; x: 10; y: 42; z: 14; scale: Qt.vector3d(0.08, 0.08, 0.08); color: "#ff5b6a" }
            Solid { visible: c > 0.6 && !sc.night; source: "#Sphere"; x: -12; y: 34; z: 22; scale: Qt.vector3d(0.08, 0.08, 0.08); color: "#ff5b6a" }
        }
    }
    Component { id: flowerC
        Node {
            property real c: 0
            Solid { source: "#Cylinder"; y: 12; scale: Qt.vector3d(0.03, 0.24, 0.03); color: "#4c9a42" }
            Solid { source: "#Sphere"; y: 26; scale: Qt.vector3d(0.16, 0.1, 0.16); color: sc.flowerColors[Math.floor(c * sc.flowerColors.length)] ?? "white" }
            Solid { source: "#Sphere"; y: 29; scale: Qt.vector3d(0.07, 0.07, 0.07); color: "#ffcf33" }
        }
    }
    Component { id: shellC
        Node { property real c: 0
            Solid { source: "#Sphere"; y: 2; scale: Qt.vector3d(0.22, 0.09, 0.26); color: c > 0.5 ? "#ffc7d6" : "#fff4e0"; rough: 0.4 } }
    }
    Component { id: moundC
        Node { property real c: 0
            Solid { source: "#Sphere"; y: 0; scale: Qt.vector3d(0.7, 0.25, 0.6); color: "white" } }
    }
    Component { id: rockC
        Node { property real c: 0
            Solid { source: "#Sphere"; y: 6; eulerRotation: Qt.vector3d(10, c * 90, 6); scale: Qt.vector3d(0.55, 0.32, 0.42); color: sc.theme === "snow" ? "#c9d3dc" : "#a9adb5"; rough: 0.95 }
            Solid { source: "#Sphere"; x: 26; y: 4; scale: Qt.vector3d(0.26, 0.18, 0.24); color: "#b8bcc4"; rough: 0.95 } }
    }
    Component { id: mushroomC
        Node { property real c: 0
            Solid { source: "#Cylinder"; y: 10; scale: Qt.vector3d(0.12, 0.2, 0.12); color: "#fff6e8" }
            Solid { source: "#Sphere"; y: 22; scale: Qt.vector3d(0.36, 0.2, 0.36); color: c > 0.5 ? "#ff5b4f" : "#c8874a" }
            Solid { source: "#Sphere"; y: 31; x: 6; scale: Qt.vector3d(0.06, 0.03, 0.06); color: "white" }
            Solid { source: "#Sphere"; y: 29; x: -8; z: 5; scale: Qt.vector3d(0.05, 0.03, 0.05); color: "white" } }
    }
    Component { id: umbrellaC
        Node { property real c: 0
            Solid { source: "#Cylinder"; y: 55; scale: Qt.vector3d(0.04, 1.1, 0.04); color: "white" }
            Solid { source: "#Cone"; y: 100; scale: Qt.vector3d(1.3, 0.3, 1.3); color: ["#ff7a66", "#3fb8a8", "#f2b705", "#9b7bff"][Math.floor(c * 4)] ?? "#ff7a66" }
            Solid { source: "#Cube"; x: 50; y: 5; scale: Qt.vector3d(0.6, 0.04, 1.2); color: c > 0.5 ? "#ffffff" : "#7db8ff" } }
    }
    Component { id: snowmanC
        Node { property real c: 0
            Solid { source: "#Sphere"; y: 30; scale: Qt.vector3d(0.62, 0.62, 0.62); color: "white" }
            Solid { source: "#Sphere"; y: 76; scale: Qt.vector3d(0.44, 0.44, 0.44); color: "white" }
            Solid { source: "#Sphere"; y: 110; scale: Qt.vector3d(0.32, 0.32, 0.32); color: "white" }
            Solid { source: "#Cone"; y: 110; z: 22; eulerRotation.x: 90; scale: Qt.vector3d(0.06, 0.2, 0.06); color: "#ff8a2a" }
            Solid { source: "#Sphere"; y: 118; x: -6; z: 14; scale: Qt.vector3d(0.04, 0.04, 0.04); color: "#26282e" }
            Solid { source: "#Sphere"; y: 118; x: 6; z: 14; scale: Qt.vector3d(0.04, 0.04, 0.04); color: "#26282e" }
            Solid { source: "#Cylinder"; y: 92; scale: Qt.vector3d(0.42, 0.06, 0.42); color: ["#ff7a66", "#3fb8a8", "#9b7bff"][Math.floor(c * 3)] ?? "#ff7a66" } }
    }
    Component { id: lanternC
        Node { property real c: 0
            Solid { source: "#Cylinder"; y: 50; scale: Qt.vector3d(0.06, 1.0, 0.06); color: "#4a4f5c" }
            Solid { source: "#Sphere"; y: 108; scale: Qt.vector3d(0.3, 0.36, 0.3); color: "#ffe9a0"; glow: true }
            Solid { source: "#Cylinder"; y: 0; scale: Qt.vector3d(1.4, 0.01, 1.4); color: "#6f8a62"; opacity: 0.5; glow: true } }
    }

    // Birds circling by day; fireflies at night.
    Repeater3D {
        model: sc.night ? 0 : 3
        Node {
            id: orbit
            required property int index
            NumberAnimation on eulerRotation.y { from: orbit.index * 120; to: orbit.index * 120 + (orbit.index % 2 ? -360 : 360); duration: 26000 + orbit.index * 7000; loops: Animation.Infinite }
            Node {
                x: sc.landR * (0.55 + orbit.index * 0.12); y: 420 + orbit.index * 90
                eulerRotation.y: orbit.index % 2 ? 180 : 0
                Solid { source: "#Sphere"; scale: Qt.vector3d(0.16, 0.14, 0.3); color: "white" }
                Solid { source: "#Cone"; z: 18; eulerRotation.x: 90; scale: Qt.vector3d(0.05, 0.08, 0.05); color: "#ffb347" }
                Repeater3D { model: [-1, 1]
                    Node { required property var modelData; eulerRotation.z: 0
                        SequentialAnimation on eulerRotation.z { loops: Animation.Infinite
                            NumberAnimation { to: 28 * modelData; duration: 260; easing.type: Easing.InOutSine }
                            NumberAnimation { to: -18 * modelData; duration: 260; easing.type: Easing.InOutSine } }
                        Solid { x: 22 * modelData; source: "#Cube"; scale: Qt.vector3d(0.4, 0.02, 0.18); color: "white" } } }
            }
        }
    }
    Repeater3D {
        model: sc.night ? 30 : 0
        Model {
            id: fly
            required property int index
            readonly property real a: index * 2.39996
            readonly property real d: sc.floorSize / 2 + 60 + (index * 37 % 400)
            x: Math.sin(a) * d; z: Math.cos(a) * d
            source: "#Sphere"; scale: Qt.vector3d(0.07, 0.07, 0.07)
            materials: PrincipledMaterial { baseColor: "#fff59a"; lighting: PrincipledMaterial.NoLighting }
            SequentialAnimation on y { loops: Animation.Infinite
                NumberAnimation { from: 30; to: 90; duration: 1400 + fly.index * 53 % 900; easing.type: Easing.InOutSine }
                NumberAnimation { to: 30; duration: 1400 + fly.index * 71 % 900; easing.type: Easing.InOutSine } }
            SequentialAnimation on opacity { loops: Animation.Infinite
                PauseAnimation { duration: fly.index * 97 % 1200 }
                NumberAnimation { to: 0.15; duration: 700 }
                NumberAnimation { to: 1; duration: 700 } }
        }
    }
    // Waves on the sea, and a couple of boats.
    Repeater3D {
        model: 12
        Model {
            id: wave
            required property int index
            property real t: 0
            readonly property real a: index * 2.1 + 0.4
            readonly property real d: sc.landR + 200 + (index * 173 % 900)
            x: Math.sin(a) * d; z: Math.cos(a) * d * (sc.spanZ / sc.spanX); y: sc.land ? -56 : -20
            source: "#Cylinder"
            scale: Qt.vector3d(0.6 + t * 1.6, 0.01, 0.25 + t * 0.6)
            opacity: (1 - t) * 0.55
            materials: PrincipledMaterial { baseColor: "white"; lighting: PrincipledMaterial.NoLighting }
            NumberAnimation on t { from: 0; to: 1; duration: 3000 + wave.index * 211; loops: Animation.Infinite }
        }
    }
    Repeater3D {
        model: sc.night ? 0 : 2
        Node {
            id: boat
            required property int index
            readonly property real a: index * 2.7 + 2.2
            x: Math.sin(a) * (sc.landR + 420); z: -Math.abs(Math.cos(a)) * (sc.landR + 420) * (sc.spanZ / sc.spanX); y: sc.land ? -60 : -26
            eulerRotation.y: index * 70 + 20
            SequentialAnimation on eulerRotation.z { loops: Animation.Infinite
                NumberAnimation { to: 4; duration: 1700; easing.type: Easing.InOutSine }
                NumberAnimation { to: -4; duration: 1700; easing.type: Easing.InOutSine } }
            Solid { source: "#Cube"; y: 12; scale: Qt.vector3d(1.4, 0.3, 0.55); color: boat.index ? "#ff7a66" : "#3f8fd8" }
            Solid { source: "#Cylinder"; y: 70; scale: Qt.vector3d(0.04, 1.0, 0.04); color: "#8a5d3b" }
            Solid { source: "#Cube"; y: 74; x: 0; scale: Qt.vector3d(0.9, 0.8, 0.02); color: "white" }
        }
    }
}
