import QtQuick
import Nos.Core
import Shots

// Seconds until it happens. Can be clicked through.
Window {
    id: w
    flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput
    color: "transparent"
    screen: Qt.application.screens.find(s => s.name === Studio.filmed.screen) ?? Qt.application.screens[0]
    width: 160
    height: 160
    visible: false
    Component.onCompleted: { Studio.place(w, 0, 0, 0, 0); visible = true; }
    Rectangle { x: 10; y: 14; width: 140; height: 140; radius: 70; color: Theme.shade }
    Rectangle {
        id: ball
        x: 10
        y: 8
        width: 140
        height: 140
        radius: 70
        color: Theme.b
        Label { anchors.centerIn: parent; text: Studio.left; font.pixelSize: 72; font.weight: Font.Black; color: Theme.onColor }
        NumberAnimation { id: pop; target: ball; property: "scale"; from: Theme.med ? 0.7 : 1; to: 1; duration: Theme.med; easing.type: Theme.spring }
    }
    readonly property int left: Studio.left
    onLeftChanged: if (left > 0) { pop.restart(); Sound.play("tap"); }
}
