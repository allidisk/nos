import QtQuick
import Nos.Core

// A plain controller drawing that lights up as its buttons are pressed and its sticks move. Our own shape:
// parts sit where most controllers have them, and the face buttons are named by position, not by letter.
Item {
    id: pic
    property var now: ({})
    property var has: ({})
    width: 560
    height: 330

    component Bit: Rectangle {
        property string part
        readonly property bool there: !!pic.has[part]
        readonly property bool down: !!pic.now[part]
        radius: height / 2
        color: down ? Theme.a : Theme.well
        opacity: there ? 1 : 0.3
        border.width: 2
        border.color: down ? Theme.a : Theme.line
        Behavior on color { ColorAnimation { duration: 60 } }
        scale: down ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 60 } }
    }
    component Stick: Item {
        property string xs
        property string ys
        property string press
        readonly property real dx: pic.now[xs] ?? 0
        readonly property real dy: pic.now[ys] ?? 0
        width: 96
        height: 96
        opacity: pic.has[xs] ? 1 : 0.3
        Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.well; border.width: 2; border.color: Theme.line }
        // Where it points, as a faint trail from the middle.
        Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: Theme.line }
        Rectangle {
            width: 52
            height: 52
            radius: 26
            x: (parent.width - width) / 2 + dx * 24
            y: (parent.height - height) / 2 + dy * 24
            color: pic.now[press] ? Theme.a : Theme.card
            border.width: 2
            border.color: pic.now[press] ? Theme.a : Theme.ink
        }
    }
    component Pull: Item {
        property string axis
        property string button
        readonly property real amount: pic.has[axis] ? (pic.now[axis] ?? 0) : (pic.now[button] ? 1 : 0)
        width: 110
        height: 26
        opacity: pic.has[axis] || pic.has[button] ? 1 : 0.3
        Rectangle { anchors.fill: parent; radius: 13; color: Theme.well; border.width: 2; border.color: Theme.line }
        Rectangle { x: 3; y: 3; height: parent.height - 6; width: Math.max(0, (parent.width - 6) * parent.amount); radius: 10; color: Theme.a }
    }

    // Triggers, then shoulders, behind the body.
    Pull { axis: "lt"; button: "tl2"; x: 70; y: 0 }
    Pull { axis: "rt"; button: "tr2"; x: pic.width - 180; y: 0 }
    Bit { part: "tl"; x: 60; y: 32; width: 130; height: 30 }
    Bit { part: "tr"; x: pic.width - 190; y: 32; width: 130; height: 30 }

    Rectangle {
        id: body
        x: 0; y: 54
        width: pic.width
        height: pic.height - 54
        radius: 120
        color: Theme.card
        border.width: 2
        border.color: Theme.line

        // The cross, on the left.
        Item {
            x: 70; y: 130
            width: 108; height: 108
            Bit { part: "up"; x: 36; y: 0; width: 36; height: 40; radius: 10 }
            Bit { part: "down"; x: 36; y: 68; width: 36; height: 40; radius: 10 }
            Bit { part: "left"; x: 0; y: 36; width: 40; height: 36; radius: 10 }
            Bit { part: "right"; x: 68; y: 36; width: 40; height: 36; radius: 10 }
        }
        Stick { xs: "lx"; ys: "ly"; press: "thumbl"; x: 76; y: 22 }

        // Four face buttons, on the right.
        Item {
            x: parent.width - 180; y: 18
            width: 112; height: 112
            Bit { part: "north"; x: 38; y: 0; width: 38; height: 38 }
            Bit { part: "south"; x: 38; y: 74; width: 38; height: 38 }
            Bit { part: "west"; x: 0; y: 37; width: 38; height: 38 }
            Bit { part: "east"; x: 74; y: 37; width: 38; height: 38 }
        }
        Stick { xs: "rx"; ys: "ry"; press: "thumbr"; x: parent.width - 178; y: 142 }

        // The small ones in the middle.
        Bit { part: "select"; x: parent.width / 2 - 70; y: 60; width: 40; height: 20 }
        Bit { part: "start"; x: parent.width / 2 + 30; y: 60; width: 40; height: 20 }
        Bit { part: "mode"; x: parent.width / 2 - 18; y: 104; width: 36; height: 36 }
        Bit { part: "capture"; x: parent.width / 2 - 13; y: 160; width: 26; height: 26; radius: 7 }
    }
}
