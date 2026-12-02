import QtQuick
import Quickshell
import Quickshell.Wayland
import Nos.Core

PanelWindow {
    id: win
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "nos-wallpaper"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: Theme.bg

    Backdrop { anchors.fill: parent }
    BigClock { x: 44; y: 36 }
}
