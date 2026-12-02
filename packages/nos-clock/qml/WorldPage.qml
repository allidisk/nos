import QtQuick
import Nos.Core
import Clocks

// What time it is elsewhere, now or at some other moment.
Item {
    id: page
    property date now
    property int shift: 0          // minutes away from now
    signal said(string text)
    readonly property real when: now.getTime() + shift * 60000
    readonly property date then: new Date(when)
    function take() { addButton.forceActiveFocus(); }
    function shiftWords() {
        if (!shift) return "Now";
        const m = Math.abs(shift), h = Math.floor(m / 60);
        return (shift > 0 ? "In " : "") + (h ? h + (h === 1 ? " hour" : " hours") : "") + (h && m % 60 ? " " : "") + (m % 60 ? m % 60 + " min" : "") + (shift < 0 ? " ago" : "");
    }
    // The sky over there.
    function sky(h) { return h < 5 || h >= 21 ? "#3d4470" : h < 8 ? "#ffc9b0" : h < 17 ? "#ffe08a" : h < 19 ? "#ffbf9b" : "#b9a6f2"; }
    function pen(h) { return h < 5 || h >= 21 ? "#f3f4f6" : "#16181c"; }

    Label { x: 26; y: 20; text: "World"; font.pixelSize: 24; font.weight: Font.Black }
    PillButton { id: addButton; anchors { right: parent.right; rightMargin: 24 } y: 14; text: "Add a place"; glyph: "plus"; strong: true; onClicked: { picker.open(); Sound.play("open"); } }
    Rectangle {
        id: here
        x: 24
        y: 72
        width: parent.width - 48
        height: 136
        radius: Theme.rLarge
        color: Theme.card
        Dial { x: 18; y: 18; width: 100; height: 100; face: Theme.well; hour: page.then.getHours(); minute: page.then.getMinutes(); second: page.then.getSeconds(); seconds: page.shift === 0 }
        Label { x: 138; y: 18; text: page.then.toLocaleTimeString(Qt.locale(), Locale.ShortFormat); font.pixelSize: 46; font.weight: Font.Black }
        Label { x: 140; y: 78; text: World.here; font.pixelSize: 17 }
        Label { x: 140; y: 102; text: page.then.toLocaleDateString(Qt.locale(), "dddd, MMMM d"); color: Theme.soft }
        Column {
            anchors { right: parent.right; rightMargin: 26; verticalCenter: parent.verticalCenter }
            width: Math.max(150, Math.min(300, parent.width - 450))
            spacing: 6
            Item {
                width: parent.width
                height: 32
                Label { anchors.verticalCenter: parent.verticalCenter; text: page.shiftWords(); font.pixelSize: 17 }
                Press {
                    visible: page.shift !== 0
                    anchors.right: parent.right
                    width: 92
                    height: 32
                    ringRadius: 16
                    Accessible.name: "Back to now"
                    onClicked: { page.shift = 0; Sound.play("close"); }
                    Rectangle { anchors.fill: parent; radius: 16; color: Theme.a; Label { anchors.centerIn: parent; text: "To now"; font.pixelSize: 14; color: Theme.onColor } }
                }
            }
            SlideBar { width: parent.width; name: "Another time"; value: 0.5 + page.shift / 1440; step: 15 / 1440; onMoved: v => { const s = Math.round((v - 0.5) * 1440 / 15) * 15; page.shift = Math.abs(s) < 15 ? 0 : s; } }
            Label { text: "Slide to see another time"; color: Theme.soft; font.pixelSize: 13 }
        }
    }
    GridView {
        id: grid
        anchors { left: parent.left; right: parent.right; top: here.bottom; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; topMargin: 10 }
        clip: true
        bottomMargin: 14
        readonly property int columns: Math.max(1, Math.floor(width / 230))
        cellWidth: Math.floor(width / columns)
        cellHeight: 176
        boundsBehavior: Flickable.StopAtBounds
        model: World.places
        delegate: Item {
            id: cell
            required property string modelData
            required property int index
            readonly property var at: World.look(modelData, page.when)
            readonly property color ink: page.pen(at.hour)
            width: grid.cellWidth
            height: grid.cellHeight
            Rectangle {
                anchors { fill: parent; margins: 6 }
                radius: Theme.rLarge
                color: page.sky(cell.at.hour)
                Behavior on color { ColorAnimation { duration: Theme.med } }
                HoverHandler { id: over }
                Glyph { anchors { right: parent.right; bottom: parent.bottom; margins: 16 } width: 40; height: 40; opacity: 0.85; name: cell.at.hour < 5 || cell.at.hour >= 21 ? "moon" : "light"; color: cell.ink }
                Label { x: 18; y: 14; width: parent.width - 60; text: cell.at.city; font.pixelSize: 18; font.weight: Font.Black; color: cell.ink }
                Label { x: 18; y: 38; width: parent.width - 60; text: cell.at.country; font.pixelSize: 13; color: cell.ink; opacity: 0.75 }
                Label { x: 18; y: 64; text: cell.at.time; font.pixelSize: 34; font.weight: Font.Black; color: cell.ink }
                Label { x: 18; y: 112; width: parent.width - 80; text: cell.at.day; color: cell.ink }
                Label { x: 18; y: 133; width: parent.width - 80; text: cell.at.diff; font.pixelSize: 13; color: cell.ink; opacity: 0.8 }
                Row {
                    anchors { right: parent.right; rightMargin: 8 }
                    y: 8
                    opacity: over.hovered || left.activeFocus || gone.activeFocus ? 1 : 0
                    GlyphButton { id: left; visible: cell.index > 0; width: 34; height: 34; glyph: "back"; label: ""; face: "transparent"; mark: cell.ink; Accessible.name: "Move forward"; onClicked: { World.move(cell.index, cell.index - 1); Sound.play("tap"); } }
                    GlyphButton { id: gone; width: 34; height: 34; glyph: "x"; label: ""; face: "transparent"; mark: cell.ink; Accessible.name: "Remove"; onClicked: { World.remove(cell.modelData); Sound.play("close"); } }
                }
            }
        }
    }
    Label { visible: World.places.length === 0; anchors.horizontalCenter: parent.horizontalCenter; y: here.y + here.height + 80; text: "Add somewhere you know someone."; color: Theme.soft }

    Rectangle {
        id: picker
        property var found: []
        property int at: 0
        function open() { box.text = ""; found = []; at = 0; visible = true; box.take(); }
        function close() { visible = false; page.take(); }
        function choose(i) {
            if (!found[i]) { Sound.play("wall"); return; }
            if (World.add(found[i].place)) Sound.play("open"); else { Sound.play("oops"); page.said("That is as many as fit. Remove one first."); }
            close();
            grid.positionViewAtEnd();
        }
        visible: false
        anchors.fill: parent
        color: Theme.bg
        Keys.onEscapePressed: { Sound.play("close"); close(); }
        Keys.onUpPressed: { at = Math.max(0, at - 1); results.positionViewAtIndex(at, ListView.Contain); }
        Keys.onDownPressed: { at = Math.min(found.length - 1, at + 1); results.positionViewAtIndex(at, ListView.Contain); }
        MouseArea { anchors.fill: parent; onWheel: w => w.accepted = true }
        GlyphButton { x: 20; y: 16; glyph: "back"; label: "Back"; onClicked: { Sound.play("close"); picker.close(); } }
        FieldBox { id: box; x: 76; y: 14; width: parent.width - 100; hint: "A city or a country"; glyph: "search"; onEdited: { picker.found = World.find(text); picker.at = 0; } onAccepted: picker.choose(picker.at) }
        ListView {
            id: results
            anchors { fill: parent; topMargin: 76; leftMargin: 24; rightMargin: 24 }
            clip: true
            spacing: 6
            topMargin: 6
            bottomMargin: 14
            boundsBehavior: Flickable.StopAtBounds
            model: picker.found
            delegate: Press {
                id: hit
                required property var modelData
                required property int index
                x: 6
                width: results.width - 12
                height: 56
                lift: 1
                ring: false
                Accessible.name: modelData.city + " " + modelData.country
                onClicked: picker.choose(index)
                Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.card; border.width: picker.at === hit.index ? 4 : 0; border.color: Theme.a }
                Label { x: 18; anchors.verticalCenter: parent.verticalCenter; text: hit.modelData.city; font.pixelSize: 17 }
                Label { anchors { right: time.left; rightMargin: 20; verticalCenter: parent.verticalCenter } text: hit.modelData.country; color: Theme.soft }
                Label { id: time; anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } width: 86; horizontalAlignment: Text.AlignRight; text: World.look(hit.modelData.place, page.now.getTime()).time }
            }
        }
        Label { visible: picker.found.length === 0; anchors.horizontalCenter: parent.horizontalCenter; y: 170; text: box.text.trim() ? "No place like that here. Try a bigger city nearby." : "Type where."; color: Theme.soft }
    }
}
