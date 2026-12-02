import QtQuick
import Nos.Core
import Shots

Window {
    id: win
    required property string appName
    width: 1000
    height: 640
    minimumWidth: 780
    minimumHeight: 520
    visible: Studio.open
    color: Theme.bg
    title: appName
    onClosing: Studio.open = false
    onVisibleChanged: if (visible) photo.forceActiveFocus()

    Rectangle {
        id: side
        width: 300
        height: parent.height
        color: Theme.card
        component Big: Press {
            id: big
            property string text
            property string hint
            property string glyph
            property color tile
            width: 268
            height: 86
            lift: 1.02
            Accessible.name: text
            Rectangle {
                anchors.fill: parent
                radius: Theme.rLarge
                color: big.tile
                Glyph { x: 22; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; name: big.glyph }
                Label { x: 82; y: 20; text: big.text; font.pixelSize: 20; font.weight: Font.Black; color: Theme.onColor }
                Label { x: 82; y: 48; text: big.hint; font.pixelSize: 13; color: Theme.onColor; opacity: 0.75 }
            }
        }
        Column {
            x: 16
            y: 16
            spacing: 10
            Big { id: photo; text: "Picture"; hint: "Print Screen"; glyph: "camera"; tile: Theme.b; onClicked: Studio.pick(false) }
            Big { text: "Video"; hint: "Windows key, Shift, R"; glyph: "record"; tile: "#ff9f94"; onClicked: Studio.pick(true) }
        }
        Flickable {
            anchors { fill: parent; topMargin: 216; bottomMargin: 8 }
            contentHeight: opts.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: opts
                x: 8
                width: 284
                component Head: Label { x: 14; height: 32; verticalAlignment: Text.AlignBottom; color: Theme.soft; font.pixelSize: 13 }
                component Opt: SwitchRow { property string key; width: 284; on: Studio.options[key]; onToggled: v => Studio.setOption(key, v) }
                Head { text: "Pictures" }
                Opt { text: "Copy it too"; key: "copy" }
                Opt { text: "Show the pointer"; key: "pointer" }
                Head { text: "Videos" }
                Opt { text: "Computer sound"; key: "sound" }
                Opt { text: "Microphone"; key: "mic" }
                Opt { text: "Show the pointer"; key: "videoPointer" }
                Opt { text: "Extra smooth"; hint: "60 pictures a second"; key: "smooth" }
                Opt { text: "Count to three first"; key: "count" }
            }
        }
    }
    Label { x: 326; y: 22; text: "Captures"; font.pixelSize: 24; font.weight: Font.Black }
    GridView {
        id: grid
        anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; topMargin: 66 }
        readonly property int columns: Math.max(1, Math.floor(width / 216))
        cellWidth: Math.floor(width / columns)
        cellHeight: Math.round(cellWidth * 0.66) + 34
        clip: true
        bottomMargin: 14
        boundsBehavior: Flickable.StopAtBounds
        model: Studio.shelf.length
        delegate: Item {
            id: cell
            required property int index
            readonly property var it: Studio.shelf[index] ?? ({ path: "", video: false, thumb: "" })
            width: grid.cellWidth
            height: grid.cellHeight
            Press {
                id: tile
                anchors { fill: parent; margins: 7 }
                lift: 1.02
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                Accessible.name: Studio.timeOf(cell.it.path)
                onClicked: b => {
                    if (b !== Qt.RightButton) { Sound.play("open"); Studio.openFile(cell.it.path); return; }
                    const p = mapToItem(menu, width / 2, height / 2), path = cell.it.path, items = [["doc", "Open", () => Studio.openFile(path)]];
                    if (!cell.it.video) items.push(["rename", "Edit", () => Studio.editFile(path)]);
                    items.push(["copy", "Copy", () => { Studio.copyFile(path); toast.say("Copied"); }], ["files", "Show in Toadstool", () => Studio.showFile(path)], null, ["trash", "Move to the trash", () => win.remove(path)]);
                    menu.open(p.x, p.y, items);
                }
                Rectangle {
                    width: parent.width
                    height: parent.height - 28
                    radius: Theme.r
                    color: Theme.card
                    clip: true
                    Image { id: pic; anchors { fill: parent; margins: 6 } source: cell.it.thumb; sourceSize: Qt.size(480, 480); fillMode: Image.PreserveAspectFit; asynchronous: true }
                    Glyph { visible: pic.status !== Image.Ready; anchors.centerIn: parent; width: 44; height: 44; name: cell.it.video ? "video" : "picture"; color: Theme.soft }
                    Rectangle { visible: cell.it.video && pic.status === Image.Ready; anchors.centerIn: parent; width: 48; height: 48; radius: 24; color: "#ffffff"; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "play" } }
                }
                Label { anchors { left: parent.left; leftMargin: 4; right: parent.right; bottom: parent.bottom } text: Studio.timeOf(cell.it.path); color: Theme.soft; font.pixelSize: 13 }
            }
        }
    }
    function remove(path) {
        if (!Studio.trash(path)) { Sound.play("oops"); toast.say("That could not be moved to the trash."); return; }
        Sound.play("close");
        toast.say("Moved to the trash", "Undo", () => { if (!Studio.undoTrash()) toast.say("It could not come back."); });
    }
    Column {
        visible: Studio.shelf.length === 0
        anchors.centerIn: grid
        spacing: 12
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; radius: 27; color: "#ff9f94"; Glyph { anchors.centerIn: parent; width: 50; height: 50; name: "camera" } }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Nothing captured yet"; font.pixelSize: 24; font.weight: Font.Black }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Press Print Screen at any time."; color: Theme.soft }
    }
    Toast { id: toast }
    CardMenu { id: menu; onClosed: photo.forceActiveFocus() }

    Connections {
        target: Studio
        function onSnapped() { Sound.play("snap"); }
        function onRaiseWanted() { if (!Studio.open) return; win.visible = true; if (win.visibility === Window.Minimized) win.showNormal(); win.raise(); win.requestActivate(); }
        function onSaid(text) { toast.say(text); }
        function onChanged() {
            // Out of the way while something is being picked or recorded.
            const busy = Studio.stage !== "idle" && Studio.stage !== "save";
            if (Studio.open && busy) win.visible = false;
        }
    }
    Instantiator {
        model: Studio.stage === "pick" ? Studio.frozen : []
        delegate: Picker {}
    }
    Instantiator { model: (Studio.stage === "wait" || (Studio.stage === "count" && Studio.left > 0)) ? 1 : 0; delegate: Count {} }
    Instantiator { model: (Studio.stage === "record") ? 1 : 0; delegate: Around {} }
    Instantiator { model: (!!Studio.saved.path) ? 1 : 0; delegate: Saved {} }
}
