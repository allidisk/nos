import QtQuick
import Nos.Core

// A colored square with the app's picture.
Rectangle {
    id: tile
    property string app
    readonly property string glyph: Apps.glyphOf(app)
    radius: width * 0.29
    color: Apps.colorOf(app)
    Glyph {
        visible: tile.glyph !== ""
        name: tile.glyph
        anchors.centerIn: parent
        width: tile.width * 0.58
        height: width
    }
    Image {
        visible: tile.glyph === ""
        source: visible ? Apps.iconOf(tile.app) : ""
        anchors.centerIn: parent
        width: tile.width * 0.66
        height: width
        sourceSize: Qt.size(width * 2, height * 2)
    }
}
