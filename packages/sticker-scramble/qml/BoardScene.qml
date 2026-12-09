import QtQuick
import QtQuick3D
import Nos.Ulings

// The board in 3D: an island in the sea, the trail of spaces, a pond and a hill on the short cuts, trees,
// and every player's Uling on its space. The camera follows whoever's turn it is.
View3D {
    id: v
    property int follow: 0                 // whose Uling the camera follows
    property real zoomOut: 0               // 0 close on the player, 1 the whole island
    readonly property var tokens: tokenRow
    camera: cam
    function token(i) { return tokenRow.objectAt(i); }

    environment: SceneEnvironment {
        backgroundMode: SceneEnvironment.Color
        clearColor: Look.sky
        antialiasingMode: SceneEnvironment.MSAA
        antialiasingQuality: SceneEnvironment.High
    }
    // Where each player stands: on its space, a little to one side when others share it.
    function placeOf(i) {
        Game.revision;
        const p = Game.players[i];
        if (!p) return Qt.vector3d(0, 0, 0);
        const sp = Trail.space(p.at);
        const here = Game.players.map((q, j) => j).filter(j => Game.players[j].at === p.at);
        let ox = 0, oz = 0;
        if (here.length > 1) {
            const k = here.indexOf(i), a = k / here.length * 2 * Math.PI + 0.6;
            ox = Math.sin(a) * 34; oz = Math.cos(a) * 34;
        }
        return Qt.vector3d(sp.x + ox, sp.y + 7, sp.z + oz);
    }
    readonly property vector3d aim: {
        tokenRow.count;                    // look again once the Ulings are made
        const t = token(follow);
        return t ? t.position : Qt.vector3d(0, 0, 0);
    }
    Node {
        id: rig
        position: Qt.vector3d(v.aim.x * (1 - v.zoomOut), 0, v.aim.z * (1 - v.zoomOut))
        Behavior on position { Vector3dAnimation { duration: 600; easing.type: Easing.InOutQuad } }
        PerspectiveCamera {
            id: cam
            y: 680 + v.zoomOut * 1340
            z: 610 + v.zoomOut * 850
            eulerRotation.x: -46 - v.zoomOut * 6
            fieldOfView: 40
            clipNear: 30; clipFar: 12000
            Behavior on y { NumberAnimation { duration: 700; easing.type: Easing.InOutQuad } }
            Behavior on z { NumberAnimation { duration: 700; easing.type: Easing.InOutQuad } }
        }
    }
    SkyDome {}
    DirectionalLight { eulerRotation: Qt.vector3d(-50, -30, 0); brightness: 1.0; ambientColor: "#8f939c"; castsShadow: true; shadowFactor: 25; shadowMapQuality: Light.ShadowMapQualityHigh }
    DirectionalLight { eulerRotation: Qt.vector3d(-20, 150, 0); brightness: 0.3 }

    component Solid: Model {
        property color color: "white"
        property real rough: 0.8
        materials: PrincipledMaterial { baseColor: color; roughness: rough }
    }
    // Sea and island
    Solid { source: "#Rectangle"; eulerRotation.x: -90; y: -24; scale: Qt.vector3d(120, 120, 1); color: Look.sea; rough: 0.3 }
    Solid { source: "#Cylinder"; y: -46; scale: Qt.vector3d(23.5, 0.8, 16.2); color: Look.sand }
    Solid { source: "#Cylinder"; y: -30; scale: Qt.vector3d(22.2, 0.6, 15.0); color: Look.grass; receivesShadows: true }

    // The pond under the stepping stones, and the hill under the path over it.
    readonly property var pondAt: middleOf("pond")
    readonly property var hillAt: middleOf("hill")
    function middleOf(cut) {
        const s = Trail.spaces.filter(x => x.cut === cut);
        return { x: s.reduce((a, b) => a + b.x, 0) / s.length, z: s.reduce((a, b) => a + b.z, 0) / s.length };
    }
    Solid { source: "#Cylinder"; x: v.pondAt.x; z: v.pondAt.z; y: 0; scale: Qt.vector3d(5.6, 0.06, 3.8); eulerRotation.y: 30; color: "#5fb3e0"; rough: 0.2 }
    Model {
        x: v.hillAt.x; z: v.hillAt.z; y: 0
        geometry: UlingShape { size: Qt.vector3d(560, 150, 420); round: 1; flat: 0.9; detail: 40 }
        materials: PrincipledMaterial { baseColor: "#86c95a"; roughness: 0.9 }
        receivesShadows: true
    }
    // Bushes, flowers, rocks, birds, waves and boats, kept off the trail, the pond and the hill.
    Scenery {
        land: false; spanX: 1050; spanZ: 700; seed: 3
        counts: ({ tree: 0, bush: 16, small: 70, rock: 12, odd: 10 })
        free: (x, z) => (x * x) / (1040 * 1040) + (z * z) / (700 * 700) < 1
                        && Math.hypot(x - v.pondAt.x, z - v.pondAt.z) > 320 && Math.hypot(x - v.hillAt.x, z - v.hillAt.z) > 320
                        && Trail.spaces.every(t => Math.hypot(t.x - x, t.z - z) > 110)
    }
    // Trees, out of the way of the trail.
    Repeater3D {
        model: [[-200, -40], [80, 60], [-420, 120], [300, -120], [-60, 220], [1000, 380], [-1020, -300], [900, -480], [-880, 480], [0, -720], [-640, -560]]
        Node {
            required property var modelData
            x: modelData[0]; z: modelData[1]
            Solid { source: "#Cylinder"; y: 25; scale: Qt.vector3d(0.22, 0.5, 0.22); color: "#9b6b43" }
            Model {
                y: 68
                geometry: UlingShape { size: Qt.vector3d(80, 90, 80); round: 0.9; taper: -0.2; point: 0.3; detail: 24 }
                materials: PrincipledMaterial { baseColor: "#4fa65a"; roughness: 0.9 }
                castsShadows: true
            }
        }
    }

    // The trail
    Repeater3D {
        model: Trail.spaces
        Node {
            required property var modelData
            x: modelData.x; y: modelData.y; z: modelData.z
            // Stepping stones under the spaces that cross the pond.
            Solid { visible: modelData.cut === "pond"; source: "#Cylinder"; y: -0.5; scale: Qt.vector3d(1.0, 0.1, 0.9); color: "#b9bcc4" }
            Solid { source: "#Cylinder"; y: 0; scale: Qt.vector3d(0.8, 0.12, 0.8); color: Look.space[modelData.kind]; rough: 0.5; receivesShadows: true }
            Model {
                source: "#Rectangle"; eulerRotation.x: -90; y: 7; scale: Qt.vector3d(0.6, 0.6, 1)
                materials: PrincipledMaterial {
                    lighting: PrincipledMaterial.NoLighting
                    alphaMode: PrincipledMaterial.Blend
                    baseColorMap: Texture { sourceItem: Image { width: 128; height: 128; source: SpaceIcons.url(modelData.kind); sourceSize: Qt.size(128, 128) } }
                }
            }
        }
    }
    // Arrows at the forks.
    Repeater3D {
        model: Trail.spaces.filter(s => s.next.length > 1)
        Model {
            required property var modelData
            readonly property var to: Trail.space(modelData.next[1])
            x: (modelData.x + to.x) / 2; z: (modelData.z + to.z) / 2; y: 4
            eulerRotation.y: Math.atan2(to.x - modelData.x, to.z - modelData.z) * 180 / Math.PI
            geometry: UlingShape { size: Qt.vector3d(26, 8, 40); round: 0.8; point: 0.9; detail: 12 }
            eulerRotation.x: 90
            materials: PrincipledMaterial { baseColor: "white"; roughness: 0.6 }
        }
    }

    // The players
    Repeater3D {
        id: tokenRow
        model: Game.players.length
        Node {
            id: tok
            required property int index
            property alias figure: one
            position: v.placeOf(index)
            Behavior on position { Vector3dAnimation { duration: 260; easing.type: Easing.InOutQuad } }
            property real facing: 0
            eulerRotation.y: facing
            Behavior on facing { NumberAnimation { duration: 200 } }
            scale: Qt.vector3d(0.62, 0.62, 0.62)
            Uling { id: one; y: 10; uling: Game.players[tok.index]?.uling ?? ({}) }
            // A ring in the player's color round its feet.
            Model {
                source: "#Cylinder"; y: 12; scale: Qt.vector3d(1.5, 0.02, 1.5)
                materials: PrincipledMaterial { baseColor: Look.seat[Game.players[tok.index]?.seat ?? 0]; roughness: 0.5 }
            }
        }
    }
}
