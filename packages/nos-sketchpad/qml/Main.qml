import QtQuick
import Nos.Core
import Sketching

Window {
    id: win
    required property string appName
    required property var startWith
    width: 1120
    height: 740
    minimumWidth: 720
    minimumHeight: 520
    visible: true
    color: Theme.bg
    title: sheet.name + (sheet.modified ? " •" : "") + " - " + appName

    readonly property var colors: ["#26282e", "#7a7f8c", "#ffffff", "#e8473c", "#ff8a3d", "#ffc833", "#8fd15b", "#2fa86b",
                                   "#5fd0c0", "#3d8bfd", "#2b4fb8", "#a98bff", "#ff7ab6", "#9a5b34", "#f2d3b1", "#c9ced8"]
    readonly property var sizes: [3, 8, 16, 32]
    readonly property var tools: [["pen", "pen", "Pen", "P"], ["brush", "brush", "Marker", "M"], ["eraser", "erase", "Eraser", "E"], ["fill", "bucket", "Fill", "F"],
                                  ["stroke", "stroke", "Line", "L"], ["box", "box", "Box", "B"], ["ring", "ring", "Circle", "C"]]
    property var then: null      // what to do once the question about saving is answered

    // Saving first is offered only when there is something to lose.
    function careful(next) { if (sheet.modified && !sheet.blank) { then = next; ask.visible = true; Sound.play("open"); } else next(); }
    function fresh() { careful(() => { sheet.fresh(); Sound.play("open"); }); }
    function open() { careful(() => picker.openFile(sheet.pictures(), "Open a picture")); }
    function save(next) {
        if (!sheet.path) { saveAs(next); return; }
        const wrong = sheet.save(sheet.path);
        if (wrong) { Sound.play("oops"); toast.say(wrong); return; }
        Sound.play("tap");
        if (next) next(); else toast.say("Saved");
    }
    function printIt() {
        const f = Printers.scratch("png");
        if (sheet.copyTo(f)) printer.printFile(f, sheet.path ? sheet.name : "Drawing", true); else { Sound.play("oops"); toast.say("It couldn't be sent to the printer."); }
    }
    function saveAs(next) { then = next ?? null; picker.saveFile(sheet.pictures(), sheet.suggestedName(), "Save drawing", "png"); }
    function openPath(path) {
        const wrong = sheet.open(path);
        if (wrong) { Sound.play("oops"); toast.say(wrong); } else Sound.play("open");
    }

    Component.onCompleted: {
        if (startWith.length) openPath(startWith[0]);
        else if (sheet.recover()) toast.say("Your drawing is back.");
    }

    component Cut: Shortcut { enabled: !picker.visible && !ask.visible }
    Cut { sequence: "Ctrl+Z"; onActivated: sheet.undo() }
    Cut { sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]; onActivated: sheet.redo() }
    Cut { sequence: "Ctrl+N"; onActivated: win.fresh() }
    Cut { sequence: "Ctrl+O"; onActivated: win.open() }
    Cut { sequence: "Ctrl+S"; onActivated: win.save() }
    Cut { sequence: "Ctrl+P"; onActivated: win.printIt() }
    Cut { sequence: "Ctrl+Shift+S"; onActivated: win.saveAs() }
    Cut { sequence: "]"; onActivated: sheet.size = sheet.size + Math.max(1, Math.round(sheet.size / 5)) }
    Cut { sequence: "["; onActivated: sheet.size = sheet.size - Math.max(1, Math.round(sheet.size / 5)) }
    Repeater {
        model: win.tools
        Item { required property var modelData; Cut { sequence: modelData[3]; onActivated: { sheet.tool = modelData[0]; Sound.play("tap"); } } }
    }

    // ---------- top
    Rectangle {
        id: top
        width: parent.width
        height: 62
        color: Theme.card
        Row {
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 8
            Rectangle { width: 40; height: 40; radius: 13; color: "#ffa9bd"; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "brush" } }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: 200
                Label { width: parent.width; elide: Text.ElideRight; text: sheet.name; font.pixelSize: 16; font.weight: Font.Black }
                Label { text: sheet.modified ? "Not saved yet" : sheet.path ? "Saved" : "Draw anything"; color: Theme.soft; font.pixelSize: 13 }
            }
        }
        Row {
            anchors.centerIn: parent
            spacing: 8
            GlyphButton { glyph: "undo"; label: "Undo"; enabled: sheet.canUndo; opacity: enabled ? 1 : 0.4; onClicked: { sheet.undo(); Sound.play("tap"); } }
            GlyphButton { glyph: "redo"; label: "Redo"; enabled: sheet.canRedo; opacity: enabled ? 1 : 0.4; onClicked: { sheet.redo(); Sound.play("tap"); } }
        }
        Row {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 8
            GlyphButton { glyph: "plus"; label: "New drawing"; onClicked: win.fresh() }
            GlyphButton { glyph: "files"; label: "Open a picture"; onClicked: win.open() }
            GlyphButton { glyph: "print"; label: "Print"; onClicked: win.printIt() }
            PillButton { glyph: "download"; text: "Save"; strong: sheet.modified; onClicked: win.save() }
        }
    }

    // ---------- tools
    Rectangle {
        id: side
        anchors { top: top.bottom; bottom: bottom.top; left: parent.left; margins: 14 }
        width: 64
        radius: Theme.r
        color: Theme.card
        Column {
            anchors.centerIn: parent
            spacing: 6
            Repeater {
                model: win.tools
                GlyphButton {
                    required property var modelData
                    glyph: modelData[1]
                    label: modelData[2] + "  (" + modelData[3] + ")"
                    on: sheet.tool === modelData[0]
                    onClicked: { sheet.tool = modelData[0]; Sound.play("tap"); }
                }
            }
        }
    }

    // ---------- the paper
    Item {
        anchors { top: top.bottom; bottom: bottom.top; left: side.right; right: parent.right; margins: 14 }
        Sheet {
            id: sheet
            anchors.fill: parent
        }
    }

    // ---------- colors and sizes
    Rectangle {
        id: bottom
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; margins: 14 }
        height: 64
        radius: Theme.r
        color: Theme.card
        Row {
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 6
            Repeater {
                model: win.colors
                Press {
                    id: dot
                    required property string modelData
                    readonly property bool here: Qt.colorEqual(sheet.color, modelData)
                    width: 34; height: 34
                    Accessible.name: "Color " + modelData
                    onClicked: { sheet.color = modelData; if (sheet.tool === "eraser") sheet.tool = "pen"; Sound.play("tap"); }
                    Rectangle {
                        anchors.centerIn: parent
                        width: dot.here ? 34 : 28; height: width; radius: width / 2
                        color: dot.modelData
                        border.width: dot.here ? 4 : 1
                        border.color: dot.here ? Theme.ink : Qt.rgba(0, 0, 0, 0.15)
                        Behavior on width { NumberAnimation { duration: Theme.fast } }
                    }
                }
            }
        }
        Row {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 6
            Repeater {
                model: win.sizes
                Press {
                    id: pick
                    required property int modelData
                    readonly property bool here: sheet.size === modelData
                    width: 44; height: 44
                    Accessible.name: "Size " + modelData
                    onClicked: { sheet.size = modelData; Sound.play("tap"); }
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: pick.here ? Theme.well : "transparent"; border.width: pick.here ? 3 : 0; border.color: Theme.ink }
                    Rectangle { anchors.centerIn: parent; width: Math.min(30, 4 + pick.modelData * 0.8); height: width; radius: width / 2; color: Theme.ink }
                }
            }
        }
    }

    FileSheet {
        id: picker
        endings: ["png", "jpg", "jpeg", "webp", "bmp"]
        onPicked: path => {
            if (!saving) { win.openPath(path); return; }
            const wrong = sheet.save(path);
            if (wrong) { Sound.play("oops"); toast.say(wrong); return; }
            Sound.play("tap");
            const next = win.then; win.then = null;
            if (next) next(); else toast.say("Saved");
        }
    }

    // ---------- save first?
    Rectangle {
        id: ask
        anchors.fill: parent
        visible: false
        color: Qt.rgba(0, 0, 0, 0.35)
        MouseArea { anchors.fill: parent }
        Rectangle {
            anchors.centerIn: parent
            width: 440
            height: inner.height + 56
            radius: Theme.r * 2
            color: Theme.card
            Column {
                id: inner
                anchors.centerIn: parent
                width: parent.width - 56
                spacing: 18
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Save this drawing first?"; font.pixelSize: 20; font.weight: Font.Black }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: "If you don't, it's gone."; color: Theme.soft }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    PillButton { text: "Save"; strong: true; onClicked: { ask.visible = false; const n = win.then; win.then = null; win.save(n); } }
                    PillButton { text: "Don't save"; onClicked: { ask.visible = false; const n = win.then; win.then = null; if (n) n(); } }
                    PillButton { text: "Cancel"; onClicked: { ask.visible = false; win.then = null; Sound.play("close"); } }
                }
            }
        }
    }

    Toast { id: toast }
    PrintSheet { id: printer; onFinished: (ok, message) => toast.say(message) }
}
