import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Nos.Core

Column {
    id: page
    spacing: 26
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var all: adapter ? adapter.devices.values : []
    readonly property var mine: all.filter(d => d.paired).sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
    // Unnamed devices nearby are mostly other people's phones and beacons: leave them out.
    readonly property var found: all.filter(d => !d.paired && d.deviceName !== "")
    Component.onCompleted: if (adapter && adapter.enabled) adapter.discovering = true
    Component.onDestruction: if (adapter) adapter.discovering = false
    // Paired things should come back on their own next time: trust it, then connect.
    property var waiting: null
    Connections {
        target: page.waiting
        function onPairedChanged() { if (page.waiting?.paired) { page.waiting.trusted = true; page.waiting.connect(); page.waiting = null; } }
    }

    function kind(d) {
        const i = d.icon;
        return i.startsWith("audio") ? "sound" : i === "input-gaming" ? "game" : i.startsWith("input-keyboard") ? "rename"
             : i.startsWith("input-mouse") || i.startsWith("input-tablet") ? "target" : i.startsWith("phone") ? "radio" : "nearby";
    }
    function stateOf(d) {
        if (d.pairing) return "Pairing…";
        if (d.state === BluetoothDeviceState.Connecting) return "Connecting…";
        if (d.state === BluetoothDeviceState.Disconnecting) return "Disconnecting…";
        if (!d.connected) return d.paired ? "Not connected" : "";
        return "Connected" + (d.batteryAvailable ? ", " + Math.round(d.battery * 100) + "%" : "");
    }

    Label {
        visible: page.adapter === null
        width: parent.width
        wrapMode: Text.Wrap
        text: "This computer has no Bluetooth, or it's switched off in the computer's own setup. A USB Bluetooth adapter adds it."
    }
    Section {
        visible: page.adapter !== null
        SwitchRow {
            text: "Bluetooth"
            hint: page.adapter?.enabled ? "This computer is called " + page.adapter.name + " on Bluetooth." : ""
            on: page.adapter?.enabled ?? false
            onToggled: v => { page.adapter.enabled = v; if (v) page.adapter.discovering = true; }
        }
    }
    Section {
        visible: (page.adapter?.enabled ?? false) && page.mine.length > 0
        title: "Yours"
        Repeater {
            model: page.mine
            Rectangle {
                id: dev
                required property var modelData
                width: page.width
                height: 64
                radius: Theme.r
                color: Theme.well
                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: page.kind(dev.modelData) }
                Column {
                    x: 52; width: parent.width - 330
                    anchors.verticalCenter: parent.verticalCenter
                    Label { width: parent.width; elide: Text.ElideRight; text: dev.modelData.name }
                    Label { text: page.stateOf(dev.modelData); font.pixelSize: 13; color: Theme.soft }
                }
                Row {
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    PillButton {
                        text: dev.modelData.connected ? "Disconnect" : "Connect"
                        onClicked: { Sound.play("tap"); if (dev.modelData.connected) dev.modelData.disconnect(); else dev.modelData.connect(); }
                    }
                    PillButton { glyph: "trash"; text: "Forget"; onClicked: { Sound.play("close"); dev.modelData.forget(); } }
                }
            }
        }
    }
    Section {
        visible: page.adapter?.enabled ?? false
        title: "Nearby"
        hint: "Put the other device in pairing mode: it's usually a button held down until a light flashes. Controllers are also in Controller Setup, where you can test them."
        Label { visible: page.found.length === 0; text: "Looking…"; color: Theme.soft }
        Repeater {
            model: page.found
            Rectangle {
                id: near
                required property var modelData
                width: page.width
                height: 60
                radius: Theme.r
                color: Theme.well
                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: page.kind(near.modelData) }
                Column {
                    x: 52; width: parent.width - 200
                    anchors.verticalCenter: parent.verticalCenter
                    Label { width: parent.width; elide: Text.ElideRight; text: near.modelData.name }
                    Label { visible: text !== ""; text: page.stateOf(near.modelData); font.pixelSize: 13; color: Theme.soft }
                }
                PillButton {
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    strong: true
                    enabled: !near.modelData.pairing
                    text: "Pair"
                    onClicked: { Sound.play("tap"); page.waiting = near.modelData; near.modelData.pair(); }
                }
            }
        }
    }
}
