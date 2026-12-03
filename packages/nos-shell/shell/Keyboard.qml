import QtQuick
import Quickshell
import Quickshell.Wayland
import Nos.Core

// The on-screen keyboard. Made for a controller first: the d-pad moves between keys, A presses, B deletes a letter
// (or closes it when there is nothing to delete), R is space and L is shift. A mouse, touch or a real keyboard work too.
// What you write shows on its own line; Done types it into the window underneath (through nos-padnav),
// and the Enter key types it and presses Enter after it.
PanelWindow {
    id: kb
    screen: Ui.screen
    visible: Ui.keysOpen
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nos-keyboard"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { bottom: true; left: true; right: true }
    implicitHeight: board.height + 28
    color: "transparent"

    property string text: ""
    property bool hidden: false        // for passwords: show dots instead
    property int page: 0               // 0 letters, 1 numbers, 2 more symbols
    property int shift: 0              // 0 off, 1 for the next letter, 2 caps lock

    readonly property var pages: [
        [["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
         ["a", "s", "d", "f", "g", "h", "j", "k", "l", "'"],
         [{ k: "shift", w: 1.5 }, "z", "x", "c", "v", "b", "n", "m", { k: "back", w: 1.5 }],
         [{ k: "page1", w: 1.5 }, ",", { k: "space", w: 5 }, ".", { k: "enter", w: 1.5 }]],
        [["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
         ["@", "#", "$", "%", "&", "-", "+", "(", ")", "/"],
         [{ k: "page2", w: 1.5 }, "*", "\"", ":", ";", "!", "?", "_", { k: "back", w: 1.5 }],
         [{ k: "page0", w: 1.5 }, ",", { k: "space", w: 5 }, ".", { k: "enter", w: 1.5 }]],
        [["~", "`", "|", "\\", "<", ">", "[", "]", "{", "}"],
         ["^", "="],
         [{ k: "page1", w: 1.5 }, { k: "back", w: 1.5 }],
         [{ k: "page0", w: 1.5 }, ",", { k: "space", w: 5 }, ".", { k: "enter", w: 1.5 }]]
    ]
    function keyOf(spec) { return typeof spec === "string" ? spec : spec.k; }
    function widthOf(spec) { return typeof spec === "string" ? 1 : spec.w; }
    function show(k) {
        if (k === "shift") return "⇧";
        if (k === "back") return "⌫";
        if (k === "space") return "space";
        if (k === "enter") return "Enter";
        if (k === "page0") return "abc";
        if (k === "page1") return "123";
        if (k === "page2") return "#+=";
        return shift > 0 ? k.toUpperCase() : k;
    }

    onVisibleChanged: {
        if (visible) { text = ""; hidden = false; page = 0; shift = 0; Qt.callLater(() => keyAt(1, 0)?.forceActiveFocus()); }
    }

    function press(k) {
        Sfx.play("tick");
        if (k === "shift") shift = (shift + 1) % 3;
        else if (k === "back") text = text.slice(0, -1);
        else if (k === "space") type(" ");
        else if (k === "enter") finish(true);
        else if (k.startsWith("page")) { page = Number(k.slice(4)); Qt.callLater(() => keyAt(row(), 0)?.forceActiveFocus()); }
        else type(shift > 0 ? k.toUpperCase() : k);
    }
    function type(s) {
        text += s;
        if (shift === 1) shift = 0;
    }
    // Close, and type what was written into the window underneath.
    function finish(enter) {
        const t = text;
        Ui.keysOpen = false;
        Sfx.play("tap");
        if (t !== "" || enter)
            Quickshell.execDetached(["busctl", "--user", "call", "org.nos.PadNav", "/PadNav", "org.nos.PadNav", "Type", "sb", t, enter ? "true" : "false"]);
    }
    function cancel() { Ui.keysOpen = false; Sfx.play("close"); }

    // Keys by row and column; row 0 is the line with the text and Done.
    function keyAt(r, c) { return r === 0 ? (c === 0 ? hide : done) : rows.itemAt(r - 1)?.keys.itemAt(c) ?? null; }
    function row() {
        for (let r = 1; r <= 4; r++) for (let c = 0; c < 12; c++) if (keyAt(r, c)?.activeFocus) return r;
        return hide.activeFocus || done.activeFocus ? 0 : 1;
    }
    function move(dx, dy) {
        let r = -1, c = -1;
        for (let i = 0; i <= 4 && r < 0; i++) for (let j = 0; j < 12; j++) if (keyAt(i, j)?.activeFocus) { r = i; c = j; break; }
        if (r < 0) { keyAt(1, 0)?.forceActiveFocus(); return; }
        let next = null;
        if (dx) next = keyAt(r, c + dx);
        else if (r + dy >= 0 && r + dy <= 4) {
            const cur = keyAt(r, c), mid = cur.mapToItem(board, cur.width / 2, 0).x;
            let best = 1e9;
            for (let j = 0; j < 12; j++) {
                const k = keyAt(r + dy, j);
                if (!k) continue;
                const d = Math.abs(k.mapToItem(board, k.width / 2, 0).x - mid);
                if (d < best) { best = d; next = k; }
            }
        }
        if (next) { next.forceActiveFocus(); Sfx.play("tick"); } else Sfx.play("wall");
    }

    component Key: Press {
        id: key
        property string label
        property bool strong: false
        arrows: false
        quiet: true
        // Shoulder buttons arrive as Tab and Shift+Tab; caught here, before they move the focus.
        Keys.onTabPressed: kb.press("space")
        Keys.onBacktabPressed: kb.press("shift")
        lift: 1.06
        ringRadius: Theme.rSmall
        Accessible.name: label
        Rectangle {
            anchors.fill: parent
            radius: Theme.rSmall
            color: key.strong ? Theme.a : key.hovered ? Theme.well : Theme.card
            Label {
                anchors.centerIn: parent
                text: key.label
                font.pixelSize: key.label.length > 1 ? 17 : 24
                font.weight: Font.ExtraBold
                color: key.strong ? Theme.onColor : Theme.ink
            }
        }
    }

    Rectangle {
        id: board
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        readonly property real unit: Math.min(84, (kb.width - 60) / 10.6)
        width: unit * 10 + 9 * 8 + 32
        height: lines.height + 32
        radius: Theme.rLarge
        color: Theme.bg
        border.width: 2
        border.color: Theme.line

        Keys.onUpPressed: kb.move(0, -1)
        Keys.onDownPressed: kb.move(0, 1)
        Keys.onLeftPressed: kb.move(-1, 0)
        Keys.onRightPressed: kb.move(1, 0)
        Keys.onEscapePressed: { if (kb.text === "") kb.cancel(); else { kb.text = kb.text.slice(0, -1); Sfx.play("tick"); } }
        Keys.onTabPressed: kb.press("space")
        Keys.onBacktabPressed: kb.press("shift")
        // A real keyboard types straight in.
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Backspace) { kb.text = kb.text.slice(0, -1); e.accepted = true; }
            else if (e.text.length === 1 && e.text >= " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) { kb.type(e.text); e.accepted = true; }
        }

        Column {
            id: lines
            x: 16; y: 16
            spacing: 8
            Row {
                spacing: 8
                Rectangle {
                    width: board.width - 32 - 8 * 2 - hide.width - done.width
                    height: 56
                    radius: Theme.rSmall
                    color: Theme.card
                    clip: true
                    Label {
                        id: written
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.min(16, parent.width - 16 - width)
                        text: kb.hidden ? "•".repeat(kb.text.length) : kb.text
                        font.pixelSize: 22
                        font.weight: Font.Bold
                    }
                    Rectangle {   // where the next letter goes
                        x: written.x + written.width + 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3; height: 28; radius: 1.5
                        color: Theme.a
                        SequentialAnimation on opacity { loops: Animation.Infinite; running: kb.visible
                            NumberAnimation { to: 0; duration: 500 } NumberAnimation { to: 1; duration: 500 } }
                    }
                    Label {
                        visible: kb.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        x: 24
                        color: Theme.soft
                        text: "Type here, then Done puts it where you were"
                    }
                }
                Key { id: hide; width: board.unit * 1.5; height: 56; label: kb.hidden ? "Show" : "Hide"; onClicked: { kb.hidden = !kb.hidden; Sfx.play("tick"); } }
                Key { id: done; width: board.unit * 1.5; height: 56; label: "Done"; strong: true; onClicked: kb.finish(false) }
            }
            Repeater {
                id: rows
                model: kb.pages[kb.page]
                Row {
                    required property var modelData
                    property alias keys: keyRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Repeater {
                        id: keyRow
                        model: parent.modelData
                        Key {
                            required property var modelData
                            readonly property string k: kb.keyOf(modelData)
                            width: board.unit * kb.widthOf(modelData) + 8 * (kb.widthOf(modelData) - 1)
                            height: board.unit * 0.8
                            label: kb.show(k)
                            strong: (k === "shift" && kb.shift > 0) || k === "enter"
                            onClicked: kb.press(k)
                        }
                    }
                }
            }
        }
    }
}
