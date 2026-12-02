import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import Nos.Core

PanelWindow {
    id: toasts
    screen: Ui.screen
    visible: Notifs.popups.length > 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nos-toasts"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; right: true }
    margins { top: 24; right: 24 }
    implicitWidth: 372
    implicitHeight: Math.max(1, list.height + 10)
    color: "transparent"

    Column {
        id: list
        width: parent.width
        spacing: 12
        Repeater {
            model: ScriptModel { values: Notifs.popups }
            Rectangle {
                id: toast
                required property var modelData
                readonly property var n: modelData
                width: list.width
                height: body.height + 32
                radius: Theme.r
                color: Theme.ink
                x: 0
                NumberAnimation on x { from: Theme.med ? 120 : 0; to: 0; duration: Theme.med; easing.type: Theme.spring }
                HoverHandler { id: over }
                Timer {
                    running: !over.hovered && toast.n?.urgency !== NotificationUrgency.Critical
                    interval: toast.n && toast.n.expireTimeout > 0 ? Math.max(2000, Math.min(15000, toast.n.expireTimeout * (toast.n.expireTimeout < 100 ? 1000 : 1))) : 6000
                    onTriggered: { const n = toast.n; Notifs.hide(n); if (n?.transient) n.expire(); }
                }
                Column {
                    id: body
                    x: 18
                    y: 16
                    width: parent.width - 60
                    spacing: 4
                    Label { width: parent.width; color: Theme.card; font.pixelSize: 16; font.weight: Font.Black; text: toast.n?.summary ?? "" }
                    Label { width: parent.width; visible: text !== ""; color: Theme.card; opacity: 0.8; wrapMode: Text.Wrap; maximumLineCount: 4; text: toast.n?.body ?? "" }
                    Row {
                        spacing: 8
                        topPadding: 8
                        visible: (toast.n?.actions ?? []).some(a => a.identifier !== "default")
                        Repeater {
                            model: Array.from(toast.n?.actions ?? []).filter(a => a.identifier !== "default").slice(0, 3)
                            Press {
                                id: act
                                required property var modelData
                                width: actText.width + 28
                                height: 36
                                Accessible.name: modelData.text
                                onClicked: { Sfx.play("tap"); modelData.invoke(); }
                                Rectangle { anchors.fill: parent; radius: Theme.rSmall; color: Theme.a; Label { id: actText; anchors.centerIn: parent; color: Theme.onColor; text: act.modelData.text } }
                            }
                        }
                    }
                }
                Press {
                    anchors { right: parent.right; top: parent.top; margins: 10 }
                    width: 28
                    height: 28
                    ringRadius: 14
                    Accessible.name: "Dismiss"
                    onClicked: { Sfx.play("close"); toast.n.dismiss(); }
                    Glyph { anchors.centerIn: parent; width: 14; height: 14; name: "x"; color: Theme.card }
                }
            }
        }
    }
}
