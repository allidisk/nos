import QtQuick
import Quickshell
import Quickshell.Wayland
import Nos.Core

// An alarm or timer going off, above everything. Does not take the keyboard, so typing cannot answer it by accident.
PanelWindow {
    id: win
    screen: Ui.screen
    visible: card.ring !== null
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nos-ring"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors.top: true
    margins.top: 36
    implicitWidth: 464
    implicitHeight: 240
    color: "transparent"
    mask: Region { item: card }
    Rectangle { x: 12; y: 14; width: card.width; height: card.height; radius: card.radius; color: Theme.shade }
    RingCard { id: card; x: 12; y: 8 }
}
