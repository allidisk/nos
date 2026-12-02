import QtQuick
import Quickshell
import Quickshell.Wayland
import Nos.Core

// Shows the volume for a moment when a key changes it.
PanelWindow {
    id: osd
    screen: Ui.screen
    property bool show: false
    function flash() { show = true; hide.restart(); }
    visible: show || pill.opacity > 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nos-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors.top: true
    margins.top: 40
    implicitWidth: 300
    implicitHeight: 64
    color: "transparent"
    mask: Region {}
    Timer { id: hide; interval: 1400; onTriggered: osd.show = false }
    Rectangle {
        id: pill
        anchors.fill: parent
        anchors.bottomMargin: 5
        radius: height / 2
        color: Theme.card
        opacity: osd.show ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        Rectangle { z: -1; anchors.fill: parent; anchors.topMargin: 5; anchors.bottomMargin: -5; radius: parent.radius; color: Theme.shade }
        Glyph { x: 22; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; name: Audio.muted ? "mute" : "sound"; color: Theme.ink }
        Rectangle {
            x: 62
            anchors.verticalCenter: parent.verticalCenter
            width: 160
            height: 16
            radius: 8
            color: Theme.well
            Rectangle { visible: !Audio.muted; width: 16 + Math.min(1, Audio.volume) * (parent.width - 16); height: 16; radius: 8; color: Theme.a }
        }
        Label { anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter } text: Audio.muted ? "Off" : Math.round(Audio.volume * 100); }
    }
}
