import QtQuick
import Nos.Core
import Reading

// Small pages, or the contents.
Rectangle {
    id: side
    property string kind
    property int page
    property bool night
    signal picked(int page)
    color: Theme.card
    clip: true
    onPageChanged: if (kind === "pages") small.positionViewAtIndex(page, ListView.Contain)
    onKindChanged: if (kind === "pages") Qt.callLater(() => small.positionViewAtIndex(page, ListView.Center))
    ListView {
        id: small
        visible: side.kind === "pages"
        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
        topMargin: 12
        bottomMargin: 12
        spacing: 6
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: visible ? Book.count : 0
        currentIndex: -1
        delegate: Press {
            id: one
            required property int index
            readonly property size s: Book.sizes[index] ?? Qt.size(1, 1)
            readonly property real k: Math.min(136 / s.width, 190 / s.height)
            width: small.width
            height: s.height * k + 38
            lift: 1.01
            quiet: true
            activeFocusOnTab: false
            Accessible.name: "Page " + (index + 1)
            onClicked: side.picked(index)
            Rectangle { anchors.fill: parent; radius: Theme.r; color: side.page === one.index ? Theme.a : one.hovered ? Theme.well : "transparent" }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 8
                width: one.s.width * one.k
                height: one.s.height * one.k
                color: side.night ? "#1e1e1e" : "#ffffff"
                border.width: Theme.dark || side.page === one.index ? 0 : 1
                border.color: Theme.line
                Image { anchors { fill: parent; margins: 1 } asynchronous: true; cache: false; source: "image://page/" + Book.round + "/" + one.index + "/0/" + (side.night ? 1 : 0); sourceSize: Qt.size(Math.min(300, Math.round(parent.width * Screen.devicePixelRatio)), Math.round(parent.height * Screen.devicePixelRatio)) }
            }
            Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 } text: one.index + 1; font.pixelSize: 13; color: side.page === one.index ? Theme.onColor : Theme.soft }
        }
    }
    ListView {
        id: toc
        visible: side.kind === "outline"
        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
        topMargin: 10
        bottomMargin: 10
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: visible ? Book.outline : []
        currentIndex: -1
        // The last heading at or before this page
        readonly property int here: { let h = -1; for (let i = 0; i < Book.outline.length; i++) if (Book.outline[i].page >= 0 && Book.outline[i].page <= side.page) h = i; return h; }
        delegate: Press {
            id: head
            required property var modelData
            required property int index
            width: toc.width
            height: 40
            lift: 1
            quiet: true
            activeFocusOnTab: false
            enabled: modelData.page >= 0
            Accessible.name: modelData.title
            onClicked: side.picked(modelData.page)
            Rectangle { anchors.fill: parent; radius: Theme.r; color: toc.here === head.index ? Theme.a : head.hovered ? Theme.well : "transparent" }
            Label { x: 12 + Math.min(5, head.modelData.depth) * 16; width: parent.width - x - 48; anchors.verticalCenter: parent.verticalCenter; text: head.modelData.title; font.pixelSize: head.modelData.depth ? 14 : 15; font.weight: head.modelData.depth ? Font.DemiBold : Font.Bold; color: toc.here === head.index ? Theme.onColor : Theme.ink }
            Label { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } visible: head.modelData.page >= 0; text: head.modelData.page + 1; font.pixelSize: 13; color: toc.here === head.index ? Theme.onColor : Theme.soft }
        }
    }
}
