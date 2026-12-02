import QtQuick
import Nos.Core
import Toadstool

Rectangle {
    id: side
    property url current
    signal go(url url)
    color: Theme.card

    function same(a, b) { return a.toString().replace(/\/+$/, "") === b.toString().replace(/\/+$/, ""); }

    component Place: Press {
        id: p
        property string text
        property string glyph
        property color tile
        property bool here: false
        property url target
        property bool droppable: true
        width: 186
        height: 46
        lift: 1
        Accessible.name: text
        Rectangle {
            anchors.fill: parent
            radius: Theme.r
            color: drop.containsDrag ? Theme.b : p.here ? Theme.a : p.hovered ? Theme.well : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            Rectangle {
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 30
                radius: 9
                color: p.tile
                Glyph { anchors.centerIn: parent; width: 17; height: 17; name: p.glyph }
            }
            Label { x: 48; width: parent.width - 58; anchors.verticalCenter: parent.verticalCenter; text: p.text; color: p.here || drop.containsDrag ? Theme.onColor : Theme.ink }
        }
        DropArea {
            id: drop
            anchors.fill: parent
            enabled: p.droppable && p.target.toString() !== ""
            onDropped: d => { if (d.hasUrls) { Engine.drop(d.urls, p.target, d.proposedAction === Qt.CopyAction); d.accept(); } }
        }
    }

    Flickable {
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: free.top; bottomMargin: 8 }
        contentHeight: col.height + 24
        clip: true
        acceptedButtons: Qt.NoButton
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 12
            y: 12
            spacing: 4
            Repeater {
                model: Engine.places
                Place {
                    required property var modelData
                    text: modelData.name
                    glyph: modelData.glyph
                    tile: modelData.color
                    target: modelData.url
                    here: side.same(side.current, modelData.url)
                    onClicked: side.go(modelData.url)
                }
            }
            Label { visible: Engine.devices.length > 0; text: "Drives"; color: Theme.soft; font.pixelSize: 13; topPadding: 12; leftPadding: 10 }
            Repeater {
                model: Engine.devices
                Place {
                    id: dev
                    required property var modelData
                    text: modelData.name
                    glyph: "drive"
                    tile: modelData.mounted ? "#6fd3c5" : Theme.line
                    target: modelData.url
                    here: modelData.mounted && side.same(side.current, modelData.url)
                    onClicked: Engine.openDevice(modelData.udi)
                    RoundButton {
                        visible: dev.modelData.mounted && dev.modelData.removable
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        width: 32
                        height: 32
                        glyph: "eject"
                        label: "Eject " + dev.modelData.name
                        onClicked: Engine.ejectDevice(dev.modelData.udi)
                    }
                }
            }
        }
    }
    Label { id: free; anchors { left: parent.left; bottom: parent.bottom; margins: 16 } width: 178; color: Theme.soft; font.pixelSize: 13; text: Engine.freeSpace(side.current) }
}
