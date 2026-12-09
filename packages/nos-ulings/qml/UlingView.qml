import QtQuick
import QtQuick3D
import Nos.Ulings

// A Uling in a ready-made scene: framed by a camera, softly lit, with a shadow under it.
// Drag sideways to turn it (when turnable). Transparent unless given a background.
View3D {
    id: view
    property alias uling: one.uling
    property alias still: one.still
    property alias action: one.action
    property alias figure: one
    property color background: "transparent"
    property bool turnable: true
    property real turn: 0                 // degrees, round the vertical
    property real tilt: -8                // the camera looking down a little
    property real zoom: 1

    environment: SceneEnvironment {
        backgroundMode: view.background.a > 0 ? SceneEnvironment.Color : SceneEnvironment.Transparent
        clearColor: view.background
        antialiasingMode: SceneEnvironment.MSAA
        antialiasingQuality: SceneEnvironment.High
    }
    // Frame the whole Uling, whatever its size: it stands about 0 to height.
    readonly property real tall: Math.max(one.reach + 24, (one.w + 40) * view.height / Math.max(1, view.width))
    Node {
        id: rig
        y: view.tall * 0.47
        eulerRotation.x: view.tilt
        PerspectiveCamera { z: view.tall * 1.9 / view.zoom; fieldOfView: 32; clipNear: 1; clipFar: 5000 }
    }
    DirectionalLight { eulerRotation: Qt.vector3d(-35, -25, 0); brightness: 1.0; ambientColor: "#8a8d96" }
    DirectionalLight { eulerRotation: Qt.vector3d(-10, 150, 0); brightness: 0.35 }
    // A soft round shadow on the ground.
    Model {
        source: "#Rectangle"
        eulerRotation.x: -90
        y: 0.2
        scale: Qt.vector3d(one.w * 0.013 * (1 - one.hopY / 160), one.d * 0.013 * (1 - one.hopY / 160), 1)
        materials: DefaultMaterial {
            lighting: DefaultMaterial.NoLighting
            diffuseMap: Texture { textureData: UlingSkin { pixels: 128; svg: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><defs><radialGradient id="g"><stop offset="0" stop-color="#000" stop-opacity=".28"/><stop offset=".7" stop-color="#000" stop-opacity=".12"/><stop offset="1" stop-color="#000" stop-opacity="0"/></radialGradient></defs><circle cx="50" cy="50" r="50" fill="url(#g)"/></svg>' } }
            blendMode: DefaultMaterial.SourceOver
        }
    }
    Uling { id: one; eulerRotation.y: view.turn }
    DragHandler {
        enabled: view.turnable
        target: null
        property real from: 0
        onActiveChanged: if (active) from = view.turn
        onTranslationChanged: view.turn = from + translation.x * 0.6
    }
}
