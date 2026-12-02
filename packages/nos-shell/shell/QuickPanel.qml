import QtQuick
import Quickshell
import Quickshell.Wayland
import Nos.Core

// Covers the area above the dock so that a click anywhere else closes it.
PanelWindow {
    id: quick
    screen: Ui.screen
    visible: Ui.quickOpen
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "nos-quick"
    WlrLayershell.keyboardFocus: Ui.quickOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    onVisibleChanged: if (visible) { intro.restart(); Qt.callLater(() => first.forceActiveFocus()); }

    MouseArea { anchors.fill: parent; onClicked: Ui.toggleQuick() }

    component Toggle: Press {
        id: tog
        property string glyph
        property string text
        property bool on
        width: 92
        height: 78
        Accessible.name: text
        Accessible.checked: on
        Rectangle {
            anchors.fill: parent
            radius: Theme.r
            color: tog.on ? Theme.a : Theme.well
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            Column {
                anchors.centerIn: parent
                spacing: 6
                Glyph { anchors.horizontalCenter: parent.horizontalCenter; width: 24; height: 24; name: tog.glyph; color: tog.on ? Theme.onColor : Theme.ink }
                Label { width: 84; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 13; text: tog.text; color: tog.on ? Theme.onColor : Theme.ink }
            }
        }
    }
    component PowerButton: Press {
        id: pb
        property string glyph
        property string text
        width: 143
        height: 46
        Accessible.name: text
        Rectangle {
            anchors.fill: parent
            radius: Theme.r
            color: Theme.well
            Row {
                anchors.centerIn: parent
                spacing: 6
                Glyph { width: 16; height: 16; anchors.verticalCenter: parent.verticalCenter; name: pb.glyph; color: Theme.ink }
                Label { font.pixelSize: 13; text: pb.text }
            }
        }
    }

    Rectangle {
        id: panel
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 16; bottomMargin: 4 }
        width: 336
        height: Math.min(col.height + 40, quick.height - 20)
        radius: Theme.rLarge
        color: Theme.card
        transformOrigin: Item.BottomRight
        Rectangle { z: -1; anchors.fill: parent; anchors.topMargin: 5; anchors.bottomMargin: -5; radius: parent.radius; color: Theme.shade }
        MouseArea { anchors.fill: parent }
        Keys.onEscapePressed: Ui.toggleQuick()
        ParallelAnimation {
            id: intro
            NumberAnimation { target: panel; property: "opacity"; from: Theme.med ? 0 : 1; to: 1; duration: Theme.fast }
            NumberAnimation { target: panel; property: "scale"; from: Theme.med ? 0.85 : 1; to: 1; duration: Theme.med; easing.type: Theme.spring }
        }
        Press {
            z: 2
            anchors { right: parent.right; rightMargin: 20 }
            y: 20
            width: 46
            height: 46
            Accessible.name: "Settings"
            onClicked: { Ui.closeAll(); Apps.launch("org.nos.Settings"); }
            Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.well; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "gear"; color: Theme.ink } }
        }
        Column {
            id: col
            x: 20
            y: 20
            width: 296
            spacing: 18
            topPadding: 0

            Row {
                spacing: 12
                Avatar { width: 46; height: 46 }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: Settings.name; font.pixelSize: 17; font.weight: Font.Black }
                    Label { text: Net.online ? "Online" : "Not connected"; color: Theme.soft; font.pixelSize: 13 }
                }
            }
            Row {
                spacing: 10
                Toggle { id: first; glyph: Net.glyph; text: Net.label; on: Net.wifi && !Net.wired ? Net.wifiOn : Net.online; onClicked: if (Net.wifi && !Net.wired) { Net.toggleWifi(); Sfx.play("tap"); } else Sfx.play("wall") }
                Toggle { glyph: "moon"; text: "Dark"; on: Settings.dark; onClicked: { Settings.dark = !Settings.dark; Sfx.play("tap"); } }
                Toggle { glyph: "note"; text: "Sounds"; on: Settings.sound; onClicked: { Settings.sound = !Settings.sound; Sfx.play("tap"); } }
            }

            // Volume
            Row {
                spacing: 12
                visible: Audio.ready
                Glyph { width: 24; height: 24; anchors.verticalCenter: parent.verticalCenter; name: Audio.muted ? "mute" : "sound"; color: Theme.ink }
                Item {
                    id: slider
                    width: 260
                    height: 32
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Slider
                    Accessible.name: "Volume"
                    Keys.onLeftPressed: { Audio.setVolume(Audio.volume - 0.05); Sfx.play("tick"); }
                    Keys.onRightPressed: { Audio.setVolume(Audio.volume + 0.05); Sfx.play("tick"); }
                    readonly property real pos: Math.max(0, Math.min(1, Audio.volume))
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 16
                        radius: 8
                        color: Theme.well
                        Rectangle { width: 16 + slider.pos * (parent.width - 16); height: 16; radius: 8; color: Theme.a }
                    }
                    Rectangle {
                        x: slider.pos * (parent.width - 30)
                        anchors.verticalCenter: parent.verticalCenter
                        width: 30
                        height: 30
                        radius: 15
                        color: Theme.card
                        border.width: 5
                        border.color: slider.activeFocus ? Theme.a : Theme.ink
                    }
                    MouseArea {
                        anchors.fill: parent
                        function set(m) { Audio.setVolume((m.x - 15) / (width - 30)); }
                        onPressed: m => set(m)
                        onPositionChanged: m => set(m)
                        onReleased: Sfx.play("tap")
                    }
                }
            }

            // What is playing
            Rectangle {
                visible: Media.any
                width: col.width
                height: 76
                radius: Theme.r
                color: Theme.well
                Rectangle {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 48
                    height: 48
                    radius: 14
                    color: Media.player ? Apps.colorOf(Media.player.desktopEntry) : "#cbb8ff"
                    Glyph { anchors.centerIn: parent; width: 26; height: 26; name: Media.player?.desktopEntry === "org.nos.Video" ? "video" : "note" }
                }
                Press {
                    x: 70
                    width: parent.width - 70 - 134
                    height: parent.height
                    lift: 1
                    Accessible.name: "Show what is playing"
                    onClicked: { if (Media.player?.canRaise) Media.player.raise(); Ui.closeAll(); }
                    Label { y: 18; width: parent.width; text: Media.player?.trackTitle || Media.player?.identity || ""; font.pixelSize: 14 }
                    Label { y: 39; width: parent.width; text: Media.player?.trackArtist || Media.player?.identity || ""; color: Theme.soft; font.pixelSize: 13 }
                }
                Row {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    GlyphButton { width: 40; height: 40; face: "transparent"; glyph: "prevone"; label: ""; Accessible.name: "Back"; enabled: Media.player?.canGoPrevious ?? false; onClicked: Media.previous() }
                    GlyphButton { width: 44; height: 44; on: true; glyph: Media.player?.isPlaying ? "pause" : "play"; label: ""; Accessible.name: "Play or pause"; onClicked: Media.toggle() }
                    GlyphButton { width: 40; height: 40; face: "transparent"; glyph: "nextone"; label: ""; Accessible.name: "Next"; enabled: Media.player?.canGoNext ?? false; onClicked: Media.next() }
                }
            }

            // Colors
            Row {
                spacing: 8
                Repeater {
                    model: Theme.duos
                    Press {
                        required property var modelData
                        required property int index
                        width: 42
                        height: 28
                        ringRadius: 14
                        Accessible.name: modelData[0]
                        onClicked: { Settings.duo = index; Sfx.play("open"); }
                        DuoPill { width: 42; height: 28; pair: parent.parent.modelData }
                        Rectangle { visible: Settings.duo === parent.parent.index; anchors.horizontalCenter: parent.horizontalCenter; y: 32; width: 16; height: 4; radius: 2; color: Theme.ink }
                    }
                }
            }

            // Notifications
            Column {
                width: parent.width
                spacing: 8
                visible: Notifs.history.length > 0
                Item {
                    width: parent.width
                    height: 24
                    Label { text: "Notifications"; font.weight: Font.Black }
                    Press {
                        anchors.right: parent.right
                        width: clearText.width + 12
                        height: 24
                        Accessible.name: "Clear notifications"
                        onClicked: { Notifs.clear(); Sfx.play("close"); }
                        Label { id: clearText; anchors.centerIn: parent; text: "Clear"; color: Theme.soft }
                    }
                }
                Repeater {
                    model: Array.from(Notifs.history).reverse().slice(0, 4)
                    Rectangle {
                        required property var modelData
                        width: col.width
                        height: t.height + 20
                        radius: Theme.r
                        color: Theme.well
                        Column {
                            id: t
                            x: 14
                            y: 10
                            width: parent.width - 28
                            Label { width: parent.width; text: parent.parent.modelData?.summary ?? "" }
                            Label { width: parent.width; visible: text !== ""; text: parent.parent.modelData?.body ?? ""; color: Theme.soft; font.pixelSize: 13; font.weight: Font.DemiBold }
                        }
                    }
                }
            }

            Grid {
                columns: 2
                spacing: 10
                PowerButton { glyph: "lock"; text: "Lock"; onClicked: { Ui.closeAll(); Quickshell.execDetached(["loginctl", "lock-session"]); } }
                PowerButton { glyph: "leave"; text: "Log out"; onClicked: Ui.ask({ title: "Log out?", text: "Open apps will close.", yes: "Log out", action: ["sh", "-c", "loginctl terminate-session \"$XDG_SESSION_ID\""] }) }
                PowerButton { glyph: "restart"; text: "Restart"; onClicked: Ui.ask({ title: "Restart?", text: "Open apps will close.", yes: "Restart", action: ["systemctl", "reboot"] }) }
                PowerButton { glyph: "power"; text: "Turn off"; onClicked: Ui.ask({ title: "Turn off?", text: "Open apps will close.", yes: "Turn off", action: ["systemctl", "poweroff"] }) }
            }
        }
    }
}
