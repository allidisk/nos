import QtQuick
import QtQuick.Window
import Nos.Ulings

// The window and which screen is showing: title, setup (who plays), board, minigame, end.
Window {
    id: win
    width: 1280
    height: 800
    minimumWidth: 960
    minimumHeight: 600
    visible: true
    visibility: Window.FullScreen
    color: Look.sky
    title: "Sticker Scramble"

    property string screen: "title"
    property string game: ""             // the minigame being played
    property bool coverWide: false
    // --stats n (with --try): play the minigame n times, logging each result, then quit.
    property int statsLeft: 0
    function afterMinigame() {
        if (!Qt.application.arguments.includes("--stats")) { screen = "board"; return; }
        if (--statsLeft <= 0) { Qt.quit(); return; }
        Minigames.choose(game);
        screen = "";
        Qt.callLater(() => screen = "minigame");
    }
    readonly property bool playing: screen === "board" || screen === "minigame"
    onScreenChanged: { Game.paused = false; songFor(); }
    // The minigame screen picks its own music as it goes; the end screen starts its own after a fanfare.
    function songFor() { if (screen !== "minigame") Sfx.song = ({ title: "title", setup: "title", board: "board" })[screen] ?? ""; }
    Binding { target: Sfx; property: "ducked"; value: Game.paused }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_F11) { win.visibility = win.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen; return; }
            // Escape pauses too, so a keyboard always has a way out.
            if (e.key === Qt.Key_Escape && !e.isAutoRepeat && win.playing && !Game.paused) { Qt.callLater(() => Game.paused = true); e.accepted = true; return; }
            e.accepted = Seats.key(e, true);
        }
        Keys.onReleased: e => e.accepted = Seats.key(e, false)
    }
    Loader { source: "PadInput.qml" }

    Loader {
        id: page
        anchors.fill: parent
        sourceComponent: ({ title: titleScreen, setup: setupScreen, board: boardScreen, minigame: minigameScreen, end: endScreen, cover: coverArt })[win.screen] ?? null
        onLoaded: keys.forceActiveFocus()
    }
    // For trying things out: --board starts a game of four computer players, --try <Minigame> plays one minigame
    // with them, --cover [wide] shows the Game Manager cover art, and --shot <file.png> <seconds> saves a picture of
    // the window and quits.
    Component.onCompleted: {
        songFor();
        const args = Qt.application.arguments;
        const arg = k => { const i = args.indexOf(k); return i >= 0 ? (args[i + 1] ?? "") : null; };
        if (args.includes("--cover")) {
            visibility = Window.Windowed;
            coverWide = arg("--cover") === "wide";
            minimumWidth = 0; minimumHeight = 0;
            width = coverWide ? 960 : 600; height = coverWide ? 310 : 900;
            win.screen = "cover";
        }
        if (args.includes("--board") || arg("--try") !== null) {
            visibility = Window.Windowed;
            // --play: the first seat is a person on the keyboard. --rounds n. --hand swap,pinch,4: their first cards.
            const person = args.includes("--play");
            const seated = [0, 1, 2, 3].map(i => ({ seat: i, cpu: !(person && i === 0), level: 1, uling: Object.assign(Ulings.random(), { name: ["Pip", "Mo", "Tuck", "Bix"][i] }) }));
            if (person) Seats.setDevice(0, "kb1");
            Game.start(seated, Number(arg("--rounds") ?? 10));
            for (let i = 0; i < 4; ++i) Game.give(i, 3 + i * 2);
            if (arg("--hand") !== null) Game.players[0].hand = arg("--hand").split(",").map(c => isNaN(Number(c)) ? { special: c } : { n: Number(c) });
            if (arg("--at") !== null) arg("--at").split(",").forEach((s, i) => Game.players[i].at = Number(s));
            if (arg("--round") !== null) Game.round = Number(arg("--round"));
            if (args.includes("--end")) win.screen = "end";
            else if (arg("--try") !== null) { Minigames.choose(arg("--try")); win.game = arg("--try"); win.screen = "minigame"; }
            else win.screen = "board";
        }
        // --keys "2:a 3.5:right 4:a": presses for the first keyboard player, at those seconds, for trying things out.
        if (arg("--stats") !== null) statsLeft = Number(arg("--stats"));
        if (arg("--keys") !== null) {
            for (const step of arg("--keys").split(" ")) {
                const [at, b] = step.split(":");
                const t = Qt.createQmlObject('import QtQuick; Timer {}', win);
                t.interval = Number(at) * 1000;
                t.triggered.connect(() => { Seats.report("kb1", b, true); Seats.report("kb1", b, false); });
                t.start();
            }
        }
        // --shots <prefix> 3,8,20: a picture at each of those seconds, as <prefix>-3.png and so on, then quit.
        if (arg("--shots") !== null) {
            const prefix = arg("--shots"), times = (args[args.indexOf("--shots") + 2] ?? "5").split(",").map(Number);
            times.forEach((s, k) => {
                const t = Qt.createQmlObject('import QtQuick; Timer {}', win);
                t.interval = s * 1000;
                t.triggered.connect(() => win.contentItem.grabToImage(r => { r.saveToFile(prefix + "-" + s + ".png"); if (k === times.length - 1) Qt.quit(); }));
                t.start();
            });
        }
        if (arg("--shot") !== null) {
            const file = arg("--shot"), secs = Number(args[args.indexOf("--shot") + 2] ?? 5);
            shot.interval = secs * 1000; shot.file = file; shot.start();
        }
    }
    Pause { anchors.fill: parent; canOpen: win.playing; onBoard: win.screen === "board"; onQuit: win.screen = "title" }

    Timer {
        id: shot
        property string file
        onTriggered: {
            const art = win.screen === "cover" ? page.item.art : null;
            if (art) art.grabToImage(r => { r.saveToFile(file); Qt.quit(); }, Qt.size(art.width * 2, art.height * 2));
            else win.contentItem.grabToImage(r => { r.saveToFile(file); Qt.quit(); });
        }
    }

    Component { id: coverArt; Item { property alias art: art; CoverArt { id: art; wide: win.coverWide; width: wide ? 960 : 600; height: wide ? 310 : 900 } } }
    Component { id: titleScreen; Title { onGo: win.screen = "setup"; onQuit: Qt.quit() } }
    Component { id: setupScreen; Setup { onBack: win.screen = "title"; onGo: win.screen = "board" } }
    Component { id: boardScreen; Board { onMinigame: name => { win.game = name; win.screen = "minigame"; } onFinished: win.screen = "end"; onQuit: win.screen = "title" } }
    Component { id: minigameScreen; MinigameHost { name: win.game; onDone: win.afterMinigame() } }
    Component { id: endScreen; End { onAgain: win.screen = "setup"; onHome: win.screen = "title" } }
}
