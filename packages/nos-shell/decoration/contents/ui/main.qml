import QtQuick
import org.kde.kwin.decoration
import Nos.Core

// nOS window frame. Reads the same theme as the shell, so it follows color and dark mode live.
Decoration {
    id: root
    alpha: true

    readonly property bool max: decoration.client.maximized
    readonly property bool active: decoration.client.active
    readonly property int bar: 48
    readonly property int edge: 5
    readonly property int shadow: 18

    Component.onCompleted: {
        borders.setBorders(edge);
        borders.setTitle(bar);
        maximizedBorders.setBorders(0);
        maximizedBorders.setTitle(bar);
        extendedBorders.setAllBorders(6);
        padding.setAllBorders(shadow);
    }
    DecorationOptions { id: options; deco: decoration }

    // Soft shadow: a few stacked, nearly clear shapes.
    Repeater {
        model: root.max ? 0 : 6
        Rectangle {
            required property int index
            anchors.fill: frame
            anchors.margins: -(index + 1) * (root.active ? 2.4 : 1.4)
            anchors.topMargin: anchors.margins + 4
            anchors.bottomMargin: anchors.margins - 3
            radius: Theme.rLarge + index * 2
            color: "#1b1e28"
            opacity: root.active ? 0.045 : 0.03
        }
    }
    Rectangle {
        id: frame
        anchors.fill: parent
        anchors.margins: root.max ? 0 : root.shadow
        radius: root.max ? 0 : Theme.rLarge - 4
        color: Theme.card

        Item {
            id: titleRow
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: root.bar
            Component.onCompleted: decoration.installTitleItem(titleRow)

            Rectangle {
                id: dot
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 12
                height: 12
                radius: 6
                color: root.active ? Theme.a : Theme.line
            }
            Text {
                anchors { left: dot.right; leftMargin: 12; right: buttons.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                text: decoration.client.caption
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.active ? Theme.ink : Theme.soft
                font.family: Theme.font
                font.pixelSize: 16
                font.weight: Font.Black
            }
            Row {
                id: buttons
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 8
                FrameButton { buttonType: DecorationOptions.DecorationButtonMinimize; kind: "min" }
                FrameButton { buttonType: DecorationOptions.DecorationButtonMaximizeRestore; kind: "max" }
                FrameButton { buttonType: DecorationOptions.DecorationButtonClose; kind: "close" }
            }
        }
    }
}
