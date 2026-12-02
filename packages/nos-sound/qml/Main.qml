import QtQuick
import Nos.Core
import Sounds

Window {
    id: win
    required property string appName
    width: 1060
    height: 660
    minimumWidth: 760
    minimumHeight: 520
    visible: true
    color: Theme.bg
    title: (Music.now.title ? Music.now.title + " - " : "") + appName
    property bool big: false
    property var past: ({ view: "songs", name: "", artist: "" })   // where an album or artist was opened from
    property bool sure: false
    readonly property bool inner: Music.view === "album" || Music.view === "artist"
    readonly property var page: Music.view === "sounds" ? sounds : Music.view === "albums" || Music.view === "artists" ? tiles : list

    Component.onCompleted: page.take()
    onClosing: e => { if (!Music.recorder.recording || sure) return; Music.recorder.stop(); }
    onBigChanged: if (big) nowPage.take(); else page.take()

    function go(view) { box.text = ""; Music.show(view); list.at = 0; tiles.at = 0; list.keyed = tiles.keyed = false; Sound.play("tap"); page.take(); }
    function open(view, name, artist) { past = { view: Music.view }; box.text = ""; Music.show(view, name, artist); list.at = 0; list.keyed = false; Sound.play("open"); list.take(); }
    function remove(path) {
        if (!Music.trash(path)) { Sound.play("oops"); toast.say("That could not be moved to the trash."); return; }
        Sound.play("close");
        toast.say("Moved to the trash", "Undo", () => { if (!Music.undoTrash()) toast.say("It could not come back."); });
    }
    function songMenu(from, x, y, s) {
        const p = from.mapToItem(menu, x, y);
        const items = [["play", "Play next", () => { Music.playNext(s.path); toast.say("Playing next"); }], ["list", "Add to the end", () => { Music.addLast(s.path); toast.say("Added"); }],
            [s.heart ? "heartfull" : "heart", s.heart ? "Not a favorite" : "Favorite", () => Music.setHeart(s.path, !s.heart)]];
        if (s.album && !s.sound && Music.view !== "album") items.push(["grid", "Go to the album", () => win.open("album", s.album, s.albumArtist)]);
        items.push(["files", "Show in Toadstool", () => Music.showInFolder(s.path)], null, ["trash", "Move to the trash", () => win.remove(s.path)]);
        menu.open(p.x, p.y, items);
    }
    Connections {
        target: Music
        function onKept(path, error) { if (error) { Sound.play("oops"); toast.say(error); } else { Sound.play("open"); toast.say("Saved in Sounds"); } }
        function onFailed(title) { toast.say(title + " can't be played"); Sound.play("oops"); }
        function onRaiseWanted() { if (win.visibility === Window.Minimized) win.showNormal(); win.raise(); win.requestActivate(); }
        function onQuitWanted() { win.close(); }
    }
    Connections { target: Music.engine; function onNoSound() { toast.say("There is no way to make sound right now."); Sound.play("oops"); } }
    Connections { target: Music.recorder; function onEnded(path) { toast.say(path ? "Recording stopped. It is saved." : "Recording stopped."); } }
    Shortcut { sequence: "Ctrl+F"; enabled: !win.big; onActivated: box.take() }
    Shortcut { sequence: "Ctrl+Right"; onActivated: Music.next() }
    Shortcut { sequence: "Ctrl+Left"; onActivated: Music.previous() }

    Item {
        anchors.fill: parent
        // Space plays and pauses wherever it is not typing.
        Keys.onSpacePressed: Music.toggle()
        Keys.onPressed: e => {
            if (e.key === Qt.Key_MediaPlay || e.key === Qt.Key_MediaTogglePlayPause || e.key === Qt.Key_MediaPause) Music.toggle();
            else if (e.key === Qt.Key_MediaNext) Music.next();
            else if (e.key === Qt.Key_MediaPrevious) Music.previous();
            else if ((e.key === Qt.Key_Escape || e.key === Qt.Key_Backspace) && win.inner) win.go(win.past.view);
        }
        Rectangle {
            id: side
            width: 208
            anchors { top: parent.top; bottom: bar.top }
            color: Theme.card
            component Tab: Press {
                id: tab
                property string text
                property string glyph
                property color tile
                property bool here: false
                width: 184
                height: 46
                lift: 1
                Accessible.name: text
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.r
                    color: tab.here ? Theme.a : tab.hovered ? Theme.well : "transparent"
                    Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 9; color: tab.tile; Glyph { anchors.centerIn: parent; width: 17; height: 17; name: tab.glyph } }
                    Label { x: 48; anchors.verticalCenter: parent.verticalCenter; text: tab.text; color: tab.here ? Theme.onColor : Theme.ink }
                }
            }
            Column {
                x: 12
                y: 12
                spacing: 4
                Tab { text: "Songs"; glyph: "note"; tile: "#cbb8ff"; here: Music.view === "songs"; onClicked: win.go("songs") }
                Tab { text: "Albums"; glyph: "grid"; tile: "#ffa9bd"; here: Music.view === "albums" || Music.view === "album"; onClicked: win.go("albums") }
                Tab { text: "Artists"; glyph: "person"; tile: "#a9c8ff"; here: Music.view === "artists" || Music.view === "artist"; onClicked: win.go("artists") }
                Tab { text: "Favorites"; glyph: "heartfull"; tile: "#ffd25e"; here: Music.view === "hearts"; onClicked: win.go("hearts") }
                Item { width: 1; height: 8 }
                Tab { text: "Sounds"; glyph: "mic"; tile: "#ffbf9b"; here: Music.view === "sounds"; onClicked: win.go("sounds") }
            }
        }
        Item {
            id: top
            anchors { left: side.right; right: parent.right; top: parent.top }
            height: 72
            GlyphButton { id: backButton; visible: win.inner; x: 20; anchors.verticalCenter: parent.verticalCenter; glyph: "back"; label: "Back"; onClicked: win.go(win.past.view) }
            Column {
                x: win.inner ? 76 : 26
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - box.width - 180
                Label { width: parent.width; text: win.inner ? Music.viewName : ({ songs: "Songs", albums: "Albums", artists: "Artists", hearts: "Favorites", sounds: "Sounds" })[Music.view]; font.pixelSize: 24; font.weight: Font.Black }
                Label { visible: win.inner; text: Music.count === 1 ? "1 song" : Music.count + " songs"; color: Theme.soft; font.pixelSize: 13 }
            }
            Row {
                anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
                spacing: 10
                PillButton { visible: win.page === list && Music.count > 0; text: "Play all"; glyph: "play"; strong: true; onClicked: Music.playShown(Music.shuffle ? Math.floor(Math.random() * Music.count) : 0) }
                FieldBox { id: box; width: 210; hint: "Find"; glyph: "search"; onEdited: { Music.query = text; list.at = tiles.at = 0; } onAccepted: win.page.take() }
            }
        }
        Item {
            anchors { left: side.right; right: parent.right; top: top.bottom; bottom: bar.top }
            SongList { id: list; anchors.fill: parent; visible: win.page === list; onMenuWanted: (x, y, s) => win.songMenu(list, x, y, s); onTrashWanted: p => win.remove(p) }
            Tiles { id: tiles; anchors.fill: parent; visible: win.page === tiles; people: Music.view === "artists"; onOpened: it => win.open(people ? "artist" : "album", it.name, it.artist ?? "") }
            SoundList { id: sounds; anchors.fill: parent; visible: win.page === sounds; onMenuWanted: (x, y, s) => win.songMenu(sounds, x, y, s); onTrashWanted: p => win.remove(p); onSaid: t => toast.say(t); onPlayWanted: i => { Music.playShown(i); win.big = true; } }
        }
        Now {
            id: nowPage
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: bar.top }
            visible: win.big
            onClosed: { win.big = false; Sound.play("close"); }
        }
        Bar { id: bar; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } onOpened: { win.big = !win.big; Sound.play(win.big ? "open" : "close"); } }
    }
    DropArea {
        anchors.fill: parent
        onDropped: d => { if (!d.hasUrls) return; const p = Music.local(d.urls[0]); if (Music.isSound(p)) Music.playOne(p); else { Sound.play("oops"); toast.say("That is not a sound nOS knows."); } }
    }
    Toast { id: toast; lift: 110 }
    CardMenu { id: menu; onClosed: if (win.big) nowPage.take(); else win.page.take() }
}
