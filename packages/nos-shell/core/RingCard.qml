import QtQuick
import Nos.Core

// The alarm or timer that is ringing, with its answers. On the desktop and on the lock screen.
Rectangle {
    id: card
    readonly property var ring: Chime.state.rings?.[0] ?? null
    property var shown: ring           // stays while the card leaves
    onRingChanged: if (ring) shown = ring
    readonly property bool alarm: shown?.kind === "alarm"
    readonly property string headline: !shown ? "" : shown.label || (alarm ? "Alarm" : "Time's up")
    width: 440
    height: 218
    radius: Theme.rLarge
    color: Theme.card
    visible: ring !== null

    Rectangle {
        id: badge
        x: 26
        y: 26
        width: 96
        height: 96
        radius: 28
        color: Theme.b
        Glyph { anchors.centerIn: parent; width: 54; height: 54; name: card.alarm ? "bell" : "timer" }
        SequentialAnimation on rotation {
            running: card.visible && Theme.med > 0
            loops: Animation.Infinite
            NumberAnimation { to: 12; duration: 90 }
            NumberAnimation { to: -12; duration: 150 }
            NumberAnimation { to: 8; duration: 130 }
            NumberAnimation { to: 0; duration: 110 }
            PauseAnimation { duration: 620 }
        }
    }
    Label {
        x: 144
        y: 30
        width: parent.width - x - 24
        text: card.shown ? (card.alarm ? new Date(card.shown.at).toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : "Time's up") : ""
        font.pixelSize: 38
        font.weight: Font.Black
    }
    Label { x: 144; y: 84; width: parent.width - x - 24; text: card.shown?.label || (card.alarm ? "Alarm" : "Timer"); font.pixelSize: 18; color: Theme.soft }
    Row {
        x: 26
        y: 146
        spacing: 12
        component Answer: Press {
            id: ans
            property string text
            property bool strong
            width: 188
            height: 48
            Accessible.name: text
            Rectangle { anchors.fill: parent; radius: Theme.r; color: ans.strong ? Theme.a : Theme.well; Label { anchors.centerIn: parent; text: ans.text; font.weight: Font.ExtraBold; color: ans.strong ? Theme.onColor : Theme.ink } }
        }
        Answer {
            text: card.alarm ? "Snooze " + (Chime.state.snooze ?? 10) + " min" : "1 more minute"
            onClicked: { if (!card.ring) return; if (card.alarm) Chime.act("snooze", { id: card.ring.id }); else Chime.act("more", { id: card.ring.id, ms: 60000 }); Sound.play("close"); }
        }
        Answer { text: "Stop"; strong: true; onClicked: { if (!card.ring) return; Chime.act("stop", { id: card.ring.id }); Sound.play("close"); } }
    }
}
