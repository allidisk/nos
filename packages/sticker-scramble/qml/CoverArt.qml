import QtQuick
import QtQuick3D
import Nos.Ulings

// The game's cover for Game Manager, drawn with the game itself: four Ulings on the island under the sky,
// the name as a big sticker, and stickers flying about. Tall (2:3) by default; wide for a header picture.
// Made with --cover [wide] --shot <file> <seconds>; the picture that ships is data/cover.png.
Item {
    id: c
    property bool wide: false
    // The same four every time, so the cover can be made again.
    readonly property var cast: [{"arms":3,"blush":false,"body":3,"color":"#7db8ff","eyeGap":0.18,"eyeHeight":0.17,"eyeSize":-0.2,"eyes":6,"hat":0,"legs":3,"mood":2,"mouth":0,"mouthHeight":-0.08,"mouthSize":-0.12,"name":"Dottle","neck":0,"pattern":0,"second":"#c9e86a","tail":2,"tall":0.59,"top":4,"wear":"#a98bff","wide":0.43},{"arms":3,"blush":false,"body":2,"color":"#8fd15b","eyeGap":0.15,"eyeHeight":-0.26,"eyeSize":-0.01,"eyes":5,"hat":0,"legs":1,"mood":1,"mouth":1,"mouthHeight":0.02,"mouthSize":-0.09,"name":"Zuzu","neck":0,"pattern":0,"second":"#7db8ff","tail":3,"tall":0.47,"top":6,"wear":"#ffc833","wide":0.6799999999999999},{"arms":1,"blush":false,"body":2,"color":"#5fd0c0","eyeGap":0.13,"eyeHeight":0.02,"eyeSize":0.27,"eyes":5,"hat":0,"legs":2,"mood":3,"mouth":5,"mouthHeight":0.09,"mouthSize":0.1,"name":"Fenna","neck":0,"pattern":2,"second":"#ff7fb0","tail":0,"tall":0.45999999999999996,"top":2,"wear":"#a98bff","wide":0.43},{"arms":0,"blush":false,"body":1,"color":"#ff9a7a","eyeGap":-0.05,"eyeHeight":0.23,"eyeSize":0.19,"eyes":3,"hat":0,"legs":1,"mood":3,"mouth":4,"mouthHeight":-0.1,"mouthSize":-0.04,"name":"Pim","neck":0,"pattern":2,"second":"#8ae0ff","tail":0,"tall":0.39,"top":4,"wear":"#5fd0c0","wide":0.52}].map((u, i) => ({ seat: i, uling: u }))

    // Where everyone stands, how high they jump, and a little lean.
    readonly property var poses: wide
        ? [{ x: 130, z: 170, y: 30, lean: 8 }, { x: 290, z: 20, y: 70, lean: -6 }, { x: 560, z: 10, y: 55, lean: -9 }, { x: 420, z: 180, y: 10, lean: 5 }]
        : [{ x: -80, z: 210, y: 16, lean: 7 }, { x: 205, z: -40, y: 26, lean: 9 }, { x: -195, z: -20, y: 66, lean: -5 }, { x: 70, z: 240, y: 40, lean: -8 }]

    Arena {
        id: arena
        anchors.fill: parent
        players: c.cast
        size: 900
        floor: "#bfe59a"; edge: "#8cc56a"
        camHeight: c.wide ? 200 : 270; camBack: c.wide ? 680 : 1060; camTilt: -2
        scaleUling: 1.0
        start: c.poses.map(p => ({ x: p.x, z: p.z, face: c.wide ? -12 : 0 }))
        // A bit of trail behind them.
        Repeater3D {
            model: ["sticker", "two", "card", "surprise", "trade", "sticker", "gust", "sticker"]
            Model {
                required property string modelData
                required property int index
                readonly property real a: -1.1 + index * 0.32
                x: Math.sin(a) * 330 + (c.wide ? 330 : 0); z: -Math.cos(a) * 220 + 20; y: 6
                source: "#Cylinder"; scale: Qt.vector3d(0.8, 0.12, 0.8)
                materials: PrincipledMaterial { baseColor: Look.space[modelData]; roughness: 0.5 }
            }
        }
    }
    Timer {
        interval: 50; running: true
        onTriggered: {
            for (let i = 0; i < 4; ++i) {
                const t = arena.token(i);
                if (!t) continue;
                t.y = c.poses[i].y;
                t.eulerRotation.z = c.poses[i].lean;
            }
        }
    }

    Column {
        x: c.wide ? 34 : (c.width - width) / 2
        y: c.wide ? (c.height - height) / 2 - 8 : c.height * 0.07
        spacing: -c.height * (c.wide ? 0.09 : 0.035)
        StickerTitle { anchors.horizontalCenter: c.wide ? undefined : parent.horizontalCenter; text: "Sticker"; fill: Look.seat[0]; size: c.wide ? 92 : 108; rotation: -4 }
        StickerTitle { anchors.horizontalCenter: c.wide ? undefined : parent.horizontalCenter; text: "Scramble"; fill: Look.seat[3]; size: c.wide ? 92 : 108; rotation: 2 }
    }
    // Stickers flying about.
    Repeater {
        model: c.wide
            ? [["fruit.0", 400, 30, 64, -18], ["bugs.1", 860, 24, 58, 14], ["sweets.2", 30, 230, 52, 10], ["shells.0", 880, 210, 60, -12], ["leaves.3", 720, 12, 46, 22]]
            : [["fruit.0", 24, 40, 92, -18], ["bugs.1", 480, 30, 84, 16], ["sweets.2", 500, 300, 78, -10], ["shells.0", 30, 330, 72, 12], ["leaves.3", 260, 380, 58, 24], ["rocks.1", 520, 470, 56, -20]]
        Image {
            required property var modelData
            source: Stickers.url(modelData[0])
            x: modelData[1]; y: modelData[2]; width: modelData[3]; height: width; rotation: modelData[4]
            sourceSize: Qt.size(width * 2, width * 2)
        }
    }
    Rectangle {
        visible: !c.wide
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 26
        width: tag.implicitWidth + 40; height: 44; radius: 22
        color: "white"; border.width: 3; border.color: Look.ink
        Words { id: tag; anchors.centerIn: parent; text: "1 to 4 players  ·  20 minigames"; font.pixelSize: 20 }
    }
}
