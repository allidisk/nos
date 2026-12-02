import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import Nos.Core

// When something needs an admin. The answer goes straight to polkit, which does the checking.
PanelWindow {
    id: auth
    readonly property var flow: agent.flow
    readonly property bool asking: agent.isActive && flow !== null
    property bool wrong: false
    screen: Ui.screen
    visible: asking
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nos-auth"
    WlrLayershell.keyboardFocus: asking ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "#aa1b1e28"
    onVisibleChanged: { field.text = ""; wrong = false; if (visible) { Ui.closeAll(); Sound.play("oops"); Qt.callLater(() => field.take()); } }

    PolkitAgent { id: agent }
    Connections {
        target: auth.flow
        function onAuthenticationFailed() { auth.wrong = true; field.wrong(); }
        function onIsResponseRequiredChanged() { if (auth.flow?.isResponseRequired) field.take(); }
    }
    function stop() { if (auth.flow) auth.flow.cancelAuthenticationRequest(); }

    Rectangle {
        anchors.centerIn: parent
        width: 460
        height: col.height + 64
        radius: Theme.rLarge
        color: Theme.card
        Keys.onEscapePressed: auth.stop()
        Column {
            id: col
            x: 30
            y: 32
            width: 400
            spacing: 14
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 64; height: 64; radius: 20; color: Theme.b; Glyph { anchors.centerIn: parent; width: 32; height: 32; name: "lock" } }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 22; font.weight: Font.Black; text: "Is it OK to do this?" }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 4; color: Theme.soft; text: auth.flow?.message ?? "" }
            SecretField {
                id: field
                anchors.horizontalCenter: parent.horizontalCenter
                width: 320
                color: Theme.well
                enabled: auth.flow?.isResponseRequired ?? false
                secret: !(auth.flow?.responseVisible ?? false)
                hint: "Password for " + (auth.flow?.selectedIdentity?.string ?? auth.flow?.selectedIdentity?.name ?? "an admin")
                onAccepted: t => { auth.wrong = false; auth.flow.submit(t); text = ""; }
                onEscaped: auth.stop()
            }
            Label { width: parent.width; visible: text !== ""; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: auth.wrong ? "That's not it. Try again." : (auth.flow?.supplementaryMessage ?? "") }
            Press {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 140
                height: 44
                Accessible.name: "Not now"
                onClicked: auth.stop()
                Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.well; Label { anchors.centerIn: parent; text: "Not now"; font.weight: Font.ExtraBold } }
            }
        }
    }
}
