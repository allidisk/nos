import QtQuick
import Nos.Core
import Photos

Window {
    id: win
    required property string appName
    width: 1040
    height: 660
    minimumWidth: 640
    minimumHeight: 440
    visible: true
    color: Theme.bg
    title: (page === "wall" ? placeName : Library.title(current)) + " - " + appName

    property string page: "wall"      // wall, view or edit
    property string current: ""       // the picture being looked at
    readonly property string placeName: Library.view === "all" ? "All photos" : Library.view === "hearts" ? "Favorites" : Library.view.split("/").pop()
    property int wasVisibility: Window.Windowed

    Component.onCompleted: if (Library.startFile) { current = Library.startFile; page = "view"; viewer.take(); } else wall.take()

    function open(path) { current = path; page = "view"; viewer.take(); Sound.play("open"); }
    function back() {
        viewer.slides = false;
        if (visibility === Window.FullScreen) unfull();
        page = "wall";
        wall.show(current);
        wall.take();
        Sound.play("close");
    }
    function edit() { if (Library.moves(current)) { toast.say("Moving pictures can't be changed here."); return; } editor.begin(current); page = "edit"; Sound.play("open"); }
    function full() { if (visibility === Window.FullScreen) return; wasVisibility = visibility; showFullScreen(); }
    function unfull() { if (wasVisibility === Window.Maximized) showMaximized(); else showNormal(); }
    function toggleFull() { if (visibility === Window.FullScreen) unfull(); else full(); }
    function remove(paths) {
        const n = Library.trash(paths);
        if (n === 0) { Sound.play("oops"); toast.say("That could not be moved to the trash."); return 0; }
        Sound.play("close");
        toast.say(n < paths.length ? n + " of " + paths.length + " moved to the trash" : n === 1 ? "Moved to the trash" : n + " pictures moved to the trash", "Undo", () => {
            if (!Library.undoTrash()) toast.say("Not everything could come back.");
        });
        return n;
    }
    function copied(paths) { Library.copy(paths); toast.say(paths.length === 1 ? "Copied" : paths.length + " pictures copied"); Sound.play("tap"); }

    Rectangle {
        id: side
        width: 218
        height: parent.height
        visible: win.page === "wall"
        color: Theme.card
        component Tab: Press {
            id: tab
            property string text
            property string glyph
            property string cover
            property color tile
            property bool here: false
            property int count: 0
            width: 194
            height: 46
            lift: 1
            Accessible.name: text
            Rectangle {
                anchors.fill: parent
                radius: Theme.r
                color: tab.here ? Theme.a : tab.hovered ? Theme.well : "transparent"
                Rectangle { visible: tab.glyph !== ""; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 9; color: tab.tile; Glyph { anchors.centerIn: parent; width: 17; height: 17; name: tab.glyph } }
                Rectangle { visible: tab.glyph === "" && face.status !== Image.Ready; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 9; color: "#ffa9bd"; Glyph { anchors.centerIn: parent; width: 17; height: 17; name: "picture" } }
                Image { id: face; visible: tab.glyph === ""; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; source: tab.glyph === "" ? Library.thumb(tab.cover) : ""; sourceSize: Qt.size(64, 64); asynchronous: true }
                Label { x: 48; width: parent.width - 92; anchors.verticalCenter: parent.verticalCenter; text: tab.text; color: tab.here ? Theme.onColor : Theme.ink }
                Label { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } text: tab.count || ""; color: tab.here ? Theme.onColor : Theme.soft; font.pixelSize: 13 }
            }
        }
        function go(v) { Library.view = v; wall.clear(); wall.toStart(); Sound.play("tap"); wall.take(); }
        Column {
            id: fixed
            x: 12
            y: 12
            spacing: 4
            Tab { text: "All photos"; glyph: "picture"; tile: "#ffa9bd"; here: Library.view === "all"; onClicked: side.go("all") }
            Tab { text: "Favorites"; glyph: "heartfull"; tile: "#ffd25e"; here: Library.view === "hearts"; onClicked: side.go("hearts") }
            Item { width: 1; height: 8 }
            Label { x: 10; text: "Folders"; color: Theme.soft; font.pixelSize: 13; visible: folders.count > 0 }
        }
        ListView {
            id: folders
            anchors { left: parent.left; leftMargin: 12; right: parent.right; top: fixed.bottom; topMargin: 6; bottom: parent.bottom; bottomMargin: 10 }
            clip: true
            spacing: 4
            model: Library.folders
            boundsBehavior: Flickable.StopAtBounds
            delegate: Tab { required property var modelData; text: modelData.name; cover: modelData.cover; count: modelData.count; here: Library.view === modelData.path; onClicked: side.go(modelData.path) }
        }
    }
    Wall {
        id: wall
        anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
        visible: win.page === "wall"
        onOpened: path => win.open(path)
        onMenuWanted: (x, y, paths) => {
            const p = mapToItem(menu, x, y), one = paths.length === 1;
            const items = [];
            if (one) items.push(["picture", "Open", () => win.open(paths[0])]);
            const all = paths.every(q => Library.heart(q));
            items.push([all ? "heartfull" : "heart", all ? "Not a favorite" : "Favorite", () => paths.forEach(q => Library.setHeart(q, !all))]);
            items.push(["copy", "Copy", () => win.copied(paths)]);
            if (one) items.push(["print", "Print", () => win.printIt(paths[0])]);
            if (one) items.push(["files", "Show in Toadstool", () => Library.showInFolder(paths[0])]);
            items.push(null, ["trash", "Move to the trash", () => { win.remove(paths); wall.clear(); }]);
            menu.open(p.x, p.y, items);
        }
        onTrashWanted: paths => { win.remove(paths); clear(); }
        onCopyWanted: paths => win.copied(paths)
    }
    Viewer {
        id: viewer
        anchors.fill: parent
        visible: win.page === "view"
        path: win.current
        isFull: win.visibility === Window.FullScreen
        onMoved: path => win.current = path
        onClosed: win.back()
        onFullWanted: win.toggleFull()
        onEditWanted: win.edit()
        onCopyWanted: win.copied([win.current])
        onTrashWanted: {
            const i = Library.indexOf(win.current), gone = win.current;
            const next = Library.path(i + 1) || Library.path(i - 1);
            if (win.remove([gone]) === 0) return;
            if (next) win.current = next; else win.back();
        }
        onMenuWanted: (x, y) => menu.open(x, y, [
            ["rename", "Change", () => win.edit()],
            ["copy", "Copy", () => win.copied([win.current])],
            ["print", "Print", () => win.printIt(win.current)],
            ["files", "Show in Toadstool", () => Library.showInFolder(win.current)],
            ["info", "About this picture", () => viewer.about = true],
            null, ["trash", "Move to the trash", () => viewer.trashWanted()]])
    }
    EditPage {
        id: editor
        anchors.fill: parent
        visible: win.page === "edit"
        onClosed: { win.page = "view"; viewer.take(); Sound.play("close"); }
        onSaved: (path, note) => {
            win.page = "view";
            win.current = path;
            viewer.refresh();
            viewer.take();
            Library.rescan();
            Sound.play("open");
            toast.say(note || "Saved as " + Library.title(path));
        }
        onSaid: text => { Sound.play("oops"); toast.say(text); }
    }
    Toast { id: toast; lift: win.page === "view" ? 106 : 26 }
    PrintSheet { id: printer; onFinished: (ok, message) => toast.say(message) }
    Shortcut { sequence: "Ctrl+P"; enabled: win.page === "view" && !printer.visible; onActivated: win.printIt(win.current) }
    function printIt(path) { if (path) printer.printFile(path, path.replace(/^.*\//, ""), true); }
    CardMenu { id: menu; onClosed: if (win.page === "wall") wall.take(); else if (win.page === "view") viewer.take() }
}
