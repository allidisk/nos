import QtQuick
import Nos.Core
import Photos

// Simple changes: crop and turn, looks, and light and color.
Item {
    id: page
    signal closed()
    signal saved(string path, string note)
    signal said(string text)
    property string tab: "look"
    property rect crop: Qt.rect(0, 0, 1, 1)
    property real shapeOf: 0           // width over height, 0 for any
    readonly property bool cropped: crop.x > 0.001 || crop.y > 0.001 || crop.width < 0.999 || crop.height < 0.999
    readonly property bool dirty: view.touched || cropped

    function begin(path) { view.reset(); view.path = ""; view.path = path; crop = Qt.rect(0, 0, 1, 1); shapeOf = 0; tab = "look"; sure.visible = false; forceActiveFocus(); }
    function leave() { if (dirty && !sure.visible) { sure.ask(); return; } closed(); }
    function whole() { crop = Qt.rect(0, 0, 1, 1); if (shapeOf > 0) fitShape(); }
    // The largest area of the chosen shape, in the middle.
    function fitShape() {
        const a = view.area, r = a.width / a.height;
        const w = shapeOf > r ? 1 : shapeOf / r, h = shapeOf > r ? r / shapeOf : 1;
        crop = Qt.rect((1 - w) / 2, (1 - h) / 2, w, h);
    }
    Keys.onEscapePressed: leave()
    Keys.onPressed: e => { if (e.key === Qt.Key_S && e.modifiers & Qt.ControlModifier && dirty) view.save(crop, false); }

    Rectangle { anchors.fill: parent; color: Theme.bg }
    Item {
        id: top
        width: parent.width
        height: 66
        GlyphButton { x: 14; anchors.verticalCenter: parent.verticalCenter; glyph: "x"; label: "Don't change it"; onClicked: page.leave() }
        Row {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 10
            PillButton { height: 42; text: "Start over"; enabled: page.dirty && !view.saving; onClicked: { view.reset(); page.shapeOf = 0; page.crop = Qt.rect(0, 0, 1, 1); Sound.play("close"); } }
            PillButton { height: 42; text: "Replace"; enabled: page.dirty && view.ready && !view.saving; onClicked: view.save(page.crop, true) }
            PillButton { height: 42; text: view.saving ? "Saving..." : "Save a copy"; strong: true; enabled: page.dirty && view.ready && !view.saving; onClicked: view.save(page.crop, false) }
        }
        Row {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -120
            visible: page.width > 860
            spacing: 4
            Label { text: "Hold the picture to see it before"; color: Theme.soft; font.pixelSize: 13; visible: page.dirty && page.tab !== "crop" }
        }
    }
    EditView {
        id: view
        anchors { left: parent.left; right: panel.left; top: top.bottom; bottom: parent.bottom; margins: 18; topMargin: 4 }
        onSaved: (path, error) => { if (path === "") page.said(error); else page.saved(path, error); }
        Label { visible: view.failed; anchors.centerIn: parent; text: "This picture can't be opened for changes."; color: Theme.soft }
        MouseArea { anchors.fill: parent; enabled: page.tab !== "crop"; onPressed: view.compare = true; onReleased: view.compare = false; onCanceled: view.compare = false }

        // The part that stays
        Item {
            id: frame
            visible: view.ready && (page.tab === "crop" || page.cropped)
            readonly property rect a: view.area
            x: a.x + page.crop.x * a.width
            y: a.y + page.crop.y * a.height
            width: page.crop.width * a.width
            height: page.crop.height * a.height
            readonly property color dim: page.tab === "crop" ? "#99101114" : Theme.bg
            Rectangle { x: frame.a.x - frame.x; y: frame.a.y - frame.y; width: frame.a.width; height: frame.y - frame.a.y; color: frame.dim }
            Rectangle { x: frame.a.x - frame.x; y: frame.height; width: frame.a.width; height: frame.a.y + frame.a.height - frame.y - frame.height; color: frame.dim }
            Rectangle { x: frame.a.x - frame.x; width: frame.x - frame.a.x; height: frame.height; color: frame.dim }
            Rectangle { x: frame.width; width: frame.a.x + frame.a.width - frame.x - frame.width; height: frame.height; color: frame.dim }
            Item {
                anchors.fill: parent
                visible: page.tab === "crop"
                Rectangle { anchors.fill: parent; color: "transparent"; border.width: 3; border.color: Theme.a }
                Repeater { model: 2; Rectangle { required property int index; x: parent.width * (index + 1) / 3; width: 1; height: parent.height; color: "#88ffffff" } }
                Repeater { model: 2; Rectangle { required property int index; y: parent.height * (index + 1) / 3; height: 1; width: parent.width; color: "#88ffffff" } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.SizeAllCursor
                    property point from
                    property rect was
                    onPressed: m => { from = mapToItem(view, m.x, m.y); was = page.crop; }
                    onPositionChanged: m => {
                        const p = mapToItem(view, m.x, m.y);
                        page.crop = Qt.rect(Math.max(0, Math.min(1 - was.width, was.x + (p.x - from.x) / frame.a.width)), Math.max(0, Math.min(1 - was.height, was.y + (p.y - from.y) / frame.a.height)), was.width, was.height);
                    }
                }
                Repeater {
                    // Corners, then edges: which sides each one moves.
                    model: [[-1, -1], [1, -1], [-1, 1], [1, 1], [0, -1], [0, 1], [-1, 0], [1, 0]]
                    Item {
                        id: grip
                        required property var modelData
                        readonly property int dx: modelData[0]
                        readonly property int dy: modelData[1]
                        readonly property bool corner: dx !== 0 && dy !== 0
                        visible: corner || page.shapeOf === 0
                        x: parent.width * (dx + 1) / 2 - width / 2
                        y: parent.height * (dy + 1) / 2 - height / 2
                        width: 36
                        height: 36
                        Rectangle { anchors.centerIn: parent; width: grip.corner ? 22 : grip.dx ? 10 : 30; height: grip.corner ? 22 : grip.dx ? 30 : 10; radius: 11; color: "#ffffff"; border.width: 4; border.color: Theme.a }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: !grip.corner ? (grip.dx ? Qt.SizeHorCursor : Qt.SizeVerCursor) : grip.dx === grip.dy ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                            property rect was
                            onPressed: was = page.crop
                            onPositionChanged: m => {
                                const p = mapToItem(view, m.x, m.y), a = frame.a, min = 0.06;
                                const u = Math.max(0, Math.min(1, (p.x - a.x) / a.width)), w = Math.max(0, Math.min(1, (p.y - a.y) / a.height));
                                let l = was.x, t = was.y, r = was.x + was.width, b = was.y + was.height;
                                if (grip.dx < 0) l = Math.min(u, r - min); if (grip.dx > 0) r = Math.max(u, l + min);
                                if (grip.dy < 0) t = Math.min(w, b - min); if (grip.dy > 0) b = Math.max(w, t + min);
                                if (page.shapeOf > 0) {
                                    // Keep the shape: the opposite corner stays put.
                                    const k = page.shapeOf * a.height / a.width;   // crop width over crop height
                                    let ww = r - l, hh = b - t;
                                    if (ww / hh > k) ww = hh * k; else hh = ww / k;
                                    if (grip.dx < 0) l = r - ww; else r = l + ww;
                                    if (grip.dy < 0) t = b - hh; else b = t + hh;
                                }
                                page.crop = Qt.rect(l, t, r - l, b - t);
                            }
                        }
                    }
                }
            }
        }
    }
    Rectangle {
        id: panel
        anchors { right: parent.right; top: top.bottom; bottom: parent.bottom; margins: 14; topMargin: 0 }
        width: 300
        radius: Theme.rLarge
        color: Theme.card
        Row {
            id: tabs
            x: 14
            y: 14
            spacing: 8
            Repeater {
                model: [["look", "wand", "Looks"], ["tone", "light", "Light"], ["crop", "crop", "Crop"]]
                Press {
                    id: tb
                    required property var modelData
                    width: 85
                    height: 62
                    Accessible.name: modelData[2]
                    onClicked: { page.tab = modelData[0]; Sound.play("tap"); }
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.r
                        color: page.tab === tb.modelData[0] ? Theme.a : Theme.well
                        Glyph { anchors.horizontalCenter: parent.horizontalCenter; y: 10; width: 22; height: 22; name: tb.modelData[1]; color: page.tab === tb.modelData[0] ? Theme.onColor : Theme.ink }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; y: 36; text: tb.modelData[2]; font.pixelSize: 13; color: page.tab === tb.modelData[0] ? Theme.onColor : Theme.ink }
                    }
                }
            }
        }
        Flickable {
            anchors { left: parent.left; right: parent.right; top: tabs.bottom; topMargin: 16; bottom: parent.bottom; bottomMargin: 10 }
            contentHeight: (page.tab === "look" ? looks : page.tab === "tone" ? tones : shapes).height + 16
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Grid {
                id: looks
                visible: page.tab === "look"
                x: 14
                y: 4
                columns: 3
                spacing: 8
                Repeater {
                    model: view.looks
                    Press {
                        id: lk
                        required property string modelData
                        required property int index
                        width: 85
                        height: 112
                        lift: 1.02
                        Accessible.name: modelData
                        onClicked: { view.look = index; Sound.play("tap"); }
                        Rectangle { anchors.fill: parent; radius: 16; color: view.look === lk.index ? Theme.a : "transparent" }
                        EditView { x: 5; y: 5; width: 75; height: 78; from: view; look: lk.index; turns: view.turns; mirrored: view.mirrored }
                        Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 } text: lk.modelData; font.pixelSize: 13; color: view.look === lk.index ? Theme.onColor : Theme.ink }
                    }
                }
            }
            component Dial: Column {
                id: dial
                property string text
                property real value
                property real span: 1
                signal moved(real value)
                width: 266
                spacing: 4
                Item {
                    width: parent.width
                    height: 22
                    Label { text: dial.text }
                    Label { anchors.right: parent.right; text: Math.round(dial.value / dial.span * 100) || "0"; color: Theme.soft; font.pixelSize: 13; visible: dial.span === 1 }
                    Label { anchors.right: parent.right; text: dial.value.toFixed(1) + "°"; color: Theme.soft; font.pixelSize: 13; visible: dial.span !== 1 }
                }
                SlideBar {
                    width: parent.width
                    name: dial.text
                    value: (dial.value / dial.span + 1) / 2
                    step: 0.025
                    // The middle is a soft stop.
                    onMoved: x => { const n = x * 2 - 1; dial.moved(Math.abs(n) < 0.03 ? 0 : n * dial.span); }
                }
            }
            Column {
                id: tones
                visible: page.tab === "tone"
                x: 17
                y: 4
                spacing: 16
                Dial { text: "Brightness"; value: view.light; onMoved: x => view.light = x }
                Dial { text: "Contrast"; value: view.contrast; onMoved: x => view.contrast = x }
                Dial { text: "Color"; value: view.color; onMoved: x => view.color = x }
                Dial { text: "Warmth"; value: view.warmth; onMoved: x => view.warmth = x }
            }
            Column {
                id: shapes
                visible: page.tab === "crop"
                x: 14
                y: 4
                spacing: 16
                Row {
                    spacing: 8
                    GlyphButton { width: 85; height: 52; face: Theme.well; glyph: "turn"; label: "Turn left"; onClicked: { view.turns = view.turns + 3; page.whole(); Sound.play("tap"); } }
                    GlyphButton { width: 85; height: 52; face: Theme.well; glyph: "restart"; label: "Turn right"; onClicked: { view.turns = view.turns + 1; page.whole(); Sound.play("tap"); } }
                    GlyphButton { width: 85; height: 52; face: Theme.well; glyph: "flip"; label: "Mirror"; on: view.mirrored; onClicked: { view.mirrored = !view.mirrored; Sound.play("tap"); } }
                }
                Dial { x: 3; text: "Straighten"; value: view.tilt; span: 20; onMoved: x => view.tilt = x }
                Label { x: 3; text: "Shape" }
                Grid {
                    columns: 3
                    spacing: 8
                    Repeater {
                        model: [["Any", 0], ["Square", 1], ["4:3", 4 / 3], ["3:2", 1.5], ["16:9", 16 / 9], ["9:16", 9 / 16]]
                        Press {
                            id: sh
                            required property var modelData
                            readonly property bool here: Math.abs(page.shapeOf - modelData[1]) < 0.001
                            width: 85
                            height: 44
                            Accessible.name: modelData[0]
                            onClicked: { page.shapeOf = modelData[1]; if (modelData[1] > 0) page.fitShape(); else page.crop = Qt.rect(0, 0, 1, 1); Sound.play("tap"); }
                            Rectangle { anchors.fill: parent; radius: Theme.r; color: sh.here ? Theme.a : Theme.well; Label { anchors.centerIn: parent; text: sh.modelData[0]; color: sh.here ? Theme.onColor : Theme.ink } }
                        }
                    }
                }
            }
        }
    }
    // Leaving with changes
    Item {
        id: sure
        anchors.fill: parent
        visible: false
        z: 40
        function ask() { visible = true; Sound.play("oops"); stay.forceActiveFocus(); }
        Keys.onEscapePressed: { visible = false; page.forceActiveFocus(); }
        Rectangle { anchors.fill: parent; color: "#881b1e28"; MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: w => w.accepted = true } }
        Rectangle {
            anchors.centerIn: parent
            width: 420
            height: 180
            radius: Theme.rLarge
            color: Theme.card
            Label { anchors.horizontalCenter: parent.horizontalCenter; y: 28; text: "Leave without saving?"; font.pixelSize: 21; font.weight: Font.Black }
            Label { anchors.horizontalCenter: parent.horizontalCenter; y: 64; text: "Your changes to this picture will be lost."; color: Theme.soft }
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 22 }
                spacing: 12
                PillButton { id: stay; text: "Keep going"; strong: true; onClicked: { sure.visible = false; page.forceActiveFocus(); } Keys.onRightPressed: go.forceActiveFocus() }
                PillButton { id: go; text: "Leave"; onClicked: { sure.visible = false; page.closed(); } Keys.onLeftPressed: stay.forceActiveFocus() }
            }
        }
    }
}
