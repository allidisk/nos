import QtQuick
import Nos.Core
import Video

Window {
    id: win
    required property string appName
    width: 1040
    height: 660
    minimumWidth: 640
    minimumHeight: 420
    visible: true
    color: watching ? "#101114" : Theme.bg
    title: watching ? Shelf.title(watch.path) + " - " + appName : appName
    property bool watching: false
    property int wasVisibility: Window.Windowed

    Component.onCompleted: if (Shelf.startFile) open(Shelf.startFile); else home.take()
    onClosing: watch.keep()
    function open(path, fresh) { watching = true; watch.play(path, fresh); }
    function full() { if (visibility === Window.FullScreen) { if (wasVisibility === Window.Maximized) showMaximized(); else showNormal(); } else { wasVisibility = visibility; showFullScreen(); } }

    Home {
        id: home
        anchors.fill: parent
        visible: !win.watching
        onOpened: path => { Sound.play("open"); win.open(path); }
        onMenuWanted: (x, y, clip) => menu.open(x, y, [
            ["video", clip.progress > 0 ? "Keep watching" : "Watch", () => win.open(clip.path)],
            ["restart", "From the beginning", () => win.open(clip.path, true)],
            [clip.seen || clip.progress > 0 ? "x" : "check", clip.seen || clip.progress > 0 ? "Forget where I was" : "Mark as watched", () => { if (clip.seen || clip.progress > 0) Shelf.forget(clip.path); else Shelf.remember(clip.path, 1, 1); }],
            ["files", "Show in Toadstool", () => Shelf.showInFolder(clip.path)],
            null, ["trash", "Move to the trash", () => {
                if (!Shelf.trash(clip.path)) { Sound.play("oops"); toast.say("That could not be moved to the trash."); return; }
                Sound.play("close");
                toast.say("Moved to the trash", "Undo", () => { if (!Shelf.undoTrash()) toast.say("It could not come back."); });
            }]])
    }
    Watch {
        id: watch
        anchors.fill: parent
        visible: win.watching
        isFull: win.visibility === Window.FullScreen
        onClosed: { if (isFull) win.full(); win.watching = false; home.take(); Sound.play("close"); }
        onFullWanted: win.full()
        onSaid: text => toast.say(text)
        onMenuWanted: (button, items) => {
            if (button.mapToItem) { const p = button.mapToItem(menu, 0, 0); menu.open(p.x + button.width - 270, p.y - 10, items, true); }
            else menu.open(button.x, button.y, items);
        }
    }
    Connections { target: Desk; function onRaiseWanted() { if (win.visibility === Window.Minimized) win.showNormal(); win.raise(); win.requestActivate(); } }
    DropArea {
        anchors.fill: parent
        onDropped: d => {
            if (!d.hasUrls) return;
            const path = Shelf.local(d.urls[0]);
            if (win.watching && watch.player.addCaption(path)) { toast.say("Captions added"); return; }
            if (Shelf.isVideo(path)) win.open(path); else { Sound.play("oops"); toast.say("That is not a video nOS knows."); }
        }
    }
    Toast { id: toast; lift: win.watching ? 150 : 26 }
    CardMenu { id: menu; onClosed: if (win.watching) watch.take(); else home.take() }
}
