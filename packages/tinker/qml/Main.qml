import QtQuick
import Nos.Core
import Tinker

Window {
    id: win
    required property string appName
    width: 840
    height: 520
    minimumWidth: 380
    minimumHeight: 240
    visible: true
    color: Theme.card
    title: (current?.title ?? "") + " - " + appName

    property int at: 0
    property int fontSize: Math.max(7, Math.min(32, Number(Helper.setting("size", 12))))
    readonly property var current: terms.count > at ? terms.itemAt(at)?.item ?? null : null
    property bool sure: false
    onFontSizeChanged: Helper.setSetting("size", fontSize)
    onAtChanged: Qt.callLater(() => current?.take())
    onClosing: e => {
        if (sure) return;
        let n = 0;
        for (let i = 0; i < terms.count; i++) { const t = terms.itemAt(i)?.item; t?.look(); if (t?.busy) n++; }
        if (n === 0) return;
        e.accepted = false;
        ask(n === 1 ? "Something is still running" : n + " things are still running", "Closing stops " + (n === 1 ? "it." : "them."), "Close anyway", () => { sure = true; win.close(); });
    }

    ListModel { id: tabs }
    Component.onCompleted: tabs.append({ key: 0, folder: Helper.folder, first: true })
    property int nextKey: 1

    function add() { current?.look(); tabs.append({ key: nextKey++, folder: current?.folder ?? Helper.folder, first: false }); at = tabs.count - 1; Sound.play("open"); }
    function drop(i) {
        if (tabs.count <= 1) { sure = true; win.close(); return; }
        tabs.remove(i);
        at = Math.min(at > i ? at - 1 : at, tabs.count - 1);
        Qt.callLater(() => current?.take());
        Sound.play("close");
    }
    function closeTab(i) {
        const t = terms.itemAt(i)?.item;
        t?.look();
        if (t?.busy) ask("Something is still running", "Closing this tab stops " + t.title + ".", "Close anyway", () => drop(i)); else drop(i);
    }
    function zoom(by) { fontSize = by === 0 ? 12 : Math.max(7, Math.min(32, fontSize + by)); }
    function paste() {
        const text = Helper.clipboard();
        // Pasted lines run as they arrive, so several at once deserve a look.
        const lines = text.replace(/\n+$/, "").split("\n");
        current?.look();
        if (lines.length > 1 && !current?.busy) ask("Paste " + lines.length + " lines?", lines.slice(0, 4).join("\n").slice(0, 220) + (lines.length > 4 ? "\n..." : ""), "Paste", () => current?.paste());
        else current?.paste();
    }
    function ask(title, text, yes, run) { card.title = title; card.text = text; card.yes = yes; card.run = run; card.visible = true; Sound.play("oops"); no.forceActiveFocus(); }
    function settle() { card.visible = false; menu.visible = false; current?.take(); }

    Shortcut { sequence: "Ctrl+Shift+T"; onActivated: win.add() }
    Shortcut { sequence: "Ctrl+Shift+W"; onActivated: win.closeTab(win.at) }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: Helper.newWindow(win.current?.folder ?? Helper.folder) }
    Shortcut { sequence: "Ctrl+Shift+C"; onActivated: win.current?.copy() }
    Shortcut { sequence: "Ctrl+Shift+V"; onActivated: win.paste() }
    Shortcut { sequences: ["Ctrl++", "Ctrl+="]; onActivated: win.zoom(1) }
    Shortcut { sequence: "Ctrl+-"; onActivated: win.zoom(-1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: win.zoom(0) }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: win.at = (win.at + 1) % tabs.count }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: win.at = (win.at + tabs.count - 1) % tabs.count }

    // Tabs, once there are two
    Item {
        id: bar
        width: parent.width
        height: tabs.count > 1 ? 50 : 0
        visible: height > 0
        Behavior on height { NumberAnimation { duration: Theme.fast; easing.type: Theme.out } }
        Row {
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Repeater {
                model: tabs
                Press {
                    id: tab
                    required property int index
                    readonly property bool here: index === win.at
                    width: Math.min(190, (win.width - 90) / tabs.count - 6)
                    height: 38
                    lift: 1
                    activeFocusOnTab: false
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    Accessible.name: label.text
                    onClicked: b => { if (b === Qt.MiddleButton) win.closeTab(index); else { win.at = index; Sound.play("tap"); win.current?.take(); } }
                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: tab.here ? Theme.a : tab.hovered ? Theme.well : "transparent"
                        Label { id: label; x: 14; width: parent.width - 46; anchors.verticalCenter: parent.verticalCenter; text: terms.itemAt(tab.index)?.item?.title ?? ""; color: tab.here ? Theme.onColor : Theme.ink; font.pixelSize: 14 }
                        Press {
                            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            width: 26
                            height: 26
                            activeFocusOnTab: false
                            Accessible.name: "Close tab"
                            onClicked: win.closeTab(tab.index)
                            Glyph { anchors.centerIn: parent; width: 12; height: 12; name: "x"; color: tab.here ? Theme.onColor : Theme.soft }
                        }
                    }
                }
            }
        }
        Press {
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            width: 38
            height: 38
            activeFocusOnTab: false
            Accessible.name: "New tab"
            onClicked: win.add()
            Rectangle { anchors.fill: parent; radius: 12; color: Theme.well; Glyph { anchors.centerIn: parent; width: 18; height: 18; name: "plus"; color: Theme.ink } }
        }
    }
    Repeater {
        id: terms
        model: tabs
        Loader {
            id: slot
            required property int index
            required property string folder
            required property bool first
            anchors { left: parent?.left; right: parent?.right; top: bar.bottom; bottom: parent?.bottom }
            visible: index === win.at
            sourceComponent: Term {
                first: slot.first
                startIn: slot.folder
                fontSize: win.fontSize
                onEnded: win.drop(slot.index)
                onMenuWanted: (x, y) => menu.open(x, y)
                onZoomed: by => win.zoom(by)
            }
            onLoaded: if (visible) item.take()
        }
    }

    // Menu
    Item {
        id: menu
        anchors.fill: parent
        visible: false
        z: 30
        function open(x, y) { box.x = Math.min(width - box.width - 8, x); box.y = Math.min(height - box.height - 8, y); visible = true; Sound.play("tap"); }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: win.settle() }
        Rectangle {
            id: box
            width: 230
            height: list.height + 16
            radius: Theme.r
            color: Theme.card
            border.width: 2
            border.color: Theme.line
            Column {
                id: list
                x: 8
                y: 8
                width: parent.width - 16
                Repeater {
                    model: [["copy", "Copy", () => win.current.copy()], ["paste", "Paste", () => win.paste()], ["plus", "New tab", () => win.add()], ["trash", "Clear", () => win.current.clear()], ["search", "Bigger text", () => win.zoom(1)], ["search", "Smaller text", () => win.zoom(-1)]]
                    Press {
                        id: it
                        required property var modelData
                        width: list.width
                        height: 38
                        lift: 1
                        Accessible.name: modelData[1]
                        onClicked: { const run = modelData[2]; win.settle(); run(); }
                        Rectangle { anchors.fill: parent; radius: Theme.rSmall; color: it.hovered ? Theme.well : "transparent" }
                        Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; name: it.modelData[0]; color: Theme.ink }
                        Label { x: 38; anchors.verticalCenter: parent.verticalCenter; text: it.modelData[1] }
                    }
                }
            }
        }
    }
    // Question
    Item {
        id: card
        property string title
        property string text
        property string yes
        property var run
        anchors.fill: parent
        visible: false
        z: 40
        Rectangle { anchors.fill: parent; color: "#881b1e28"; MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: w => w.accepted = true } }
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(440, card.width - 40)
            height: words.height + 124
            radius: Theme.rLarge
            color: Theme.card
            Keys.onEscapePressed: win.settle()
            Column {
                id: words
                x: 26
                y: 28
                width: parent.width - 52
                spacing: 8
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; font.pixelSize: 21; font.weight: Font.Black; text: card.title }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WrapAnywhere; maximumLineCount: 6; color: Theme.soft; text: card.text }
            }
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
                spacing: 12
                PillButton { id: no; text: "Not now"; onClicked: win.settle(); Keys.onRightPressed: yes.forceActiveFocus() }
                PillButton { id: yes; text: card.yes; strong: true; Keys.onLeftPressed: no.forceActiveFocus(); onClicked: { const run = card.run; win.settle(); run(); } }
            }
        }
    }
}
