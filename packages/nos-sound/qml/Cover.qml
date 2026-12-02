import QtQuick
import Nos.Core
import Sounds

// An album's picture, or a tile in its own color.
Item {
    id: c
    property string path
    property string seed: path
    property bool sound: false
    readonly property color tint: { let h = 7; for (let i = 0; i < seed.length; i++) h = (h * 31 + seed.charCodeAt(i)) >>> 0; return Theme.tiles[h % Theme.tiles.length]; }
    Rectangle { anchors.fill: parent; visible: img.status !== Image.Ready || img.implicitWidth <= 1; radius: width * 0.14; color: c.sound ? "#ffd25e" : c.tint; Glyph { anchors.centerIn: parent; width: Math.round(c.width * 0.5); height: width; name: c.sound ? "mic" : "note" } }
    Image { id: img; anchors.fill: parent; source: c.sound ? "" : Music.cover(c.path); sourceSize: Qt.size(Math.ceil(c.width / 48) * 48 * Screen.devicePixelRatio, 0); asynchronous: true }
}
