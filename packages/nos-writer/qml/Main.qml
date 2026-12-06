import QtQuick
import Nos.Core
import Writing

Window {
    id: win
    required property string appName
    width: 980
    height: 660
    minimumWidth: 560
    minimumHeight: 400
    visible: true
    color: Theme.bg
    title: (here ? here.paper.name + " - " : "") + appName
    property int current: 0
    readonly property Page here: pages.count > 0 && pages.itemAt(current) ? pages.itemAt(current) : null
    property int size: Math.max(9, Math.min(40, Number(Shelf.setting("size", 16))))
    property bool wrap: Shelf.setting("wrap", true)
    property bool lines: Shelf.setting("lines", true)
    property bool typewriter: Shelf.setting("typewriter", false)
    property bool leaving: false          // closing the window, one question at a time
    property var afterSave: null
    onSizeChanged: Shelf.setSetting("size", size)
    onWrapChanged: Shelf.setSetting("wrap", wrap)
    onLinesChanged: Shelf.setSetting("lines", lines)
    onTypewriterChanged: Shelf.setSetting("typewriter", typewriter)
    onCurrentChanged: Qt.callLater(() => here?.take())

    ListModel { id: tabs }
    function add() { tabs.append({ dummy: 0 }); current = tabs.count - 1; return pages.itemAt(current); }
    function openPath(path) {
        for (let i = 0; i < pages.count; i++) if (pages.itemAt(i).paper.path === path) { current = i; return; }
        // A new, untouched page is used up first.
        const fresh = here && here.paper.blank ? here : add();
        const wrong = fresh.paper.open(path);
        if (wrong) { Sound.play("oops"); toast.say(wrong); if (fresh.paper.blank && pages.count > 1) drop(tabs.count - 1); return; }
        fresh.begin();
    }
    function drop(i) {
        pages.itemAt(i).paper.forget();
        tabs.remove(i);
        if (tabs.count === 0) { if (leaving) return; add(); }
        if (current >= tabs.count) current = tabs.count - 1; else if (i < current) current--;
        currentChanged();
    }
    function closeTab(i) {
        current = i;
        if (!here.paper.modified) { if (tabs.count === 1 && here.paper.blank) { Sound.play("wall"); return; } Sound.play("close"); drop(i); return; }
        ask.open(here);
    }
    function save(then) {
        if (!here) return;
        if (!here.paper.path) { saveAs(then); return; }
        const wrong = here.paper.save();
        if (wrong) { Sound.play("oops"); if (!here.paper.changedOutside) toast.say(wrong); else here.nudge(); leaving = false; return; }
        Sound.play("tap");
        if (then) then(); else toast.say("Saved");
    }
    function saveAs(then) {
        afterSave = then ?? null;
        const p = here.paper;
        picker.saveFile(p.folder || String(Shelf.setting("folder", "")), p.name, "Save as", p.path ? "" : "txt");
    }
    // Plain text keeps its lines and spaces on paper; code is in even letters, as on screen.
    function printIt() {
        if (!here) return;
        const t = here.edit.text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const face = here.paper.code || typewriter ? "font-family: monospace; font-size: 10pt;" : "";
        printer.printText("<div style=\"white-space: pre-wrap; " + face + "\">" + t + "</div>", here.paper.name);
    }
    function open() { picker.openFile(here?.paper.folder || String(Shelf.setting("folder", "")), "Open"); }
    // Asks about each unsaved page in turn.
    function leave() {
        leaving = true;
        for (let i = 0; i < pages.count; i++) if (pages.itemAt(i).paper.modified) { current = i; ask.open(pages.itemAt(i)); return; }
        for (let i = 0; i < pages.count; i++) pages.itemAt(i).paper.forget();
        Qt.quit();
    }
    onClosing: e => { e.accepted = false; leave(); }
    Component.onCompleted: {
        const lost = Shelf.drafts();
        for (const d of lost) { const p = add(); p.paper.recover(d); if (!p.paper.modified) drop(tabs.count - 1); }
        if (lost.length && tabs.count) toast.say(tabs.count === 1 ? "Your unsaved text is back." : "Your " + tabs.count + " unsaved texts are back.");
        if (tabs.count === 0) add();
        Qt.callLater(() => here?.take());
    }
    Connections {
        target: Shelf
        function onAsked(paths) {
            for (const p of paths) win.openPath(p);
            if (win.visibility === Window.Minimized) win.showNormal();
            win.raise();
            win.requestActivate();
        }
    }
    component Cut: Shortcut { enabled: !picker.visible && !ask.visible && !langs.visible }
    Cut { sequences: ["Ctrl+N", "Ctrl+T"]; onActivated: { win.add(); Sound.play("open"); } }
    Cut { sequence: "Ctrl+O"; onActivated: win.open() }
    Cut { sequence: "Ctrl+S"; onActivated: win.save() }
    Cut { sequence: "Ctrl+P"; onActivated: win.printIt() }
    Cut { sequence: "Ctrl+Shift+S"; onActivated: win.saveAs() }
    Cut { sequence: "Ctrl+W"; onActivated: win.closeTab(win.current) }
    Cut { sequence: "Ctrl+F"; onActivated: finder.open(false) }
    Cut { sequences: ["Ctrl+H", "Ctrl+R"]; onActivated: finder.open(true) }
    Cut { sequence: "Ctrl+G"; onActivated: finder.openLine() }
    Cut { sequence: "F3"; onActivated: finder.next(false) }
    Cut { sequence: "Shift+F3"; onActivated: finder.next(true) }
    Cut { sequences: ["Ctrl++", "Ctrl+="]; onActivated: win.size = Math.min(40, win.size + 1) }
    Cut { sequence: "Ctrl+-"; onActivated: win.size = Math.max(9, win.size - 1) }
    Cut { sequence: "Ctrl+0"; onActivated: win.size = 16 }
    Cut { sequence: "Ctrl+Tab"; onActivated: win.current = (win.current + 1) % tabs.count }
    Cut { sequence: "Ctrl+Shift+Tab"; onActivated: win.current = (win.current + tabs.count - 1) % tabs.count }

    Rectangle {
        id: top
        width: parent.width
        height: 58
        color: Theme.card
        ListView {
            id: strip
            anchors { left: parent.left; leftMargin: 10; right: tools.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            height: 42
            orientation: ListView.Horizontal
            spacing: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: tabs
            currentIndex: win.current
            delegate: Press {
                id: tab
                required property int index
                readonly property var paper: pages.count > index ? pages.itemAt(index)?.paper : null
                readonly property bool here: win.current === index
                width: Math.max(130, Math.min(220, name.implicitWidth + 70))
                height: 42
                lift: 1
                quiet: true
                activeFocusOnTab: false
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                Accessible.name: paper?.name ?? ""
                onClicked: b => { if (b === Qt.MiddleButton) win.closeTab(index); else { win.current = index; Sound.play("tap"); } }
                Rectangle { anchors.fill: parent; radius: Theme.r; color: tab.here ? Theme.a : tab.hovered ? Theme.line : Theme.well }
                Rectangle { visible: tab.paper?.modified ?? false; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: tab.here ? Theme.onColor : Theme.ink }
                Label { id: name; x: tab.paper?.modified ? 32 : 16; width: parent.width - x - 38; anchors.verticalCenter: parent.verticalCenter; text: tab.paper?.name ?? ""; color: tab.here ? Theme.onColor : Theme.ink }
                GlyphButton { anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } width: 30; height: 30; activeFocusOnTab: false; face: "transparent"; mark: tab.here ? Theme.onColor : Theme.soft; glyph: "x"; label: ""; Accessible.name: "Close"; onClicked: win.closeTab(tab.index) }
            }
        }
        Row {
            id: tools
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 6
            GlyphButton { face: Theme.well; glyph: "plus"; label: "New"; onClicked: { win.add(); Sound.play("open"); } }
            GlyphButton { face: Theme.well; glyph: "files"; label: "Open"; onClicked: win.open() }
            GlyphButton { face: Theme.well; glyph: "check"; label: "Save"; on: win.here?.paper.modified ?? false; onClicked: { win.save(); win.here?.take(); } }
            GlyphButton { face: Theme.well; glyph: "search"; label: "Find"; on: finder.visible; onClicked: if (finder.visible) finder.close(); else finder.open(false) }
            GlyphButton {
                id: more
                face: Theme.well
                glyph: "dots"
                label: "More"
                onClicked: {
                    const p = mapToItem(menu, width, height + 6);
                    menu.open(p.x - 270, p.y, [["doc", "Save as", () => win.saveAs()], ["print", "Print", () => win.printIt()], ["rename", "Find and replace", () => finder.open(true)], ["list", "Go to a line", () => finder.openLine()], ["code", "Kind of text", () => langs.open()], null,
                        [win.wrap ? "check" : "minus", "Wrap long lines", () => win.wrap = !win.wrap], [win.lines ? "check" : "minus", "Line numbers", () => win.lines = !win.lines],
                        [win.typewriter ? "check" : "minus", "Always even letters", () => win.typewriter = !win.typewriter], null,
                        ["plus", "Bigger", () => win.size = Math.min(40, win.size + 2)], ["minus", "Smaller", () => win.size = Math.max(9, win.size - 2)]]);
                }
            }
        }
    }
    FindBar { id: finder; anchors { top: top.bottom; left: parent.left; right: parent.right } page: win.here; onClosed: win.here?.take(); onSaid: t => toast.say(t) }
    Item {
        anchors { left: parent.left; right: parent.right; top: finder.visible ? finder.bottom : top.bottom; bottom: foot.top }
        Repeater {
            id: pages
            model: tabs
            Page { required property int index; anchors.fill: parent; visible: win.current === index; size: win.size; wrap: win.wrap; numbered: win.lines; even: win.typewriter; onSaid: t => toast.say(t); onZoomed: by => win.size = Math.max(9, Math.min(40, win.size + by)) }
        }
        Start { anchors.fill: parent; visible: tabs.count === 1 && (win.here?.paper.blank ?? false) && Shelf.recent.length > 0; onPicked: p => win.openPath(p) }
    }
    Rectangle {
        id: foot
        anchors.bottom: parent.bottom
        width: parent.width
        height: 34
        color: Theme.card
        component Bit: Label { anchors.verticalCenter: parent.verticalCenter; color: Theme.soft; font.pixelSize: 13 }
        Row {
            x: 18
            height: parent.height
            spacing: 22
            Bit { text: win.here ? "Line " + win.here.line + ", column " + win.here.column : "" }
            Bit { text: win.here?.chosen ? win.here.chosen + " chosen" : (win.here?.words ?? 0) + ((win.here?.words ?? 0) === 1 ? " word" : " words") }
            Bit { visible: (win.here?.paper.fixed || win.here?.paper.odd) ?? false; text: "Read only" }
        }
        Row {
            anchors { right: parent.right; rightMargin: 18 }
            height: parent.height
            spacing: 22
            Bit { text: win.here?.paper.details ?? "" }
            Press {
                width: kind.implicitWidth + 12
                height: parent.height
                lift: 1
                activeFocusOnTab: false
                Accessible.name: "Kind of text"
                onClicked: langs.open()
                Bit { id: kind; x: 6; text: win.here?.paper.language ?? ""; color: parent.parent.hovered ? Theme.ink : Theme.soft }
            }
        }
    }
    DropArea { anchors.fill: parent; keys: ["text/uri-list"]; onDropped: d => { if (!d.hasUrls) return; for (const u of d.urls) { const p = Shelf.local(u); if (p) win.openPath(p); } } }
    Toast { id: toast; lift: 54 }
    PrintSheet { id: printer; onFinished: (ok, message) => toast.say(message); onVisibleChanged: if (!visible) win.here?.edit.forceActiveFocus() }
    CardMenu { id: menu; onClosed: win.here?.take() }
    FileSheet {
        id: picker
        onPicked: path => {
            Shelf.setSetting("folder", path.replace(/\/[^/]*$/, ""));
            if (!saving) { win.openPath(path); return; }
            const wrong = win.here.paper.saveAs(path), then = win.afterSave;
            win.afterSave = null;
            if (wrong) { Sound.play("oops"); toast.say(wrong); win.leaving = false; return; }
            Sound.play("tap");
            if (then) then(); else toast.say("Saved");
        }
        onClosed: { if (saving && win.afterSave && !visible) Qt.callLater(() => { if (win.afterSave) { win.afterSave = null; win.leaving = false; } }); win.here?.take(); }
    }
    // Unsaved changes: three answers
    Item {
        id: ask
        property var page: null
        function open(p) { page = p; visible = true; saveIt.forceActiveFocus(); Sound.play("oops"); }
        function over() { visible = false; if (win.leaving) win.leave(); }
        function cancel() { visible = false; win.leaving = false; Sound.play("close"); win.here?.take(); }
        anchors.fill: parent
        visible: false
        z: 70
        Keys.onEscapePressed: cancel()
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: w => w.accepted = true }
        Rectangle { anchors.fill: parent; color: "#7a14161a" }
        Rectangle {
            anchors.centerIn: parent
            width: 460
            height: 196
            radius: Theme.rLarge
            color: Theme.bg
            Label { x: 28; y: 28; width: parent.width - 56; text: "Save your changes?"; font.pixelSize: 22; font.weight: Font.Black }
            Label { x: 28; y: 64; width: parent.width - 56; text: ask.page?.paper.name ?? ""; color: Theme.soft }
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
                spacing: 10
                PillButton { text: "Cancel"; onClicked: ask.cancel() }
                PillButton { text: "Don't save"; onClicked: { Sound.play("close"); ask.visible = false; win.drop(win.current); if (win.leaving) win.leave(); } }
                PillButton { id: saveIt; text: "Save"; strong: true; onClicked: { ask.visible = false; win.save(() => { win.drop(win.current); if (win.leaving) win.leave(); }); } }
            }
        }
    }
    // What kind of text it is, for the colors
    Item {
        id: langs
        property var all: []
        function open() { if (!all.length) all = win.here.paper.languages(); box.text = ""; visible = true; box.take(); Sound.play("open"); }
        function close() { visible = false; win.here?.take(); }
        function choose(n) { win.here.paper.setLanguage(n); Sound.play("tap"); close(); }
        readonly property var shown: { const t = box.text.trim().toLowerCase(); return t ? all.filter(n => n.toLowerCase().includes(t)) : all; }
        anchors.fill: parent
        visible: false
        z: 65
        Keys.onEscapePressed: { Sound.play("close"); close(); }
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: langs.close(); onWheel: w => w.accepted = true }
        Rectangle { anchors.fill: parent; color: "#7a14161a" }
        Rectangle {
            anchors.centerIn: parent
            width: 380
            height: Math.min(460, parent.height - 60)
            radius: Theme.rLarge
            color: Theme.bg
            MouseArea { anchors.fill: parent }
            FieldBox { id: box; x: 16; y: 16; width: parent.width - 32; hint: "Kind of text"; glyph: "search"; onAccepted: if (langs.shown.length) langs.choose(langs.shown[0]) }
            ListView {
                anchors { fill: parent; margins: 16; topMargin: 74 }
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: langs.shown
                delegate: Press {
                    id: lg
                    required property string modelData
                    width: ListView.view.width
                    height: 40
                    lift: 1
                    ring: false
                    quiet: true
                    activeFocusOnTab: false
                    Accessible.name: modelData
                    onClicked: langs.choose(modelData)
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: lg.hovered ? Theme.card : "transparent" }
                    Label { x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter; text: lg.modelData }
                }
            }
        }
    }
}
