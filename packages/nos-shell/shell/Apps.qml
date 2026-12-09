pragma Singleton
import QtQuick
import Quickshell
import Nos.Core
import Nos.Windows

Singleton {
    id: apps

    // Friendly names, hints and our own drawings for the apps we ship.
    readonly property var known: ({
        "org.nos.Toadstool": { name: "Toadstool", text: "Everything you keep, in one place", glyph: "files", color: "#ffd25e" },
        "org.nos.Settings": { name: "Settings", text: "Make it yours", glyph: "gear", color: "#c9ced8" },
        "org.nos.Market": { name: "nOS Market", text: "Find something new", glyph: "store", color: "#6fd3c5" },
        "org.nos.Tinker": { name: "Tinker", text: "A terminal, for when you want to type at it", glyph: "term", color: "#b9e28a" },
        "org.nos.Photos": { name: "nOS Photos", text: "Your pictures, all in one place", glyph: "picture", color: "#ffa9bd" },
        "org.nos.Video": { name: "nOS Video", text: "Watch something", glyph: "video", color: "#ffbf9b" },
        "org.nos.Sound": { name: "nOS Sound", text: "Play it, record it, bend it", glyph: "note", color: "#cbb8ff" },
        "org.nos.Clock": { name: "nOS Clock", text: "Alarms, timers, and the time elsewhere", glyph: "clock", color: "#8fdcf0" },
        "org.nos.Capture": { name: "nOS Capture", text: "Take a picture or a video of your screen", glyph: "camera", color: "#ff9f94" },
        "org.nos.Writer": { name: "nOS Writer", text: "Write it down, or change what is written", glyph: "pen", color: "#e9d5a6" },
        "org.nos.Reader": { name: "nOS Reader", text: "Read PDFs", glyph: "book", color: "#e3b7f0" },
        "org.nos.Calculator": { name: "nOS Calculator", text: "Add it up, or turn it into something else", glyph: "calc", color: "#9fe0b0" },
        "org.nos.Sketchpad": { name: "Sketchpad", text: "Draw, scribble and color in", glyph: "brush", color: "#ffa9bd" },
        "org.nos.Pictonotes": { name: "Pictonotes", text: "Jot it down, or draw it", glyph: "words", color: "#ffd25e" },
        "org.nos.Notebook": { name: "Notebook", text: "Notes with headings, lists and checklists", glyph: "book", color: "#a9c8ff" },
        "org.nos.Calendar": { name: "nOS Calendar", text: "What's coming up", glyph: "calendar", color: "#ff9a7a" },
        "org.nos.Activity": { name: "Activity", text: "What you have been up to", glyph: "activity", color: "#f7b2e0" },
        "org.nos.Windows": { name: "Windows programs", text: "Run programs made for Windows", glyph: "window", color: "#9fd3f2" },
        "org.nos.Games": { name: "Game Manager", text: "Every game on this computer in one place", glyph: "game", color: "#c4b0ff" },
        "org.nos.Controllers": { name: "Controller Setup", text: "Pair, test and join controllers", glyph: "game", color: "#ffb38a" },
        "org.nos.SmartUpdate": { name: "nOS Smart Update", text: "Keep nOS up to date", glyph: "loop", color: "#ffd25e" },
        "org.nos.Backup": { name: "nOS Backup", text: "Copies of everyone's files", glyph: "drive", color: "#b9e28a" },
        "org.nos.Repair": { name: "nOS Repair", text: "For when nOS acts up", glyph: "gear", color: "#ffa9bd" },
        "org.nos.Help": { name: "nOS Help", text: "How things work in nOS", glyph: "info", color: "#ffd25e" },
        "org.nos.UlingStudio": { name: "Uling Studio", text: "Make and dress Ulings", glyph: "person", color: "#a98bff" },
        "org.nos.StickerScramble": { name: "Sticker Scramble", text: "The Uling party board game", glyph: "game", color: "#ff9f8a" },
        "org.nos.Installer": { name: "Install nOS", text: "Install nOS on this computer", glyph: "download", color: "#6fd3c5" },
        "firefox": { name: "Firefox", text: "The web", glyph: "fox", color: "#a9c8ff" }
    })
    // Helpers and developer tools that come along with other packages.
    readonly property var hidden: ["foot", "footclient", "foot-server", "nos-shell", "assistant", "designer", "linguist", "qdbusviewer", "qv4l2", "qvidcap", "avahi-discover", "bssh", "bvnc", "cups", "org.openrgb.OpenRGB", "kdesystemsettings", "lstopo", "mpv", "umpv", "org.kde.kuserfeedback-console"]
    readonly property var all: DesktopEntries.applications.values
        .filter(e => !e.noDisplay && !hidden.includes(e.id))
        .slice().sort((x, y) => rank(x.id) - rank(y.id) || nameOf(x.id).localeCompare(nameOf(y.id)))

    function rank(id) { const i = Settings.pinned.indexOf(id); return i < 0 ? 999 : i; }
    // Reading the list first makes every caller update once the app list has loaded.
    function entry(id) { return DesktopEntries.applications.values.length ? DesktopEntries.byId(id) : null; }
    function nameOf(id) { return known[id]?.name ?? entry(id)?.name ?? id; }
    function textOf(id) { const e = entry(id); return known[id]?.text ?? ((e?.comment || e?.genericName) ?? ""); }
    function glyphOf(id) { return known[id]?.glyph ?? (iconOf(id) === "" ? "app" : ""); }
    function iconOf(id) { const i = entry(id)?.icon ?? ""; return i === "" ? "" : i.startsWith("/") ? "file://" + i : (Quickshell.iconPath(i, true) || Settings.iconFile(i)); }
    function colorOf(id) {
        if (known[id]) return known[id].color;
        let h = 0;
        for (let i = 0; i < id.length; i++) h = (h * 31 + id.charCodeAt(i)) >>> 0;
        return Theme.tiles[h % Theme.tiles.length];
    }
    // Which app a window belongs to.
    function keyOf(win) { return DesktopEntries.heuristicLookup(win.appId)?.id ?? win.appId; }
    readonly property var windows: Windows.list.filter(w => !w.skipTaskbar && w.appId !== "")
    function windowsOf(id) { return windows.filter(w => keyOf(w) === id); }

    signal launching(string id)
    function launch(id) {
        const e = entry(id);
        if (!e) return;
        // Help keeps one window, so bring it forward rather than start it again.
        if (id === "org.nos.Help" && windowsOf(id).length) { windowsOf(id)[0].activate(); return; }
        launching(id);
        Sfx.play("open");
        if (e.runInTerminal) Quickshell.execDetached(["tinker", "-e"].concat(Array.from(e.command)));
        else e.execute();
    }
    function togglePin(id) {
        const p = Array.from(Settings.pinned), i = p.indexOf(id);
        if (i < 0) p.push(id); else p.splice(i, 1);
        Settings.pinned = p;
    }
}
