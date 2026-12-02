pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking

Singleton {
    readonly property var devices: Networking.devices.values
    readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property bool wired: devices.some(d => d.type === DeviceType.Wired && d.connected)
    readonly property bool online: devices.some(d => d.connected)
    readonly property string glyph: wired ? "wired" : (wifi?.connected ? "wifi" : "offline")
    readonly property string label: wired ? "Wired" : (wifi ? (wifi.connected ? (wifi.networks.values.find(n => n.connected)?.name ?? "Wi-Fi") : "Wi-Fi") : "Offline")
    function toggleWifi() { Networking.wifiEnabled = !Networking.wifiEnabled; }
    readonly property bool wifiOn: Networking.wifiEnabled
}
