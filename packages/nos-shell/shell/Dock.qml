import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Networking
import Quickshell.Services.UPower
import Nos.Core

PanelWindow {
    id: dock
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "nos-dock"
    anchors { bottom: true; left: true; right: true }
    implicitHeight: 250              // room above the bar for tooltips and menus
    exclusiveZone: 100
    color: "transparent"
    Rectangle { visible: Ui.homeOpen && Ui.screen === dock.screen; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 100; color: Theme.bg }
    mask: Region {
        item: left
        Region { item: middle }
        Region { item: right }
        Region { item: menu.visible ? menu : null }
    }

    readonly property var keys: {
        const k = Array.from(Settings.pinned).filter(id => Apps.entry(id));
        for (const w of Apps.windows) { const id = Apps.keyOf(w); if (!k.includes(id)) k.push(id); }
        return k;
    }

    component Bar: Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        height: 72
        radius: Theme.rLarge
        color: Theme.card
        Rectangle { z: -1; anchors.fill: parent; anchors.topMargin: 4; anchors.bottomMargin: -4; radius: parent.radius; color: Theme.shade }
    }

    // Home
    Bar {
        id: left
        anchors.left: parent.left
        anchors.leftMargin: 16
        width: 72
        Press {
            anchors.centerIn: parent
            width: 52
            height: 52
            ringRadius: 26
            lift: 1
            Accessible.name: "Home"
            onClicked: Ui.toggleHome(dock.screen)
            Rectangle {
                anchors.fill: parent
                radius: 26
                color: Theme.ink
                Grid {
                    anchors.centerIn: parent
                    columns: 2
                    spacing: 5
                    rotation: Ui.homeOpen ? 90 : 0
                    Behavior on rotation { NumberAnimation { duration: Theme.med; easing.type: Theme.spring } }
                    Repeater {
                        model: [Theme.a, Theme.card, Theme.card, Theme.b]
                        Rectangle { required property color modelData; required property int index; width: 11; height: 11; radius: index === 3 ? 6 : 4; color: modelData }
                    }
                }
            }
        }
    }

    // Apps
    Bar {
        id: middle
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(72, row.width + 20)
        Behavior on width { NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8
            Repeater {
                model: ScriptModel { values: dock.keys }
                Press {
                    id: item
                    required property string modelData
                    readonly property var wins: Apps.windowsOf(modelData)
                    readonly property bool active: wins.some(w => w.active && !w.minimized)
                    property bool starting: false
                    width: 52
                    height: 52
                    lift: 1
                    ring: false
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    Accessible.name: Apps.nameOf(modelData)
                    onWinsChanged: if (wins.length) starting = false
                    onClicked: button => {
                        if (button === Qt.RightButton) { menu.openFor(item); return; }
                        menu.visible = false;
                        Ui.closeAll();
                        if (button === Qt.MiddleButton || wins.length === 0) { Apps.launch(modelData); return; }
                        const at = wins.findIndex(w => w.active && !w.minimized);
                        Sfx.play("tap");
                        if (at >= 0 && wins.length === 1) wins[0].minimize();
                        else wins[(at + 1) % wins.length].activate();
                    }
                    Connections {
                        target: Apps
                        function onLaunching(id) { if (id === item.modelData && item.wins.length === 0) { item.starting = true; giveUp.restart(); } }
                    }
                    Timer { id: giveUp; interval: 6000; onTriggered: item.starting = false }
                    AppTile {
                        id: pic
                        app: item.modelData
                        width: 52
                        height: 52
                        y: item.hovered ? -6 : 0
                        Behavior on y { NumberAnimation { duration: Theme.fast; easing.type: Theme.spring } }
                        transform: Translate { id: hop }
                        SequentialAnimation {
                            running: item.starting && Theme.med > 0
                            loops: Animation.Infinite
                            onStopped: hop.y = 0
                            NumberAnimation { target: hop; property: "y"; to: -12; duration: 220; easing.type: Easing.OutQuad }
                            NumberAnimation { target: hop; property: "y"; to: 0; duration: 220; easing.type: Easing.InQuad }
                        }
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 55
                        height: 5
                        radius: 3
                        width: item.active ? 22 : (item.wins.length ? 6 : 0)
                        color: item.active ? Theme.a : (item.wins.some(w => w.urgent) ? Theme.stop : Theme.ink)
                        Behavior on width { NumberAnimation { duration: Theme.med; easing.type: Theme.spring } }
                    }
                    Rectangle {
                        visible: item.hovered && !menu.visible
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: -50
                        width: tip.width + 24
                        height: 30
                        radius: Theme.rSmall
                        color: Theme.ink
                        Label { id: tip; anchors.centerIn: parent; color: Theme.card; font.pixelSize: 14; text: Apps.nameOf(item.modelData) }
                    }
                }
            }
        }
    }

    // Right-click menu
    Rectangle {
        id: menu
        property string app: ""
        property var wins: []
        visible: false
        width: 190
        height: list.height + 16
        y: dock.height - 100 - height
        radius: Theme.r
        color: Theme.card
        border.width: 2
        border.color: Theme.line
        function openFor(item) {
            app = item.modelData;
            wins = item.wins;
            x = Math.max(8, Math.min(dock.width - width - 8, item.mapToItem(null, item.width / 2, 0).x - width / 2));
            visible = true;
            Sfx.play("tap");
        }
        HoverHandler { id: over }
        Timer { interval: 4000; running: menu.visible && !over.hovered; onTriggered: menu.visible = false }
        Column {
            id: list
            x: 8
            y: 8
            width: parent.width - 16
            Repeater {
                model: [
                    { text: "New window", run: () => Apps.launch(menu.app) },
                    { text: Settings.pinned.includes(menu.app) ? "Remove from dock" : "Keep in dock", run: () => Apps.togglePin(menu.app) },
                    { text: menu.wins.length > 1 ? "Close all windows" : "Close window", run: () => { for (const w of menu.wins) w.closeWindow(); Sfx.play("close"); }, hide: menu.wins.length === 0 }
                ].filter(m => !m.hide)
                Press {
                    required property var modelData
                    width: list.width
                    height: 38
                    lift: 1
                    Accessible.name: modelData.text
                    onClicked: { menu.visible = false; modelData.run(); }
                    Rectangle { anchors.fill: parent; radius: Theme.rSmall; color: parent.parent.hovered ? Theme.well : "transparent" }
                    Label { x: 12; anchors.verticalCenter: parent.verticalCenter; text: parent.parent.modelData.text }
                }
            }
        }
    }

    // Status
    Bar {
        id: right
        anchors.right: parent.right
        anchors.rightMargin: 16
        width: status.width + 30
        SystemClock { id: clock; precision: SystemClock.Minutes }
        Press {
            anchors.fill: parent
            lift: 1
            ringRadius: Theme.rLarge
            Accessible.name: "Quick settings"
            onClicked: Ui.toggleQuick(dock.screen)
            Row {
                id: status
                anchors.centerIn: parent
                spacing: 12
                Press {
                    // Always shown while the screen is being recorded
                    id: reel
                    property real now: Date.now()
                    function words(ms) { const s = Math.max(0, Math.floor(ms / 1000)), m = Math.floor(s / 60); return m + ":" + String(s % 60).padStart(2, "0"); }
                    visible: Reel.recording
                    anchors.verticalCenter: parent.verticalCenter
                    width: reelRow.width + 24
                    height: 40
                    ringRadius: 20
                    Accessible.name: "Stop recording"
                    onClicked: Reel.act("stop")
                    onVisibleChanged: now = Date.now()
                    Timer { interval: 500; repeat: true; running: reel.visible; onTriggered: reel.now = Date.now() }
                    Rectangle {
                        anchors.fill: parent
                        radius: 20
                        color: Theme.stop
                        Row {
                            id: reelRow
                            anchors.centerIn: parent
                            spacing: 8
                            Rectangle { width: 14; height: 14; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: Theme.onColor }
                            Label { color: Theme.onColor; font.features: ({ "tnum": 1 }); text: reel.words(reel.now - Reel.since) }
                        }
                    }
                }
                Press {
                    id: chip
                    readonly property var soonest: (Chime.state.timers ?? []).filter(t => t.running).sort((x, y) => x.end - y.end)[0] ?? null
                    readonly property var watch: Chime.state.watch ?? null
                    readonly property bool watching: !soonest && (watch?.on ?? false)
                    property real now: Date.now()
                    function words(ms) {
                        const s = Math.max(0, soonest ? Math.ceil(ms / 1000) : Math.floor(ms / 1000)), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
                        return (h ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(s % 60).padStart(2, "0");
                    }
                    visible: soonest !== null || watching
                    anchors.verticalCenter: parent.verticalCenter
                    width: chipRow.width + 24
                    height: 40
                    ringRadius: 20
                    Accessible.name: soonest ? "Timer" : "Stopwatch"
                    onClicked: Quickshell.execDetached(["nos-clock", "--page", soonest ? "timer" : "stopwatch"])
                    onVisibleChanged: now = Date.now()
                    onSoonestChanged: now = Date.now()
                    Timer { interval: 250; repeat: true; running: chip.visible; onTriggered: chip.now = Date.now() }
                    Rectangle {
                        anchors.fill: parent
                        radius: 20
                        color: Theme.a
                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 6
                            Glyph { width: 18; height: 18; anchors.verticalCenter: parent.verticalCenter; name: chip.soonest ? "timer" : "watch"; color: Theme.onColor }
                            Label { color: Theme.onColor; font.features: ({ "tnum": 1 }); text: chip.words(chip.soonest ? chip.soonest.end - chip.now : chip.watching ? chip.watch.held + chip.now - chip.watch.from : 0) }
                        }
                    }
                }
                Glyph {
                    // An alarm is set for today or tomorrow
                    visible: (Chime.state.alarms ?? []).some(a => a.snoozed || (a.on && a.due - clock.date.getTime() < 86400000))
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: 22
                    color: Theme.ink
                    name: "bell"
                }
                Rectangle {
                    visible: Notifs.history.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(24, count.width + 14)
                    height: 24
                    radius: 12
                    color: Theme.b
                    Label { id: count; anchors.centerIn: parent; color: Theme.onColor; font.pixelSize: 13; text: Notifs.history.length }
                }
                Glyph { anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; color: Theme.ink; name: Net.glyph }
                Glyph { anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; color: Theme.ink; name: Audio.muted ? "mute" : "sound" }
                Row {
                    visible: UPower.displayDevice?.isLaptopBattery ?? false
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Glyph { width: 22; height: 22; color: Theme.ink; name: "battery" }
                    Label { text: Math.round((UPower.displayDevice?.percentage ?? 0) * 100) + "%" }
                }
                Label { anchors.verticalCenter: parent.verticalCenter; font.weight: Font.ExtraBold; text: clock.date.toLocaleTimeString(Qt.locale(), Locale.ShortFormat) }
                Avatar { width: 46; height: 46; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
