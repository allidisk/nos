import QtQuick
import QtQuick.Shapes
import Nos.Core

// Counting down, as many at once as you like.
Item {
    id: page
    signal said(string text)
    property int h: 0
    property int m: 5
    property int s: 0
    readonly property var timers: Chime.state.timers ?? []
    readonly property var paint: ["#ffa9bd", "#a9c8ff", "#ffd25e", "#b9e28a", "#cbb8ff", "#ffbf9b"]
    property real now: Date.now()
    Timer { interval: 100; repeat: true; running: page.visible && page.timers.some(t => t.running); onTriggered: page.now = Date.now() }
    onTimersChanged: now = Date.now()
    function take() { if (timers.length === 0) mins.forceActiveFocus(); else startButton.forceActiveFocus(); }
    function words(ms) {
        const all = Math.ceil(Math.max(0, ms) / 1000), hh = Math.floor(all / 3600), mm = Math.floor(all / 60) % 60;
        return (hh ? hh + ":" + String(mm).padStart(2, "0") : mm) + ":" + String(all % 60).padStart(2, "0");
    }
    function start(ms) {
        if (ms < 1000) { Sound.play("oops"); said("Pick how long first."); return; }
        if (timers.length >= 20) { Sound.play("oops"); said("That is a lot of timers. Remove one first."); return; }
        Chime.act("timer", { ms: ms, name: nameBox.text });
        nameBox.text = "";
        Sound.play("open");
        startButton.forceActiveFocus();
    }
    readonly property int picked: ((h * 60 + m) * 60 + s) * 1000

    Label { x: 26; y: 20; text: "Timer"; font.pixelSize: 24; font.weight: Font.Black }
    Item {
        id: desk
        x: 24
        y: 66
        width: parent.width - 48
        height: 214
        Keys.onReturnPressed: page.start(page.picked)
        Keys.onEnterPressed: page.start(page.picked)
        Row {
            spacing: 8
            component Unit: Label { anchors.verticalCenter: parent.verticalCenter; color: Theme.soft; font.pixelSize: 13 }
            Wheel { name: "Hours"; to: 99; value: page.h; onMoved: v => page.h = v }
            Unit { text: "h" }
            Wheel { id: mins; name: "Minutes"; value: page.m; onMoved: v => page.m = v }
            Unit { text: "m" }
            Wheel { name: "Seconds"; value: page.s; onMoved: v => page.s = v }
            Unit { text: "s" }
        }
        Column {
            anchors { right: parent.right }
            width: Math.min(250, parent.width - 410)
            spacing: 10
            FieldBox { id: nameBox; width: parent.width; hint: "Name (optional)"; maximumLength: 40; onAccepted: page.start(page.picked) }
            PillButton { id: startButton; width: parent.width; height: 92; text: "Start"; glyph: "play"; strong: true; onClicked: page.start(page.picked) }
        }
        Row {
            y: 164
            spacing: 8
            Repeater {
                model: [1, 3, 5, 10, 15, 30, 60]
                Press {
                    id: quick
                    required property int modelData
                    width: (desk.width - 48) / 7
                    height: 46
                    Accessible.name: modelData + " minutes"
                    onClicked: page.start(modelData * 60000)
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.card; Label { anchors.centerIn: parent; text: quick.modelData === 60 ? "1 hour" : quick.modelData + " min" } }
                }
            }
        }
    }
    GridView {
        id: grid
        anchors { left: parent.left; right: parent.right; top: desk.bottom; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; topMargin: 12 }
        clip: true
        readonly property int columns: Math.max(1, Math.floor(width / 236))
        cellWidth: Math.floor(width / columns)
        cellHeight: 268
        boundsBehavior: Flickable.StopAtBounds
        model: page.timers.length
        delegate: Item {
            id: cell
            required property int index
            readonly property var t: page.timers[page.timers.length - 1 - index] ?? ({ id: "", name: "", total: 1, left: 0, running: false, fired: false, end: 0 })
            readonly property real remain: t.running ? Math.max(0, t.end - page.now) : t.left
            readonly property color tint: page.paint[parseInt(t.id || 0) % page.paint.length]
            width: grid.cellWidth
            height: grid.cellHeight
            Rectangle {
                anchors { fill: parent; margins: 6 }
                radius: Theme.rLarge
                color: cell.t.fired ? Theme.b : Theme.card
                Label { x: 18; y: 14; width: parent.width - 62; text: cell.t.name || page.words(cell.t.total) + " timer"; color: cell.t.fired ? Theme.onColor : Theme.soft }
                GlyphButton { anchors { right: parent.right; rightMargin: 8 } y: 6; width: 34; height: 34; glyph: "x"; label: ""; face: "transparent"; mark: cell.t.fired ? Theme.onColor : Theme.soft; Accessible.name: "Remove"; onClicked: { Chime.act("drop", { id: cell.t.id }); Sound.play("close"); } }
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 44
                    width: 142
                    height: 142
                    Shape {
                        anchors.fill: parent
                        layer.enabled: true
                        layer.samples: 4
                        ShapePath { strokeWidth: 14; strokeColor: cell.t.fired ? "#40ffffff" : Theme.well; fillColor: "transparent"; PathAngleArc { centerX: 71; centerY: 71; radiusX: 62; radiusY: 62; startAngle: 0; sweepAngle: 360 } }
                        ShapePath { strokeWidth: cell.remain > 0 ? 14 : 0; strokeColor: cell.remain > 0 ? cell.tint : "transparent"; capStyle: ShapePath.RoundCap; fillColor: "transparent"; PathAngleArc { centerX: 71; centerY: 71; radiusX: 62; radiusY: 62; startAngle: -90; sweepAngle: 360 * Math.min(1, cell.remain / cell.t.total) } }
                    }
                    Label { anchors.centerIn: parent; text: cell.t.fired ? "Done" : page.words(cell.remain); font.pixelSize: cell.remain >= 3600000 ? 24 : 32; font.weight: Font.Black; font.features: ({ "tnum": 1 }); color: cell.t.fired ? Theme.onColor : cell.t.running ? Theme.ink : Theme.soft }
                }
                Row {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
                    spacing: 8
                    readonly property color bed: cell.t.fired ? "#40ffffff" : Theme.well
                    readonly property color pen: cell.t.fired ? Theme.onColor : Theme.ink
                    Press {
                        width: 66
                        height: 42
                        Accessible.name: "One more minute"
                        onClicked: { Chime.act("more", { id: cell.t.id, ms: 60000 }); Sound.play("tap"); }
                        Rectangle { anchors.fill: parent; radius: Theme.r; color: parent.parent.parent.bed; Label { anchors.centerIn: parent; text: "+1 min"; font.pixelSize: 14; color: parent.parent.parent.parent.pen } }
                    }
                    GlyphButton { face: parent.bed; mark: parent.pen; glyph: "restart"; label: "Start over"; tipAbove: true; enabled: cell.t.fired || cell.remain !== cell.t.total; onClicked: { Chime.act("reset", { id: cell.t.id }); Sound.play("tap"); } }
                    GlyphButton { face: parent.bed; mark: parent.pen; on: !cell.t.fired; glyph: cell.t.running ? "pause" : "play"; label: cell.t.running ? "Pause" : "Go"; tipAbove: true; onClicked: { Chime.act("run", { id: cell.t.id, on: !cell.t.running }); Sound.play("tap"); } }
                }
            }
        }
    }
    Label { visible: Chime.ready && page.timers.length === 0; anchors.horizontalCenter: parent.horizontalCenter; y: desk.y + desk.height + 80; text: "Timers keep going when this window is closed."; color: Theme.soft }
}
