import QtQuick
import Nos.Core
import Shots

// One screen, held still, to choose from.
Window {
    id: w
    required property var modelData
    readonly property string name: modelData.name
    flags: Qt.FramelessWindowHint
    color: "black"
    screen: Qt.application.screens.find(s => s.name === name) ?? Qt.application.screens[0]
    width: modelData.width
    height: modelData.height
    visible: false
    Component.onCompleted: { Studio.place(w, 15, 1, 0, 0); visible = true; keys.forceActiveFocus(); }

    readonly property bool video: Studio.video
    readonly property string shape: Studio.shape
    // The area, as dragged
    property rect area: Qt.rect(0, 0, 0, 0)
    readonly property bool has: area.width >= 8 && area.height >= 8
    property var pane: null
    readonly property rect hole: shape === "area" ? area : shape === "screen" ? (mouse.containsMouse || Studio.frozen.length === 1 ? Qt.rect(0, 0, width, height) : Qt.rect(0, 0, 0, 0))
        : pane ? Qt.rect(Math.max(0, pane.x), Math.max(0, pane.y), Math.min(width, pane.x + pane.width) - Math.max(0, pane.x), Math.min(height, pane.y + pane.height) - Math.max(0, pane.y)) : Qt.rect(0, 0, 0, 0)
    function paneAt(x, y) {
        for (const p of Studio.panes) {
            const px = p.x - modelData.x, py = p.y - modelData.y;
            if (x >= px && y >= py && x < px + p.width && y < py + p.height) return { uuid: p.uuid, title: p.title, x: px, y: py, width: p.width, height: p.height };
        }
        return null;
    }
    function go() {
        if (shape === "area") { if (has) Studio.takeArea(name, area.x, area.y, area.width, area.height); else Sound.play("wall"); }
        else if (shape === "screen") Studio.takeScreen(name);
        else if (pane) Studio.takeWindow(pane.uuid, name);
        else Sound.play("wall");
    }
    function choose(s) { Studio.shape = s; area = Qt.rect(0, 0, 0, 0); pane = null; Sound.play("tap"); }

    Image { anchors.fill: parent; source: w.modelData.url; cache: false; smooth: false }
    component Dim: Rectangle { color: "#7a14161a" }
    Dim { width: w.width; height: w.hole.y; visible: w.hole.width > 0 }
    Dim { y: w.hole.y + w.hole.height; width: w.width; height: w.height - y; visible: w.hole.width > 0 }
    Dim { y: w.hole.y; width: w.hole.x; height: w.hole.height }
    Dim { x: w.hole.x + w.hole.width; y: w.hole.y; width: w.width - x; height: w.hole.height }
    Dim { anchors.fill: parent; visible: w.hole.width <= 0 }
    Rectangle { x: w.hole.x - 3; y: w.hole.y - 3; width: w.hole.width + 6; height: w.hole.height + 6; visible: w.hole.width > 0 && w.shape !== "screen"; color: "transparent"; border.width: 3; border.color: Theme.a; radius: 4 }
    Repeater {
        model: w.shape === "area" && w.has && w.video && !mouse.pressed ? 4 : 0
        Rectangle { required property int index; x: w.area.x + (index % 2 ? w.area.width : 0) - 9; y: w.area.y + (index > 1 ? w.area.height : 0) - 9; width: 18; height: 18; radius: 9; color: "#ffffff"; border.width: 4; border.color: Theme.a }
    }
    Rectangle {
        visible: w.shape === "area" && w.has || w.shape === "window" && w.pane !== null
        x: Math.max(8, Math.min(w.width - width - 8, w.hole.x))
        y: w.hole.y > 48 ? w.hole.y - 44 : w.hole.y + 10
        width: size.implicitWidth + 24
        height: 34
        radius: 12
        color: "#26282e"
        Label { id: size; anchors.centerIn: parent; color: "#ffffff"; width: Math.min(implicitWidth, 360); text: w.shape === "window" ? w.pane?.title ?? "" : Math.round(w.area.width * w.k) + " × " + Math.round(w.area.height * w.k) }
    }
    readonly property real k: screen?.devicePixelRatio ?? 1

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: w.shape === "area" ? Qt.CrossCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property point from
        property string doing: ""
        property rect was
        onPositionChanged: m => {
            if (w.shape === "window" && !pressed) w.pane = w.paneAt(m.x, m.y);
            if (w.shape !== "area" || !pressed || doing === "") return;
            const x = Math.max(0, Math.min(width, m.x)), y = Math.max(0, Math.min(height, m.y));
            if (doing === "move") w.area = Qt.rect(Math.max(0, Math.min(width - was.width, was.x + m.x - from.x)), Math.max(0, Math.min(height - was.height, was.y + m.y - from.y)), was.width, was.height);
            else w.area = Qt.rect(Math.min(from.x, x), Math.min(from.y, y), Math.abs(x - from.x), Math.abs(y - from.y));
        }
        onPressed: m => {
            keys.forceActiveFocus();
            if (m.button === Qt.RightButton) { Studio.cancel(); Sound.play("close"); return; }
            if (w.shape !== "area") return;
            const a = w.area;
            doing = "draw";
            from = Qt.point(m.x, m.y);
            if (w.video && w.has) {
                // A corner moves with its opposite held, the middle moves everything.
                for (let i = 0; i < 4; i++) {
                    const cx = a.x + (i % 2 ? a.width : 0), cy = a.y + (i > 1 ? a.height : 0);
                    if (Math.hypot(m.x - cx, m.y - cy) < 18) { from = Qt.point(a.x + (i % 2 ? 0 : a.width), a.y + (i > 1 ? 0 : a.height)); return; }
                }
                if (m.x > a.x && m.y > a.y && m.x < a.x + a.width && m.y < a.y + a.height) { doing = "move"; was = a; return; }
            }
            w.area = Qt.rect(m.x, m.y, 0, 0);
        }
        onReleased: m => {
            if (m.button === Qt.RightButton) return;
            doing = "";
            if (w.shape !== "area") { if (w.shape === "window") w.pane = w.paneAt(m.x, m.y); w.go(); }
            else if (!w.video && w.has) w.go();
        }
    }
    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: { Studio.cancel(); Sound.play("close"); }
        Keys.onReturnPressed: w.go()
        Keys.onEnterPressed: w.go()
        Keys.onPressed: e => {
            if (e.key === Qt.Key_A) w.choose("area");
            else if (e.key === Qt.Key_W) w.choose("window");
            else if (e.key === Qt.Key_S) w.choose("screen");
            else if (e.key === Qt.Key_V) { Studio.video = !Studio.video; Sound.play("tap"); }
        }
    }
    PillButton {
        visible: w.video && w.shape === "area" && w.has && !mouse.pressed
        x: Math.max(8, Math.min(w.width - width - 8, w.area.x + (w.area.width - width) / 2))
        y: w.area.y + w.area.height + 60 < w.height ? w.area.y + w.area.height + 12 : w.area.y + w.area.height - 60
        z: 2
        text: "Start"
        glyph: "record"
        strong: true
        onClicked: w.go()
    }

    Rectangle {
        id: bar
        anchors.horizontalCenter: parent.horizontalCenter
        // Steps aside when the area is dragged under it
        readonly property bool under: w.shape === "area" && w.has && w.area.y + w.area.height > w.height - 130 && w.area.x < x + width && w.area.x + w.area.width > x
        y: under && w.area.y > 120 ? 28 : w.height - height - 28
        Behavior on y { NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
        visible: !mouse.pressed || w.shape !== "area"
        width: tools.width + 28
        height: 78
        radius: Theme.rLarge
        color: Theme.card
        MouseArea { anchors.fill: parent; hoverEnabled: true }
        component Split: Rectangle { width: 3; height: 34; radius: 2; color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
        component Kind: Press {
            id: kd
            property string text
            property string glyph
            property bool here
            width: inner.width + 30
            height: 50
            quiet: true
            activeFocusOnTab: false
            Accessible.name: text
            Rectangle { anchors.fill: parent; radius: Theme.r; color: kd.here ? Theme.a : Theme.well; Row { id: inner; anchors.centerIn: parent; spacing: 8; Glyph { anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; name: kd.glyph; color: kd.here ? Theme.onColor : Theme.ink } Label { text: kd.text; color: kd.here ? Theme.onColor : Theme.ink } } }
        }
        component Tool: GlyphButton { width: 50; height: 50; face: Theme.well; tipAbove: bar.y > 100; activeFocusOnTab: false }
        Row {
            id: tools
            anchors.centerIn: parent
            spacing: 8
            Kind { text: "Picture"; glyph: "camera"; here: !w.video; onClicked: { Studio.video = false; Sound.play("tap"); keys.forceActiveFocus(); } }
            Kind { text: "Video"; glyph: "record"; here: w.video; onClicked: { Studio.video = true; Sound.play("tap"); keys.forceActiveFocus(); } }
            Split {}
            Kind { text: "Area"; glyph: "crop"; here: w.shape === "area"; onClicked: { w.choose("area"); keys.forceActiveFocus(); } }
            Kind { text: "Window"; glyph: "window"; here: w.shape === "window"; onClicked: { w.choose("window"); keys.forceActiveFocus(); } }
            Kind { text: "Screen"; glyph: "desktop"; here: w.shape === "screen"; onClicked: { w.choose("screen"); keys.forceActiveFocus(); } }
            Split {}
            Tool { visible: w.video; glyph: Studio.options.sound ? "sound" : "mute"; on: Studio.options.sound; label: Studio.options.sound ? "Computer sound is on" : "Computer sound is off"; onClicked: { Studio.setOption("sound", !Studio.options.sound); Sound.play("tap"); } }
            Tool { visible: w.video; glyph: "mic"; on: Studio.options.mic; label: Studio.options.mic ? "Microphone is on" : "Microphone is off"; onClicked: { Studio.setOption("mic", !Studio.options.mic); Sound.play("tap"); } }
            Tool { visible: !w.video; glyph: "timer"; label: "In 5 seconds"; onClicked: { Sound.play("tap"); Studio.later(5); } }
            Tool { glyph: "x"; label: "Close"; onClicked: { Studio.cancel(); Sound.play("close"); } }
        }
    }
}
