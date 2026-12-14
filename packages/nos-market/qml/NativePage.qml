import QtQuick
import Nos.Core
import Market

// Games made to run on nOS as they are, straight from the people who make them.
Flickable {
    id: page
    property var market
    property var at
    contentHeight: col.height + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Component.onCompleted: Native.look()
    Column {
        id: col
        x: 24
        y: 4
        width: page.width - 48
        spacing: 16
        Column {
            width: parent.width
            spacing: 2
            Label { text: "nOS Native"; font.pixelSize: 24; font.weight: Font.Black }
            Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: "Games that run on nOS as they are, straight from their makers. Once installed, they show up in the Game Manager by themselves." }
        }
        Label { visible: !Native.online; width: parent.width; wrapMode: Text.Wrap; text: "Can't look for new versions right now. Is the internet connected?" }
        Flow {
            id: flow
            width: parent.width
            spacing: 16
            readonly property int across: Math.max(1, Math.floor((width + 16) / 380))
            Repeater {
                model: Native.games.map(g => g.id)
                Press {
                    id: card
                    required property string modelData
                    readonly property var g: Native.games.find(x => x.id === modelData) ?? ({})
                    width: Math.min(520, Math.floor((flow.width - 16 * (flow.across - 1)) / flow.across))
                    height: pic.height + 88
                    lift: 1.01
                    ringRadius: Theme.rLarge
                    Accessible.name: g.name ?? ""
                    Accessible.description: g.summary ?? ""
                    onClicked: page.market.openNative(modelData)
                    Rectangle { anchors.fill: parent; radius: Theme.rLarge; color: Theme.card }
                    Image {
                        id: pic
                        x: 8
                        y: 8
                        width: parent.width - 16
                        height: Math.round(width * 5 / 12)
                        source: "file:///usr/share/nos/native/" + card.modelData + "/header.png"
                        sourceSize.width: 1040
                        asynchronous: true
                        mipmap: true
                    }
                    Column {
                        anchors { left: parent.left; leftMargin: 18; right: get.left; rightMargin: 12; verticalCenter: get.verticalCenter }
                        Label { width: parent.width; text: card.g.name ?? ""; font.pixelSize: 18; font.weight: Font.Black }
                        Label { width: parent.width; text: card.g.maker ?? ""; color: Theme.soft; font.pixelSize: 13 }
                        Label { visible: !!card.g.steam; width: parent.width; text: "Online play needs Steam"; color: Theme.soft; font.pixelSize: 13 }
                    }
                    NativeButton { id: get; anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 20 } app: card.modelData }
                }
            }
        }
    }
}
