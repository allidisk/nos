import QtQuick
import Quickshell
import Quickshell.Wayland
import Nos.Core

PanelWindow {
    id: home
    screen: Ui.screen
    visible: Ui.homeOpen
    WlrLayershell.layer: Ui.overGame ? WlrLayer.Overlay : WlrLayer.Top   // above a full-screen game too
    WlrLayershell.namespace: "nos-home"
    WlrLayershell.keyboardFocus: Ui.homeOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    anchors { top: true; bottom: true; left: true; right: true }
    color: Theme.bg

    property string query: ""
    readonly property var shown: {
        const q = query.trim().toLowerCase();
        const ids = Apps.all.map(e => e.id);
        return q === "" ? ids : ids.filter(id => (Apps.nameOf(id) + " " + Apps.textOf(id) + " " + (Apps.entry(id)?.keywords ?? "")).toLowerCase().includes(q));
    }
    property string hint: ""

    onVisibleChanged: if (visible) { query = ""; box.text = ""; hint = ""; intro.restart(); Qt.callLater(focusFirst); } else Ui.overGame = false
    onShownChanged: if (visible && query !== "") Qt.callLater(() => { mosaic.contentX = 0; })

    function focusFirst() { const t = tiles.itemAt(0); if (t) t.forceActiveFocus(); else box.forceActiveFocus(); }
    function open(id) { Ui.homeOpen = false; Apps.launch(id); }

    // Nearest tile in a direction.
    function move(dx, dy) {
        let cur = null;
        for (let i = 0; i < tiles.count; i++) if (tiles.itemAt(i)?.activeFocus) cur = tiles.itemAt(i);
        if (!cur) { focusFirst(); return; }
        const cx = cur.x + cur.width / 2, cy = cur.y + cur.height / 2;
        let best = null, score = 1e9;
        for (let i = 0; i < tiles.count; i++) {
            const t = tiles.itemAt(i);
            if (!t || t === cur) continue;
            const ex = t.x + t.width / 2 - cx, ey = t.y + t.height / 2 - cy;
            const along = ex * dx + ey * dy, side = Math.abs(ex * dy) + Math.abs(ey * dx);
            if (along > 4 && along + side * 2 < score) { score = along + side * 2; best = t; }
        }
        if (best) { best.forceActiveFocus(); Sfx.play("tick"); mosaic.reveal(best); }
        else { Sfx.play("wall"); if (dy < 0) box.forceActiveFocus(); }
    }

    Item {
        id: page
        anchors.fill: parent
        anchors.margins: 44
        focus: true
        Keys.onEscapePressed: Ui.toggleHome()
        Keys.onLeftPressed: home.move(-1, 0)
        Keys.onRightPressed: home.move(1, 0)
        Keys.onUpPressed: home.move(0, -1)
        Keys.onDownPressed: home.move(0, 1)
        // Typing anywhere starts a search.
        Keys.onPressed: e => {
            if (!box.activeFocus && e.text.length === 1 && e.text > " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                box.forceActiveFocus();
                box.insert(box.length, e.text);
                e.accepted = true;
            }
        }
        ParallelAnimation {
            id: intro
            NumberAnimation { target: page; property: "opacity"; from: Theme.med ? 0 : 1; to: 1; duration: Theme.med }
            NumberAnimation { target: page; property: "anchors.topMargin"; from: Theme.med ? 90 : 44; to: 44; duration: Theme.med; easing.type: Theme.out }
        }

        Column {
            id: head
            Label { text: "Hi, " + Settings.name; font.pixelSize: 34; font.weight: Font.Black }
            Label { text: home.hint || " "; color: Theme.soft; width: page.width - 340 }
        }
        Rectangle {
            anchors.right: parent.right
            width: 280
            height: 48
            radius: 24
            color: Theme.card
            border.width: box.activeFocus ? 4 : 0
            border.color: Theme.a
            Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; name: "search"; color: Theme.soft }
            TextInput {
                id: box
                anchors.fill: parent
                anchors.leftMargin: 46
                anchors.rightMargin: 16
                verticalAlignment: Text.AlignVCenter
                color: Theme.ink
                selectionColor: Theme.a
                font.family: Theme.font
                font.pixelSize: 16
                font.weight: Font.Bold
                clip: true
                Accessible.name: "Search"
                onTextChanged: home.query = text
                onAccepted: if (home.shown.length) home.open(home.shown[0])
                Keys.onDownPressed: home.focusFirst()
                Label { visible: !box.text; anchors.verticalCenter: parent.verticalCenter; color: Theme.soft; text: "Search" }
            }
        }

        Flickable {
            id: mosaic
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: hints.top; topMargin: 10; bottomMargin: 10 }
            anchors.leftMargin: -16
            anchors.rightMargin: -44
            clip: true
            readonly property int gap: 18
            readonly property int cell: Math.max(110, Math.min(200, (height - gap * 3 - 20) / 2))
            contentWidth: layout.width + 32
            contentHeight: height
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.DragOverBounds
            Behavior on contentX { enabled: !mosaic.moving; NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
            function reveal(t) {
                const l = t.x - 30, r = t.x + t.width + 60;
                if (l < contentX) contentX = Math.max(0, l);
                else if (r > contentX + width) contentX = Math.min(Math.max(0, contentWidth - width), r - width);
            }
            WheelHandler { onWheel: e => mosaic.contentX = Math.max(0, Math.min(Math.max(0, mosaic.contentWidth - mosaic.width), mosaic.contentX - e.angleDelta.y)) }

            Item {
                id: layout
                // Two rows; pinned apps are double width. Each tile goes in the shorter row.
                readonly property var spots: {
                    const at = [0, 0];
                    return home.shown.map(id => {
                        const w = Settings.pinned.includes(id) ? 2 : 1, row = at[1] < at[0] ? 1 : 0, col = at[row];
                        at[row] += w;
                        return { col: col, row: row, w: w };
                    });
                }
                readonly property int step: mosaic.cell + mosaic.gap
                width: spots.reduce((m, s) => Math.max(m, s.col + s.w), 0) * step
                height: mosaic.height
                Repeater {
                    id: tiles
                    model: home.shown
                    Press {
                        id: tile
                        arrows: false   // Home moves by where the tiles are
                        required property string modelData
                        required property int index
                        readonly property var spot: layout.spots[index] ?? { col: 0, row: 0, w: 1 }
                        x: 16 + spot.col * layout.step
                        y: (mosaic.height - 2 * mosaic.cell - mosaic.gap) / 2 + spot.row * layout.step
                        width: spot.w * layout.step - mosaic.gap
                        height: mosaic.cell
                        lift: 1.03
                        Accessible.name: Apps.nameOf(modelData)
                        onClicked: home.open(modelData)
                        onActiveFocusChanged: if (activeFocus) home.hint = Apps.textOf(modelData)
                        onHoveredChanged: if (hovered) home.hint = Apps.textOf(modelData)
                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.r
                            color: Apps.colorOf(tile.modelData)
                            clip: true
                            Label { x: 18; y: 14; width: parent.width - 30; text: Apps.nameOf(tile.modelData); color: Theme.onColor; font.pixelSize: 19; font.weight: Font.Black }
                            readonly property string glyph: Apps.glyphOf(tile.modelData)
                            Glyph { visible: parent.glyph !== ""; name: parent.glyph; anchors { right: parent.right; bottom: parent.bottom; margins: 14 } width: parent.height * 0.56; height: width }
                            Image { visible: parent.glyph === ""; source: visible ? Apps.iconOf(tile.modelData) : ""; anchors { right: parent.right; bottom: parent.bottom; margins: 14 } width: parent.height * 0.5; height: width; sourceSize: Qt.size(width * 2, height * 2) }
                        }
                    }
                }
            }
        }
        Label {
            visible: home.shown.length === 0
            anchors.centerIn: mosaic
            text: "Nothing called \"" + home.query + "\" here."
            font.pixelSize: 20
            color: Theme.soft
        }

        Row {
            id: hints
            anchors { right: parent.right; bottom: parent.bottom }
            spacing: 22
            Repeater {
                model: [["Arrows", "Move"], ["Enter", "Open"], ["Esc", "Back"]]
                Row {
                    required property var modelData
                    spacing: 8
                    Rectangle { width: k.width + 18; height: 24; radius: 8; color: Theme.ink; Label { id: k; anchors.centerIn: parent; color: Theme.card; font.pixelSize: 13; text: parent.parent.modelData[0] } }
                    Label { color: Theme.soft; text: parent.modelData[1]; height: 24; verticalAlignment: Text.AlignVCenter }
                }
            }
        }
    }
}
