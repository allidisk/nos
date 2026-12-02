import QtQuick
import Nos.Core
import Photos

// All the pictures, newest first, under their months.
Item {
    id: wall
    signal opened(string path)
    signal menuWanted(real x, real y, var paths)
    signal trashWanted(var paths)
    signal copyWanted(var paths)

    readonly property int gap: 10
    readonly property int columns: Math.max(2, Math.floor((list.width + gap) / (Math.min(170, Math.max(120, width / 5)) + gap)))
    readonly property real side: Math.floor((list.width + gap) / columns - gap)
    readonly property var rows: Library.revision >= 0 ? Library.rows(columns) : []
    property int at: 0                 // where the keyboard is
    property bool keyed: false         // show the ring only once keys are used
    property var picked: ({})
    property int anchorAt: 0
    readonly property var pickedPaths: Object.keys(picked).filter(p => Library.revision >= 0 && Library.indexOf(p) >= 0)

    function take() { keys.forceActiveFocus(); }
    function clear() { picked = {}; }
    function toStart() { at = 0; list.positionViewAtBeginning(); }
    function rowOf(i) { return rows.findIndex(r => r.first !== undefined && i >= r.first && i < r.first + r.many); }
    function show(path) { const i = Library.indexOf(path); if (i < 0) return; at = i; list.positionViewAtIndex(rowOf(i), ListView.Contain); }
    function toggle(i) { const p = Library.path(i), next = Object.assign({}, picked); if (next[p]) delete next[p]; else next[p] = true; picked = next; anchorAt = i; Sound.play("tap"); }
    function range(i) { const next = {}; for (let k = Math.min(i, anchorAt); k <= Math.max(i, anchorAt); k++) next[Library.path(k)] = true; picked = next; }
    function move(to) {
        keyed = true;
        to = Math.max(0, Math.min(Library.count - 1, to));
        if (to === at) { Sound.play("wall"); return; }
        at = to;
        list.positionViewAtIndex(rowOf(at), ListView.Contain);
        Sound.play("tick");
    }
    function upDown(dir) {
        const r = rowOf(at);
        if (r < 0) return move(0);
        const col = at - rows[r].first;
        let k = r + dir;
        while (k >= 0 && k < rows.length && rows[k].first === undefined) k += dir;
        if (k < 0 || k >= rows.length) { Sound.play("wall"); if (dir < 0) list.positionViewAtBeginning(); return; }
        move(rows[k].first + Math.min(col, rows[k].many - 1));
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier, chosen = wall.pickedPaths.length ? wall.pickedPaths : wall.keyed && Library.count ? [Library.path(wall.at)] : [];
            e.accepted = true;
            if (e.key === Qt.Key_Left) wall.move(wall.at - 1);
            else if (e.key === Qt.Key_Right) wall.move(wall.at + 1);
            else if (e.key === Qt.Key_Up) wall.upDown(-1);
            else if (e.key === Qt.Key_Down) wall.upDown(1);
            else if (e.key === Qt.Key_Home) wall.move(0);
            else if (e.key === Qt.Key_End) wall.move(Library.count - 1);
            else if (e.key === Qt.Key_PageDown) list.flick(0, -2600);
            else if (e.key === Qt.Key_PageUp) list.flick(0, 2600);
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && Library.count) wall.opened(Library.path(wall.at));
            else if (e.key === Qt.Key_Space && Library.count) { wall.keyed = true; wall.toggle(wall.at); }
            else if (ctrl && e.key === Qt.Key_A) { wall.anchorAt = 0; wall.range(Library.count - 1); }
            else if (ctrl && e.key === Qt.Key_C && chosen.length) wall.copyWanted(chosen);
            else if (e.key === Qt.Key_Delete && chosen.length) wall.trashWanted(chosen);
            else if (e.key === Qt.Key_Menu && chosen.length) wall.menuWanted(width / 2, height / 2, chosen);
            else if (e.key === Qt.Key_Escape) wall.clear();
            else e.accepted = false;
        }
    }
    MouseArea { anchors.fill: parent; onClicked: { wall.clear(); wall.take(); } }

    ListView {
        id: list
        anchors { fill: parent; leftMargin: 24; rightMargin: 24 }
        topMargin: 8
        bottomMargin: 24
        model: wall.rows
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 600
        spacing: 0
        // Keep the place when the list is rebuilt.
        property real keep: 0
        onModelChanged: contentY = Math.max(originY - topMargin, Math.min(keep, contentHeight + bottomMargin - height))
        onContentYChanged: if (moving || flicking) keep = contentY
        delegate: Item {
            id: line
            required property var modelData
            readonly property bool isTitle: modelData.first === undefined
            width: list.width
            height: isTitle ? 58 : wall.side + wall.gap
            Label { visible: line.isTitle; y: 20; text: line.modelData.title ?? ""; font.pixelSize: 24; font.weight: Font.Black }
            Label { visible: line.isTitle; anchors { right: parent.right; baseline: parent.top; baselineOffset: 43 } text: (line.modelData.many ?? 0) === 1 ? "1 picture" : line.modelData.many + " pictures"; color: Theme.soft; font.pixelSize: 13 }
            Row {
                visible: !line.isTitle
                spacing: wall.gap
                Repeater {
                    model: line.isTitle ? 0 : line.modelData.many
                    Press {
                        id: cell
                        required property int index
                        readonly property int where: line.modelData.first + index
                        readonly property string path: Library.revision >= 0 ? Library.path(where) : ""
                        readonly property bool on: wall.picked[path] === true
                        width: wall.side
                        height: wall.side
                        lift: 1.03
                        z: hovered ? 1 : 0
                        ring: false
                        activeFocusOnTab: false
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        Accessible.name: Library.title(path)
                        onClicked: button => {
                            wall.take();
                            wall.at = where;
                            wall.keyed = false;
                            const mods = Library.mods();
                            if (button === Qt.RightButton) { if (!on) { wall.picked = {}; } const p = mapToItem(wall, width / 2, height / 2); wall.menuWanted(p.x, p.y, on ? wall.pickedPaths : [path]); }
                            else if (mods & Qt.ShiftModifier) wall.range(where);
                            else if (mods & Qt.ControlModifier || wall.pickedPaths.length) wall.toggle(where);
                            else wall.opened(path);
                        }
                        Rectangle { anchors.fill: parent; radius: width * 0.09; color: Theme.card; visible: pic.status !== Image.Ready; Glyph { anchors.centerIn: parent; width: 34; height: 34; name: "picture"; color: Theme.line } }
                        Image { id: pic; anchors.fill: parent; source: Library.revision >= 0 ? Library.thumb(cell.path) : ""; sourceSize: Qt.size(Math.ceil(wall.side / 64) * 64 * Screen.devicePixelRatio, 0); asynchronous: true; opacity: cell.on ? 0.75 : 1 }
                        Rectangle { anchors.fill: parent; radius: width * 0.09; visible: cell.on || (wall.keyed && wall.at === cell.where); color: "transparent"; border.width: 5; border.color: cell.on ? Theme.a : Theme.b }
                        Press {
                            visible: cell.hovered || hovered || cell.on || wall.pickedPaths.length > 0
                            anchors { left: parent.left; top: parent.top; margins: 8 }
                            width: 28
                            height: 28
                            ring: false
                            quiet: true
                            activeFocusOnTab: false
                            Accessible.name: "Pick"
                            onClicked: { wall.toggle(cell.where); wall.take(); }
                            Rectangle { anchors.fill: parent; radius: 14; color: cell.on ? Theme.a : "#ccffffff"; border.width: cell.on ? 0 : 3; border.color: "#26282e"; Glyph { visible: cell.on; anchors.centerIn: parent; width: 16; height: 16; name: "check" } }
                        }
                        Rectangle { visible: Library.revision >= 0 && Library.heart(cell.path); anchors { right: parent.right; bottom: parent.bottom; margins: 8 } width: 26; height: 26; radius: 13; color: "#ffd25e"; Glyph { anchors.centerIn: parent; width: 14; height: 14; name: "heartfull" } }
                    }
                }
            }
        }
    }
    // Where we are in a long list
    Rectangle {
        visible: list.contentHeight > list.height
        anchors.right: parent.right
        anchors.rightMargin: 6
        width: 8
        radius: 4
        color: bar.pressed || bar.containsMouse ? Theme.a : Theme.line
        height: Math.max(40, list.visibleArea.heightRatio * (wall.height - 16))
        y: 8 + (wall.height - 16 - height) * Math.max(0, Math.min(1, list.visibleArea.yPosition / Math.max(0.0001, 1 - list.visibleArea.heightRatio)))
        MouseArea {
            id: bar
            anchors { fill: parent; leftMargin: -6; rightMargin: -6 }
            hoverEnabled: true
            property real grab: 0
            onPressed: m => grab = m.y
            onPositionChanged: m => {
                if (!pressed) return;
                const y = mapToItem(wall, 0, m.y).y - grab - 8, span = wall.height - 16 - parent.height;
                list.contentY = list.originY - list.topMargin + Math.max(0, Math.min(1, y / span)) * (list.contentHeight + list.topMargin + list.bottomMargin - list.height);
                list.keep = list.contentY;
            }
        }
    }
    // Nothing here
    Column {
        visible: Library.ready && Library.count === 0
        anchors.centerIn: parent
        spacing: 12
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; radius: 27; color: Library.view === "hearts" ? "#ffd25e" : "#ffa9bd"; Glyph { anchors.centerIn: parent; width: 50; height: 50; name: Library.view === "hearts" ? "heartfull" : "picture" } }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: Library.view === "hearts" ? "No favorites yet" : "No pictures yet"; font.pixelSize: 24; font.weight: Font.Black }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: Library.view === "hearts" ? "Open a picture and press the heart." : "Put some in your Pictures folder and they show up here."; color: Theme.soft }
    }
    Label { visible: !Library.ready; anchors.centerIn: parent; text: "Looking for pictures..."; color: Theme.soft }

    // Several picked
    Rectangle {
        visible: wall.pickedPaths.length > 0
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
        width: bits.width + 28
        height: 62
        radius: 20
        color: Theme.card
        border.width: 2
        border.color: Theme.line
        Row {
            id: bits
            anchors.centerIn: parent
            spacing: 8
            Label { anchors.verticalCenter: parent.verticalCenter; leftPadding: 8; rightPadding: 8; text: wall.pickedPaths.length + " picked" }
            GlyphButton { tipAbove: true; face: Theme.well; glyph: "heart"; label: "Favorite"; onClicked: { wall.pickedPaths.forEach(p => Library.setHeart(p, true)); wall.clear(); Sound.play("tap"); } }
            GlyphButton { tipAbove: true; face: Theme.well; glyph: "copy"; label: "Copy"; onClicked: wall.copyWanted(wall.pickedPaths) }
            GlyphButton { tipAbove: true; face: Theme.well; glyph: "trash"; label: "Move to the trash"; onClicked: wall.trashWanted(wall.pickedPaths) }
            GlyphButton { tipAbove: true; face: Theme.well; glyph: "x"; label: "Never mind"; onClicked: { wall.clear(); wall.take(); } }
        }
    }
}
