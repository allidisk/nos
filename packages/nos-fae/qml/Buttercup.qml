import QtQuick
import Nos.Core

// Fae: a tiny glowing fairy with petal wings, a flower skirt and a leaf cap.
// mood: idle, thinking (looks up, glow breathes, wings flutter), answering (bobs along), oops.
Item {
    id: f
    property string mood: "idle"
    property real size: 160
    width: size
    height: size
    Accessible.role: Accessible.Graphic
    Accessible.name: "Fae"
    readonly property bool moves: Theme.med > 0 && visible && (Window.window?.active ?? true)
    readonly property bool busy: mood === "thinking" || mood === "answering"
    property real t: 0            // seconds, for everything that sways
    property real flap: 0         // how far the wings are folded, 0 to 1
    property real hop: 0
    FrameAnimation {
        running: f.moves
        onTriggered: {
            f.t += Math.min(0.05, frameTime);
            f.flap = (1 - Math.cos(f.t * (f.mood === "thinking" ? 16 : f.mood === "answering" ? 11 : 3.2))) / 2;
        }
    }
    onMoodChanged: if (mood === "answering" && moves) cheer.restart()
    SequentialAnimation {
        id: cheer
        NumberAnimation { target: f; property: "hop"; to: 0.12; duration: 150; easing.type: Easing.OutQuad }
        NumberAnimation { target: f; property: "hop"; to: 0; duration: 320; easing.type: Easing.OutBounce }
    }
    component Part: Image { anchors.fill: parent; sourceSize: Qt.size(f.size * 2, f.size * 2); smooth: true; mipmap: true }

    Part {
        source: "qrc:/fae/art/glow.svg"
        opacity: f.mood === "oops" ? 0.35 : f.busy ? 0.75 + 0.25 * Math.sin(f.t * 4) : 0.8 + 0.1 * Math.sin(f.t * 1.4)
        scale: f.mood === "thinking" ? 1 + 0.09 * Math.sin(f.t * 4) : 1
    }
    Item {
        id: body
        width: f.size
        height: f.size
        y: f.size * ((f.moves ? Math.sin(f.t * 2) * 0.016 : 0) - f.hop)
        rotation: f.mood === "oops" ? -7 : f.moves ? Math.sin(f.t * 1.3) * 1.8 : 0
        // The wings turn about where they meet the back.
        Part { source: "qrc:/fae/art/wing.svg"; transform: Scale { origin.x: f.size / 2; origin.y: f.size / 2; xScale: 1 - f.flap * (f.busy ? 0.42 : 0.16) } }
        Part { source: "qrc:/fae/art/wing.svg"; transform: Scale { origin.x: f.size / 2; origin.y: f.size / 2; xScale: -(1 - f.flap * (f.busy ? 0.42 : 0.16)) } }
        Part { source: "qrc:/fae/art/dress.svg" }
        Item {
            width: f.size
            height: f.size
            rotation: f.mood === "thinking" ? 6 : 0
            Behavior on rotation { NumberAnimation { duration: Theme.med } }
            Part { source: "qrc:/fae/art/head.svg" }
            Part {
                id: eyes
                source: "qrc:/fae/art/eyes.svg"
                property real open: 1
                anchors.fill: undefined
                width: f.size
                height: f.size
                y: f.mood === "thinking" ? -f.size * 0.017 : 0
                Behavior on y { NumberAnimation { duration: Theme.med } }
                transform: Scale { origin.y: f.size * 0.41; yScale: eyes.open }
            }
        }
    }
    Timer {
        interval: 2600 + Math.random() * 2600
        running: f.moves
        repeat: true
        onTriggered: { blink.restart(); interval = 2600 + Math.random() * 2600; }
    }
    SequentialAnimation {
        id: blink
        NumberAnimation { target: eyes; property: "open"; to: 0.08; duration: 70 }
        NumberAnimation { target: eyes; property: "open"; to: 1; duration: 110 }
    }
}
