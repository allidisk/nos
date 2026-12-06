import QtQuick
import Nos.Core
import Reading

Window {
    id: win
    required property string appName
    required property string start
    width: 1040
    height: 700
    minimumWidth: 620
    minimumHeight: 420
    visible: true
    color: Theme.bg
    title: (Book.open ? Book.name + " - " : "") + appName
    property bool full: false
    property string side: Book.setting("side", "")         // "", pages, outline
    property bool night: Book.setting("night", false)
    property bool finding: false
    property string choiceText: ""
    onSideChanged: Book.setSetting("side", side)
    onNightChanged: Book.setSetting("night", night)
    function openPath(path) {
        remember();
        const wrong = Book.load(path);
        if (wrong) { Sound.play("oops"); toast.say(wrong); return; }
        begin();
    }
    function begin() {
        finding = false;
        if (Book.locked) { pass.begin(); return; }
        const p = Book.place();
        sheets.begin(p.page ?? 0, p.part ?? 0, p.fit ?? "width", p.zoom ?? 1);
        Sound.play("open");
        sheets.take();
    }
    function remember() { if (Book.open) Book.setPlace({ page: sheets.page, part: sheets.part, fit: sheets.fit, zoom: sheets.zoom }); }
    function find() { if (!Book.open) return; finding = true; box.take(); box.pick(0, box.text.length); }
    function unfind() { finding = false; Book.search("", false); sheets.take(); }
    function setFull(on) { const p = sheets.page; full = on; win.visibility = on ? Window.FullScreen : Window.Windowed; sheets.page = p; sheets.fullChanged2(on); sheets.take(); }
    onClosing: remember()
    Component.onCompleted: { if (start) openPath(start); else if (Book.recent.length === 0) openButton.forceActiveFocus(); }
    Connections { target: Book; function onReloaded() { sheets.settle(); toast.say("The document has changed, so it was read again."); } }
    component Cut: Shortcut { enabled: !picker.visible && !Book.locked }
    Cut { sequence: "Ctrl+O"; onActivated: picker.openFile(Book.folder, "Open") }
    Cut { sequence: "Ctrl+P"; onActivated: win.printIt() }
    function printIt() { if (Book.open) printer.printFile(Book.path, Book.name, false); else Sound.play("wall"); }
    Cut { sequence: "Ctrl+F"; onActivated: win.find() }
    Cut { sequence: "F3"; onActivated: sheets.hit(1) }
    Cut { sequence: "Shift+F3"; onActivated: sheets.hit(-1) }
    Cut { sequences: ["F11", "F5"]; enabled: Book.open && !picker.visible; onActivated: win.setFull(!win.full) }
    Cut { sequences: ["Ctrl++", "Ctrl+="]; onActivated: sheets.zoomBy(1.2) }
    Cut { sequence: "Ctrl+-"; onActivated: sheets.zoomBy(1 / 1.2) }
    Cut { sequence: "Ctrl+0"; onActivated: sheets.setFit("width") }
    Cut { sequence: "Ctrl+C"; onActivated: sheets.copy() }
    Cut { sequence: "Ctrl+A"; onActivated: sheets.chooseAll() }
    Cut { sequence: "Ctrl+G"; onActivated: { if (Book.open) { number.text = ""; number.take(); } } }
    Cut { sequence: "Ctrl+Q"; onActivated: win.close() }

    Rectangle {
        id: top
        visible: !win.full && Book.open
        width: parent.width
        height: visible ? 58 : 0
        color: Theme.card
        Row {
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            GlyphButton { face: Theme.well; glyph: "grid"; label: "Pages"; on: win.side === "pages"; onClicked: { win.side = win.side === "pages" ? "" : "pages"; Sound.play("tap"); sheets.take(); } }
            GlyphButton { visible: Book.outline.length > 0; face: Theme.well; glyph: "list"; label: "Contents"; on: win.side === "outline"; onClicked: { win.side = win.side === "outline" ? "" : "outline"; Sound.play("tap"); sheets.take(); } }
            GlyphButton { face: Theme.well; glyph: "files"; label: "Open"; onClicked: picker.openFile(Book.folder, "Open") }
        }
        Row {
            anchors.centerIn: parent
            spacing: 6
            GlyphButton { face: Theme.well; glyph: "up"; label: "Page before"; enabled: sheets.page > 0; onClicked: { sheets.goTo(sheets.page - 1, 0); sheets.take(); } }
            FieldBox {
                id: number
                width: 64
                height: 42
                color: Theme.well
                maximumLength: 5
                hint: String(sheets.page + 1)
                onAccepted: { const n = parseInt(text); if (n >= 1 && n <= Book.count) { sheets.goTo(n - 1, 0); Sound.play("tap"); } else Sound.play("wall"); text = ""; sheets.take(); }
                Keys.onEscapePressed: { text = ""; sheets.take(); }
            }
            Label { anchors.verticalCenter: parent.verticalCenter; text: "of " + Book.count; color: Theme.soft }
            GlyphButton { face: Theme.well; glyph: "up"; rotation: 180; label: ""; Accessible.name: "Next page"; enabled: sheets.page < Book.count - 1; onClicked: { sheets.goTo(sheets.page + 1, 0); sheets.take(); } }
        }
        Row {
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 6
            GlyphButton { face: Theme.well; glyph: "minus"; label: "Smaller"; onClicked: { sheets.zoomBy(1 / 1.2); sheets.take(); } }
            GlyphButton { face: Theme.well; glyph: "plus"; label: "Bigger"; onClicked: { sheets.zoomBy(1.2); sheets.take(); } }
            GlyphButton { face: Theme.well; glyph: "search"; label: "Find"; on: win.finding; onClicked: if (win.finding) win.unfind(); else win.find() }
            GlyphButton { face: Theme.well; glyph: win.night ? "light" : "moon"; label: win.night ? "Light pages" : "Dark pages"; onClicked: { win.night = !win.night; Sound.play("tap"); sheets.take(); } }
            GlyphButton {
                face: Theme.well
                glyph: "dots"
                label: "More"
                onClicked: {
                    const p = mapToItem(menu, width, height + 6);
                    menu.open(p.x - 270, p.y, [["print", "Print", () => win.printIt()], ["full", "Full screen", () => win.setFull(true)], [sheets.fit === "width" ? "check" : "minus", "As wide as the window", () => sheets.setFit("width")],
                        [sheets.fit === "page" ? "check" : "minus", "Whole pages", () => sheets.setFit("page")], ["doc", "Real size", () => sheets.setZoom(96 / 72)], ["turn", "Turn", () => sheets.turn()], null,
                        ["copy", "Copy what is chosen", () => sheets.copy()], ["words", "Choose everything", () => sheets.chooseAll()]]);
                }
            }
        }
    }
    Rectangle {
        id: findBar
        anchors.top: top.bottom
        visible: win.finding && !win.full
        width: parent.width
        height: visible ? 60 : 0
        color: Theme.well
        Row {
            x: 12
            y: 9
            spacing: 8
            FieldBox {
                id: box
                width: 300
                height: 42
                hint: "Find"
                glyph: "search"
                onEdited: { sheets.hitAt = -1; wait.restart(); }
                onAccepted: { if (wait.running) { wait.stop(); Book.search(text, false); } else sheets.hit(1); }
                Keys.onEscapePressed: win.unfind()
                Keys.onUpPressed: sheets.hit(-1)
                Keys.onDownPressed: sheets.hit(1)
                Timer { id: wait; interval: 250; onTriggered: Book.search(box.text, false) }
            }
            Label { anchors.verticalCenter: parent.verticalCenter; width: 110; horizontalAlignment: Text.AlignHCenter; color: Theme.soft; font.pixelSize: 14
                text: !box.text.trim() ? "" : Book.hits.length ? (sheets.hitAt >= 0 ? (sheets.hitAt + 1) + " of " : "") + Book.hits.length + (Book.searching ? "..." : "") : Book.searching || wait.running ? "Looking..." : "None" }
            GlyphButton { glyph: "up"; label: "Before"; enabled: Book.hits.length > 0; onClicked: sheets.hit(-1) }
            GlyphButton { glyph: "up"; rotation: 180; label: ""; Accessible.name: "Next"; enabled: Book.hits.length > 0; onClicked: sheets.hit(1) }
            GlyphButton { glyph: "x"; label: "Close"; onClicked: { Sound.play("close"); win.unfind(); } }
        }
    }
    Side {
        id: sideBar
        anchors { top: findBar.visible ? findBar.bottom : top.bottom; bottom: parent.bottom }
        visible: Book.open && !win.full && win.side !== "" && (win.side !== "outline" || Book.outline.length > 0)
        width: visible ? (win.side === "pages" ? 178 : 270) : 0
        kind: win.side
        page: sheets.page
        night: win.night
        onPicked: p => { sheets.goTo(p, 0); Sound.play("tap"); sheets.take(); }
    }
    Sheets {
        id: sheets
        anchors { left: sideBar.right; right: parent.right; top: findBar.visible ? findBar.bottom : top.bottom; bottom: parent.bottom }
        visible: Book.open
        night: win.night
        full: win.full
        onSaid: t => toast.say(t)
        onLinkWanted: u => { link.url = u; link.visible = true; goThere.forceActiveFocus(); Sound.play("oops"); }
        onGone: { if (win.full) win.setFull(false); else if (win.finding) win.unfind(); }
        onMenuWanted: (x, y) => { const p = sheets.mapToItem(menu, x, y); menu.open(p.x, p.y, (sheets.chosen ? [["copy", "Copy", () => sheets.copy()], ["search", "Find this", () => { const t = sheets.chosen.replace(/\s+/g, " ").trim().slice(0, 80); win.find(); box.text = t; sheets.hitAt = -1; Book.search(t, false); }]] : []).concat([["words", "Choose everything", () => sheets.chooseAll()]])); }
    }
    Start { anchors.fill: parent; visible: !Book.open && !Book.locked; onPicked: p => win.openPath(p); onOpenWanted: picker.openFile("", "Open")
        PillButton { id: openButton; anchors { right: parent.right; rightMargin: 40 } y: 36; text: "Open a PDF"; glyph: "files"; strong: true; onClicked: picker.openFile("", "Open") }
    }
    // A password is needed
    Item {
        id: pass
        anchors.fill: parent
        visible: Book.locked
        function begin() { word.text = ""; note.text = ""; word.take(); }
        function go() { if (Book.unlock(word.text)) { word.text = ""; win.begin(); } else { Sound.play("oops"); note.text = "That's not it. Try again."; word.pick(0, word.text.length); } }
        Column {
            anchors.centerIn: parent
            spacing: 14
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; radius: 27; color: "#e3b7f0"; Glyph { anchors.centerIn: parent; width: 50; height: 50; name: "lock" } }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: Book.name; font.pixelSize: 22; font.weight: Font.Black }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: "This document has a password."; color: Theme.soft }
            FieldBox { id: word; anchors.horizontalCenter: parent.horizontalCenter; width: 320; secret: true; hint: "Password"; onAccepted: pass.go() }
            PillButton { anchors.horizontalCenter: parent.horizontalCenter; text: "Open"; strong: true; onClicked: pass.go() }
            Label { id: note; anchors.horizontalCenter: parent.horizontalCenter; color: Theme.soft }
        }
    }
    // A link out of the document is shown before it is followed
    Item {
        id: link
        property string url
        function done() { visible = false; sheets.take(); }
        anchors.fill: parent
        visible: false
        z: 70
        Keys.onEscapePressed: { Sound.play("close"); done(); }
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: w => w.accepted = true }
        Rectangle { anchors.fill: parent; color: "#7a14161a" }
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(560, parent.width - 60)
            height: 130 + address.height + 60
            radius: Theme.rLarge
            color: Theme.bg
            Label { x: 28; y: 26; text: "Open this link?"; font.pixelSize: 22; font.weight: Font.Black }
            Label { id: address; x: 28; y: 64; width: parent.width - 56; wrapMode: Text.WrapAnywhere; maximumLineCount: 5; text: link.url; color: Theme.soft }
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
                spacing: 10
                PillButton { text: "Not now"; onClicked: { Sound.play("close"); link.done(); } }
                PillButton { id: goThere; text: "Open in the browser"; strong: true; onClicked: { Book.go(link.url); Sound.play("open"); link.done(); } }
            }
        }
    }
    DropArea { anchors.fill: parent; keys: ["text/uri-list"]; onDropped: d => { if (d.hasUrls) { const p = Book.local(d.urls[0]); if (p) win.openPath(p); } } }
    Toast { id: toast }
    PrintSheet { id: printer; onFinished: (ok, message) => toast.say(message); onVisibleChanged: if (!visible && Book.open) sheets.take() }
    CardMenu { id: menu; onClosed: sheets.take() }
    FileSheet { id: picker; endings: ["pdf"]; onPicked: p => win.openPath(p); onClosed: if (Book.open) sheets.take() }
}
