import QtQuick
import Nos.Core
import Toadstool

Window {
    id: win
    required property url startUrl
    required property string appName
    width: 1000
    height: 640
    minimumWidth: 620
    minimumHeight: 420
    visible: true
    color: Theme.bg
    title: folder.title + " - " + appName

    readonly property FolderModel dir: folder
    property var past: []
    property var future: []
    property bool grid: Engine.setting("grid", true) === true || Engine.setting("grid", "true") === "true"
    property int anchorRow: -1        // where a Shift selection starts
    property int currentRow: -1
    property url renaming: ""
    readonly property var view: grid ? gridView : listView
    readonly property bool busyWithText: renaming.toString() !== "" || top.searching

    FolderModel {
        id: folder
        sortBy: Engine.setting("sort", "name")
        showHidden: Engine.setting("hidden", false) === true || Engine.setting("hidden", false) === "true"
        Component.onCompleted: url = win.startUrl
        onUrlChanged: { win.currentRow = -1; win.anchorRow = -1; win.renaming = ""; }
    }
    onGridChanged: Engine.setSetting("grid", grid)

    function go(url) {
        if (url.toString() === folder.url.toString()) return;
        past = past.concat([folder.url]);
        future = [];
        folder.url = url;
        Sound.play("tap");
    }
    function back() { if (!past.length) return; future = [folder.url].concat(future); const u = past[past.length - 1]; past = past.slice(0, -1); folder.url = u; Sound.play("tap"); }
    function forward() { if (!future.length) return; past = past.concat([folder.url]); const u = future[0]; future = future.slice(1); folder.url = u; Sound.play("tap"); }
    function up() { const u = folder.parentUrl(); if (u.toString() !== folder.url.toString()) go(u); }
    function openRow(row) {
        if (row < 0) return;
        if (folder.isTrash) { Engine.showInfo([folder.urlAt(row)]); return; }
        if (folder.isDirAt(row)) go(folder.urlAt(row)); else Engine.open(folder.urlAt(row));
    }
    function openSelection() { const urls = folder.selectedUrls; if (urls.length === 1) openRow(folder.rowOf(urls[0])); else for (const u of urls) { const r = folder.rowOf(u); if (!folder.isDirAt(r)) Engine.open(u); } }
    function startRename() { const urls = folder.selectedUrls; if (urls.length === 1 && !folder.isTrash) renaming = urls[0]; }
    function removeSelection() { if (folder.isTrash) Engine.deleteForever(folder.selectedUrls); else Engine.trash(folder.selectedUrls); }
    function focusView() { keys.forceActiveFocus(); }

    // Mouse selection, shared by both views.
    function press(row, modifiers) {
        focusView();
        if (modifiers & Qt.ShiftModifier && anchorRow >= 0) folder.selectRange(anchorRow, row);
        else if (modifiers & Qt.ControlModifier) { folder.select(row, true, true); anchorRow = row; }
        else { if (!folder.isSelected(row)) folder.select(row); anchorRow = row; }
        currentRow = row;
    }
    function moveTo(row, extend) {
        if (folder.count === 0) return;
        row = Math.max(0, Math.min(folder.count - 1, row));
        if (row === currentRow) { Sound.play("wall"); return; }
        currentRow = row;
        if (extend && anchorRow >= 0) folder.selectRange(anchorRow, row); else { folder.select(row); anchorRow = row; }
        view.positionViewAtIndex(row, grid ? GridView.Contain : ListView.Contain);
        Sound.play("tick");
    }

    Connections {
        target: Engine
        function onSound(name) { Sound.play(name); }
        function onNavigate(url) { win.go(url); }
        function onCreated(url) { pending.url = url; pending.tries = 0; pending.restart(); }
    }
    // A new item appears a moment after the job ends; select it once it does.
    Timer {
        id: pending
        property url url
        property int tries: 0
        interval: 120
        onTriggered: {
            const r = folder.rowOf(url);
            if (r >= 0) { folder.select(r); win.currentRow = r; win.anchorRow = r; win.view.positionViewAtIndex(r, GridView.Contain); }
            else if (++tries < 15) restart();
        }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.enabled: !win.busyWithText && !question.visible
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier, alt = e.modifiers & Qt.AltModifier;
            const cols = win.grid ? Math.max(1, Math.floor(gridView.width / gridView.cellWidth)) : 1;
            const cur = win.currentRow;
            e.accepted = true;
            if (alt && e.key === Qt.Key_Left) win.back();
            else if (alt && e.key === Qt.Key_Right) win.forward();
            else if ((alt && e.key === Qt.Key_Up) || e.key === Qt.Key_Backspace) win.up();
            else if (e.key === Qt.Key_Left && win.grid) win.moveTo(cur - 1, shift);
            else if (e.key === Qt.Key_Right && win.grid) win.moveTo(cur + 1, shift);
            else if (e.key === Qt.Key_Up) win.moveTo(cur < 0 ? 0 : cur - cols >= 0 ? cur - cols : cur, shift);
            else if (e.key === Qt.Key_Down) win.moveTo(cur < 0 ? 0 : cur + cols, shift);
            else if (e.key === Qt.Key_Home) win.moveTo(0, shift);
            else if (e.key === Qt.Key_End) win.moveTo(folder.count - 1, shift);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.openSelection();
            else if (e.key === Qt.Key_Delete) { if (shift) Engine.deleteForever(folder.selectedUrls); else win.removeSelection(); }
            else if (e.key === Qt.Key_F2) win.startRename();
            else if (e.key === Qt.Key_F5) folder.reload();
            else if (e.key === Qt.Key_Escape) { menu.close(); folder.clearSelection(); }
            else if (ctrl && e.key === Qt.Key_A) folder.selectAll();
            else if (ctrl && e.key === Qt.Key_C) Engine.copyToClipboard(folder.selectedUrls, false);
            else if (ctrl && e.key === Qt.Key_X && !folder.isTrash) Engine.copyToClipboard(folder.selectedUrls, true);
            else if (ctrl && e.key === Qt.Key_V && !folder.isTrash) Engine.paste(folder.url);
            else if (ctrl && e.key === Qt.Key_Z) Engine.undo();
            else if (ctrl && e.key === Qt.Key_N && !folder.isTrash) Engine.newFolder(folder.url);
            else if (ctrl && e.key === Qt.Key_H) win.toggleHidden();
            else if (ctrl && e.key === Qt.Key_F) top.focusSearch();
            else if (ctrl && e.key === Qt.Key_I) Engine.showInfo(folder.selectedUrls);
            else if (ctrl && e.key === Qt.Key_Q) win.close();
            else e.accepted = false;
        }
        Keys.onMenuPressed: win.openMenu(mapFromItem(body, 60, 60).x, mapFromItem(body, 60, 60).y, folder.selectedCount > 0)

        Sidebar {
            id: side
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: 210
            current: folder.url
            onGo: url => win.go(url)
        }
        TopBar {
            id: top
            anchors { left: side.right; right: parent.right; top: parent.top }
            folder: win.dir
            window: win
        }
        Item {
            id: body
            anchors { left: side.right; right: parent.right; top: top.bottom; bottom: parent.bottom; leftMargin: 14; rightMargin: 8; bottomMargin: 8 }

            // Drop onto empty space, rubber-band select, clear, context menu.
            DropArea {
                anchors.fill: parent
                onDropped: d => { if (d.hasUrls) { Engine.drop(d.urls, folder.url, d.proposedAction === Qt.CopyAction); d.accept(); } }
            }
            MouseArea {
                id: canvas
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.BackButton | Qt.ForwardButton
                property point from
                onPressed: m => {
                    win.renaming = "";
                    win.focusView();
                    if (m.button === Qt.BackButton) { win.back(); return; }
                    if (m.button === Qt.ForwardButton) { win.forward(); return; }
                    menu.close();
                    folder.clearSelection();
                    win.currentRow = -1;
                    if (m.button === Qt.RightButton) { const p = mapToItem(keys, m.x, m.y); win.openMenu(p.x, p.y, false); return; }
                    from = Qt.point(m.x, m.y);
                    band.visible = false;
                }
                onPositionChanged: m => {
                    if (!(m.buttons & Qt.LeftButton)) return;
                    band.x = Math.min(from.x, m.x); band.y = Math.min(from.y, m.y);
                    band.width = Math.abs(m.x - from.x); band.height = Math.abs(m.y - from.y);
                    band.visible = band.width + band.height > 8;
                    const rows = [];
                    for (let i = 0; i < folder.count; i++) {
                        const it = win.view.itemAtIndex(i);
                        if (!it) continue;
                        const p = it.mapToItem(body, 0, 0);
                        if (p.x < band.x + band.width && p.x + it.width > band.x && p.y < band.y + band.height && p.y + it.height > band.y) rows.push(i);
                    }
                    folder.selectRows(rows);
                }
                onReleased: band.visible = false
            }

            GridView {
                id: gridView
                anchors.fill: parent
                visible: win.grid
                clip: true
                acceptedButtons: Qt.NoButton
                model: visible ? folder : null
                cellWidth: width / Math.max(1, Math.floor(width / 148))
                cellHeight: 160
                topMargin: 4
                bottomMargin: 76
                boundsBehavior: Flickable.StopAtBounds
                add: Transition { NumberAnimation { properties: "scale,opacity"; from: 0.7; to: 1; duration: Theme.med; easing.type: Theme.spring } }
                displaced: Transition { NumberAnimation { properties: "x,y"; duration: Theme.med; easing.type: Theme.out } NumberAnimation { properties: "scale,opacity"; to: 1; duration: Theme.fast } }
                delegate: FileCell { width: gridView.cellWidth; height: gridView.cellHeight; window: win; folder: win.dir }
            }
            ListView {
                id: listView
                anchors.fill: parent
                visible: !win.grid
                clip: true
                acceptedButtons: Qt.NoButton
                model: visible ? folder : null
                spacing: 4
                topMargin: 4
                bottomMargin: 76
                boundsBehavior: Flickable.StopAtBounds
                delegate: FileRow { width: listView.width - 12; height: 52; window: win; folder: win.dir }
            }
            Rectangle {
                // Scroll mark
                readonly property var area: win.view.visibleArea
                visible: area.heightRatio < 1
                anchors.right: parent.right
                y: area.yPosition * parent.height
                height: Math.max(30, area.heightRatio * parent.height)
                width: 6
                radius: 3
                color: Theme.line
            }
            Rectangle { id: band; visible: false; radius: Theme.rSmall; color: Qt.alpha(Theme.a, 0.18); border.width: 2; border.color: Theme.a }

            Column {
                anchors.centerIn: parent
                spacing: 8
                visible: folder.count === 0 && !folder.loading
                Label { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 22; font.weight: Font.Black; text: folder.error !== "" ? "Can't look in here" : folder.query !== "" ? "No matches" : folder.isTrash ? "The trash is empty" : "Nothing here yet" }
                Label { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, body.width - 60); wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Theme.soft; text: folder.error !== "" ? folder.error : folder.query !== "" ? "Nothing in this folder has that name." : folder.isTrash ? "Things you throw away wait here." : "Drop something in, or make a folder." }
            }
        }
        ActionBar {
            anchors { horizontalCenter: body.horizontalCenter; bottom: parent.bottom; bottomMargin: 16 }
            folder: win.dir
            window: win
        }
        Jobs { anchors { right: parent.right; bottom: parent.bottom; rightMargin: 16; bottomMargin: 84 } }
        Menu { id: menu }
    }
    Question { id: question; anchors.fill: parent; onClosed: win.focusView() }

    function toggleHidden() { folder.showHidden = !folder.showHidden; Engine.setSetting("hidden", folder.showHidden); Sound.play("tap"); }
    function setSort(by) { folder.sortBy = by; Engine.setSetting("sort", by); Sound.play("tap"); }
    function showMenu(x, y, items) { menu.open(x, y, items); Sound.play("tap"); }
    function openMenu(x, y, onItems) {
        const one = folder.selectedCount === 1;
        let items;
        if (folder.isTrash) items = onItems
            ? [["undo", "Put back", () => Engine.putBack(folder.selectedUrls)], ["trash", "Delete for good", () => Engine.deleteForever(folder.selectedUrls)], ["info", "Info", () => Engine.showInfo(folder.selectedUrls)]]
            : [["trash", "Empty the trash", () => Engine.emptyTrash()]];
        else if (onItems) items = [
            ["forward", "Open", () => win.openSelection()],
            ["copy", "Copy", () => Engine.copyToClipboard(folder.selectedUrls, false)],
            ["cut", "Cut", () => Engine.copyToClipboard(folder.selectedUrls, true)],
            one ? ["rename", "Rename", () => win.startRename()] : null,
            ["trash", "Move to trash", () => win.removeSelection()],
            ["info", "Info", () => Engine.showInfo(folder.selectedUrls)]];
        else items = [
            ["plus", "New folder", () => Engine.newFolder(folder.url)],
            Engine.canPaste ? ["paste", "Paste", () => Engine.paste(folder.url)] : null,
            Engine.canUndo ? ["undo", Engine.undoText, () => Engine.undo()] : null,
            ["check", folder.showHidden ? "Hide hidden files" : "Show hidden files", () => win.toggleHidden()],
            ["info", "Info", () => Engine.showInfo([folder.url])]];
        menu.open(x, y, items.filter(i => i));
        Sound.play("tap");
    }
}
