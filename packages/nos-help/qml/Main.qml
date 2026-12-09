import QtQuick
import Nos.Core
import Guide

Window {
    id: win
    required property string appName
    property string current: ""
    width: 1080
    height: 720
    minimumWidth: 760
    minimumHeight: 480
    visible: true
    color: Theme.bg
    title: (guide.title ? guide.title + " - " : "") + appName

    readonly property var guide: Guides.guide(current)
    property var past: []
    readonly property var found: find.text.trim() ? Guides.find(find.text) : []
    // The list on the left: headings and guides, or what was found.
    readonly property var rows: {
        if (find.text.trim()) return found;
        const out = [];
        for (const g of Guides.groups) {
            const inIt = Guides.list.filter(x => x.group === g.id);
            if (inIt.length) out.push({ head: g.name }, ...inIt);
        }
        return out;
    }

    Component.onCompleted: { if (!Guides.guide(current).id) current = Guides.list.length ? Guides.list[0].id : ""; page.take(); }

    // Another start of Help asked for a guide (see main.cpp).
    function openGuide(id) { if (Guides.guide(id).id) go(id); }
    function go(id) {
        if (id === current || !Guides.guide(id).id) return;
        past = past.concat([current]);
        current = id;
        flick.contentY = 0;
        Sound.play("tap");
    }
    function back() {
        if (!past.length) return;
        current = past[past.length - 1];
        past = past.slice(0, -1);
        flick.contentY = 0;
        Sound.play("close");
    }
    // Up and down the list, skipping the headings.
    function step(by) {
        const list = rows.filter(r => !r.head);
        if (!list.length) return;
        const i = list.findIndex(r => r.id === current);
        const next = list[Math.max(0, Math.min(list.length - 1, i < 0 ? 0 : i + by))];
        go(next.id);
        side.positionViewAtIndex(rows.indexOf(next), ListView.Contain);
    }
    function link(url) {
        if (url.startsWith("help:")) go(url.slice(5));
        else if (url.startsWith("run:")) { if (!Guides.run(decodeURIComponent(url.slice(4)))) toast.say("That isn't on this computer."); else Sound.play("open"); }
    }

    Shortcut { sequence: "Ctrl+F"; onActivated: { find.take(); find.pick(0, find.text.length); } }
    Shortcut { sequences: ["Alt+Left", "Back"]; onActivated: win.back() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: win.close() }

    // ---------- every guide
    Rectangle {
        id: left
        width: 300
        height: parent.height
        color: Theme.card
        Column {
            id: leftTop
            x: 16; y: 16
            width: parent.width - 32
            spacing: 12
            Row {
                spacing: 12
                Image { width: 40; height: 40; source: "image://icon/org.nos.Help"; sourceSize: Qt.size(80, 80) }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: win.appName; font.pixelSize: 17; font.weight: Font.Black }
                    Label { text: "How things work in nOS"; color: Theme.soft; font.pixelSize: 13 }
                }
            }
            FieldBox {
                id: find
                width: parent.width
                glyph: "search"
                hint: "What do you want to do?"
                onAccepted: { const r = win.found[0]; if (r) { win.go(r.id); page.take(); } }
                Keys.onDownPressed: { const r = win.found[0]; if (r) win.go(r.id); page.take(); }
                Keys.onEscapePressed: { text = ""; page.take(); }
            }
        }
        ListView {
            id: side
            anchors { top: leftTop.bottom; topMargin: 10; left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
            clip: true
            spacing: 2
            model: win.rows
            boundsBehavior: Flickable.StopAtBounds
            delegate: Item {
                id: row
                required property var modelData
                width: ListView.view.width
                height: modelData.head ? 38 : modelData.line ? 66 : 46
                Label { visible: !!row.modelData.head; x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; text: row.modelData.head ?? ""; color: Theme.soft; font.pixelSize: 13 }
                Press {
                    id: hit
                    visible: !row.modelData.head
                    anchors.fill: parent
                    lift: 1
                    Accessible.name: row.modelData.title ?? ""
                    onClicked: win.go(row.modelData.id)
                    readonly property bool here: row.modelData.id === win.current
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: hit.here ? Theme.a : hit.hovered ? Theme.well : "transparent" }
                    Tile { x: 8; anchors.verticalCenter: parent.verticalCenter; side: 30; info: row.modelData }
                    Column {
                        x: 48
                        width: parent.width - 58
                        anchors.verticalCenter: parent.verticalCenter
                        Label { width: parent.width; elide: Text.ElideRight; text: row.modelData.title ?? ""; color: hit.here ? Theme.onColor : Theme.ink }
                        Label { visible: !!row.modelData.line; width: parent.width; elide: Text.ElideRight; maximumLineCount: 1; text: row.modelData.line ?? ""; font.pixelSize: 13; color: hit.here ? Theme.onColor : Theme.soft }
                    }
                }
            }
            Label { anchors.centerIn: parent; visible: parent.count === 0; width: parent.width - 40; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: find.text.trim() ? "Nothing about that yet. Try other words." : "No guides were found."; color: Theme.soft }
        }
    }

    // A guide's tile: its app's icon, or an nOS drawing on a color.
    component Tile: Item {
        id: t
        property var info
        property int side: 30
        width: side; height: side
        Image { visible: !!t.info?.icon; anchors.fill: parent; source: t.info?.icon ? "image://icon/" + t.info.icon : ""; sourceSize: Qt.size(t.side * 2, t.side * 2) }
        Rectangle {
            visible: !t.info?.icon
            anchors.fill: parent
            radius: t.side * 0.3
            color: t.info?.color || "#c9ced8"
            Glyph { anchors.centerIn: parent; width: t.side * 0.58; height: width; name: t.info?.glyph || "info" }
        }
    }

    // ---------- the guide
    FocusScope {
        id: page
        anchors { left: left.right; right: parent.right; top: parent.top; bottom: parent.bottom }
        function take() { flick.forceActiveFocus(); }
        Rectangle {
            id: bar
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 14 }
            height: 72
            radius: Theme.rLarge
            color: Theme.card
            GlyphButton {
                id: backButton
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: win.past.length > 0
                glyph: "back"
                label: "Back"
                onClicked: win.back()
            }
            Tile { id: big; x: backButton.visible ? 64 : 16; anchors.verticalCenter: parent.verticalCenter; side: 44; info: win.guide }
            Label {
                anchors { left: big.right; leftMargin: 14; right: openIt.visible ? openIt.left : parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                elide: Text.ElideRight
                text: win.guide.title ?? ""
                font.pixelSize: 24
                font.weight: Font.Black
            }
            PillButton {
                id: openIt
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                visible: !!win.guide.open
                strong: true
                text: win.guide.button || "Open it"
                onClicked: win.link("run:" + encodeURIComponent(win.guide.open))
            }
        }
        Rectangle {
            anchors { top: bar.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 14 }
            radius: Theme.rLarge
            color: Theme.card
            Flickable {
                id: flick
                anchors { fill: parent; margins: 6 }
                contentWidth: width
                contentHeight: text.height + 60
                clip: true
                focus: true
                boundsBehavior: Flickable.StopAtBounds
                function scrollBy(d) { contentY = Math.max(0, Math.min(contentHeight - height, contentY + d)); }
                Keys.onPressed: e => {
                    e.accepted = true;
                    if (e.key === Qt.Key_Up && e.modifiers & Qt.AltModifier) win.step(-1);
                    else if (e.key === Qt.Key_Down && e.modifiers & Qt.AltModifier) win.step(1);
                    else if (e.key === Qt.Key_Up) flick.scrollBy(-60);
                    else if (e.key === Qt.Key_Down) flick.scrollBy(60);
                    else if (e.key === Qt.Key_PageUp) flick.scrollBy(-flick.height + 60);
                    else if (e.key === Qt.Key_PageDown || e.key === Qt.Key_Space) flick.scrollBy(flick.height - 60);
                    else if (e.key === Qt.Key_Home) flick.contentY = 0;
                    else if (e.key === Qt.Key_End) flick.scrollBy(flick.contentHeight);
                    else if (e.key === Qt.Key_Backspace) win.back();
                    else if (e.text.length === 1 && e.text.trim() && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier))) { find.text = e.text; find.take(); }
                    else e.accepted = false;
                }
                Text {
                    id: text
                    x: Math.max(30, (flick.width - 720) / 2)
                    y: 26
                    width: Math.min(720, flick.width - 60)
                    textFormat: Text.RichText
                    text: Guides.body(win.current, Theme.ink)
                    wrapMode: Text.Wrap
                    font.family: Theme.font
                    font.pixelSize: 17
                    color: Theme.ink
                    linkColor: Theme.ink
                    onLinkActivated: url => win.link(url)
                    HoverHandler { cursorShape: text.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                }
            }
        }
    }

    Toast { id: toast }
}
