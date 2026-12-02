import QtQuick
import Nos.Core
import Writing

// Finding, replacing, and going to a line.
Rectangle {
    id: bar
    property Page page
    property bool replacing: false
    property bool lining: false
    property bool exact: false
    property bool words: false
    property var found: ({})
    signal closed()
    signal said(string text)
    visible: false
    height: visible ? (replacing ? 116 : 62) : 0
    color: Theme.well
    function open(replace) {
        lining = false;
        replacing = replace;
        visible = true;
        const e = page?.edit;
        if (e && page.chosen > 0 && page.chosen < 100 && page.paper.lineOf(e.selectionStart) === page.paper.lineOf(e.selectionEnd)) what.text = e.selectedText;
        what.take();
        what.pick(0, what.text.length);
        look(false, true);
    }
    function openLine() { lining = true; replacing = false; visible = true; number.text = ""; number.take(); }
    function close() { if (!visible) return; visible = false; Sound.play("close"); closed(); }
    // still: from where the match begins, so typing more keeps the same one
    function look(back, still) {
        if (!page || !what.text) { found = {}; return; }
        const e = page.edit;
        found = page.paper.find(what.text, still || back ? e.selectionStart : e.selectionEnd, back, exact, words);
        if (found.count) page.select(found.from, found.to);
    }
    function next(back) { if (!visible || lining) { open(false); return; } look(back, false); if (found.count) Sound.play("tick"); else Sound.play("wall"); }
    function replaceOne() {
        const e = page.edit;
        if (!found.count || e.selectionStart !== found.from || e.selectionEnd !== found.to) { next(false); return; }
        page.paper.replace(found.from, found.to, other.text);
        e.cursorPosition = found.from + other.text.length;
        look(false, true);
        Sound.play("tap");
    }
    function replaceAll() {
        const n = page.paper.replaceAll(what.text, other.text, exact, words);
        Sound.play(n ? "tap" : "wall");
        said(n === 0 ? "Nothing to replace" : n === 1 ? "Replaced 1" : "Replaced " + n);
        look(false, true);
    }
    Keys.onEscapePressed: close()
    component Toggle: Press {
        id: tg
        property string text
        property bool on
        width: label.implicitWidth + 26
        height: 42
        lift: 1
        Accessible.role: Accessible.CheckBox
        Accessible.name: text
        Accessible.checked: on
        Rectangle { anchors.fill: parent; radius: Theme.r; color: tg.on ? Theme.a : Theme.card; Label { id: label; anchors.centerIn: parent; text: tg.text; font.pixelSize: 14; color: tg.on ? Theme.onColor : Theme.ink } }
    }
    Row {
        x: 12
        y: 10
        spacing: 8
        visible: bar.lining
        FieldBox { id: number; width: 200; height: 42; hint: "Line number"; maximumLength: 9; onAccepted: { const n = parseInt(text); if (n > 0) { bar.visible = false; bar.page.goTo(n); Sound.play("tap"); } else Sound.play("wall"); } }
        PillButton { height: 42; text: "Go"; strong: true; onClicked: number.accepted() }
        GlyphButton { glyph: "x"; label: "Close"; onClicked: bar.close() }
    }
    Row {
        x: 12
        y: 10
        spacing: 8
        visible: !bar.lining
        FieldBox {
            id: what
            width: Math.max(160, Math.min(300, bar.width - 480))
            height: 42
            hint: "Find"
            glyph: "search"
            onEdited: bar.look(false, true)
            onAccepted: bar.next(false)
            Keys.onUpPressed: bar.next(true)
            Keys.onDownPressed: bar.next(false)
        }
        Label { anchors.verticalCenter: parent.verticalCenter; width: 84; horizontalAlignment: Text.AlignHCenter; color: Theme.soft; font.pixelSize: 14; text: !what.text ? "" : bar.found.count ? bar.found.at + " of " + bar.found.count : "None" }
        GlyphButton { glyph: "up"; label: "Before"; onClicked: bar.next(true) }
        GlyphButton { glyph: "download"; label: "Next"; visible: false }
        GlyphButton { label: "Next"; glyph: "up"; rotation: 180; onClicked: bar.next(false) }
        Toggle { text: "Aa"; on: bar.exact; Accessible.name: "Same capitals"; onClicked: { bar.exact = !bar.exact; bar.look(false, true); Sound.play("tap"); } }
        Toggle { text: "Whole words"; on: bar.words; onClicked: { bar.words = !bar.words; bar.look(false, true); Sound.play("tap"); } }
        GlyphButton { glyph: "x"; label: "Close"; onClicked: bar.close() }
    }
    Row {
        x: 12
        y: 62
        spacing: 8
        visible: bar.replacing
        FieldBox { id: other; width: what.width; height: 42; hint: "Replace with"; glyph: "rename"; onAccepted: bar.replaceOne() }
        PillButton { height: 42; text: "Replace"; enabled: !!bar.found.count; onClicked: bar.replaceOne() }
        PillButton { height: 42; text: "Replace all"; enabled: !!bar.found.count; onClicked: bar.replaceAll() }
    }
}
