import QtQuick
import Nos.Core
import Writing

// One text, with its line numbers.
Item {
    id: page
    readonly property Paper paper: sheet
    property int size: 16
    property bool wrap: true
    property bool numbered: true
    property bool even: false             // every letter as wide as the next
    readonly property bool mono: even || sheet.code
    readonly property string face: mono ? "JetBrains Mono" : Theme.font
    property int line: 1
    property int column: 1
    property int words: 0
    readonly property int chosen: edit.selectionEnd - edit.selectionStart
    property alias edit: edit
    signal said(string text)
    signal zoomed(int by)
    function take() { edit.forceActiveFocus(); }
    function begin() { edit.cursorPosition = 0; flick.contentY = 0; flick.contentX = 0; count(); take(); }
    function count() { words = sheet.wordCount(); }
    function select(from, to) { edit.select(from, to); Qt.callLater(show); }
    function goTo(n) { edit.cursorPosition = sheet.lineStart(n); Qt.callLater(show); take(); }
    function nudge() { shake.restart(); }
    function show() {
        const r = edit.cursorRectangle, pad = 24;
        const x = r.x + edit.x, y = r.y + edit.y;
        if (y < flick.contentY + pad) flick.contentY = Math.max(0, y - pad);
        else if (y + r.height > flick.contentY + flick.height - pad) flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), y + r.height + pad - flick.height);
        if (!wrap) {
            if (x < flick.contentX + pad) flick.contentX = Math.max(0, x - pad);
            else if (x > flick.contentX + flick.width - pad) flick.contentX = x + pad - flick.width;
        } else flick.contentX = 0;
    }
    Paper {
        id: sheet
        document: edit.textDocument
        dark: Theme.dark
        onConverted: page.said("Saved as UTF-8, so every letter fits.")
        onShortened: page.said("That is a very long file. Only the beginning is shown, to read.")
        onLinesChanged: soon.restart()
    }
    Timer { id: soon; interval: 400; onTriggered: page.count() }

    Rectangle { anchors.fill: parent; color: Theme.card }
    Rectangle {
        id: notice
        width: parent.width - 24
        x: 12
        y: 8
        height: 50
        radius: Theme.r
        color: Theme.b
        visible: sheet.changedOutside
        Label { x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 330; color: Theme.onColor; text: "Something else changed this file." }
        Row {
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 8
            PillButton { height: 36; text: "Keep mine"; onClicked: { sheet.keepMine(); Sound.play("tap"); page.take(); } }
            PillButton { height: 36; text: "Use theirs"; onClicked: { const w = sheet.reload(); if (w) page.said(w); Sound.play("tap"); page.take(); } }
        }
        SequentialAnimation { id: shake; NumberAnimation { target: notice; property: "x"; to: 20; duration: 60 } NumberAnimation { target: notice; property: "x"; to: 4; duration: 80 } NumberAnimation { target: notice; property: "x"; to: 12; duration: 60 } }
    }
    readonly property real gutter: numbered ? Math.max(2, String(sheet.lineCount).length) * size * 0.62 + 30 : 18
    Item {
        id: side
        y: flick.y
        width: page.gutter
        height: flick.height
        clip: true
        visible: page.numbered
        // Asked again whenever the text, the view or the size changes.
        readonly property var shown: { sheet.lineCount; edit.contentHeight; edit.width; return page.visible ? sheet.numbers(flick.contentY - edit.y - 40, flick.height + 80) : []; }
        Repeater {
            model: side.shown
            Label {
                required property var modelData
                y: modelData.y + edit.y - flick.contentY
                height: modelData.height
                width: page.gutter - 16
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                text: modelData.n
                font { family: "JetBrains Mono"; pixelSize: Math.max(8, page.size * 0.82); weight: modelData.n === page.line ? Font.Bold : Font.Normal }
                color: modelData.n === page.line ? Theme.ink : Theme.soft
                opacity: modelData.n === page.line ? 1 : 0.7
            }
        }
    }
    Flickable {
        id: flick
        anchors { left: parent.left; leftMargin: page.gutter; right: parent.right; top: notice.visible ? notice.bottom : parent.top; bottom: parent.bottom; rightMargin: 4 }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: page.wrap ? width : Math.max(width, edit.contentWidth + 60)
        contentHeight: Math.max(height, edit.height + edit.y + height * 0.4)
        interactive: false
        MouseArea { anchors.fill: parent; anchors.topMargin: edit.y + edit.height; cursorShape: Qt.IBeamCursor; onPressed: { edit.cursorPosition = edit.length; page.take(); } }
        TextEdit {
            id: edit
            y: 14
            width: page.wrap ? flick.width - 24 : Math.max(flick.width - 24, contentWidth + 40)
            color: Theme.ink
            selectionColor: Theme.a
            selectedTextColor: Theme.onColor
            font { family: page.face; pixelSize: page.size; weight: page.mono ? Font.Normal : Font.DemiBold; features: ({ "calt": 0, "liga": 0 }) }   // what is typed is what is shown
            textFormat: TextEdit.PlainText
            wrapMode: page.wrap ? TextEdit.WrapAtWordBoundaryOrAnywhere : TextEdit.NoWrap
            selectByMouse: true
            persistentSelection: true
            readOnly: sheet.odd
            tabStopDistance: metrics.advanceWidth("    ")
            cursorDelegate: Rectangle {
                width: 3
                radius: 1.5
                color: Theme.a
                visible: edit.activeFocus
                SequentialAnimation on opacity { running: edit.activeFocus && Theme.med > 0; loops: Animation.Infinite; PauseAnimation { duration: 500 } NumberAnimation { to: 0; duration: 60 } PauseAnimation { duration: 400 } NumberAnimation { to: 1; duration: 60 } }
            }
            onCursorPositionChanged: { page.line = sheet.lineOf(cursorPosition); page.column = sheet.columnOf(cursorPosition); }
            onCursorRectangleChanged: if (activeFocus) page.show()
            Keys.onPressed: e => {
                if (readOnly) return;
                const some = selectionStart !== selectionEnd, many = some && sheet.lineOf(selectionStart) !== sheet.lineOf(selectionEnd);
                if (e.key === Qt.Key_Backtab || (e.key === Qt.Key_Tab && many)) {
                    const r = sheet.shift(selectionStart, selectionEnd, e.key === Qt.Key_Backtab);
                    if (some) select(r.from, r.to);
                    e.accepted = true;
                } else if (e.key === Qt.Key_Tab && !e.modifiers) {
                    if (some) remove(selectionStart, selectionEnd);
                    insert(cursorPosition, sheet.indent);
                    e.accepted = true;
                } else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & ~(Qt.ShiftModifier | Qt.KeypadModifier))) {
                    // The next line begins where this one did. One step, so one undo takes it back.
                    const lead = sheet.leading(selectionStart);
                    sheet.replace(selectionStart, selectionEnd, "\n" + lead);
                    e.accepted = true;
                } else if (e.key === Qt.Key_Escape) { deselect(); e.accepted = false; }
                else if (e.key === Qt.Key_PageUp || e.key === Qt.Key_PageDown) {
                    const down = e.key === Qt.Key_PageDown, r = cursorRectangle;
                    const at = positionAt(r.x, r.y + r.height / 2 + (down ? 1 : -1) * (flick.height - 40));
                    if (e.modifiers & Qt.ShiftModifier) moveCursorSelection(at); else cursorPosition = at;
                    e.accepted = true;
                }
            }
            FontMetrics { id: metrics; font: edit.font }
        }
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: e => {
                if (e.modifiers & Qt.ControlModifier) { page.zoomed(e.angleDelta.y > 0 ? 1 : -1); return; }
                const dy = e.pixelDelta.y || e.angleDelta.y * 0.6, dx = e.pixelDelta.x || e.angleDelta.x * 0.6;
                flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY - (e.modifiers & Qt.ShiftModifier ? 0 : dy)));
                flick.contentX = Math.max(0, Math.min(flick.contentWidth - flick.width, flick.contentX - dx - (e.modifiers & Qt.ShiftModifier ? dy : 0)));
            }
        }
        // Dragging to select past the edge keeps going.
        Timer {
            interval: 30
            repeat: true
            running: edit.activeFocus && drag.active
            onTriggered: { const y = drag.centroid.position.y; if (y < 0) flick.contentY = Math.max(0, flick.contentY + y * 0.3); else if (y > flick.height) flick.contentY = Math.min(flick.contentHeight - flick.height, flick.contentY + (y - flick.height) * 0.3); }
        }
    }
    PointHandler { id: drag; parent: flick; acceptedButtons: Qt.LeftButton }
    MouseArea {
        anchors.fill: flick
        acceptedButtons: Qt.RightButton
        onPressed: m => {
            const p = mapToItem(edit, m.x, m.y), at = edit.positionAt(p.x, p.y);
            if (at < edit.selectionStart || at > edit.selectionEnd || !page.chosen) edit.cursorPosition = at;
            page.take();
            const q = mapToItem(menu, m.x, m.y), some = page.chosen > 0, items = [];
            if (some) items.push(["cut", "Cut", () => edit.cut()], ["copy", "Copy", () => edit.copy()]);
            if (edit.canPaste) items.push(["paste", "Paste", () => edit.paste()]);
            if (edit.canUndo) items.push(["undo", "Undo", () => edit.undo()]);
            items.push(["list", "Choose everything", () => edit.selectAll()]);
            menu.open(q.x, q.y, items);
        }
    }
    Rectangle {
        // Where in the text this is
        readonly property real ratio: flick.height / Math.max(1, flick.contentHeight)
        visible: ratio < 0.99
        anchors { right: parent.right; rightMargin: 3 }
        width: 9
        radius: 4.5
        height: Math.max(36, (flick.height - 8) * ratio)
        y: flick.y + 4 + (flick.height - 8 - height) * (flick.contentY / Math.max(1, flick.contentHeight - flick.height))
        color: bar.pressed || bar.containsMouse ? Theme.a : Theme.line
        MouseArea {
            id: bar
            anchors { fill: parent; leftMargin: -5; rightMargin: -3 }
            hoverEnabled: true
            property real grab
            onPressed: m => grab = m.y
            onPositionChanged: m => { if (!pressed) return; const y = mapToItem(page, 0, m.y).y - grab - flick.y - 4; flick.contentY = Math.max(0, Math.min(1, y / (flick.height - 8 - parent.height))) * (flick.contentHeight - flick.height); }
        }
    }
    CardMenu { id: menu; onClosed: page.take() }
}
