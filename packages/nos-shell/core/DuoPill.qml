import QtQuick

// A color pair, half and half, fully rounded.
Rectangle {
    id: pill
    property var pair: ["", "#00b8a3", "#ffc833"]
    radius: height / 2
    color: pair[2]
    Item {
        width: pill.width / 2
        height: pill.height
        clip: true
        Rectangle { width: pill.width; height: pill.height; radius: pill.radius; color: pill.pair[1] }
    }
}
