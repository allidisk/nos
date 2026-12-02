import QtQuick
import Nos.Core

Column {
    property var now: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: { const d = new Date(); if (d.getMinutes() !== parent.now.getMinutes() || d.getDate() !== parent.now.getDate()) parent.now = d; } }
    Label { text: parent.now.toLocaleTimeString(Qt.locale(), Locale.ShortFormat); font.pixelSize: 92; font.weight: Font.Black }
    Label { text: parent.now.toLocaleDateString(Qt.locale(), "dddd, MMMM d"); font.pixelSize: 20 }
}
