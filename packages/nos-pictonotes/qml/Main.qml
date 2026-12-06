import QtQuick
import Nos.Core
import Picto

Window {
    id: win
    required property string appName
    width: 1040
    height: 720
    minimumWidth: 640
    minimumHeight: 520
    visible: true
    color: Theme.bg
    title: appName

    // Paper colors. Plain cards, nothing printed on them.
    readonly property var papers: ["#fff3c9", "#d9f3e8", "#dde9ff", "#ffe0ea", "#ebe2ff", "#eef0f3"]
    readonly property var inks: ["#26282e", "#e8473c", "#3d8bfd", "#2fa86b", "#ff8a3d", "#a98bff"]
    property string open: ""        // the note being changed, or "" for all of them
    property string mode: "draw"    // "draw" or "type"

    function paper(i) { return papers[Math.max(0, Math.min(papers.length - 1, i))]; }
    function newNote() {
        const id = Notes.create(Math.floor(Math.random() * papers.length));
        mode = "draw";
        edit(id);
        Sound.play("open");
    }
    function edit(id) {
        open = id; const n = Notes.note(id); words.text = n.text ?? ""; ink.file = Notes.inkFile(id); paperColor = n.color ?? 0;
        // Keys go to the note now, not to the wall behind it.
        Qt.callLater(() => mode === "type" ? words.forceActiveFocus() : card.forceActiveFocus());
    }
    function back() {
        if (!open) return;
        saveWords.stop();
        Notes.setText(open, words.text);
        ink.flush();
        Notes.dropIfEmpty(open, !ink.isBlank());
        open = "";
        ink.file = "";
        Sound.play("close");
    }
    property int paperColor: 0
    onClosing: back()

    Shortcut { sequence: "Ctrl+N"; onActivated: win.newNote() }
    Shortcut { sequence: "Escape"; enabled: win.open !== ""; onActivated: win.back() }
    Shortcut { sequence: "Ctrl+Z"; enabled: win.open !== "" && win.mode === "draw"; onActivated: ink.undo() }
    Shortcut { sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]; enabled: win.open !== "" && win.mode === "draw"; onActivated: ink.redo() }

    // How a note looks, at any size: the same layout on the wall and in the editor.
    component Card: Rectangle {
        property int paperIndex: 0
        radius: width * 0.04
        color: win.paper(paperIndex)
        border.width: 1
        border.color: Qt.rgba(0, 0, 0, 0.06)
    }
    component Words: Text {
        x: parent.width * 0.05
        y: parent.width * 0.04
        width: parent.width * 0.9
        height: parent.height - y * 2
        font.family: Theme.font
        font.pixelSize: parent.width * 0.042
        font.weight: Font.Bold
        color: "#26282e"
        wrapMode: Text.Wrap
        elide: Text.ElideRight
    }

    // ---------- all the notes
    Item {
        anchors.fill: parent
        visible: win.open === ""
        Row {
            id: head
            x: 28; y: 22
            spacing: 12
            Rectangle { width: 44; height: 44; radius: 14; color: "#ffd25e"; Glyph { anchors.centerIn: parent; width: 24; height: 24; name: "words" } }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Label { text: win.appName; font.pixelSize: 20; font.weight: Font.Black }
                Label { text: Notes.list.length === 0 ? "Jot something down, or draw it" : Notes.list.length === 1 ? "1 note" : Notes.list.length + " notes"; color: Theme.soft; font.pixelSize: 14 }
            }
        }
        GridView {
            id: wall
            anchors { top: head.bottom; topMargin: 20; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 28; rightMargin: 12 }
            readonly property int across: Math.max(2, Math.floor(width / 270))
            cellWidth: width / across
            cellHeight: cellWidth * 0.75 + 4
            clip: true
            model: [{ id: "" }].concat(Notes.list)
            delegate: Item {
                id: cell
                required property var modelData
                width: wall.cellWidth
                height: wall.cellHeight
                Press {
                    x: 0; y: 0
                    width: cell.width - 16
                    height: width * 0.75
                    lift: 1.03
                    ringRadius: width * 0.04
                    Accessible.name: cell.modelData.id ? (cell.modelData.text || "A drawing") : "New note"
                    onClicked: { if (cell.modelData.id) { win.mode = cell.modelData.text && !cell.modelData.picture ? "type" : "draw"; win.edit(cell.modelData.id); Sound.play("open"); } else win.newNote(); }
                    Card {
                        anchors.fill: parent
                        visible: cell.modelData.id !== ""
                        paperIndex: cell.modelData.color ?? 0
                        Image { anchors.fill: parent; source: cell.modelData.picture ?? ""; smooth: true; asynchronous: true; cache: false }
                        Words { text: cell.modelData.text ?? "" }
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: cell.modelData.id === ""
                        radius: width * 0.04
                        color: "transparent"
                        border.width: 3
                        border.color: Theme.line
                        Column {
                            anchors.centerIn: parent
                            spacing: 8
                            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 52; height: 52; radius: 26; color: Theme.a; Glyph { anchors.centerIn: parent; width: 26; height: 26; name: "plus" } }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; text: "New note"; font.weight: Font.Black }
                        }
                    }
                }
            }
        }
    }

    // ---------- one note
    Item {
        anchors.fill: parent
        visible: win.open !== ""
        Rectangle {
            id: bar
            width: parent.width
            height: 64
            color: Theme.card
            Row {
                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 8
                PillButton { glyph: "back"; text: "All notes"; onClicked: win.back() }
                Rectangle { width: 1; height: 30; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                PillButton { glyph: "pen"; text: "Draw"; strong: win.mode === "draw"; onClicked: { win.mode = "draw"; Sound.play("tap"); } }
                PillButton { glyph: "words"; text: "Type"; strong: win.mode === "type"; onClicked: { win.mode = "type"; Sound.play("tap"); Qt.callLater(() => words.forceActiveFocus()); } }
            }
            Row {
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 8
                GlyphButton { glyph: "print"; label: "Print"; onClicked: printer.printItem(card, "Pictonote") }
                GlyphButton { glyph: "picture"; label: "Save as a picture"; onClicked: card.grabToImage(r => { const p = Notes.pictureName(win.open); if (r.saveToFile(p)) { Sound.play("tap"); toast.say("Saved in Pictures, in Pictonotes"); } else { Sound.play("oops"); toast.say("It couldn't be saved."); } }) }
                GlyphButton {
                    glyph: "trash"
                    label: "Remove this note"
                    onClicked: {
                        const id = win.open;
                        saveWords.stop();
                        Notes.setText(id, words.text);
                        ink.flush();
                        win.open = "";
                        ink.file = "";
                        Notes.remove(id);
                        Sound.play("close");
                        toast.say("Note removed", "Bring it back", () => { Notes.restore(id); Sound.play("open"); });
                    }
                }
            }
        }
        // Drawing tools, or nothing when typing.
        Rectangle {
            id: tools
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 14 }
            width: toolRow.width + 28
            height: 60
            radius: 30
            color: Theme.card
            Row {
                id: toolRow
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: win.inks
                    Press {
                        id: dot
                        required property string modelData
                        readonly property bool here: !ink.eraser && Qt.colorEqual(ink.color, modelData)
                        width: 36; height: 36
                        Accessible.name: "Ink " + modelData
                        onClicked: { ink.color = modelData; ink.eraser = false; win.mode = "draw"; Sound.play("tap"); }
                        Rectangle { anchors.centerIn: parent; width: dot.here ? 34 : 26; height: width; radius: width / 2; color: dot.modelData; border.width: dot.here ? 4 : 0; border.color: Theme.ink }
                    }
                }
                Rectangle { width: 1; height: 30; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                Press {
                    id: thin
                    width: 40; height: 40
                    Accessible.name: "Thin"
                    onClicked: { ink.size = 4; Sound.play("tap"); }
                    Rectangle { anchors.fill: parent; radius: 12; color: ink.size === 4 ? Theme.well : "transparent"; border.width: ink.size === 4 ? 3 : 0; border.color: Theme.ink }
                    Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: Theme.ink }
                }
                Press {
                    id: thick
                    width: 40; height: 40
                    Accessible.name: "Thick"
                    onClicked: { ink.size = 10; Sound.play("tap"); }
                    Rectangle { anchors.fill: parent; radius: 12; color: ink.size === 10 ? Theme.well : "transparent"; border.width: ink.size === 10 ? 3 : 0; border.color: Theme.ink }
                    Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: Theme.ink }
                }
                GlyphButton { glyph: "erase"; label: "Eraser"; on: ink.eraser; onClicked: { ink.eraser = !ink.eraser; win.mode = "draw"; Sound.play("tap"); } }
                GlyphButton { glyph: "undo"; label: "Undo"; enabled: ink.canUndo; opacity: enabled ? 1 : 0.4; onClicked: ink.undo() }
                GlyphButton { glyph: "redo"; label: "Redo"; enabled: ink.canRedo; opacity: enabled ? 1 : 0.4; onClicked: ink.redo() }
                Rectangle { width: 1; height: 30; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                Repeater {
                    model: win.papers.length
                    Press {
                        id: sw
                        required property int index
                        width: 32; height: 32
                        Accessible.name: "Paper " + (index + 1)
                        onClicked: { win.paperColor = index; Notes.setColor(win.open, index); Sound.play("tap"); }
                        Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 8; color: win.papers[sw.index]; border.width: win.paperColor === sw.index ? 3 : 1; border.color: win.paperColor === sw.index ? Theme.ink : Theme.line }
                    }
                }
            }
        }
        Item {
            anchors { top: bar.bottom; bottom: tools.top; left: parent.left; right: parent.right; margins: 18 }
            Card {
                id: card
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height / 0.75)
                height: width * 0.75
                paperIndex: win.paperColor
                Ink {
                    id: ink
                    anchors.fill: parent
                    drawing: win.mode === "draw"
                    onSaved: if (win.open) Notes.touched(win.open)
                }
                TextEdit {
                    id: words
                    x: parent.width * 0.05
                    y: parent.width * 0.04
                    width: parent.width * 0.9
                    height: parent.height - y * 2
                    enabled: win.mode === "type"
                    font.family: Theme.font
                    font.pixelSize: parent.width * 0.042
                    font.weight: Font.Bold
                    color: "#26282e"
                    selectionColor: Theme.a
                    wrapMode: TextEdit.Wrap
                    clip: true
                    onTextChanged: if (win.open) saveWords.restart()
                    Text {
                        visible: !words.text && win.mode === "type"
                        text: "Type here"
                        font: words.font
                        color: Qt.rgba(0.15, 0.16, 0.18, 0.35)
                    }
                }
                Timer { id: saveWords; interval: 600; onTriggered: if (win.open) Notes.setText(win.open, words.text) }
            }
        }
    }

    Toast { id: toast }
    PrintSheet { id: printer; onFinished: (ok, message) => toast.say(message) }
}
