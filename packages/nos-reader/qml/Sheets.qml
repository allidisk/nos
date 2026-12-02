import QtQuick
import Nos.Core
import Reading

// The pages, one under the other.
Item {
    id: sheets
    property bool night: false
    property bool full: false
    property string fit: "width"          // width, page, or "" for a zoom of its own
    property real zoom: 1                 // screen dots for each point
    property int turns: 0
    property int page: 0                  // the one being read
    property real part: 0                 // how far down it
    property int hitAt: -1
    property string chosen: ""
    property var from: null               // where a choice began: page, x, y
    property var to: null
    property var marks: ({})              // chosen rects by page
    signal said(string text)
    signal linkWanted(string url)
    signal gone()
    signal menuWanted(real x, real y)
    function take() { keys.forceActiveFocus(); }

    // --- Where everything is
    readonly property int gap: full ? 0 : 14
    readonly property var sizes: Book.sizes.map(s => turns % 2 ? Qt.size(s.height, s.width) : s)
    readonly property real widest: sizes.reduce((m, s) => Math.max(m, s.width), 1)
    readonly property real room: Math.max(100, width - (full ? 0 : 44))
    function scaleOf(p) {
        const s = sizes[p];
        if (!s) return 1;
        if (full || fit === "page") return Math.min(room / s.width, Math.max(100, height - gap * 2) / s.height);
        if (fit === "width") return Math.min(room / s.width, 4);
        return zoom;
    }
    // Tops of all the pages, worked out once for each layout.
    readonly property var tops: {
        const out = [];
        let y = gap;
        for (let p = 0; p < sizes.length; p++) {
            out.push(y);
            y += full ? Math.max(height, sizes[p].height * scaleOf(p)) : sizes[p].height * scaleOf(p) + gap;
        }
        out.push(y);
        return out;
    }
    onTopsChanged: if (!moving) hold()
    property bool moving: false           // while we put it somewhere on purpose
    function pageAt(y) {
        let lo = 0, hi = Math.max(0, sizes.length - 1);
        while (lo < hi) { const mid = (lo + hi + 1) >> 1; if (tops[mid] <= y) lo = mid; else hi = mid - 1; }
        return lo;
    }
    function clampY(y) { return Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), y)); }
    function hold() { if (full) part = 0; if (sizes.length) { moving = true; flick.contentY = clampY(tops[Math.min(page, sizes.length - 1)] + part * heightOf(page)); moving = false; } }
    function heightOf(p) { return sizes[p] ? sizes[p].height * scaleOf(p) : 0; }
    function note() { if (moving || !sizes.length) return; const at = flick.contentY + (full ? flick.height / 2 : Math.min(60, flick.height / 4)); page = pageAt(at); part = Math.max(-0.02, (flick.contentY - tops[page]) / Math.max(1, heightOf(page))); }
    function begin(p, where, how, z) { turns = 0; from = to = null; marks = {}; chosen = ""; hitAt = -1; fit = how; zoom = z; page = Math.max(0, Math.min(Book.count - 1, p)); part = where; hold(); Qt.callLater(() => { hold(); flick.contentX = Math.max(0, (flick.contentWidth - flick.width) / 2); }); }
    function settle() { page = Math.min(page, Math.max(0, Book.count - 1)); from = to = null; marks = {}; chosen = ""; hold(); }
    function goTo(p, where) { if (p < 0 || p >= sizes.length) { Sound.play("wall"); return; } page = p; part = where || (full ? 0 : -gap / 2 / Math.max(1, heightOf(p))); hold(); }
    function fullChanged2(on) { part = 0; from = to = null; choose(); Qt.callLater(hold); }
    function setFit(f) { fit = f; if (f === "page") part = 0; Qt.callLater(hold); }
    function setZoom(z) {
        // Keeps the middle of the view where it is.
        const c = (flick.contentY + flick.height / 2), p = pageAt(c), k = (c - tops[p]) / Math.max(1, heightOf(p)), cx = (flick.contentX + flick.width / 2) / Math.max(1, flick.contentWidth);
        moving = true;
        zoom = Math.max(0.15, Math.min(6, z));
        fit = "";
        flick.contentY = clampY(tops[p] + k * heightOf(p) - flick.height / 2);
        flick.contentX = Math.max(0, Math.min(flick.contentWidth - flick.width, cx * flick.contentWidth - flick.width / 2));
        moving = false;
        note();
    }
    function zoomBy(by) { if (!full) setZoom(scaleOf(page) * by); }
    function turn() { turns = (turns + 1) % 4; from = to = null; marks = {}; chosen = ""; Qt.callLater(hold); }
    function scrollBy(dy) { const y = clampY(flick.contentY + dy); if (y === flick.contentY) return false; glide.stop(); glide.to = y; glide.duration = Theme.fast; glide.start(); return true; }
    function next(by) { if (page + by < 0 || page + by >= sizes.length) Sound.play("wall"); else goTo(page + by, 0); }

    // --- From points on a page to the picture of it, and back, whichever way it is turned
    function toView(p, r) {
        const s = Book.sizes[p], k = scaleOf(p), w = s.width, h = s.height;
        const q = turns === 0 ? [r.x, r.y, r.width, r.height] : turns === 1 ? [h - r.y - r.height, r.x, r.height, r.width] : turns === 2 ? [w - r.x - r.width, h - r.y - r.height, r.width, r.height] : [r.y, w - r.x - r.width, r.height, r.width];
        return Qt.rect(q[0] * k, q[1] * k, q[2] * k, q[3] * k);
    }
    function toPage(p, x, y) {
        const s = Book.sizes[p], k = scaleOf(p), vx = x / k, vy = y / k;
        return turns === 0 ? Qt.point(vx, vy) : turns === 1 ? Qt.point(vy, s.height - vx) : turns === 2 ? Qt.point(s.width - vx, s.height - vy) : Qt.point(s.width - vy, vx);
    }
    function spot(x, y) {           // in the view
        const cy = y + flick.contentY, p = pageAt(cy), w = sizes[p].width * scaleOf(p), top = full ? tops[p] + Math.max(0, (flick.height - heightOf(p)) / 2) : tops[p];
        const px = x + flick.contentX - Math.max(0, (flick.contentWidth - w) / 2), py = cy - top, q = toPage(p, px, py);
        return { page: p, x: q.x, y: q.y, inside: px >= 0 && py >= 0 && px <= w && py <= heightOf(p) };
    }

    // --- Choosing words
    function choose() {
        if (!from || !to) { marks = {}; chosen = ""; return; }
        let a = from, b = to;
        if (b.page < a.page) [a, b] = [b, a];
        const out = {}, words = [];
        for (let p = a.page; p <= b.page && p - a.page < 400; p++) {
            const s = Book.sizes[p];
            const r = Book.choose(p, p === a.page ? a.x : 0, p === a.page ? a.y : -1, p === b.page ? b.x : s.width, p === b.page ? b.y : s.height + 1);
            out[p] = r.rects;
            if (r.text) words.push(r.text);
        }
        marks = out;
        chosen = words.join("\n\n");
    }
    function chooseAll() { if (!Book.open) return; from = { page: 0, x: 0, y: -1 }; to = { page: Book.count - 1, x: 1e6, y: 1e6 }; choose(); if (Book.count > 400) said("Only the first 400 pages are chosen."); }
    function copy() { if (!chosen) { Sound.play("wall"); return; } Book.copy(chosen); Sound.play("tap"); said("Copied"); }

    // --- Finding
    Connections {
        target: Book
        function onHitsChanged() { if (Book.hits.length && sheets.hitAt < 0) sheets.firstHit(); }
    }
    function firstHit() { for (let i = 0; i < Book.hits.length; i++) if (Book.hits[i].page >= page) { hitAt = i; showHit(); return; } if (!Book.searching) { hitAt = 0; showHit(); } }
    function hit(by) { const n = Book.hits.length; if (!n) { Sound.play("wall"); return; } hitAt = ((hitAt < 0 ? (by > 0 ? -1 : 0) : hitAt) + by + n) % n; showHit(); Sound.play("tick"); }
    function showHit() {
        const h = Book.hits[hitAt];
        if (!h) return;
        const r = toView(h.page, h), y = tops[h.page] + r.y;
        if (y < flick.contentY + 40 || y + r.height > flick.contentY + flick.height - 40) flick.contentY = clampY(y - flick.height / 3);
        const x = Math.max(0, (flick.contentWidth - sizes[h.page].width * scaleOf(h.page)) / 2) + r.x;
        if (x < flick.contentX || x + r.width > flick.contentX + flick.width) flick.contentX = Math.max(0, Math.min(flick.contentWidth - flick.width, x - flick.width / 3));
        note();
    }

    Rectangle { anchors.fill: parent; color: sheets.full ? "#000000" : Theme.dark ? "#1d1f24" : "#d3d6dc" }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            e.accepted = true;
            const big = flick.height - 60;
            if (sheets.full && [Qt.Key_Down, Qt.Key_Right, Qt.Key_Space, Qt.Key_PageDown, Qt.Key_Return].includes(e.key) && !(e.modifiers & Qt.ShiftModifier)) sheets.next(1);
            else if (sheets.full && [Qt.Key_Up, Qt.Key_Left, Qt.Key_Backspace, Qt.Key_PageUp, Qt.Key_Space].includes(e.key)) sheets.next(-1);
            else if (e.key === Qt.Key_Down) sheets.scrollBy(80);
            else if (e.key === Qt.Key_Up) sheets.scrollBy(-80);
            else if (e.key === Qt.Key_Right) { if (flick.contentWidth > flick.width + 1) flick.contentX = Math.min(flick.contentWidth - flick.width, flick.contentX + 80); else sheets.next(1); }
            else if (e.key === Qt.Key_Left) { if (flick.contentWidth > flick.width + 1) flick.contentX = Math.max(0, flick.contentX - 80); else sheets.next(-1); }
            else if (e.key === Qt.Key_PageDown || (e.key === Qt.Key_Space && !(e.modifiers & Qt.ShiftModifier))) { if (!sheets.scrollBy(big)) Sound.play("wall"); }
            else if (e.key === Qt.Key_PageUp || e.key === Qt.Key_Space) { if (!sheets.scrollBy(-big)) Sound.play("wall"); }
            else if (e.key === Qt.Key_Home) sheets.goTo(0, 0);
            else if (e.key === Qt.Key_End) sheets.goTo(Book.count - 1, 0);
            else if (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) sheets.zoomBy(1.2);
            else if (e.key === Qt.Key_Minus) sheets.zoomBy(1 / 1.2);
            else if (e.key === Qt.Key_R && !e.modifiers) sheets.turn();
            else if (e.key === Qt.Key_Escape) { if (sheets.chosen) { sheets.from = sheets.to = null; sheets.choose(); } else sheets.gone(); }
            else e.accepted = false;
        }
    }
    Flickable {
        id: flick
        anchors.fill: parent
        clip: true
        interactive: false
        contentWidth: Math.max(width, (sheets.full || sheets.fit !== "" ? 0 : sheets.widest * sheets.zoom + 44))
        contentHeight: sheets.tops[sheets.tops.length - 1] ?? height
        onContentYChanged: sheets.note()
        onHeightChanged: sheets.hold()
        NumberAnimation { id: glide; target: flick; property: "contentY"; easing.type: Theme.out }
        // Pages in view and a few around them. A slot shows whichever of those pages falls to it, so scrolling keeps the rest.
        readonly property int first: Math.max(0, sheets.pageAt(contentY - height * 0.7))
        readonly property int last: Math.min(sheets.sizes.length - 1, sheets.pageAt(contentY + height * 1.7))
        readonly property int slots: 24
        Repeater {
            model: flick.slots
            Item {
                id: leaf
                required property int index
                readonly property int p: { const n = flick.first + ((index - flick.first) % flick.slots + flick.slots) % flick.slots; return n <= flick.last ? n : -1; }
                readonly property bool real: p >= 0 && sheets.visible
                readonly property real k: real ? sheets.scaleOf(p) : 1
                visible: real
                width: real ? sheets.sizes[p].width * k : 0
                height: real ? sheets.sizes[p].height * k : 0
                x: Math.max(0, (flick.contentWidth - width) / 2)
                y: real ? sheets.tops[p] + (sheets.full ? Math.max(0, (flick.height - height) / 2) : 0) : 0
                Rectangle { anchors.fill: parent; color: sheets.night ? "#1e1e1e" : "#ffffff" }
                // The size asked for follows a moment later, so zooming stays quick: until then the old picture is stretched.
                property size want: Qt.size(0, 0)
                readonly property size now: Qt.size(Math.round(width * Screen.devicePixelRatio), Math.round(height * Screen.devicePixelRatio))
                onNowChanged: sharpen.restart()
                onPChanged: { kept = -1; want = Qt.size(0, 0); sharpen.restart(); }
                Timer { id: sharpen; interval: leaf.want.width > 0 ? 180 : 1; onTriggered: leaf.want = leaf.now }
                Image {
                    id: pic
                    anchors.fill: parent
                    asynchronous: true
                    cache: false
                    retainWhileLoading: true
                    opacity: leaf.kept === leaf.p ? 1 : 0       // what is kept may be another page
                    source: leaf.real && leaf.want.width > 0 && leaf.want.height > 0 ? "image://page/" + Book.round + "/" + leaf.p + "/" + sheets.turns + "/" + (sheets.night ? 1 : 0) : ""
                    sourceSize: leaf.want
                    onStatusChanged: if (status === Image.Ready) leaf.kept = leaf.p
                }
                property int kept: -1
                Label { visible: pic.status === Image.Error && leaf.real; anchors.centerIn: parent; text: "This page could not be drawn."; color: sheets.night ? "#a8adb9" : "#646873" }
                Repeater {
                    model: leaf.real ? (sheets.marks[leaf.p] ?? []) : []
                    Rectangle { required property var modelData; readonly property rect r: leaf.real ? sheets.toView(leaf.p, modelData) : Qt.rect(0, 0, 0, 0); x: r.x - 1; y: r.y - 1; width: r.width + 2; height: r.height + 2; radius: 3; color: Theme.a; opacity: 0.38 }
                }
                Repeater {
                    model: leaf.real && Book.hits.length ? Book.hits.map((h, i) => ({ h: h, i: i })).filter(m => m.h.page === leaf.p) : []
                    Rectangle { required property var modelData; readonly property rect r: leaf.real ? sheets.toView(leaf.p, modelData.h) : Qt.rect(0, 0, 0, 0); x: r.x - 2; y: r.y - 2; width: r.width + 4; height: r.height + 4; radius: 4; color: modelData.i === sheets.hitAt ? Theme.a : Theme.b; opacity: modelData.i === sheets.hitAt ? 0.6 : 0.45 }
                }
            }
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        property var links: ({})
        property int round: -1
        property var over: null
        property bool text: false
        property point start
        property bool hand: false
        property point pan
        cursorShape: hand ? Qt.ClosedHandCursor : over ? Qt.PointingHandCursor : text ? Qt.IBeamCursor : Qt.ArrowCursor
        function linkAt(s) {
            if (!s.inside) return null;
            if (round !== Book.round) { links = {}; round = Book.round; }
            if (links[s.page] === undefined) links[s.page] = Book.links(s.page);
            return links[s.page].find(l => s.x >= l.x && s.y >= l.y && s.x <= l.x + l.width && s.y <= l.y + l.height) ?? null;
        }
        onPositionChanged: m => {
            if (!sheets.sizes.length) return;
            if (hand) { flick.contentY = sheets.clampY(flick.contentY - m.y + pan.y); flick.contentX = Math.max(0, Math.min(flick.contentWidth - flick.width, flick.contentX - m.x + pan.x)); pan = Qt.point(m.x, m.y); return; }
            const s = sheets.spot(m.x, m.y);
            if (pressedButtons & Qt.LeftButton) {
                if (!sheets.from && Math.hypot(m.x - start.x, m.y - start.y) < 5) return;
                if (!sheets.from) sheets.from = sheets.spot(start.x, start.y);
                sheets.to = s;
                sheets.choose();
            } else { over = linkAt(s); text = !over && s.inside && Book.overText(s.page, s.x, s.y); }
        }
        onPressed: m => {
            sheets.take();
            glide.stop();
            start = Qt.point(m.x, m.y);
            if (m.button === Qt.MiddleButton) { hand = true; pan = start; return; }
            if (m.button === Qt.RightButton) return;
            sheets.from = sheets.to = null;
            sheets.choose();
        }
        onReleased: m => {
            if (m.button === Qt.MiddleButton) { hand = false; return; }
            if (m.button === Qt.RightButton) { sheets.menuWanted(m.x, m.y); return; }
            if (sheets.from || !sheets.sizes.length) return;
            const l = linkAt(sheets.spot(m.x, m.y));
            if (!l) return;
            if (l.url !== undefined) sheets.linkWanted(l.url);
            else { Sound.play("tap"); sheets.goTo(l.page, l.top); }
        }
        onDoubleClicked: m => {
            const s = sheets.spot(m.x, m.y), w = Book.word(s.page, s.x, s.y);
            if (!s.inside || w.x0 === undefined) return;
            sheets.from = { page: s.page, x: w.x0, y: w.y0 };
            sheets.to = { page: s.page, x: w.x1, y: w.y1 };
            sheets.choose();
        }
        onWheel: w => {
            glide.stop();
            if (w.modifiers & Qt.ControlModifier) { if (w.angleDelta.y) sheets.zoomBy(w.angleDelta.y > 0 ? 1.1 : 1 / 1.1); return; }
            if (sheets.full) { turnWait.move(w.angleDelta.y); return; }
            const dy = w.pixelDelta.y || w.angleDelta.y * 0.8, dx = w.pixelDelta.x || w.angleDelta.x * 0.8, sideways = w.modifiers & Qt.ShiftModifier;
            flick.contentY = sheets.clampY(flick.contentY - (sideways ? 0 : dy));
            flick.contentX = Math.max(0, Math.min(Math.max(0, flick.contentWidth - flick.width), flick.contentX - dx - (sideways ? dy : 0)));
        }
        Timer { id: turnWait; interval: 180; function move(d) { if (running || !d) return; sheets.next(d > 0 ? -1 : 1); restart(); } }
        // Dragging to the edge keeps going.
        Timer {
            interval: 30
            repeat: true
            running: mouse.pressed && sheets.from !== null && (mouse.mouseY < 0 || mouse.mouseY > mouse.height)
            onTriggered: { flick.contentY = sheets.clampY(flick.contentY + (mouse.mouseY < 0 ? mouse.mouseY : mouse.mouseY - mouse.height) * 0.4); sheets.to = sheets.spot(mouse.mouseX, Math.max(0, Math.min(mouse.height, mouse.mouseY))); sheets.choose(); }
        }
    }
    Rectangle {
        readonly property real ratio: flick.height / Math.max(1, flick.contentHeight)
        visible: !sheets.full && ratio < 0.995
        anchors { right: parent.right; rightMargin: 4 }
        width: 10
        radius: 5
        height: Math.max(40, (flick.height - 8) * ratio)
        y: 4 + (flick.height - 8 - height) * (flick.contentY / Math.max(1, flick.contentHeight - flick.height))
        color: bar.pressed || bar.containsMouse ? Theme.a : Theme.dark ? "#5a5f6b" : "#a9aeb9"
        MouseArea {
            id: bar
            anchors { fill: parent; leftMargin: -6; rightMargin: -4 }
            hoverEnabled: true
            property real grab
            onPressed: m => grab = m.y
            onPositionChanged: m => { if (!pressed) return; const y = mapToItem(sheets, 0, m.y).y - grab - 4; flick.contentY = Math.max(0, Math.min(1, y / (flick.height - 8 - parent.height))) * (flick.contentHeight - flick.height); }
        }
    }
    Rectangle {
        // While reading full screen, for a moment after the page turns
        visible: opacity > 0
        opacity: sheets.full && peek.running ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.med } }
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
        width: where.implicitWidth + 36
        height: 40
        radius: 20
        color: "#cc26282e"
        Label { id: where; anchors.centerIn: parent; color: "#ffffff"; text: (sheets.page + 1) + " of " + Book.count }
        Timer { id: peek; interval: 1400 }
        Connections { target: sheets; function onPageChanged() { peek.restart(); } function onFullChanged() { peek.restart(); } }
    }
}
