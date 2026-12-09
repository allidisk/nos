//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Nos.Core
import Nos.Windows

ShellRoot {
    id: root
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
    LazyLoader { active: Settings.buddy; Buddy {} }
    QuickPanel {}
    Toasts {}
    Ring {}
    Ask {}
    Keyboard { id: keyboard }
    Welcome { id: welcome }
    Auth { id: auth }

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
        // Help keeps one window: the new start hands it the guide, and the shell brings it forward (KWin would not let Help do that itself).
        function onScreenReader() { Quickshell.execDetached(["/usr/lib/nos/screen-reader", "toggle"]); Sfx.play("tap"); }
        function onHelp() { Quickshell.execDetached(["nos-help", "--for", root.front?.appId ?? ""]); Apps.windowsOf("org.nos.Help")[0]?.activate(); }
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
    // Controllers (nos-padnav): their buttons act as keys only while something of ours is in front.
    // Controller Setup is left out, so testing a button there does not also press it, and so is Sticker Scramble,
    // which reads each controller itself so up to four people can play.
    readonly property var front: Windows.list.find(w => w.active && !w.minimized) ?? null
    readonly property bool padNav: menuOpen || front === null
        || (front.appId.startsWith("org.nos.") && front.appId !== "org.nos.Controllers" && front.appId !== "org.nos.StickerScramble") || front.appId === "firefox"
    readonly property bool gameInFront: !padNav && front !== null && (/^steam/i.test(front.appId) || front.appId === "gamescope" || front.fullscreen)
    // The window too, so the first push in a new one can pick its first button. Empty while a menu of ours is open.
    readonly property bool menuOpen: Ui.homeOpen || Ui.quickOpen || Ui.keysOpen || Ui.question !== null || auth.visible || welcome.visible
    // In Firefox, the nOS Controller add-on moves around the page itself (see nos-firefox/pad), so the service sends it its own keys.
    readonly property bool padWeb: !menuOpen && front !== null && front.appId === "firefox"
    readonly property string frontNote: JSON.stringify({ nav: padNav, web: padWeb, win: menuOpen || padWeb || front === null ? "" : front.uuid })
    onFrontNoteChanged: frontFile.setText(frontNote)
    FileView { id: frontFile; path: Quickshell.env("XDG_RUNTIME_DIR") + "/nos-front.json"; blockWrites: true; Component.onCompleted: setText(root.frontNote) }
    // Steam's controller settings bring Steam forward when Home is tapped, on top of nOS Home. Say once how to turn that off.
    readonly property bool steamOpen: Windows.list.some(w => /^steam$/i.test(w.appId))
    onSteamOpenChanged: if (steamOpen) Quickshell.execDetached(["sh", "-c", 'f="${XDG_CONFIG_HOME:-$HOME/.config}/nos/steam-tip"; [ -e "$f" ] && exit; mkdir -p "${f%/*}"; touch "$f"; '
        + 'gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify '
        + '"nOS" 0 "" "Steam and the Home button" "$1" "[]" "{}" 0 >/dev/null', "tip",
        "On a controller, tapping Home opens nOS Home, and holding it for a second opens it over a game. Steam brings itself forward too when Home is tapped: "
        + "to stop that, open Steam's Settings, then Controller, and turn off “Guide button focuses Steam”. If buttons do two things at once on the desktop, "
        + "turn off Steam's desktop layout there as well."])

    IpcHandler {
        target: "shell"
        // A controller's Home button. A tap is Steam's while a game or Steam is in front; holding it opens Home anywhere.
        function pad(what: string): void {
            if (Ui.homeOpen) Ui.toggleHome();
            else if (what === "hold") { Ui.overGame = root.gameInFront; Ui.toggleHome(); }
            else if (!root.gameInFront) Ui.toggleHome();
        }
        // The on-screen keyboard: open it, or (pressed again) type what was written and close it.
        function keys(): void { if (Ui.keysOpen) keyboard.finish(false); else { Ui.keysOpen = true; Sfx.play("tap"); } }
        function openKeys(): void { if (!Ui.keysOpen) { Ui.keysOpen = true; Sfx.play("tap"); } }
        function home(): void { Ui.toggleHome(); }
        function quick(): void { Ui.toggleQuick(); }
        function status(): string {
            return "windows=" + Windows.available + " list=" + Windows.list.map(w => w.appId + (w.active ? "*" : "") + (w.minimized ? "_" : "")).join(",")
                + " nav=" + root.padNav + " game=" + root.gameInFront + " home=" + Ui.homeOpen + " over=" + Ui.overGame + " quick=" + Ui.quickOpen + " apps=" + Apps.all.length + " toasts=" + Notifs.popups.length + " ring=" + (Chime.state.rings?.length ?? -1) + " media=" + (Media.any ? Media.player.identity + ":" + Media.player.trackTitle + ":" + Media.player.isPlaying : "");
        }
    }
}
