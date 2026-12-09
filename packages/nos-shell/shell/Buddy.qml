import QtQuick
import Quickshell
import Quickshell.Wayland
import Nos.Core

// Your Uling, living on the desktop just above the dock: behind every window, in front of the wallpaper.
// Only made when Settings.buddy is on. The scene is loaded separately so the shell still starts when nos-ulings
// (and Qt Quick 3D) are not installed.
PanelWindow {
    id: win
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "nos-buddy"
    exclusionMode: ExclusionMode.Ignore
    anchors { bottom: true; left: true; right: true }
    implicitHeight: 320
    color: "transparent"
    // Only the Uling itself takes clicks; the rest of the strip lets them through to the desktop.
    mask: Region { item: scene.item ? scene.item.hit : null }
    Loader { id: scene; anchors.fill: parent; source: "BuddyScene.qml" }
}
