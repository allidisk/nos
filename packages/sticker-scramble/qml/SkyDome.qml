import QtQuick
import QtQuick3D

// A sky all round: a big ball seen from inside, painted with a gradient, a soft sun and puffy clouds.
// It turns very slowly so the clouds drift. night: a dark blue sky with stars for night games.
Node {
    id: sky
    property bool night: false
    property real radius: 4200
    Model {
        source: "#Sphere"
        scale: Qt.vector3d(sky.radius / 50, sky.radius / 50, sky.radius / 50)
        castsShadows: false; receivesShadows: false
        NumberAnimation on eulerRotation.y { from: 0; to: 360; duration: 600000; loops: Animation.Infinite }
        materials: PrincipledMaterial {
            lighting: PrincipledMaterial.NoLighting
            cullMode: Material.FrontFaceCulling
            baseColorMap: Texture { sourceItem: paint }
        }
    }
    // The picture wrapped round the inside. Its top is straight up; its middle is the horizon.
    Item {
        id: paint
        width: 2048; height: 1024
        visible: false
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: sky.night ? "#0d1430" : "#3f8fe0" }
                GradientStop { position: 0.32; color: sky.night ? "#1a2550" : "#79bdf2" }
                GradientStop { position: 0.47; color: sky.night ? "#2d3d70" : "#c9ebff" }
                GradientStop { position: 0.5; color: sky.night ? "#3a4a7a" : "#eef9ff" }
                GradientStop { position: 0.53; color: sky.night ? "#1f2c52" : "#9fd9f5" }
                GradientStop { position: 1.0; color: sky.night ? "#121a38" : "#5fb3e0" }
            }
        }
        // Sun, or moon
        Rectangle {
            x: 1500; y: 230; width: 220; height: 220; radius: 110
            color: sky.night ? "#30ffffff" : "#55fff6c8"
            Rectangle { anchors.centerIn: parent; width: 110; height: 110; radius: 55; color: sky.night ? "#f2f0e0" : "#fffbe6" }
        }
        // Stars
        Repeater {
            model: sky.night ? 140 : 0
            Rectangle {
                required property int index
                readonly property real r1: (Math.sin(index * 12.9898) * 43758.5453) % 1
                readonly property real r2: (Math.sin(index * 78.233) * 12345.678) % 1
                x: Math.abs(r1) * 2048; y: Math.abs(r2) * 440
                width: 3 + (index % 3) * 2; height: width; radius: width / 2
                color: "white"; opacity: 0.5 + (index % 5) * 0.1
            }
        }
        // Clouds: a few round puffs each, near the horizon so they show from above.
        Repeater {
            model: [[60, 380, 1.0], [430, 330, 0.8], [760, 400, 1.2], [1130, 350, 0.9], [1420, 410, 0.7], [1750, 340, 1.1], [250, 270, 0.6], [980, 260, 0.7], [1880, 280, 0.6]]
            Item {
                id: cloud
                required property var modelData
                x: modelData[0]; y: modelData[1]
                scale: modelData[2]
                opacity: sky.night ? 0.25 : 0.95
                Repeater {
                    model: [[0, 30, 70], [50, 0, 95], [120, 20, 80], [175, 40, 60], [40, 45, 70], [110, 50, 70]]
                    Rectangle {
                        required property var modelData
                        x: modelData[0]; y: modelData[1]; width: modelData[2] * 1.4; height: modelData[2]; radius: height / 2
                        color: "white"
                    }
                }
            }
        }
    }
}
