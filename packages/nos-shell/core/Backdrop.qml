import QtQuick
import Nos.Core

// The nOS wallpaper, shared by the desktop, login and lock screens. Drawn on a 1600x900 canvas that covers the area.
Rectangle {
    id: bd
    color: Theme.bg
    clip: true
    Item {
        width: 1600
        height: 900
        anchors.centerIn: parent
        scale: Math.max(bd.width / 1600, bd.height / 900)
        Rectangle { x: 1000; y: 430; width: 660; height: 660; radius: 330; color: Theme.a }
        Rectangle { x: 830; y: 670; width: 460; height: 460; radius: 230; color: Theme.b }
        Rectangle { x: 1120; y: 250; width: 150; height: 150; radius: 42; color: Theme.card }
        Rectangle { x: 1338; y: 178; width: 124; height: 124; radius: 62; color: Theme.b }
        Rectangle { x: 820; y: 400; width: 190; height: 92; radius: 46; rotation: -14; antialiasing: true; color: Theme.a }
        Rectangle { x: 1210; y: 640; width: 240; height: 240; radius: 120; color: Theme.card }
    }
}
