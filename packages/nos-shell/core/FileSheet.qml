import QtQuick
import Nos.Core

// Picks a file to open, or a place and a name to save. Covers the window it is in.
Item {
    id: sheet
    property bool saving: false
    property string title
    property alias endings: folder.endings
    property string sure: ""          // the name that would be replaced
    property string ending: ""        // added to a new name that has none
    property bool making: false
    property int at: -1
    signal picked(string path)
    signal closed()
    anchors.fill: parent
    visible: false
    z: 60
    function openFile(where, words) { saving = false; title = words ?? "Open"; begin(where); keys.forceActiveFocus(); }
    function saveFile(where, name, words, end) { saving = true; ending = end ?? ""; title = words ?? "Save as"; begin(where); nameBox.text = name; nameBox.take(); nameBox.selectName(); }
    function begin(where) { sure = ""; making = false; at = -1; folder.path = where || folder.path; folder.refresh(); list.positionViewAtBeginning(); visible = true; intro.restart(); Sound.play("open"); }
    function close() { if (!visible) return; visible = false; Sound.play("close"); closed(); }
    function go(path) { folder.path = path; at = -1; sure = ""; list.positionViewAtBeginning(); Sound.play("tap"); }
    function done(path) { visible = false; closed(); picked(path); }
    function press(i) {
        const e = folder.entries[i];
        if (!e) return;
        if (e.folder) go(e.path);
        else if (saving) { nameBox.text = e.name; sure = ""; Sound.play("tap"); }
        else done(e.path);
    }
    function accept() {
        if (making) { const n = newBox.text.trim(); if (folder.make(n)) { making = false; go(folder.path + "/" + n); nameBox.take(); } else Sound.play("oops"); return; }
        if (!saving) { if (at >= 0) press(at); else Sound.play("wall"); return; }
        let n = nameBox.text.trim();
        if (ending && n && !n.includes(".")) { n += "." + ending; nameBox.text = n; }
        if (!folder.fine(n) || folder.isFolder(n) || !folder.writable) { Sound.play("oops"); return; }
        if (folder.exists(n) && sure !== n) { sure = n; Sound.play("wall"); return; }
        done((folder.root ? "" : folder.path) + "/" + n);
    }
    Folder { id: folder }
    Keys.onEscapePressed: { if (making) making = false; else close(); }
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }
    Rectangle { anchors.fill: parent; color: "#7a14161a" }
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(820, parent.width - 48)
        height: Math.min(560, parent.height - 40)
        radius: Theme.rLarge
        color: Theme.bg
        NumberAnimation { id: intro; target: card; property: "scale"; from: Theme.med ? 0.94 : 1; to: 1; duration: Theme.fast; easing.type: Theme.spring }
        Rectangle {
            id: side
            width: 188
            height: parent.height
            radius: Theme.rLarge
            color: Theme.card
            Rectangle { anchors.right: parent.right; width: Theme.rLarge; height: parent.height; color: Theme.card }
            Label { x: 18; y: 18; width: parent.width - 30; text: sheet.title; font.pixelSize: 20; font.weight: Font.Black }
            Column {
                x: 10
                y: 60
                spacing: 2
                Repeater {
                    model: folder.places
                    Press {
                        id: pl
                        required property var modelData
                        readonly property bool here: folder.path === modelData.path
                        width: side.width - 20
                        height: 42
                        lift: 1
                        Accessible.name: modelData.name
                        onClicked: sheet.go(modelData.path)
                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.r
                            color: pl.here ? Theme.a : pl.hovered ? Theme.well : "transparent"
                            Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 9; color: pl.modelData.color; Glyph { anchors.centerIn: parent; width: 16; height: 16; name: pl.modelData.glyph } }
                            Label { x: 46; width: parent.width - 52; anchors.verticalCenter: parent.verticalCenter; text: pl.modelData.name; color: pl.here ? Theme.onColor : Theme.ink }
                        }
                    }
                }
            }
        }
        GlyphButton { id: upButton; x: side.width + 16; y: 14; enabled: !folder.root; glyph: "up"; label: "Up one folder"; onClicked: sheet.go(folder.path.replace(/\/[^/]*$/, "") || "/") }
        Label { x: upButton.x + 56; y: 24; width: card.width - x - 160; text: folder.name; font.pixelSize: 18; font.weight: Font.Black }
        Row {
            anchors { right: parent.right; rightMargin: 16 }
            y: 14
            spacing: 8
            GlyphButton { visible: sheet.saving; enabled: folder.writable; glyph: "plus"; label: "New folder"; onClicked: { sheet.making = true; newBox.text = ""; newBox.take(); Sound.play("tap"); } }
            GlyphButton { glyph: "x"; label: "Close"; onClicked: sheet.close() }
        }
        Item {
            id: keys          // not the list itself, which hands the keys to its first row
            anchors.fill: list
            activeFocusOnTab: true
            Keys.onDownPressed: { sheet.at = Math.min(list.count - 1, sheet.at + 1); list.positionViewAtIndex(sheet.at, ListView.Contain); Sound.play("tick"); }
            Keys.onUpPressed: { sheet.at = Math.max(0, sheet.at - 1); list.positionViewAtIndex(sheet.at, ListView.Contain); Sound.play("tick"); }
            Keys.onReturnPressed: sheet.accept()
            Keys.onEnterPressed: sheet.accept()
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Backspace) { if (!folder.root) sheet.go(folder.path.replace(/\/[^/]*$/, "") || "/"); e.accepted = true; return; }
                if (e.key === Qt.Key_H && (e.modifiers & Qt.ControlModifier)) { folder.hidden = !folder.hidden; e.accepted = true; return; }
                // Jump to what starts with that letter
                if (e.text.length !== 1 || e.text <= " " || e.modifiers & ~Qt.ShiftModifier) return;
                for (let k = 1; k <= list.count; k++) {
                    const i = (sheet.at + k) % list.count;
                    if (folder.entries[i].name.toLowerCase().startsWith(e.text.toLowerCase())) { sheet.at = i; list.positionViewAtIndex(i, ListView.Contain); break; }
                }
                e.accepted = true;
            }
        }
        ListView {
            id: list
            anchors { left: side.right; right: parent.right; top: upButton.bottom; bottom: foot.top; leftMargin: 16; rightMargin: 16; topMargin: 12; bottomMargin: 8 }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: folder.entries
            delegate: Press {
                id: row
                required property var modelData
                required property int index
                width: list.width
                height: 44
                lift: 1
                ring: false
                quiet: true
                activeFocusOnTab: false
                Accessible.name: modelData.name
                onClicked: { if (!sheet.saving) keys.forceActiveFocus(); sheet.at = index; sheet.press(index); }
                Rectangle { anchors.fill: parent; anchors.margins: 1; radius: Theme.r; color: sheet.at === row.index && keys.activeFocus ? Theme.a : row.hovered ? Theme.card : "transparent" }
                Glyph { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; name: row.modelData.folder ? "files" : "doc"; color: sheet.at === row.index && keys.activeFocus ? Theme.onColor : row.modelData.folder ? Theme.ink : Theme.soft }
                Label { x: 44; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 180; text: row.modelData.name; color: sheet.at === row.index && keys.activeFocus ? Theme.onColor : Theme.ink }
                Label { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } visible: !row.modelData.folder; text: row.modelData.when; font.pixelSize: 13; color: sheet.at === row.index && keys.activeFocus ? Theme.onColor : Theme.soft }
            }
            Label { visible: list.count === 0; anchors.centerIn: parent; text: "Nothing in here"; color: Theme.soft }
        }
        Item {
            id: foot
            anchors { left: side.right; right: parent.right; bottom: parent.bottom; leftMargin: 16; rightMargin: 16; bottomMargin: 16 }
            height: sheet.saving || sheet.making ? 46 : 0
            visible: height > 0
            FieldBox { id: newBox; visible: sheet.making; width: parent.width - 250; hint: "New folder"; onAccepted: sheet.accept() }
            FieldBox {
                id: nameBox
                visible: sheet.saving && !sheet.making
                width: parent.width - 250
                hint: "Name"
                onEdited: sheet.sure = ""
                onAccepted: sheet.accept()
                // Everything up to the ending, ready to be typed over
                function selectName() { const dot = text.lastIndexOf("."); pick(0, dot > 0 ? dot : text.length); }
            }
            Row {
                anchors.right: parent.right
                spacing: 8
                PillButton { text: "Cancel"; onClicked: { if (sheet.making) sheet.making = false; else sheet.close(); } }
                PillButton { strong: true; enabled: folder.writable; text: sheet.making ? "Make it" : sheet.sure !== "" && sheet.sure === nameBox.text.trim() ? "Replace it" : "Save"; onClicked: sheet.accept() }
            }
        }
    }
}
