import QtQuick
import Nos.Core
import Notebook

Window {
    id: win
    required property string appName
    width: 1120
    height: 740
    minimumWidth: 760
    minimumHeight: 480
    visible: true
    color: Theme.bg
    title: (page.path ? page.notes.find(n => n.here)?.title ?? "" : "New note") + " - " + appName

    Page {
        id: page
        document: edit.textDocument
        cursor: edit.cursorPosition
        selectionStart: edit.selectionStart
        selectionEnd: edit.selectionEnd
        onLoaded: { edit.cursorPosition = 0; edit.forceActiveFocus(); }
    }
    Component.onCompleted: { if (page.notes.length) page.open(page.notes[0].path); else page.fresh(); }
    onClosing: page.save()

    // Bold, slanted or crossed out: the selection or the word under the cursor,
    // or with neither, whatever is typed next.
    function mark(kind) {
        if (kind === "bold") page.toggleBold();
        else if (kind === "italic") page.toggleItalic();
        else page.toggleStrike();
    }

    function when(d) {
        const now = new Date(), t = new Date(d);
        if (t.toDateString() === now.toDateString()) return Qt.formatTime(t, "h:mm AP");
        const y = new Date(now); y.setDate(now.getDate() - 1);
        if (t.toDateString() === y.toDateString()) return "Yesterday";
        return Qt.formatDate(t, t.getFullYear() === now.getFullYear() ? "MMM d" : "MMM d, yyyy");
    }

    Shortcut { sequence: "Ctrl+N"; onActivated: { page.fresh(); Sound.play("open"); } }
    Shortcut { sequence: "Ctrl+P"; onActivated: win.printIt() }
    function printIt() {
        if (edit.length === 0) { Sound.play("wall"); return; }
        printer.printText(edit.getFormattedText(0, edit.length), page.notes.find(n => n.here)?.title || "Note");
    }
    Shortcut { sequence: "Ctrl+F"; onActivated: find.take() }
    Shortcut { sequence: "Ctrl+B"; onActivated: win.mark("bold") }
    Shortcut { sequence: "Ctrl+I"; onActivated: win.mark("italic") }
    Shortcut { sequence: "Ctrl+1"; onActivated: page.setHeading(1) }
    Shortcut { sequence: "Ctrl+2"; onActivated: page.setHeading(2) }
    Shortcut { sequence: "Ctrl+3"; onActivated: page.setHeading(3) }
    Shortcut { sequence: "Ctrl+Shift+8"; onActivated: page.setList(1) }
    Shortcut { sequence: "Ctrl+Shift+7"; onActivated: page.setList(2) }
    Shortcut { sequence: "Ctrl+Shift+9"; onActivated: page.setList(3) }

    // ---------- every note
    Rectangle {
        id: side
        width: 300
        height: parent.height
        color: Theme.card
        Column {
            id: sideTop
            x: 16; y: 16
            width: parent.width - 32
            spacing: 12
            Row {
                spacing: 12
                Rectangle { width: 40; height: 40; radius: 13; color: "#a9c8ff"; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "book" } }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: win.appName; font.pixelSize: 17; font.weight: Font.Black }
                    Label { text: "In Documents, in Notebook"; color: Theme.soft; font.pixelSize: 13 }
                }
            }
            FieldBox { id: find; width: parent.width; glyph: "search"; hint: "Find in notes"; onEdited: page.search = text; onTextChanged: page.search = text }
            PillButton { width: parent.width; glyph: "plus"; text: "New note"; strong: true; onClicked: { page.fresh(); Sound.play("open"); } }
        }
        ListView {
            anchors { top: sideTop.bottom; topMargin: 12; left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
            clip: true
            spacing: 4
            model: page.notes
            delegate: Press {
                id: row
                required property var modelData
                width: ListView.view.width
                height: 70
                lift: 1.01
                Accessible.name: modelData.title
                onClicked: { page.open(modelData.path); Sound.play("tap"); }
                Rectangle { anchors.fill: parent; radius: Theme.r; color: row.modelData.here ? Theme.well : row.hovered ? Theme.well : "transparent"; border.width: row.modelData.here ? 2 : 0; border.color: Theme.a }
                Column {
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 24
                    spacing: 2
                    Row {
                        width: parent.width
                        Label { width: parent.width - stamp.width; elide: Text.ElideRight; text: row.modelData.title; font.pixelSize: 15; font.weight: Font.Black }
                        Label { id: stamp; text: win.when(row.modelData.when); color: Theme.soft; font.pixelSize: 12 }
                    }
                    Label { width: parent.width; elide: Text.ElideRight; text: row.modelData.rest || "Nothing else yet"; color: Theme.soft; font.pixelSize: 13 }
                }
            }
            Label { anchors.centerIn: parent; visible: parent.count === 0; text: page.search ? "Nothing found" : "No notes yet"; color: Theme.soft }
        }
    }

    // ---------- the note
    Item {
        anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
        Rectangle {
            id: bar
            anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 14 }
            width: tools.width + 20
            height: 54
            radius: 27
            color: Theme.card
            Row {
                id: tools
                anchors.centerIn: parent
                spacing: 4
                component Mark: Press {
                    id: m
                    property string text
                    property string tip
                    property bool on: false
                    property bool b: false
                    property bool i: false
                    property bool s: false
                    width: 40; height: 40
                    Accessible.name: tip
                    Rectangle { anchors.fill: parent; radius: 12; color: m.on ? Theme.a : m.hovered ? Theme.well : "transparent" }
                    Text { anchors.centerIn: parent; text: m.text; font.family: Theme.font; font.pixelSize: 17; font.weight: m.b ? Font.Black : Font.Bold; font.italic: m.i; font.strikeout: m.s; color: m.on ? Theme.onColor : Theme.ink }
                }
                Mark { text: "H1"; tip: "Big heading"; on: page.heading === 1; onClicked: { page.setHeading(1); edit.forceActiveFocus(); } }
                Mark { text: "H2"; tip: "Heading"; on: page.heading === 2; onClicked: { page.setHeading(2); edit.forceActiveFocus(); } }
                Mark { text: "H3"; tip: "Small heading"; on: page.heading === 3; onClicked: { page.setHeading(3); edit.forceActiveFocus(); } }
                Rectangle { width: 1; height: 26; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                Mark { text: "B"; b: true; tip: "Bold"; on: page.bold; onClicked: { win.mark("bold"); edit.forceActiveFocus(); } }
                Mark { text: "I"; i: true; tip: "Slanted"; on: page.italic; onClicked: { win.mark("italic"); edit.forceActiveFocus(); } }
                Mark { text: "S"; s: true; tip: "Crossed out"; on: page.strike; onClicked: { win.mark("strike"); edit.forceActiveFocus(); } }
                Rectangle { width: 1; height: 26; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                GlyphButton { glyph: "list"; label: "Bullets"; on: page.list === 1; onClicked: { page.setList(1); edit.forceActiveFocus(); } }
                GlyphButton { glyph: "sort"; label: "Numbers"; on: page.list === 2; onClicked: { page.setList(2); edit.forceActiveFocus(); } }
                GlyphButton { glyph: "check"; label: "Checklist"; on: page.list === 3; onClicked: { page.setList(3); edit.forceActiveFocus(); } }
                Rectangle { width: 1; height: 26; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                GlyphButton { glyph: "print"; label: "Print"; enabled: edit.length > 0; opacity: enabled ? 1 : 0.4; onClicked: win.printIt() }
                GlyphButton {
                    glyph: "trash"
                    label: "Put this note in the trash"
                    enabled: page.path !== "" || edit.length > 0
                    opacity: enabled ? 1 : 0.4
                    onClicked: { page.remove(); Sound.play("close"); toast.say("The note is in the trash. Toadstool can bring it back."); }
                }
            }
        }
        Rectangle {
            id: sheet
            anchors { top: bar.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 14 }
            radius: Theme.rLarge
            color: Theme.card
            Flickable {
                id: flick
                anchors { fill: parent; margins: 6 }
                contentWidth: width
                contentHeight: edit.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                function follow(r) {
                    if (r.y < contentY) contentY = r.y;
                    else if (r.y + r.height > contentY + height) contentY = r.y + r.height - height + 20;
                }
                TextEdit {
                    id: edit
                    x: Math.max(30, (flick.width - 760) / 2)
                    width: Math.min(760, flick.width - 60)
                    height: Math.max(flick.height, implicitHeight + 40)
                    topPadding: 30
                    textFormat: TextEdit.RichText
                    wrapMode: TextEdit.Wrap
                    font.family: Theme.font
                    font.pixelSize: 17
                    color: Theme.ink
                    selectionColor: Theme.a
                    selectedTextColor: Theme.onColor
                    selectByMouse: true
                    persistentSelection: true
                    onCursorRectangleChanged: flick.follow(cursorRectangle)
                    Text {
                        visible: edit.length === 0
                        y: edit.topPadding
                        text: "Start with a title on the first line"
                        font: edit.font
                        color: Theme.soft
                    }
                    // Sits on top of the text and keeps only presses on a checklist box; the rest go to the text.
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        onPressed: (ev) => {
                            const pos = edit.positionAt(ev.x, ev.y);
                            ev.accepted = page.tapped(pos, ev.x < edit.positionToRectangle(pos).x - 2);
                            if (ev.accepted) Sound.play("tap");
                        }
                    }
                }
            }
        }
    }

    Toast { id: toast }
    PrintSheet { id: printer; onFinished: (ok, message) => toast.say(message); onVisibleChanged: if (!visible) edit.forceActiveFocus() }
}
