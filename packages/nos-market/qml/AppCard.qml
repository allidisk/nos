import QtQuick
import Nos.Core

Press {
    id: card
    property var app: ({})
    property var market
    width: 260
    height: 96
    lift: 1.02
    Accessible.name: app.name ?? ""
    Accessible.description: app.summary ?? ""
    onClicked: app.native ? market.openNative(app.id) : market.openApp(app.id)
    Rectangle {
        anchors.fill: parent
        radius: Theme.r
        color: Theme.card
        AppIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 68; height: 68; app: card.app.id ?? ""; source: card.app.icon ?? "" }
        Column {
            x: 92
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 106
            spacing: 2
            Label { width: parent.width; text: card.app.name ?? ""; font.pixelSize: 16; font.weight: Font.Black }
            Label { width: parent.width; text: card.app.summary ?? ""; color: Theme.soft; font.pixelSize: 13; font.weight: Font.DemiBold; wrapMode: Text.Wrap; maximumLineCount: 2 }
        }
    }
}
