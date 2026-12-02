//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Nos.Core
import Nos.Windows

ShellRoot {
    settings.watchFiles: false   // an update replaces these files while we run
    Variants {
        model: Quickshell.screens
        Scope {
            id: perScreen
            required property var modelData
            Wallpaper { screen: perScreen.modelData }
            Dock { screen: perScreen.modelData }
        }
    }
    Home {}
    QuickPanel {}
    Toasts {}
    Ring {}
    Ask {}
    Welcome {}
    Auth {}

    // For Activity: which app is in front, a minute at a time, while someone is there.
    // A playing video keeps the screen awake, so watching counts too.
    IdleMonitor { id: idle; enabled: Settings.tracking; timeout: 180; respectInhibitors: true }
    Timer {
        interval: 60000
        repeat: true
        running: Settings.tracking
        onTriggered: {
            if (idle.isIdle) return;
            const w = Apps.windows.find(w => w.active && !w.minimized);
            if (w) Settings.spent(Apps.keyOf(w), 60);
        }
    }
    Osd { id: osd }

    // GTK, Firefox and Flatpak apps read this; ours read Settings directly.
    // Firefox's colors and home page. It reads them when it starts.
    readonly property string forFirefox: [Settings.duo, Settings.name, Settings.avatarShape, Settings.avatarColor, Settings.avatarFace, Settings.motion].join()
    onForFirefoxChanged: firefoxSoon.restart()
    Timer { id: firefoxSoon; interval: 800; onTriggered: Quickshell.execDetached(["/usr/lib/nos/firefox-style"]) }
    readonly property bool dark: Settings.dark
    onDarkChanged: followDark()
    Component.onCompleted: { followDark(); Quickshell.execDetached(["/usr/lib/nos/firefox-style"]); trySoon.start(); }
    // Started from a snapshot: say so, and offer to keep it or leave.
    FileView { id: cmdline; path: "/proc/cmdline"; blockLoading: true }
    Timer { id: trySoon; interval: 2500; onTriggered: { if (/(^|\s)nos\.snapshot=/.test(cmdline.text())) Quickshell.execDetached(["nos-smart-update"]); else if (/(^|\s)nos\.recovery=1/.test(cmdline.text())) Quickshell.execDetached(["nos-repair"]); } }
    function followDark() { Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", Settings.dark ? "prefer-dark" : "prefer-light"]); }

    Connections {
        target: Hotkeys
        function onHome() { Ui.toggleHome(); }
        function onQuick() { Ui.toggleQuick(); }
        function onCalculator() { Quickshell.execDetached(["nos-calculator"]); }
        function onCapture() { Quickshell.execDetached(["nos-capture", "--pick"]); }
        function onCaptureScreen() { Quickshell.execDetached(["nos-capture", "--screen"]); }
        function onCaptureWindow() { Quickshell.execDetached(["nos-capture", "--window"]); }
        function onCaptureVideo() { Quickshell.execDetached(["nos-capture", "--toggle"]); }
        function onMediaToggle() { Media.toggle(); }
        function onMediaNext() { Media.next(); }
        function onMediaPrevious() { Media.previous(); }
        function onVolumeUp() { Audio.setVolume(Audio.volume + 0.05); Sfx.play("tick"); osd.flash(); }
        function onVolumeDown() { Audio.setVolume(Audio.volume - 0.05); Sfx.play("tick"); osd.flash(); }
        function onVolumeMute() { Audio.toggleMute(); osd.flash(); }
    }
    IpcHandler {
        target: "shell"
        function home(): void { Ui.toggleHome(); }
        function quick(): void { Ui.toggleQuick(); }
        function status(): string {
            return "windows=" + Windows.available + " list=" + Windows.list.map(w => w.appId + (w.active ? "*" : "") + (w.minimized ? "_" : "")).join(",")
                + " home=" + Ui.homeOpen + " quick=" + Ui.quickOpen + " apps=" + Apps.all.length + " toasts=" + Notifs.popups.length + " ring=" + (Chime.state.rings?.length ?? -1) + " media=" + (Media.any ? Media.player.identity + ":" + Media.player.trackTitle + ":" + Media.player.isPlaying : "");
        }
    }
}
