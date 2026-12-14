import QtQuick
import Nos.Core
import Market

Item {
    id: page
    property var market
    property var at: ({})
    readonly property var ours: at.query === undefined ? [] : Native.search(at.query).map(g => ({ id: g.id, name: g.name, summary: g.summary, icon: "file:///usr/share/icons/hicolor/256x256/apps/" + g.id + ".png", native: true }))
    readonly property var apps: !Catalog.ready ? [] : at.query !== undefined ? ours.concat(Catalog.search(at.query)) : Catalog.inCategory(at.ids ?? [])
    onAppsChanged: grid.positionViewAtBeginning()
    Label { id: head; x: 24; y: 4; text: page.at.query !== undefined ? (page.apps.length ? "Found for \"" + page.at.query + "\"" : "Nothing called \"" + page.at.query + "\"") : (page.at.title ?? ""); width: parent.width - 48; font.pixelSize: 24; font.weight: Font.Black }
    GridView {
        id: grid
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; leftMargin: 24; topMargin: 14 }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        readonly property int cols: Math.max(1, Math.floor(width / 290))
        cellWidth: (width - 10) / cols
        cellHeight: 110
        bottomMargin: 30
        model: page.apps
        delegate: Item {
            required property var modelData
            width: grid.cellWidth
            height: grid.cellHeight
            AppCard { width: parent.width - 14; app: parent.modelData; market: page.market }
        }
    }
}
