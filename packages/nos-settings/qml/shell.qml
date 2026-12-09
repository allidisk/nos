//@ pragma AppId org.nos.Settings
//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Nos.Core
import Nos.Windows

ShellRoot {
    settings.watchFiles: false   // an update replaces these files while we run
    id: root
    readonly property bool ready: Windows.available   // load the window list now, so a later call can bring us forward
    property string page: Quickshell.env("NOS_SETTINGS_PAGE") || "you"
    // Lights only shows up on computers that have RGB lights (see /usr/lib/nos/lighting).
    property var lights: ({})
    FileView { path: "/run/nos/lighting.json"; watchChanges: true; onFileChanged: reload(); onLoaded: { try { root.lights = JSON.parse(text()); } catch (e) { root.lights = {}; } } }
    readonly property bool hasLights: (lights.devices ?? []).length > 0 || (lights.choice ?? "nos") !== "nos"
    readonly property var pages: allPages.filter(p => p.id !== "lights" || hasLights)
    readonly property var allPages: [
        { id: "you", name: "You", glyph: "person", color: "#ffd25e", file: "PageYou.qml" },
        { id: "look", name: "Look", glyph: "moon", color: "#cbb8ff", file: "PageLook.qml" },
        { id: "access", name: "Accessibility", glyph: "access", color: "#ffbf9b", file: "PageAccess.qml" },
        { id: "screen", name: "Screen", glyph: "desktop", color: "#a9c8ff", file: "PageScreen.qml" },
        { id: "sound", name: "Sound", glyph: "sound", color: "#ffa9bd", file: "PageSound.qml" },
        { id: "network", name: "Network", glyph: "wifi", color: "#6fd3c5", file: "PageNetwork.qml" },
        { id: "bluetooth", name: "Bluetooth", glyph: "nearby", color: "#9fc4ff", file: "PageBluetooth.qml" },
        { id: "printers", name: "Printers", glyph: "print", color: "#ffd9a0", file: "PagePrinters.qml" },
        { id: "lights", name: "Lights", glyph: "light", color: "#8fe3d8", file: "PageLights.qml" },
        { id: "input", name: "Keyboard and mouse", glyph: "rename", color: "#ffbf9b", file: "PageInput.qml" },
        { id: "time", name: "Time", glyph: "clock", color: "#b9e28a", file: "PageTime.qml" },
        { id: "everyone", name: "Everyone", glyph: "people", color: "#9fe0c9", file: "PageEveryone.qml" },
        { id: "lock", name: "Locking", glyph: "lock", color: "#c9ced8", file: "PageLock.qml" },
        { id: "about", name: "About", glyph: "info", color: "#a9c8ff", file: "PageAbout.qml" }]

    IpcHandler {
        target: "settings"
        // A second launch shows this window instead of opening another.
        function openPage(page: string): void { if (page !== "") root.page = page; Windows.list.find(w => w.appId === "org.nos.Settings")?.activate(); }
    }
    FloatingWindow {
        id: win
        title: "Settings"
        implicitWidth: 900
        implicitHeight: 600
        minimumSize: Qt.size(720, 480)
        color: Theme.bg
        onClosed: Qt.quit()

        Rectangle {
            id: side
            width: 230
            height: parent.height
            color: Theme.card
            Flickable {
                anchors.fill: parent
                contentHeight: list.height + 24
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                Column {
                    id: list
                    x: 12
                    y: 12
                    spacing: 4
                    Repeater {
                        id: tabs
                        model: root.pages
                        Press {
                            id: tab
                            required property var modelData
                            required property int index
                            readonly property bool here: root.page === modelData.id
                            width: 206
                            height: 48
                            lift: 1
                            Accessible.name: modelData.name
                            onClicked: { root.page = modelData.id; Sound.play("tap"); }
                            Keys.onUpPressed: tabs.itemAt(Math.max(0, index - 1)).forceActiveFocus()
                            Keys.onDownPressed: tabs.itemAt(Math.min(tabs.count - 1, index + 1)).forceActiveFocus()
                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.r
                                color: tab.here ? Theme.a : tab.hovered ? Theme.well : "transparent"
                                Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 10; color: tab.modelData.color; Glyph { anchors.centerIn: parent; width: 18; height: 18; name: tab.modelData.glyph } }
                                Label { x: 50; width: parent.width - 58; anchors.verticalCenter: parent.verticalCenter; text: tab.modelData.name; color: tab.here ? Theme.onColor : Theme.ink }
                            }
                        }
                    }
                }
            }
        }
        Flickable {
            id: scroll
            // Follow the keyboard: whatever has focus stays in view.
            readonly property Item focused: Window.activeFocusItem
            onFocusedChanged: {
                let p = focused;
                while (p && p !== body) p = p.parent;
                if (!p) return;
                const y = focused.mapToItem(body, 0, 0).y + body.y;
                if (y < contentY + 20) contentY = Math.max(0, y - 40);
                else if (y + focused.height > contentY + height - 20) contentY = Math.min(contentHeight - height, y + focused.height - height + 60);
            }
            Behavior on contentY { enabled: !scroll.moving; NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
            anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            contentHeight: body.height + 56
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Column {
                id: body
                x: 32
                y: 26
                width: scroll.width - 64
                spacing: 18
                Label { text: root.pages.find(p => p.id === root.page)?.name ?? ""; font.pixelSize: 30; font.weight: Font.Black }
                Loader {
                    id: page
                    width: parent.width
                    source: Quickshell.shellPath(root.pages.find(p => p.id === root.page)?.file ?? "PageYou.qml")
                    onLoaded: { scroll.contentY = 0; rise.restart(); }
                }
                NumberAnimation { id: rise; target: page; property: "opacity"; from: Theme.med ? 0 : 1; to: 1; duration: Theme.med }
            }
        }
        Rectangle {
            visible: scroll.visibleArea.heightRatio < 1
            x: parent.width - 8
            y: scroll.visibleArea.yPosition * scroll.height
            height: Math.max(30, scroll.visibleArea.heightRatio * scroll.height)
            width: 5
            radius: 3
            color: Theme.line
        }
    }
}
