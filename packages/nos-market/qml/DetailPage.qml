import QtQuick
import Nos.Core
import Market

Flickable {
    id: page
    property var market
    property var at: ({})
    readonly property string app: at.id ?? ""
    readonly property var info: Catalog.ready && app ? Catalog.full(app) : ({})
    readonly property bool have: Flatpak.installed[app] !== undefined
    property var extra: null
    property bool sure: false
    contentHeight: col.height + 60
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    onAppChanged: { extra = null; sure = false; contentY = 0; }
    onInfoChanged: if (info.ref && extra === null) Flatpak.details(info.ref)
    Connections { target: Flatpak; function onDetailed(ref, d) { if (ref === page.info.ref) page.extra = d; } }

    Column {
        id: col
        x: 24
        y: 6
        width: page.width - 48
        spacing: 24
        Row {
            width: parent.width
            spacing: 22
            AppIcon { id: ic; width: 116; height: 116; app: page.app; source: page.info.icon ?? "" }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - ic.width - 22
                spacing: 4
                Label { width: parent.width; text: page.info.name ?? page.app; font.pixelSize: 30; font.weight: Font.Black }
                Label { width: parent.width; text: page.info.summary ?? ""; wrapMode: Text.Wrap; maximumLineCount: 2; font.pixelSize: 16 }
                Row {
                    spacing: 8
                    Label { text: page.info.developer ?? ""; color: Theme.soft }
                    Rectangle {
                        visible: page.info.verified ?? false
                        width: vr.width + 20
                        height: 24
                        radius: 12
                        color: Theme.a
                        Row { id: vr; anchors.centerIn: parent; spacing: 5; Glyph { width: 13; height: 13; anchors.verticalCenter: parent.verticalCenter; name: "check" } Label { text: "Verified by its maker"; font.pixelSize: 12; color: Theme.onColor } }
                    }
                }
            }
        }
        Row {
            spacing: 12
            GetButton { big: true; app: page.app; ref: page.info.ref ?? "" }
            Press {
                visible: page.have && !Flatpak.jobs[page.app]
                width: 150
                height: 50
                Accessible.name: "Remove"
                // Asks once, in place.
                onClicked: { if (!page.sure) { page.sure = true; Sound.play("oops"); calm.restart(); } else { page.sure = false; Flatpak.remove(Flatpak.installed[page.app].ref); Sound.play("close"); } }
                Timer { id: calm; interval: 4000; onTriggered: page.sure = false }
                Rectangle { anchors.fill: parent; radius: Theme.r; color: page.sure ? Theme.stop : Theme.card; Label { anchors.centerIn: parent; text: page.sure ? "Really?" : "Remove"; font.weight: Font.ExtraBold; color: page.sure ? Theme.onColor : Theme.ink } }
            }
            Label { anchors.verticalCenter: parent.verticalCenter; color: Theme.soft; text: page.have ? (Flatpak.installed[page.app].size + " on this computer") : page.extra && !page.extra.error ? page.extra.download + " to download, " + page.extra.installed + " installed, plus shared parts if needed" : "" }
        }
        Rectangle {
            visible: !!(page.extra && page.extra.eol)
            width: parent.width
            height: eol.height + 28
            radius: Theme.r
            color: Theme.b
            Label { id: eol; x: 18; y: 14; width: parent.width - 36; wrapMode: Text.Wrap; color: Theme.onColor; text: "No longer looked after: " + (page.extra?.eol ?? "") }
        }
        ListView {
            id: shots
            visible: count > 0
            width: parent.width
            height: 270
            orientation: ListView.Horizontal
            spacing: 14
            boundsBehavior: Flickable.StopAtBounds
            model: page.info.shots ?? []
            delegate: Rectangle {
                required property url modelData
                width: im.status === Image.Ready ? Math.max(120, im.implicitWidth * 270 / Math.max(1, im.implicitHeight)) : 430
                height: 270
                radius: Theme.r
                color: Theme.card
                Image { id: im; anchors.fill: parent; anchors.margins: 6; source: parent.modelData; asynchronous: true; fillMode: Image.PreserveAspectFit; sourceSize.height: 540; mipmap: true }
                Label { visible: im.status === Image.Loading; anchors.centerIn: parent; text: "Loading"; color: Theme.soft }
            }
        }
        Text {
            width: parent.width
            text: page.info.description ?? ""
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            color: Theme.ink
            lineHeight: 1.15
            font { family: Theme.font; pixelSize: 16; weight: Font.DemiBold }
        }
        Column {
            width: parent.width
            spacing: 8
            Label { text: "What it can do on your computer"; font.pixelSize: 18; font.weight: Font.Black }
            Label { visible: !page.extra; text: "Checking"; color: Theme.soft }
            Label { visible: !!(page.extra && page.extra.error); width: parent.width; wrapMode: Text.Wrap; text: "Couldn't check: " + (page.extra?.error ?? ""); color: Theme.soft }
            Repeater {
                model: page.extra && !page.extra.error ? (page.extra.can.length ? page.extra.can : ["Nothing special. It stays in its own box."]) : []
                Row { required property string modelData; spacing: 10; Rectangle { width: 10; height: 10; radius: 5; anchors.verticalCenter: parent.verticalCenter; color: /all your files|home folder|outside its box/.test(parent.modelData) ? Theme.stop : Theme.a } Label { text: parent.modelData } }
            }
        }
        Column {
            width: parent.width
            spacing: 8
            Label { text: "Details"; font.pixelSize: 18; font.weight: Font.Black }
            Repeater {
                model: [["Version", page.info.version], ["Updated", page.info.released], ["License", page.info.license], ["Website", page.info.home?.toString()]].filter(r => r[1])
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
