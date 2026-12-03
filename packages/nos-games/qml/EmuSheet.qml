import QtQuick
import Nos.Core
import Shelf

// One emulator's launch options, as switches, choices, sliders and boxes instead of a typed command.
// Each is saved as it changes and used every time the emulator opens from here.
Rectangle {
    id: sheet
    property var emu: ({ id: "", name: "", art: "" })
    property var opts: []
    property var vals: ({})
    property int tick: 0                       // the command shown below follows every change
    property string picking                    // the option a file is being picked for
    signal toast(string text)
    anchors.fill: parent
    visible: false
    color: Qt.rgba(0, 0, 0, 0.35)
    z: 35

    function open(e) {
        emu = e;
        opts = Library.options(e.id);
        const v = {};
        for (const o of opts) if (o.value !== undefined && o.value !== null) v[o.k] = o.value;
        vals = v;
        tick++;
        flick.contentY = 0;
        visible = true;
        Sound.play("open");
    }
    function set(k, v) {
        const copy = Object.assign({}, vals);
        if (v === null || v === undefined || v === "" || v === false) delete copy[k]; else copy[k] = v;
        vals = copy;
        Library.setOption(emu.id, k, v === undefined ? null : v);
        tick++;
    }
    function base(p) { return p ? p.split("/").pop() : ""; }

    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: { sheet.visible = false; Sound.play("close"); } }
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 760)
        height: parent.height - 50
        radius: Theme.rLarge
        color: Theme.card
        MouseArea { anchors.fill: parent; hoverEnabled: true }

        Row {
            id: head
            x: 26; y: 22
            spacing: 14
            Image { width: 48; height: 48; sourceSize: Qt.size(96, 96); source: sheet.emu.art }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Label { text: sheet.emu.name; font.pixelSize: 20; font.weight: Font.Black }
                Label { text: "Launch options"; color: Theme.soft; font.pixelSize: 14 }
            }
        }
        GlyphButton { anchors { right: parent.right; top: parent.top; margins: 18 } glyph: "x"; label: "Close"; onClicked: { sheet.visible = false; Sound.play("close"); } }
        Flow {
            id: actions
            anchors { left: parent.left; right: parent.right; top: head.bottom; margins: 26; topMargin: 16 }
            spacing: 8
            PillButton { glyph: "play"; text: "Open it"; strong: true; onClicked: { const r = Library.playWith(sheet.emu.id, ""); if (r) sheet.toast(r); else { Sound.play("open"); sheet.visible = false; } } }
            PillButton { glyph: "files"; text: "Play a game file"; onClicked: { sheet.picking = "_play"; files.endings = []; files.openFile(Library.home(), "Play a game with " + sheet.emu.name); } }
            PillButton { glyph: "plus"; text: "Add a game file"; onClicked: { sheet.picking = "_add"; files.endings = []; files.openFile(Library.home(), "A game for " + sheet.emu.name); } }
            PillButton { glyph: "undo"; text: "Back to how it was"; onClicked: { Library.resetOptions(sheet.emu.id); sheet.open(sheet.emu); } }
        }

        Flickable {
            id: flick
            anchors { left: parent.left; right: parent.right; top: actions.bottom; bottom: shown.top; margins: 26; topMargin: 14; bottomMargin: 10 }
            clip: true
            contentHeight: list.height
            Column {
                id: list
                width: flick.width
                spacing: 14
                Label { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: Library.note(sheet.emu.id) + (sheet.visible ? "" : "") }
                Repeater {
                    model: sheet.opts
                    Column {
                        id: opt
                        required property var modelData
                        readonly property var o: modelData
                        readonly property var v: sheet.vals[o.k]
                        width: list.width
                        spacing: 6

                        // On or off.
                        SwitchRow { visible: opt.o.t === "switch"; text: opt.o.l; hint: opt.o.h ?? ""; on: !!opt.v; onToggled: on => sheet.set(opt.o.k, on) }

                        // Everything else has its name above it.
                        Label { visible: opt.o.t !== "switch"; text: opt.o.l; font.pixelSize: 15 }
                        Label { visible: opt.o.t !== "switch" && (opt.o.h ?? "") !== ""; width: parent.width; wrapMode: Text.Wrap; text: opt.o.h ?? ""; color: Theme.soft; font.pixelSize: 13 }

                        // One of several.
                        Flow {
                            visible: opt.o.t === "choice"
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: opt.o.t === "choice" ? opt.o.v : []
                                Press {
                                    id: pill
                                    required property var modelData
                                    required property int index
                                    readonly property bool chosen: (opt.v ?? opt.o.v[0][0]) === modelData[0]
                                    width: pillText.width + 26
                                    height: 34
                                    ringRadius: 17
                                    Rectangle { anchors.fill: parent; radius: 17; color: pill.chosen ? Theme.a : Theme.well }
                                    Label { id: pillText; anchors.centerIn: parent; text: pill.modelData[0]; color: pill.chosen ? Theme.onColor : Theme.ink; font.pixelSize: 14 }
                                    onClicked: { Sound.play("tap"); sheet.set(opt.o.k, pill.index === 0 ? null : pill.modelData[0]); }
                                }
                            }
                        }

                        // A number.
                        Row {
                            visible: opt.o.t === "number"
                            width: parent.width
                            spacing: 12
                            readonly property real span: (opt.o.max ?? 1) - (opt.o.min ?? 0)
                            SlideBar {
                                id: slide
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - amount.width - unset.width - 24
                                name: opt.o.l
                                step: parent.span > 0 ? (opt.o.step ?? 1) / parent.span : 0.05
                                value: opt.v === undefined || parent.span <= 0 ? 0 : (opt.v - opt.o.min) / parent.span
                                onMoved: f => {
                                    const s = opt.o.step ?? 1;
                                    const n = opt.o.min + Math.round(f * parent.span / s) * s;
                                    sheet.set(opt.o.k, Math.round(n * 10) / 10);
                                }
                            }
                            Label {
                                id: amount
                                anchors.verticalCenter: parent.verticalCenter
                                width: 130
                                text: opt.v === undefined ? "As the emulator has it" : String(opt.v)
                                color: opt.v === undefined ? Theme.soft : Theme.ink
                                font.pixelSize: 14
                            }
                            PillButton { id: unset; anchors.verticalCenter: parent.verticalCenter; text: "Clear"; enabled: opt.v !== undefined; onClicked: sheet.set(opt.o.k, null) }
                        }

                        // Words, or a folder's path.
                        FieldBox {
                            visible: opt.o.t === "text" || opt.o.t === "folder"
                            width: parent.width
                            color: Theme.well
                            hint: opt.o.t === "folder" ? "The folder's full path" : (opt.o.many ? "Several: put ; between them" : "")
                            Component.onCompleted: text = opt.v ?? ""
                            onEdited: sheet.set(opt.o.k, text)
                        }

                        // A file.
                        Row {
                            visible: opt.o.t === "file"
                            spacing: 8
                            PillButton {
                                glyph: "files"
                                text: opt.v ? sheet.base(opt.v) : "Pick a file"
                                onClicked: { sheet.picking = opt.o.k; files.endings = opt.o.ends ?? []; files.openFile(opt.v ? opt.v.substring(0, opt.v.lastIndexOf("/")) : Library.home(), opt.o.l); }
                            }
                            PillButton { visible: !!opt.v; text: "Clear"; onClicked: sheet.set(opt.o.k, null) }
                        }
                    }
                }
            }
        }

        // What actually runs, for anyone who wants to see it.
        Rectangle {
            id: shown
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 26 }
            height: words.height + 24
            radius: Theme.r
            color: Theme.well
            Column {
                id: words
                x: 12; y: 12
                width: parent.width - 24
                spacing: 4
                Label { text: "What runs"; color: Theme.soft; font.pixelSize: 12 }
                Text {
                    width: parent.width; wrapMode: Text.WrapAnywhere; color: Theme.ink; font.family: "monospace"; font.pixelSize: 12
                    text: sheet.tick >= 0 && sheet.visible ? Library.preview(sheet.emu.id, Library.home() + "/Games/game-file") : ""
                }
            }
        }
    }

    FileSheet {
        id: files
        onPicked: path => {
            if (sheet.picking === "_play") {
                const r = Library.playWith(sheet.emu.id, path);
                if (r) sheet.toast(r); else { Sound.play("open"); sheet.visible = false; }
            } else if (sheet.picking === "_add") {
                if (Library.addWith(path, sheet.emu.id) !== "") { sheet.toast("Added. It's with your games now."); sheet.visible = false; }
            } else sheet.set(sheet.picking, path);
        }
    }
}
