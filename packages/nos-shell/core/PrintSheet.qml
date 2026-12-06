import QtQuick
import Nos.Core

// Picks a printer and how many copies, then prints. Covers the window it is in.
//   printFile(path, title, fit)  a PDF, picture or text file; fit: make a picture fill the page
//   printText(html, title)       formatted text, laid out on pages here
//   printItem(item, title)       what an item on screen looks like, as a picture filling the page
Item {
    id: sheet
    property string title
    property var job: null
    property string chosen: ""
    property int copies: 1
    property bool sending: false
    signal finished(bool ok, string message)
    anchors.fill: parent
    visible: false
    z: 60

    function printFile(path, words, fit) { begin({ kind: "file", path: path, fit: !!fit }, words); }
    function printText(html, words) { begin({ kind: "text", html: html }, words); }
    function printItem(item, words) { begin({ kind: "item", item: item }, words); }
    function begin(j, words) {
        job = j;
        title = words ?? "";
        copies = 1;
        sending = false;
        chosen = "";
        Printers.watching = true;
        pickDefault();
        visible = true;
        intro.restart();
        keys.forceActiveFocus();
        Sound.play("open");
    }
    function close() {
        if (!visible) return;
        visible = false;
        Printers.watching = false;
        Sound.play("close");
    }
    function pickDefault() {
        if (chosen !== "" && Printers.list.some(p => p.name === chosen)) return;
        chosen = Printers.list.length ? Printers.list[0].name : "";   // the one in use comes first
    }
    readonly property int at: Printers.list.findIndex(p => p.name === chosen)
    function move(d) {
        if (!Printers.list.length) return;
        chosen = Printers.list[Math.max(0, Math.min(Printers.list.length - 1, at + d))].name;
        Sound.play("tick");
    }
    function go() {
        if (sending || chosen === "" || !job) { Sound.play("wall"); return; }
        sending = true;
        Sound.play("tap");
        if (job.kind === "file") Printers.printFile(job.path, title, chosen, copies, job.fit);
        else if (job.kind === "text") Printers.printText(job.html, title, chosen, copies);
        else {
            const p = chosen, n = copies, t = title;
            job.item.grabToImage(r => {
                const f = Printers.scratch("png");
                if (r.saveToFile(f)) Printers.printFile(f, t, p, n, true);
                else { sending = false; sheet.visible = false; Printers.watching = false; sheet.finished(false, "It couldn't be sent to the printer."); }
            });
        }
    }
    Connections {
        target: Printers
        function onChanged() { if (sheet.visible) sheet.pickDefault(); }
        function onSent(ok, message) {
            if (!sheet.sending) return;
            sheet.sending = false;
            sheet.visible = false;
            Printers.watching = false;
            Sound.play(ok ? "close" : "oops");
            sheet.finished(ok, message);
        }
    }

    Keys.onEscapePressed: close()
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }
    Rectangle { anchors.fill: parent; color: "#7a14161a" }
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(520, parent.width - 48)
        height: Math.min(470, parent.height - 40)
        radius: Theme.rLarge
        color: Theme.bg
        NumberAnimation { id: intro; target: card; property: "scale"; from: Theme.med ? 0.94 : 1; to: 1; duration: Theme.fast; easing.type: Theme.spring }
        Rectangle { x: 20; y: 20; width: 44; height: 44; radius: 14; color: Theme.a; Glyph { anchors.centerIn: parent; width: 24; height: 24; name: "print"; color: Theme.onColor } }
        Label { x: 78; y: 18; width: card.width - 140; text: "Print"; font.pixelSize: 22; font.weight: Font.Black }
        Label { x: 78; y: 46; width: card.width - 140; text: sheet.title; color: Theme.soft; elide: Text.ElideMiddle }
        GlyphButton { anchors { right: parent.right; rightMargin: 16 } y: 16; glyph: "x"; label: "Close"; onClicked: sheet.close() }

        Item {
            id: keys        // not the list, which would hand the keys to its first row
            anchors.fill: list
            activeFocusOnTab: true
            Keys.onDownPressed: sheet.move(1)
            Keys.onUpPressed: sheet.move(-1)
            Keys.onRightPressed: if (sheet.copies < 99) { sheet.copies++; Sound.play("tick"); }
            Keys.onLeftPressed: if (sheet.copies > 1) { sheet.copies--; Sound.play("tick"); }
            Keys.onReturnPressed: sheet.go()
            Keys.onEnterPressed: sheet.go()
        }
        ListView {
            id: list
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: copiesRow.top; leftMargin: 16; rightMargin: 16; topMargin: 84; bottomMargin: 12 }
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: Printers.list
            delegate: Press {
                id: row
                required property var modelData
                readonly property bool here: sheet.chosen === modelData.name
                width: list.width
                height: 58
                lift: 1
                ring: false
                quiet: true
                activeFocusOnTab: false
                Accessible.name: modelData.label
                onClicked: { sheet.chosen = modelData.name; keys.forceActiveFocus(); Sound.play("tap"); }
                Rectangle { anchors.fill: parent; radius: Theme.r; color: row.here ? Theme.a : row.hovered ? Theme.card : Theme.well }
                Glyph { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: "print"; color: row.here ? Theme.onColor : Theme.ink }
                Label { x: 50; y: 9; width: parent.width - 64; text: row.modelData.label; font.weight: Font.Bold; elide: Text.ElideRight; color: row.here ? Theme.onColor : Theme.ink }
                Label {
                    x: 50; y: 31; width: parent.width - 64
                    font.pixelSize: 13
                    elide: Text.ElideRight
                    color: row.here ? Theme.onColor : Theme.soft
                    text: (row.modelData.state === "stopped" ? "Stopped" : row.modelData.waiting > 0 ? (row.modelData.waiting === 1 ? "1 thing waiting" : row.modelData.waiting + " things waiting") : "Ready")
                          + (row.modelData.isDefault ? "  ·  The one you use" : "")
                }
            }
            Column {
                visible: list.count === 0
                anchors.centerIn: parent
                width: parent.width - 40
                spacing: 8
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Printers.looking ? "Looking for printers..." : !Printers.working ? "Printing isn't running on this computer." : "No printers found"; font.weight: Font.Bold }
                Label { visible: !Printers.looking && Printers.working; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.soft
                        text: "Turn the printer on. Printers on your network show up here by themselves, and most USB printers do too. Older ones can be added in Settings, Printers." }
            }
        }
        Row {
            id: copiesRow
            anchors { left: parent.left; leftMargin: 20; bottom: parent.bottom; bottomMargin: 20 }
            spacing: 6
            height: 46
            Label { anchors.verticalCenter: parent.verticalCenter; text: "Copies"; font.weight: Font.Bold; rightPadding: 6 }
            GlyphButton { anchors.verticalCenter: parent.verticalCenter; glyph: "minus"; label: "Fewer"; enabled: sheet.copies > 1; opacity: enabled ? 1 : 0.4; onClicked: { sheet.copies--; Sound.play("tick"); } }
            Label { anchors.verticalCenter: parent.verticalCenter; width: 30; horizontalAlignment: Text.AlignHCenter; text: sheet.copies; font.pixelSize: 18; font.weight: Font.Black }
            GlyphButton { anchors.verticalCenter: parent.verticalCenter; glyph: "plus"; label: "More"; enabled: sheet.copies < 99; opacity: enabled ? 1 : 0.4; onClicked: { sheet.copies++; Sound.play("tick"); } }
        }
        Row {
            anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 20 }
            spacing: 8
            PillButton { text: "Cancel"; onClicked: sheet.close() }
            PillButton { strong: true; glyph: "print"; enabled: sheet.chosen !== "" && !sheet.sending; text: sheet.sending ? "Sending..." : "Print"; onClicked: sheet.go() }
        }
    }
}
