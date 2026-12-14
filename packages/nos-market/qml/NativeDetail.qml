import QtQuick
import Nos.Core
import Market

// One game's own page.
Flickable {
    id: page
    property var market
    property var at: ({})
    readonly property string app: at.id ?? ""
    readonly property var g: Native.games.find(x => x.id === app) ?? ({})
    readonly property bool have: g.installed ?? false
    property bool sure: false
    contentHeight: col.height + 60
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    onAppChanged: { sure = false; contentY = 0; }
    function mb(n) { return Math.max(1, Math.round(n / 1e6)) + " MB"; }

    Column {
        id: col
        x: 24
        y: 6
        width: page.width - 48
        spacing: 22
        Row {
            width: parent.width
            spacing: 22
            Image {
                id: cover
                width: 150
                height: 225
                source: page.app ? "file:///usr/share/nos/native/" + page.app + "/cover.png" : ""
                sourceSize.width: 300
                asynchronous: true
                mipmap: true
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - cover.width - 22
                spacing: 6
                Label { width: parent.width; text: page.g.name ?? ""; font.pixelSize: 30; font.weight: Font.Black }
                Label { width: parent.width; text: page.g.summary ?? ""; wrapMode: Text.Wrap; maximumLineCount: 3; font.pixelSize: 16 }
                Label { text: page.g.maker ?? ""; color: Theme.soft }
                Item { width: 1; height: 6 }
                Row {
                    spacing: 12
                    NativeButton { big: true; app: page.app }
                    Press {
                        visible: page.have && !Native.jobs[page.app]
                        width: 130
                        height: 50
                        Accessible.name: "Remove"
                        // Asks once, in place.
                        onClicked: { if (!page.sure) { page.sure = true; Sound.play("oops"); calm.restart(); } else { page.sure = false; Native.run("remove", page.app); Sound.play("close"); } }
                        Timer { id: calm; interval: 4000; onTriggered: page.sure = false }
                        Rectangle { anchors.fill: parent; radius: Theme.r; color: page.sure ? Theme.stop : Theme.card; Label { anchors.centerIn: parent; text: page.sure ? "Really?" : "Remove"; font.weight: Font.ExtraBold; color: page.sure ? Theme.onColor : Theme.ink } }
                    }
                }
                Label { color: Theme.soft; text: page.g.update ? "Version " + page.g.latest + " is out, " + page.mb(page.g.size) + " to download" : page.have ? (page.g.version ? "Version " + page.g.version : "") : page.g.size ? page.mb(page.g.size) + " to download" : "" }
            }
        }
        // What it needs to play online
        Rectangle {
            visible: !!page.g.steam
            width: parent.width
            height: Math.max(note.height, get.visible ? get.height : 0) + 32
            radius: Theme.r
            color: Theme.card
            Glyph { id: mark; x: 18; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 24; name: "globe"; color: Theme.ink }
            Column {
                id: note
                anchors { left: mark.right; leftMargin: 16; right: get.visible ? get.left : parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                Label { width: parent.width; wrapMode: Text.Wrap; text: page.g.steam ?? "" }
                Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; font.pixelSize: 13; text: Native.steam ? "Steam is on this computer." : "Steam isn't on this computer yet. The Game Manager installs it." }
            }
            PillButton { id: get; visible: !Native.steam; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } face: Theme.well; glyph: "game"; text: "Get Steam"; onClicked: { Sound.play("tap"); Native.getSteam(); } }
        }
        // Who you can play with online
        Rectangle {
            visible: !!page.g.online
            width: parent.width
            height: who.height + 32
            radius: Theme.r
            color: Theme.card
            Glyph { id: crowd; x: 18; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 24; name: "people"; color: Theme.ink }
            Label { id: who; anchors { left: crowd.right; leftMargin: 16; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } wrapMode: Text.Wrap; text: page.g.online ?? "" }
        }
        Label { width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.15; font.pixelSize: 16; font.weight: Font.DemiBold; text: page.g.description ?? "" }
        Column {
            visible: !!page.g.notes
            width: parent.width
            spacing: 8
            Label { text: "New in " + (page.g.latest ?? ""); font.pixelSize: 18; font.weight: Font.Black }
            Text {
                width: parent.width
                text: page.g.notes ?? ""
                textFormat: Text.MarkdownText
                wrapMode: Text.Wrap
                color: Theme.ink
                font { family: Theme.font; pixelSize: 15; weight: Font.DemiBold }
            }
        }
        Column {
            width: parent.width
            spacing: 8
            Label { text: "What it can do on your computer"; font.pixelSize: 18; font.weight: Font.Black }
            Row {
                width: parent.width
                spacing: 10
                Rectangle { width: 10; height: 10; radius: 5; y: 6; color: Theme.stop }
                Label { width: parent.width - 20; wrapMode: Text.Wrap; text: "Reach all your files, like a game from Steam. It doesn't run in a box of its own." }
            }
        }
        Column {
            width: parent.width
            spacing: 8
            Label { text: "Details"; font.pixelSize: 18; font.weight: Font.Black }
            Repeater {
                model: [["Newest", page.g.latest], ["Updated", page.g.date ? new Date(page.g.date + "T12:00:00").toLocaleDateString(Qt.locale(), "MMMM d, yyyy") : ""], ["Comes from", page.g.home]].filter(r => r[1])
                Rectangle {
                    id: row
                    required property var modelData
                    width: col.width
                    height: 44
                    radius: Theme.r
                    color: Theme.card
                    Label { x: 16; anchors.verticalCenter: parent.verticalCenter; text: row.modelData[0]; color: Theme.soft }
                    Label { x: 130; width: parent.width - 146; anchors.verticalCenter: parent.verticalCenter; text: row.modelData[1] }
                }
            }
        }
    }
}
