import QtQuick
import Nos.Core
import Market

Flickable {
    id: page
    property var market
    property var at
    readonly property var star: Catalog.trending[0] ?? null
    contentHeight: col.height + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Column {
        id: col
        x: 24
        y: 6
        width: page.width - 48
        spacing: 26
        Press {
            visible: page.star !== null
            width: parent.width
            height: 148
            lift: 1.01
            ringRadius: Theme.rLarge
            Accessible.name: page.star?.name ?? ""
            onClicked: page.market.openApp(page.star.id)
            Rectangle {
                anchors.fill: parent
                radius: Theme.rLarge
                color: Theme.a
                clip: true
                Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 190; topRightRadius: Theme.rLarge; bottomRightRadius: Theme.rLarge; topLeftRadius: 74; bottomLeftRadius: 74; color: Theme.b }
                AppIcon { x: parent.width - 158; anchors.verticalCenter: parent.verticalCenter; width: 112; height: 112; app: page.star?.id ?? ""; source: page.star?.icon ?? "" }
                Column {
                    x: 28
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 260
                    spacing: 4
                    Label { text: "On everyone's mind"; color: Theme.onColor; opacity: 0.75; font.pixelSize: 14 }
                    Label { width: parent.width; text: page.star?.name ?? ""; color: Theme.onColor; font.pixelSize: 30; font.weight: Font.Black }
                    Label { width: parent.width; text: page.star?.summary ?? ""; color: Theme.onColor; wrapMode: Text.Wrap; maximumLineCount: 2 }
                }
            }
        }
        Shelf { title: "Popular"; apps: Catalog.popular; market: page.market }
        Shelf { title: "Trending"; apps: Catalog.trending.slice(1); market: page.market }
        Shelf { title: "Just updated"; apps: Catalog.fresh; market: page.market }
        Label { visible: !Catalog.popular.length && !Catalog.trending.length; width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: "Popular apps will show here once you're online. You can search and browse right away." }
    }
}
