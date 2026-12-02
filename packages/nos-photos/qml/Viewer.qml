import QtQuick
import Nos.Core
import Photos

// One picture, as large as the window.
Item {
    id: v
    property string path
    property bool isFull: false
    property bool slides: false
    property bool about: false
    property int bump: 0              // reload after an edit under the same name
    readonly property int index: Library.revision >= 0 ? Library.indexOf(path) : -1
    readonly property bool moves: path !== "" && visible && Library.moves(path)
    signal moved(string path)
    signal closed()
    signal fullWanted()
    signal editWanted()
    signal copyWanted()
    signal trashWanted()
    signal menuWanted(real x, real y)

    function take() { forceActiveFocus(); calm.poke(); }
    function refresh() { bump++; }
    function step(by) {
        const to = Library.path(index + by);
        if (index < 0 || to === "") { if (slides) { const first = Library.path(0); if (first && first !== path) moved(first); else slides = false; } else Sound.play("wall"); return; }
        moved(to);
        if (!slides) Sound.play("tick");
    }
    onPathChanged: { stage.fit(); if (strip.visible) Qt.callLater(() => strip.positionViewAtIndex(index, ListView.Contain)); }
    onSlidesChanged: if (slides && !isFull) fullWanted()
    onIsFullChanged: if (!isFull) slides = false

    Timer { interval: 4000; repeat: true; running: v.slides && v.visible; onTriggered: v.step(1) }
    Keys.onPressed: e => {
        e.accepted = true;
        calm.poke();
        if (e.key === Qt.Key_Escape) { if (v.about) v.about = false; else if (v.isFull) v.fullWanted(); else v.closed(); }
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_PageUp) v.step(-1);
        else if (e.key === Qt.Key_Right || e.key === Qt.Key_PageDown || e.key === Qt.Key_Space) v.step(1);
        else if (e.key === Qt.Key_Backspace) v.closed();
        else if (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal || e.key === Qt.Key_Up) stage.zoomBy(1.25);
        else if (e.key === Qt.Key_Minus || e.key === Qt.Key_Down) stage.zoomBy(0.8);
        else if (e.key === Qt.Key_0) stage.fit();
        else if (e.key === Qt.Key_F || e.key === Qt.Key_F11) v.fullWanted();
        else if (e.key === Qt.Key_Delete) v.trashWanted();
        else if (e.key === Qt.Key_C && e.modifiers & Qt.ControlModifier) v.copyWanted();
        else if (e.key === Qt.Key_E) v.editWanted();
        else if (e.key === Qt.Key_H) heart.clicked(Qt.LeftButton);
        else if (e.key === Qt.Key_I) v.about = !v.about;
        else if (e.key === Qt.Key_S) v.slides = !v.slides;
        else e.accepted = false;
    }

    Rectangle { anchors.fill: parent; color: v.isFull ? "#101114" : Theme.bg }

    Item {
        id: stage
        anchors { fill: parent; topMargin: v.isFull ? 0 : 66; bottomMargin: v.isFull || !strip.visible ? 0 : 92; rightMargin: v.about && !v.isFull ? 290 : 0 }
        anchors.margins: v.isFull ? 0 : 12
        clip: !v.isFull
        property real zoom: 1
        property real px: 0
        property real py: 0
        readonly property size pictureSize: v.moves ? Qt.size(movie.implicitWidth, movie.implicitHeight) : Qt.size(pic.implicitWidth, pic.implicitHeight)
        // Never blown up past its own size just to fill the window.
        readonly property real base: pictureSize.width > 0 ? Math.min(width / pictureSize.width, height / pictureSize.height, small ? 4 : 1 / Screen.devicePixelRatio) : 1
        readonly property bool small: pictureSize.width < 200 && pictureSize.height < 200
        readonly property real w: pictureSize.width * base * zoom
        readonly property real h: pictureSize.height * base * zoom
        function fit() { zoom = 1; px = 0; py = 0; }
        function hold() { const mx = Math.max(0, (w - width) / 2), my = Math.max(0, (h - height) / 2); px = Math.max(-mx, Math.min(mx, px)); py = Math.max(-my, Math.min(my, py)); }
        function zoomBy(f, x, y) {
            const z = Math.max(1, Math.min(12, zoom * f));
            f = z / zoom;
            // Keep what is under the pointer where it is.
            const cx = (x ?? width / 2) - width / 2, cy = (y ?? height / 2) - height / 2;
            px = cx - (cx - px) * f;
            py = cy - (cy - py) * f;
            zoom = z;
            hold();
        }
        onWidthChanged: hold()
        onHeightChanged: hold()
        Image {
            id: pic
            visible: !v.moves
            x: (stage.width - stage.w) / 2 + stage.px
            y: (stage.height - stage.h) / 2 + stage.py
            width: stage.w
            height: stage.h
            source: v.visible && !v.moves && v.path !== "" ? Library.full(v.path) + "/" + v.bump : ""
            asynchronous: true
            retainWhileLoading: true
            mipmap: true
            smooth: !stage.small
            cache: false
        }
        AnimatedImage { id: movie; visible: v.moves; playing: visible; x: pic.x; y: pic.y; width: stage.w; height: stage.h; source: v.moves ? Library.fileUrl(v.path) : ""; cache: false }
        Column {
            visible: (v.moves ? movie : pic).status === Image.Error
            anchors.centerIn: parent
            spacing: 10
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 80; height: 80; radius: 24; color: "#c9ced8"; Glyph { anchors.centerIn: parent; width: 42; height: 42; name: "picture" } }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: "This picture can't be shown"; font.pixelSize: 20; font.weight: Font.Black; color: v.isFull ? "#f3f4f6" : Theme.ink }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: "It may be damaged, or a kind nOS doesn't know."; color: v.isFull ? "#a8adb9" : Theme.soft }
        }
        MouseArea {
            id: hand
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.BackButton
            cursorShape: v.isFull && calm.quiet ? Qt.BlankCursor : stage.zoom > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
            property point last
            property real swiped: 0
            onPressed: m => { v.forceActiveFocus(); last = Qt.point(m.x, m.y); swiped = 0; }
            onPositionChanged: m => {
                calm.poke();
                if (!(pressedButtons & Qt.LeftButton)) return;
                if (stage.zoom > 1) { stage.px += m.x - last.x; stage.py += m.y - last.y; stage.hold(); } else swiped += m.x - last.x;
                last = Qt.point(m.x, m.y);
            }
            onReleased: m => { if (m.button === Qt.LeftButton && stage.zoom === 1 && Math.abs(swiped) > 90) v.step(swiped < 0 ? 1 : -1); }
            onClicked: m => { if (m.button === Qt.BackButton) v.closed(); else if (m.button === Qt.RightButton) { const p = mapToItem(v, m.x, m.y); v.menuWanted(p.x, p.y); } }
            onDoubleClicked: m => { if (m.button !== Qt.LeftButton) return; if (stage.zoom > 1) stage.fit(); else stage.zoomBy(2.5, m.x, m.y); }
            onWheel: w => { stage.zoomBy(w.angleDelta.y > 0 ? 1.15 : 1 / 1.15, w.x, w.y); calm.poke(); }
        }
        PinchHandler { target: null; onScaleChanged: delta => stage.zoomBy(delta, centroid.position.x, centroid.position.y) }
    }
    // Controls leave the picture alone in full screen.
    Timer { id: calm; property bool quiet: false; function poke() { quiet = false; restart(); } interval: 2200; onTriggered: quiet = true }

    Item {
        id: top
        width: parent.width
        height: 66
        opacity: v.isFull && calm.quiet ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.med } }
        Rectangle { anchors.fill: parent; visible: v.isFull; color: "#cc101114" }
        readonly property color face: v.isFull ? "#32353c" : Theme.card
        readonly property color mark: v.isFull ? "#f3f4f6" : Theme.ink
        GlyphButton { id: backButton; x: 14; anchors.verticalCenter: parent.verticalCenter; face: top.face; mark: top.mark; glyph: "back"; label: "All pictures"; onClicked: v.closed() }
        Label {
            anchors { left: backButton.right; leftMargin: 14; right: tools.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            text: Library.title(v.path) + (v.index >= 0 ? "   " + (v.index + 1) + " of " + Library.count : "")
            color: top.mark
            elide: Text.ElideMiddle
            font.pixelSize: 16
        }
        Row {
            id: tools
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 8
            GlyphButton {
                id: heart
                readonly property bool loved: Library.revision >= 0 && Library.heart(v.path)
                face: loved ? "#ffd25e" : top.face; mark: loved ? Theme.onColor : top.mark
                glyph: loved ? "heartfull" : "heart"; label: loved ? "Not a favorite" : "Favorite"
                onClicked: { Library.setHeart(v.path, !loved); Sound.play("tap"); }
            }
            GlyphButton { face: top.face; mark: top.mark; glyph: "rename"; label: "Change"; enabled: !v.moves; onClicked: v.editWanted() }
            GlyphButton { face: top.face; mark: top.mark; glyph: "info"; label: "About this picture"; on: v.about; onClicked: { v.about = !v.about; Sound.play("tap"); } }
            GlyphButton { face: top.face; mark: top.mark; glyph: v.slides ? "pause" : "play"; label: v.slides ? "Stop" : "Slideshow"; onClicked: v.slides = !v.slides }
            GlyphButton { face: top.face; mark: top.mark; glyph: v.isFull ? "unfull" : "full"; label: v.isFull ? "Leave full screen" : "Full screen"; onClicked: v.fullWanted() }
            GlyphButton { face: top.face; mark: top.mark; glyph: "trash"; label: "Move to the trash"; onClicked: v.trashWanted() }
        }
    }
    GlyphButton { visible: v.index > 0; opacity: hovered || (hand.containsMouse && !calm.quiet) ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.fast } } x: 20; anchors.verticalCenter: stage.verticalCenter; width: 52; height: 52; activeFocusOnTab: false; glyph: "back"; label: ""; onClicked: v.step(-1) }
    GlyphButton { visible: v.index >= 0 && v.index < Library.count - 1; opacity: hovered || (hand.containsMouse && !calm.quiet) ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.fast } } x: stage.x + stage.width - width - 8; anchors.verticalCenter: stage.verticalCenter; width: 52; height: 52; activeFocusOnTab: false; glyph: "forward"; label: ""; onClicked: v.step(1) }

    // The neighbors
    ListView {
        id: strip
        visible: Library.count > 1 && !v.isFull
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
        height: 72
        orientation: ListView.Horizontal
        spacing: 8
        model: visible && v.visible ? Library.count : 0
        currentIndex: v.index
        highlightMoveDuration: Theme.med
        preferredHighlightBegin: width / 2 - 36
        preferredHighlightEnd: width / 2 + 36
        highlightRangeMode: ListView.ApplyRange
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        delegate: Press {
            id: small
            required property int index
            readonly property string path: Library.revision >= 0 ? Library.path(index) : ""
            width: 72
            height: 72
            lift: 1
            activeFocusOnTab: false
            Accessible.name: Library.title(path)
            onClicked: { v.moved(path); v.take(); Sound.play("tap"); }
            Rectangle { anchors.fill: parent; radius: 10; color: small.index === v.index ? Theme.a : "transparent" }
            Rectangle { visible: mini.status === Image.Error; anchors.fill: parent; anchors.margins: 4; radius: 8; color: Theme.card; Glyph { anchors.centerIn: parent; width: 24; height: 24; name: "picture"; color: Theme.soft } }
            Image { id: mini; anchors.fill: parent; anchors.margins: 4; source: Library.thumb(small.path); sourceSize: Qt.size(128, 0); asynchronous: true }
        }
    }
    Rectangle {
        visible: v.about
        anchors { right: parent.right; rightMargin: 14; top: top.bottom; topMargin: 4 }
        width: 272
        height: facts.height + 40
        radius: Theme.rLarge
        color: Theme.card
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        Column {
            id: facts
            x: 20
            y: 20
            width: parent.width - 40
            spacing: 12
            Repeater {
                model: v.about && v.visible ? Library.info(v.path) : []
                Column {
                    required property var modelData
                    width: facts.width
                    Label { text: parent.modelData.name; color: Theme.soft; font.pixelSize: 13 }
                    Label { width: parent.width; text: parent.modelData.value; wrapMode: Text.WrapAnywhere; maximumLineCount: 3 }
                }
            }
        }
    }
}
