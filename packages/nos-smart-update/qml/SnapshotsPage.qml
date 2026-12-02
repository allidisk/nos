import QtQuick
import Nos.Core
import SmartUpdate

// The copies of nOS to go back to.
Flickable {
    id: page
    property var app
    property string sure: ""          // the snapshot that is asked about, with "keep" or "drop" before it
    property string going: ""
    contentHeight: col.height + 60
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    // The question under a snapshot near the bottom edge must not be out of sight.
    function reveal(item) { const b = item.mapToItem(contentItem, 0, 0).y + 150; if (b > contentY + height) slide.to = Math.min(b - height, Math.max(0, contentHeight + 60 - height)), slide.restart(); }
    NumberAnimation { id: slide; target: page; property: "contentY"; duration: Theme.med; easing.type: Theme.out }
    Column {
        id: col
        x: 28
        y: 24
        width: page.width - 56
        spacing: 14
        Item {
            width: col.width
            height: 46
            Label { anchors.verticalCenter: parent.verticalCenter; text: "Snapshots"; font.pixelSize: 28; font.weight: Font.Black }
            PillButton { visible: System.installed && System.trying === ""; anchors { right: parent.right; verticalCenter: parent.verticalCenter } enabled: System.busy === "" && System.job.state !== "running"; text: System.busy === "take" ? "Taking one" : "Take one now"; glyph: "camera"; onClicked: { Sound.play("tap"); System.act("take"); } }
        }
        TryBanner {}
        Label { width: col.width; wrapMode: Text.Wrap; maximumLineCount: 4; color: Theme.soft; text: System.installed ? "Going back changes nOS and its programs, never your files. If nOS won't start, the same list is in the menu when the computer starts, under Snapshots." : "Snapshots are for an installed nOS." }
        Label { visible: System.installed && System.snapshots.length === 0; text: "None yet. The first update takes one."; color: Theme.soft }
        Repeater {
            model: System.installed ? System.snapshots : []
            Rectangle {
                id: row
                required property var modelData
                readonly property bool here: modelData.id === System.trying
                readonly property bool askKeep: page.sure === "keep " + modelData.id
                readonly property bool askDrop: page.sure === "drop " + modelData.id
                width: col.width
                height: askKeep || askDrop ? 132 : 74
                radius: Theme.r
                color: Theme.card
                clip: true
                Behavior on height { NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
                Rectangle { x: 14; y: 14; width: 46; height: 46; radius: 15; color: row.modelData.kind === "mine" ? "#ffa9bd" : row.modelData.kind === "back" ? "#cbb8ff" : "#6fd3c5"; Glyph { anchors.centerIn: parent; width: 24; height: 24; name: row.modelData.kind === "mine" ? "camera" : row.modelData.kind === "back" ? "undo" : "download" } }
                Column {
                    x: 76
                    y: 14
                    width: parent.width - 76 - 270
                    spacing: 2
                    Label { width: parent.width; text: System.when(row.modelData.at); font.pixelSize: 16; font.weight: Font.Black }
                    Label { width: parent.width; text: row.here ? "You are in this one" : row.modelData.what; color: Theme.soft; font.pixelSize: 13 }
                }
                Row {
                    visible: !row.here && !row.askKeep && !row.askDrop
                    anchors { right: parent.right; rightMargin: 14 }
                    y: 14
                    spacing: 8
                    PillButton { face: Theme.well; enabled: System.busy === "" && System.job.state !== "running"; text: System.busy === "keep" && page.going === row.modelData.id ? "Going back" : "Go back to this"; onClicked: { page.sure = "keep " + row.modelData.id; page.reveal(row); Sound.play("wall"); } }
                    GlyphButton { enabled: System.busy === "" && System.job.state !== "running"; width: 46; height: 46; glyph: "trash"; label: "Remove"; tipAbove: true; face: Theme.well; onClicked: { page.sure = "drop " + row.modelData.id; page.reveal(row); Sound.play("wall"); } }
                }
                Item {
                    visible: row.askKeep || row.askDrop
                    x: 76
                    y: 70
                    width: parent.width - 90
                    height: 48
                    Label { anchors.verticalCenter: parent.verticalCenter; width: parent.width - yes.width - no.width - 30; wrapMode: Text.Wrap; maximumLineCount: 2; font.pixelSize: 14; text: row.askDrop ? "Remove this snapshot? It can't be brought back." : "The computer restarts right away. Save your work first." }
                    PillButton { id: no; face: Theme.well; anchors { right: yes.left; rightMargin: 8 } text: "Cancel"; onClicked: { page.sure = ""; Sound.play("close"); } }
                    PillButton { id: yes; anchors.right: parent.right; strong: true; text: row.askDrop ? "Remove" : "Go back and restart"; onClicked: { Sound.play("tap"); page.going = row.modelData.id; System.act(row.askDrop ? "drop" : "keep", row.modelData.id); page.sure = ""; } }
                }
            }
        }
    }
}
