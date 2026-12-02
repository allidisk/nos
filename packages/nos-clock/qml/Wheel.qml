import QtQuick
import Nos.Core

// A number to turn: wheel, drag, arrows, or just type it.
Rectangle {
    id: w
    property int value: 0
    property int from: 0
    property int to: 59
    property bool pad: true
    property string name
    property string typed
    signal moved(int value)
    function step(by) {
        typed = "";
        const n = to - from + 1;
        w.moved(from + ((value - from + by) % n + n) % n);
        Sound.play("tick");
    }
    width: 104
    height: 148
    radius: Theme.rLarge
    color: Theme.card
    border.width: activeFocus ? 4 : 0
    border.color: Theme.a
    activeFocusOnTab: true
    onActiveFocusChanged: typed = ""
    Accessible.role: Accessible.SpinBox
    Accessible.name: name + " " + value
    Keys.onUpPressed: step(1)
    Keys.onDownPressed: step(-1)
    Keys.onPressed: e => {
        if (e.key === Qt.Key_PageUp) step(10);
        else if (e.key === Qt.Key_PageDown) step(-10);
        else if (e.text >= "0" && e.text <= "9" && e.text.length === 1) {
            const both = parseInt(typed + e.text), one = parseInt(e.text);
            typed = typed.length === 1 && both <= to ? typed + e.text : e.text;
            const v = parseInt(typed);
            if (v >= from && v <= to) w.moved(v);
            if (typed.length === 2 || v * 10 > to) { typed = ""; const next = nextItemInFocusChain(); if (next instanceof Wheel) next.forceActiveFocus(Qt.TabFocusReason); }
        }
        else return;
        e.accepted = true;
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.SizeVerCursor
        property real from: 0
        property real spare: 0
        onPressed: m => { w.forceActiveFocus(); from = m.y; }
        onPositionChanged: m => { if (!pressed) return; const by = Math.trunc((from - m.y) / 14); if (by) { from -= by * 14; w.step(by); } }
        onWheel: e => { spare += e.angleDelta.y; const by = Math.trunc(spare / 120); if (by) { spare -= by * 120; w.step(by); } }
    }
    component Arrow: Press {
        property bool down
        width: w.width - 20
        height: 34
        lift: 1.1
        ring: false
        quiet: true
        activeFocusOnTab: false
        anchors.horizontalCenter: parent.horizontalCenter
        onClicked: w.step(down ? -1 : 1)
        Glyph { anchors.centerIn: parent; width: 20; height: 20; name: "back"; rotation: parent.parent.down ? -90 : 90; color: Theme.soft }
    }
    Arrow { y: 4; Accessible.name: "More" }
    Arrow { y: w.height - height - 4; down: true; Accessible.name: "Less" }
    Label { anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter; text: w.pad ? String(w.value).padStart(2, "0") : w.value; font.pixelSize: 52; font.weight: Font.Black; font.features: ({ "tnum": 1 }) }
}
