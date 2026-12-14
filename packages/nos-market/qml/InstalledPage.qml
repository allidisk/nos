import QtQuick
import Nos.Core
import Market

Flickable {
    id: page
    property var market
    property var at
    readonly property var list: Array.from(Flatpak.installedList).sort((a, b) => (Flatpak.updates.includes(b.id) - Flatpak.updates.includes(a.id)) || nameOf(a).localeCompare(nameOf(b)))
    readonly property int waiting: Flatpak.updates.length + Flatpak.runtimeUpdates + Native.updates
    readonly property var ours: Native.games.filter(g => g.installed)
    function nameOf(a) { return Catalog.brief(a.id).name || a.name || a.id; }
    contentHeight: col.height + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Column {
        id: col
        x: 24
        y: 6
        width: page.width - 48
        spacing: 12
        Item {
            width: parent.width
            height: 56
            Label { anchors.verticalCenter: parent.verticalCenter; text: page.list.length || page.ours.length ? "Installed" : "Nothing installed yet"; font.pixelSize: 24; font.weight: Font.Black }
            Press {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: page.waiting > 0 || Flatpak.updatingAll
                width: 190
                height: 46
                Accessible.name: "Update everything"
                onClicked: { if (Flatpak.updates.length + Flatpak.runtimeUpdates > 0) Flatpak.updateAll(); Native.updateAll(); Sound.play("tap"); }
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.r
                    clip: true
                    color: Flatpak.updatingAll ? Theme.line : Theme.a
                    Rectangle { visible: Flatpak.updatingAll; height: parent.height; radius: Theme.r; width: Math.max(28, parent.width * Flatpak.allPercent / 100); color: Theme.a }
                    Label { anchors.centerIn: parent; color: Theme.onColor; font.weight: Font.ExtraBold; text: Flatpak.updatingAll ? "Updating " + Flatpak.allPercent + "%" : "Update everything" }
                }
            }
        }
        Label { visible: page.list.length + page.ours.length === 0; text: "Apps you get from Discover show up here."; color: Theme.soft }
        Repeater {
            model: page.ours
            Press {
                id: own
                required property var modelData
                width: col.width
                height: 78
                lift: 1
                Accessible.name: modelData.name
                onClicked: page.market.openNative(modelData.id)
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.r
                    color: Theme.card
                    AppIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 54; height: 54; app: own.modelData.id; source: "file:///usr/share/icons/hicolor/256x256/apps/" + own.modelData.id + ".png" }
                    Column {
                        x: 80
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 210
                        Label { width: parent.width; text: own.modelData.name; font.pixelSize: 16; font.weight: Font.Black }
                        Label { width: parent.width; text: ["nOS Native", own.modelData.version ? "version " + own.modelData.version : ""].filter(x => x).join(", "); color: Theme.soft; font.pixelSize: 13 }
                    }
                }
                NativeButton { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } app: own.modelData.id }
            }
        }
        Repeater {
            model: page.list
            Press {
                id: row
                required property var modelData
                readonly property var b: Catalog.brief(modelData.id)
                width: col.width
                height: 78
                lift: 1
                Accessible.name: page.nameOf(modelData)
                onClicked: page.market.openApp(modelData.id)
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.r
                    color: Theme.card
                    AppIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 54; height: 54; app: row.modelData.id; source: row.b.icon ?? "" }
                    Column {
                        x: 80
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 210
                        Label { width: parent.width; text: page.nameOf(row.modelData); font.pixelSize: 16; font.weight: Font.Black }
                        Label { width: parent.width; text: [row.modelData.version ? "Version " + row.modelData.version : "", row.modelData.size].filter(x => x).join(", "); color: Theme.soft; font.pixelSize: 13 }
                    }
                }
                GetButton { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } app: row.modelData.id; ref: row.modelData.ref }
            }
        }
        Label { visible: Flatpak.runtimeUpdates > 0; text: Flatpak.runtimeUpdates + " shared parts also have updates."; color: Theme.soft }
    }
}
