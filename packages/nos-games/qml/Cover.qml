import QtQuick
import QtQuick.Effects
import Nos.Core

// One game: its cover as the place it came from has it, or a tile of its own made from its name.
Press {
    id: c
    required property var game
    property bool current: false
    property bool named: true          // the name under the cover
    signal more()
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    ringRadius: Theme.r
    readonly property string badge: ({ steam: "Steam", heroic: "Heroic", mine: "Yours", nos: "nOS" })[game.version ?? game.source] ?? ""
    readonly property color tone: Theme.tiles[Math.abs(game.id.split("").reduce((h, x) => (h * 31 + x.charCodeAt(0)) | 0, 0)) % Theme.tiles.length]

    Rectangle {
        id: card
        width: c.width
        height: c.width * 1.5
        radius: Theme.r
        color: c.tone
        clip: true
        opacity: c.game.missing ? 0.45 : 1
        // Pictures are cut to the card's round corners.
        layer.enabled: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: corners; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
        Image {
            id: art
            anchors.fill: parent
            source: c.game.art
            fillMode: Image.PreserveAspectCrop
            sourceSize.height: card.height * 2
            asynchronous: true
            visible: status === Image.Ready
        }
        // A wide header picture: shown whole in the middle, on its own colors.
        Rectangle { visible: !!c.game.wide && art.visible; anchors.fill: parent; color: c.tone }
        Image {
            visible: !!c.game.wide && art.visible
            anchors.centerIn: parent
            width: parent.width
            source: c.game.wide ? c.game.art : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
        Label {
            visible: !art.visible
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -18
            text: c.game.name.charAt(0).toUpperCase()
            color: Theme.onColor
            font.pixelSize: c.width * 0.42
            font.weight: Font.Black
        }
        Label {
            visible: !art.visible
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12; bottomMargin: 16 }
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            text: c.game.name
            color: Theme.onColor
            font.pixelSize: 15
        }
        Rectangle {
            visible: c.badge !== "" || c.game.playing === true
            anchors { left: parent.left; top: parent.top; margins: 8 }
            width: tag.width + 16
            height: 24
            radius: 12
            color: "#e6ffffff"
            Label { id: tag; anchors.centerIn: parent; text: c.game.playing ? "Playing" : c.badge; color: Theme.onColor; font.pixelSize: 12 }
        }
        GlyphButton {
            anchors { right: parent.right; top: parent.top; margins: 6 }
            visible: c.hovered || c.current
            glyph: "dots"
            label: "More"
            onClicked: c.more()
        }
    }
    Rectangle { id: corners; width: card.width; height: card.height; radius: Theme.r; visible: false; layer.enabled: true }
    Label {
        visible: c.named
        anchors { top: card.bottom; topMargin: 8; left: parent.left; right: parent.right }
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: c.game.name
        font.pixelSize: 14
    }
    onClicked: button => { if (button === Qt.RightButton) c.more(); }
}
