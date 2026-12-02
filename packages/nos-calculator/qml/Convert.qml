import QtQuick
import Nos.Core
import Sums

// One thing in other units. The amount may be a sum.
Item {
    id: page
    signal said(string text)
    property int kind: Math.max(0, Math.min(Desk.kinds.length - 1, Desk.setting("kind", 0)))
    property int from: 0
    readonly property var units: Desk.kinds[kind].units
    onKindChanged: { Desk.setSetting("kind", kind); from = Math.max(0, Math.min(units.length - 1, Desk.setting("unit" + kind, 0))); }
    onFromChanged: Desk.setSetting("unit" + kind, from)
    Component.onCompleted: from = Math.max(0, Math.min(units.length - 1, Desk.setting("unit" + kind, 0)))
    function take() { amount.take(); amount.pick(0, amount.text.length); }
    Flickable {
        id: strip
        x: 14
        width: parent.width - 28
        height: 46
        contentWidth: kinds.width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // The wheel goes along it
        WheelHandler { onWheel: w => strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width, strip.contentX - (w.angleDelta.y || w.angleDelta.x))) }
        Row {
            id: kinds
            spacing: 6
            Repeater {
                model: Desk.kinds
                Press {
                    id: kd
                    required property var modelData
                    required property int index
                    readonly property bool here: page.kind === index
                    width: name.implicitWidth + 54
                    height: 44
                    lift: 1
                    activeFocusOnTab: false
                    Accessible.name: modelData.name
                    onClicked: { page.kind = index; Sound.play("tap"); amount.take(); }
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: kd.here ? Theme.b : Theme.card }
                    Glyph { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: kd.modelData.glyph; color: kd.here ? Theme.onColor : Theme.ink }
                    Label { id: name; x: 40; anchors.verticalCenter: parent.verticalCenter; text: kd.modelData.name; color: kd.here ? Theme.onColor : Theme.ink }
                }
            }
        }
    }
    FieldBox {
        id: amount
        x: 14
        y: 60
        width: parent.width - 28
        height: 58
        text: "1"
        hint: "How much?"
        maximumLength: 200
        onEdited: { const t = Desk.tidy(text); if (t !== text) text = t; }
        Label { anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter } text: page.units[page.from]?.name ?? ""; color: Theme.soft }
    }
    GridView {
        id: grid
        anchors { fill: parent; leftMargin: 9; rightMargin: 9; topMargin: 128; bottomMargin: 4 }
        readonly property int columns: Math.max(1, Math.floor(width / 320))
        cellWidth: Math.floor(width / columns)
        cellHeight: 70
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: -1
        model: page.units.length
        delegate: Item {
            id: cell
            required property int index
            readonly property var unit: page.units[index] ?? ({ name: "", mark: "" })
            readonly property string value: Desk.convert(amount.text, page.kind, page.from, index)
            readonly property bool here: page.from === index
            width: grid.cellWidth
            height: grid.cellHeight
            Press {
                id: box
                anchors { fill: parent; margins: 5 }
                lift: 1.01
                quiet: true
                activeFocusOnTab: false
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                Accessible.name: cell.value + " " + cell.unit.name
                // From this unit, or with the other button copy it
                onClicked: b => {
                    if (b === Qt.RightButton) { if (cell.value) { Desk.copy(cell.value); Sound.play("tap"); page.said("Copied"); } return; }
                    page.from = cell.index;
                    Sound.play("tap");
                    page.take();
                }
                Rectangle { anchors.fill: parent; radius: Theme.r; color: cell.here ? Theme.a : Theme.card }
                Label { x: 16; y: 8; width: parent.width - 80; text: cell.unit.name; font.pixelSize: 13; color: cell.here ? Theme.onColor : Theme.soft }
                Text { x: 16; y: 26; width: parent.width - 84; height: 30; verticalAlignment: Text.AlignVCenter; textFormat: Text.PlainText; text: cell.value || "..."; color: cell.here ? Theme.onColor : Theme.ink; fontSizeMode: Text.Fit; minimumPixelSize: 11; font { family: Theme.font; pixelSize: 21; weight: Font.Black; features: ({ "tnum": 1 }) } }
                Label { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: cell.unit.mark; font.weight: Font.Black; color: cell.here ? Theme.onColor : Theme.soft }
            }
        }
    }
}
