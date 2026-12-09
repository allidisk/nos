import QtQuick
import QtQuick3D
import Nos.Ulings

// A ready-made 3D stage for minigames: a floor (round or square), lights, a camera looking down at it
// and every player's Uling. Games move the Ulings with place(i, x, z) and turn them to where they head.
View3D {
    id: a
    property real size: 900                 // across the floor
    property bool round: true
    property color floor: "#e9f6ff"
    property color edge: "#9fd2f0"
    property real camHeight: 1250           // camera height
    property real camBack: 900              // camera distance back from the middle
    property real camTilt: -54
    property var players: Game.players
    property real scaleUling: 0.95
    property string theme: "meadow"         // the land round the floor: meadow, beach, snow or night
    property var start: []                  // where each player stands before the game begins: [{ x, z }]
    default property alias extra: stuff.data
    function token(i) { return row.objectAt(i); }
    // Stand a token where start says; face says which way (degrees), or it faces the middle.
    function put(t, i) { const s = start[i]; if (s) { t.x = s.x; t.z = s.z; t.facing = s.face ?? Math.atan2(-s.x, -s.z) * 180 / Math.PI; } }
    onStartChanged: { for (let i = 0; i < players.length; ++i) { const t = row.objectAt(i); if (t) put(t, i); } }
    function place(i, x, z) {
        const t = row.objectAt(i);
        if (!t) return;
        const dx = x - t.x, dz = z - t.z;
        if (dx * dx + dz * dz > 0.5) t.facing = Math.atan2(dx, dz) * 180 / Math.PI;
        t.x = x; t.z = z;
    }

    environment: SceneEnvironment {
        backgroundMode: SceneEnvironment.Color
        clearColor: Look.sky
        antialiasingMode: SceneEnvironment.MSAA
        antialiasingQuality: SceneEnvironment.High
    }
    PerspectiveCamera { y: a.camHeight; z: a.camBack; eulerRotation.x: a.camTilt; fieldOfView: 40; clipNear: 30; clipFar: 12000 }
    DirectionalLight { eulerRotation: Qt.vector3d(-55, -25, 0); brightness: a.theme === "night" ? 0.45 : 1.0; color: a.theme === "night" ? "#b8c4ff" : "white"; ambientColor: a.theme === "night" ? "#3a4160" : "#8f939c"; castsShadow: true; shadowFactor: 22; shadowMapQuality: Light.ShadowMapQualityHigh }
    DirectionalLight { eulerRotation: Qt.vector3d(-20, 150, 0); brightness: 0.3 }
    Model { source: "#Rectangle"; eulerRotation.x: -90; y: -60; scale: Qt.vector3d(80, 80, 1); materials: PrincipledMaterial { baseColor: Look.sea; roughness: 0.3 } }
    Model {
        source: a.round ? "#Cylinder" : "#Cube"
        y: -20; scale: Qt.vector3d(a.size / 100 + 0.3, 0.4, a.size / 100 + 0.3)
        materials: PrincipledMaterial { baseColor: a.edge; roughness: 0.7 }
    }
    Model {
        source: a.round ? "#Cylinder" : "#Cube"
        y: -10; scale: Qt.vector3d(a.size / 100, 0.3, a.size / 100)
        materials: PrincipledMaterial { baseColor: a.floor; roughness: 0.6 }
        receivesShadows: true
    }
    SkyDome { night: a.theme === "night" }
    Scenery { theme: a.theme; floorSize: a.size; round: a.round }
    Node { id: stuff }
    Repeater3D {
        id: row
        model: a.players.length
        Node {
            id: t
            required property int index
            property alias figure: one
            property real facing: 0
            Component.onCompleted: a.put(t, index)
            eulerRotation.y: facing
            scale: Qt.vector3d(a.scaleUling, a.scaleUling, a.scaleUling)
            Uling { id: one; y: 6; uling: a.players[t.index]?.uling ?? ({}) }
            Model { source: "#Cylinder"; y: 7; scale: Qt.vector3d(1.5, 0.02, 1.5); materials: PrincipledMaterial { baseColor: Look.seat[a.players[t.index]?.seat ?? 0] } }
        }
    }
}
