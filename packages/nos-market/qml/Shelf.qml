import QtQuick
import Nos.Core

// A titled row of apps that scrolls sideways.
Column {
    id: shelf
    property string title
    property var apps: []
    property var market
    width: parent ? parent.width : 600
    spacing: 12
    visible: apps.length > 0
    Label { text: shelf.title; font.pixelSize: 20; font.weight: Font.Black }
    ListView {
        id: list
        width: shelf.width
        height: 204
        orientation: ListView.Horizontal
        spacing: 14
        clip: false
        boundsBehavior: Flickable.StopAtBounds
        // Two cards per column
        model: Math.ceil(shelf.apps.length / 2)
        delegate: Column {
            id: pair
            required property int index
            spacing: 12
            Repeater {
                model: 2
                AppCard { required property int index; readonly property var mine: shelf.apps[pair.index * 2 + index]; visible: mine !== undefined; app: mine ?? ({}); market: shelf.market; onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(pair.index, ListView.Contain) }
            }
        }
        WheelHandler { acceptedModifiers: Qt.ShiftModifier; onWheel: e => list.contentX = Math.max(0, Math.min(Math.max(0, list.contentWidth - list.width), list.contentX - e.angleDelta.y - e.angleDelta.x)) }
    }
}
