import QtQuick
import Nos.Core

// An app's picture on a colored tile.
Rectangle {
    id: t
    property string app
    property url source
    radius: width * 0.26
    color: {
        let h = 0;
        for (let i = 0; i < app.length; i++) h = (h * 31 + app.charCodeAt(i)) >>> 0;
        return Theme.tiles[h % Theme.tiles.length];
    }
    Image { id: img; anchors.centerIn: parent; width: parent.width * 0.72; height: width; source: t.source; sourceSize: Qt.size(128, 128); asynchronous: true; fillMode: Image.PreserveAspectFit; mipmap: true }
    Glyph { visible: img.status !== Image.Ready; anchors.centerIn: parent; width: parent.width * 0.5; height: width; name: "app" }
}
