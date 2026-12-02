import QtQuick
import Quickshell.Networking
import Nos.Core

Column {
    id: page
    spacing: 26
    readonly property var devs: Networking.devices.values
    readonly property var wired: devs.filter(d => d.type === DeviceType.Wired)
    readonly property var wifi: devs.filter(d => d.type === DeviceType.Wifi)
    property var asking: null      // a network waiting for its password
    property string note
    Component.onCompleted: { for (const d of wifi) d.scannerEnabled = true; }
    Component.onDestruction: { for (const d of wifi) d.scannerEnabled = false; }
    onWifiChanged: { for (const d of wifi) d.scannerEnabled = true; }

    function open(n) { return n.security === WifiSecurityType.Open || n.security === WifiSecurityType.Owe; }
    function pick(n) {
        note = "";
        Sound.play("tap");
        if (n.connected) { n.disconnect(); return; }
        if (n.known || open(n)) { n.connect(); return; }
        asking = asking === n ? null : n;
    }
    Section {
        visible: page.wired.length > 0
        title: "Wired"
        Repeater { model: page.wired; PickRow { required property var modelData; glyph: "wired"; text: "Cable"; detail: (modelData.connected ? "Connected, " : "Not connected, ") + modelData.name; on: modelData.connected; activeFocusOnTab: false } }
    }
    Section {
        visible: page.wifi.length > 0
        title: "Wi-Fi"
        SwitchRow { text: "Wi-Fi"; hint: Networking.wifiHardwareEnabled ? "" : "Switched off on the computer itself."; on: Networking.wifiEnabled; onToggled: v => Networking.wifiEnabled = v }
        Label { visible: page.note !== ""; text: page.note; width: parent.width; wrapMode: Text.Wrap }
        Repeater {
            model: page.wifi
            Column {
                id: dev
                required property var modelData
                width: page.width
                spacing: 8
                visible: Networking.wifiEnabled
                readonly property var nets: modelData.networks.values.filter(n => n.name !== "").sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength))
                Label { visible: dev.nets.length === 0; text: "Looking around"; color: Theme.soft }
                Repeater {
                    model: dev.nets
                    Column {
                        id: net
                        required property var modelData
                        width: dev.width
                        spacing: 8
                        Connections {
                            target: net.modelData
                            function onConnectedChanged() { if (net.modelData.connected) page.note = ""; }
                            function onConnectionFailed(reason) {
                                page.note = reason === ConnectionFailReason.NoSecrets || reason === ConnectionFailReason.WifiAuthTimeout ? "That password didn't work for " + net.modelData.name + "." : "Couldn't connect to " + net.modelData.name + ".";
                                Sound.play("oops");
                                if (!page.open(net.modelData)) page.asking = net.modelData;
                            }
                        }
                        PickRow {
                            glyph: page.open(net.modelData) ? "wifi" : "lock"
                            text: net.modelData.name
                            detail: net.modelData.connected ? "Connected" : net.modelData.stateChanging ? "Connecting" : net.modelData.known ? "Saved" : Math.round(net.modelData.signalStrength * 100) + "%"
                            on: net.modelData.connected
                            onClicked: page.pick(net.modelData)
                        }
                        Row {
                            visible: page.asking === net.modelData
                            spacing: 10
                            FieldBox { id: psk; secret: true; hint: "Password"; width: 280; onVisibleChanged: { text = ""; if (visible) take(); } onAccepted: join.clicked(Qt.LeftButton) }
                            PillButton { id: join; text: "Join"; strong: true; enabled: psk.text.length >= 8; onClicked: if (enabled) { net.modelData.connectWithPsk(psk.text); psk.text = ""; page.asking = null; Sound.play("open"); } }
                        }
                        Row {
                            visible: net.modelData.connected || (net.modelData.known && page.asking !== net.modelData)
                            PillButton { height: 38; text: "Forget this network"; onClicked: { net.modelData.forget(); Sound.play("close"); } }
                        }
                    }
                }
            }
        }
    }
    Label { visible: page.devs.length === 0; text: "No network hardware found."; color: Theme.soft }
}
