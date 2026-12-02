import QtQuick
import Nos.Core

// How a file looks: a flat tile for its kind, or the picture itself.
Item {
    id: pic
    property string kind
    property url thumb
    readonly property bool hasThumb: thumb.toString() !== "" && img.status === Image.Ready
    readonly property var look: ({
        folder: ["#ffd25e", "files"], picture: ["#ffa9bd", "picture"], audio: ["#cbb8ff", "note"], video: ["#ffbf9b", "video"],
        archive: ["#c9ced8", "archive"], code: ["#b9e28a", "code"], app: ["#6fd3c5", "app"], doc: ["#a9c8ff", "doc"]
    })[kind] ?? ["#a9c8ff", "doc"]

    Rectangle {
        anchors.fill: parent
        visible: !pic.hasThumb
        radius: width * 0.26
        color: pic.look[0]
        Glyph { anchors.centerIn: parent; width: parent.width * 0.54; height: width; name: pic.look[1] }
    }
    Rectangle {
        visible: pic.hasThumb
        anchors.centerIn: parent
        width: img.paintedWidth + pic.width * 0.1
        height: img.paintedHeight + pic.width * 0.1
        radius: Math.max(4, pic.width * 0.08)
        color: "#ffffff"
    }
    Image {
        id: img
        anchors.fill: parent
        anchors.margins: pic.width * 0.05
        source: pic.thumb
        sourceSize: Qt.size(256, 256)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        autoTransform: true
    }
}
