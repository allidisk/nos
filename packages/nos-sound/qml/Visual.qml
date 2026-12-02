import QtQuick
import QtQuick.Shapes
import Nos.Core
import Sounds

// The sound, drawn. All ours: plain shapes in the system's colors.
Item {
    id: v
    property string kind: "blocks"
    readonly property var bands: Music.engine.bands
    readonly property var wave: Music.engine.wave
    readonly property var paint: [Theme.b, Theme.a, "#ffa9bd", "#a9c8ff", "#cbb8ff", "#b9e28a"]
    clip: true

    // Blocks: stacks of tiles
    Row {
        visible: v.kind === "blocks"
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        spacing: 8
        Repeater {
            model: v.kind === "blocks" ? 12 : 0
            Item {
                id: stack
                required property int index
                readonly property real level: Math.max(v.bands[index * 2], v.bands[index * 2 + 1])
                readonly property int rows: Math.max(4, Math.floor(v.height / (width * 0.62)))
                width: Math.max(20, Math.min(86, (v.width - 88) / 12))
                height: v.height
                Repeater {
                    model: stack.rows
                    Rectangle {
                        required property int index
                        readonly property bool lit: stack.level * stack.rows > index + 0.4
                        y: stack.height - (index + 1) * (stack.height / stack.rows) + 4
                        width: stack.width
                        height: stack.height / stack.rows - 8
                        radius: 10
                        color: lit ? (index > stack.rows * 0.72 ? Theme.b : Theme.a) : Theme.card
                        Behavior on color { ColorAnimation { duration: 90 } }
                    }
                }
            }
        }
    }
    // Pond: rings that spread with the beat
    Item {
        visible: v.kind === "pond"
        anchors.fill: parent
        Repeater {
            model: v.kind === "pond" ? 6 : 0
            Rectangle {
                required property int index
                readonly property real level: (v.bands[index * 4] + v.bands[index * 4 + 1] + v.bands[index * 4 + 2] + v.bands[index * 4 + 3]) / 4
                anchors.centerIn: parent
                z: -index
                width: Math.min(v.width, v.height) * (0.14 + 0.13 * index + 0.16 * level)
                height: width
                radius: width / 2
                color: v.paint[index]
                Behavior on width { NumberAnimation { duration: 80 } }
            }
        }
    }
    // Ribbon: the wave itself
    Shape {
        visible: v.kind === "ribbon"
        anchors.fill: parent
        component Band: ShapePath {
            id: band
            property real lift
            property real push: 1
            fillColor: "transparent"
            strokeWidth: 26
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline {
                path: {
                    const out = [];
                    if (v.kind !== "ribbon") return out;
                    const w = v.wave, n = w.length, at = i => w[Math.max(0, Math.min(n - 1, i))];
                    // Through the points, with round turns between them.
                    for (let i = 0; i < n - 1; i++) {
                        for (let k = 0; k < 4; k++) {
                            const t = k / 4, a = at(i - 1), b = at(i), c = at(i + 1), d = at(i + 2);
                            const y = (a * (1 - t) ** 3 + b * (3 * t ** 3 - 6 * t * t + 4) + c * (-3 * t ** 3 + 3 * t * t + 3 * t + 1) + d * t ** 3) / 6;
                            out.push(Qt.point(20 + (v.width - 40) * (i + t) / (n - 1), v.height * band.lift + y * band.push * v.height * 0.5));
                        }
                    }
                    return out;
                }
            }
        }
        Band { strokeColor: "#a9c8ff"; lift: 0.62; push: -0.7 }
        Band { strokeColor: Theme.b; lift: 0.5; push: 0.8 }
        Band { strokeColor: Theme.a; lift: 0.4; push: 1 }
    }
    // Hop: shapes that jump
    Row {
        visible: v.kind === "hop"
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 18 }
        spacing: Math.max(6, v.width * 0.012)
        Repeater {
            model: v.kind === "hop" ? 8 : 0
            Item {
                id: hopper
                required property int index
                readonly property real level: (v.bands[index * 3] + v.bands[index * 3 + 1] + v.bands[index * 3 + 2]) / 3
                width: Math.min(96, v.width / 9.6)
                height: v.height - 36
                Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } width: hopper.width * (0.8 - hopper.level * 0.5); height: 10; radius: 5; color: Theme.shade }
                Rectangle {
                    width: hopper.width
                    height: hopper.width * (1 + 0.16 * hopper.level)
                    y: hopper.height - height - 12 - hopper.level * (hopper.height - height - 24)
                    radius: hopper.index % 3 === 0 ? width / 2 : hopper.index % 3 === 1 ? width * 0.28 : width * 0.1
                    rotation: hopper.index % 2 ? hopper.level * 40 - 12 : 12 - hopper.level * 40
                    color: v.paint[hopper.index % v.paint.length]
                    Behavior on y { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
                }
            }
        }
    }
}
