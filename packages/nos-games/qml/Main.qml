import QtQuick
import Nos.Core
import Shelf

Window {
    id: win
    required property string appName
    property string filter: "all"
    property var picked: null          // the game the details sheet is about
    property string waiting            // the game that asked for Proton
    width: 1120
    height: 740
    minimumWidth: 760
    minimumHeight: 520
    visible: true
    color: Theme.bg
    title: appName

    // Games installed in Steam or Heroic while this was open show up when coming back to it.
    onActiveChanged: if (active) Library.reload()
    Timer { interval: 15000; repeat: true; running: win.visible && Library.getting === ""; onTriggered: Library.reload() }

    readonly property var shown: Library.games.filter(g => filter === "all" || win.from(g, filter))
        .map(g => Object.assign({}, g, { playing: g.id === Library.playing }))
    readonly property var tabs: [
        { key: "all", text: "All" },
        { key: "steam", text: "Steam" },
        { key: "heroic", text: "Heroic" },
        { key: "nos", text: "nOS" },
        { key: "mine", text: "Yours" },
        { key: "emulator", text: "Emulators" }
    ].filter(t => t.key === "all" || (t.key === "emulator" ? Library.emulators.length > 0 : Library.games.some(g => win.from(g, t.key))))
    // One that is here from nOS and from Steam belongs to both.
    function from(g, key) { return g.source === key || (key === "steam" && !!g.twin); }

    function play(game) {
        if (game.missing) { toast.say("Its file isn't there any more. Was it moved?"); Sound.play("oops"); return; }
        const r = Library.play(game.id);
        if (r === "proton") { waiting = game.id; askProton.visible = true; Sound.play("open"); return; }
        if (r !== "") { toast.say(r); Sound.play("oops"); return; }
        Sound.play("open");
        toast.say("Starting " + game.name + "…");
    }
    function details(game) { picked = game; nameBox.text = game.name; sheet.visible = true; Sound.play("open"); }

    Connections {
        target: Library
        function onDone(ok, text) {
            if (text === "") return;
            Sound.play(ok ? "open" : "oops");
            toast.say(text);
        }
        function onChanged() {
            if (win.picked) {
                const now = Library.games.find(g => g.id === win.picked.id);
                if (now) win.picked = now; else sheet.visible = false;
            }
            if (!win.tabs.some(t => t.key === win.filter)) win.filter = "all";
        }
    }

    // ---------- top
    Rectangle {
        id: bar
        width: parent.width
        height: 66
        color: Theme.card
        Row {
            id: brand
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 10
            Rectangle { width: 40; height: 40; radius: 13; color: "#c4b0ff"; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "game" } }
            Label { anchors.verticalCenter: parent.verticalCenter; text: win.appName; font.pixelSize: 17; font.weight: Font.Black }
        }
        Row {
            anchors { left: brand.right; leftMargin: 26; verticalCenter: parent.verticalCenter }
            spacing: 6
            Repeater {
                model: win.tabs
                Press {
                    id: tab
                    required property var modelData
                    readonly property bool on: win.filter === modelData.key
                    width: tabText.width + 28
                    height: 38
                    ringRadius: 19
                    Rectangle { anchors.fill: parent; radius: 19; color: tab.on ? Theme.a : Theme.well }
                    Label { id: tabText; anchors.centerIn: parent; text: tab.modelData.text; color: tab.on ? Theme.onColor : Theme.ink; font.pixelSize: 15 }
                    onClicked: { win.filter = modelData.key; Sound.play("tap"); }
                }
            }
        }
        Row {
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 10
            PillButton { visible: !Library.steam && grid.count > 0; glyph: "download"; text: "Install Steam"; enabled: Library.getting === ""; onClicked: Library.get("steam") }
            PillButton { glyph: "plus"; text: "Add a game"; strong: true; onClicked: files.openFile(Library.home(), "Add a game") }
        }
    }

    // ---------- games
    GridView {
        id: grid
        anchors { top: bar.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 22; topMargin: 18 }
        visible: win.filter !== "emulator"
        clip: true
        focus: true
        readonly property int across: Math.max(2, Math.floor((width - 4) / 196))
        cellWidth: Math.floor((width - 4) / across)
        cellHeight: cellWidth * 1.5 + 30
        model: win.shown
        keyNavigationWraps: false
        highlightFollowsCurrentItem: false
        delegate: Item {
            required property var modelData
            required property int index
            width: grid.cellWidth
            height: grid.cellHeight
            Cover {
                x: 8; y: 6
                width: parent.width - 22
                height: width * 1.5 + 28
                game: parent.modelData
                current: grid.activeFocus && grid.currentIndex === parent.index
                onClicked: button => { if (button === Qt.LeftButton) win.play(game); }
                onMore: win.details(game)
            }
        }
        Keys.onReturnPressed: if (currentIndex >= 0) win.play(win.shown[currentIndex])
        Keys.onMenuPressed: if (currentIndex >= 0) win.details(win.shown[currentIndex])
        footer: Item { width: 1; height: 24 }

        // Nothing yet: what can bring games here.
        Column {
            visible: grid.count === 0
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -40
            width: Math.min(parent.width - 60, 520)
            spacing: 12
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 76; height: 76; radius: 24; color: "#c4b0ff"; Glyph { anchors.centerIn: parent; width: 40; height: 40; name: "game" } }
            Label {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 22; font.weight: Font.Black
                text: win.filter === "steam" ? "No Steam games yet" : win.filter === "heroic" ? "No Heroic games yet" : win.filter === "mine" ? "None of your own yet" : "No games yet"
            }
            Label {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.soft
                text: (Library.steam ? "Install games in Steam and they show up here. " : "Steam brings your Steam games. ")
                    + (Library.heroic ? "Games installed in Heroic show up too. " : "For Epic and GOG, get Heroic in the Market. ")
                    + "Any other game can be added from its file."
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                topPadding: 8
                PillButton { visible: !Library.steam; glyph: "download"; text: "Install Steam"; strong: true; enabled: Library.getting === ""; onClicked: Library.get("steam") }
                PillButton { visible: !Library.heroic; glyph: "store"; text: "Heroic in the Market"; onClicked: Library.openMarket() }
            }
        }
    }

    // ---------- emulators
    ListView {
        id: emus
        anchors { top: bar.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: 22 }
        visible: win.filter === "emulator"
        clip: true
        spacing: 10
        model: Library.emulators
        header: Label {
            width: emus.width; bottomPadding: 14; wrapMode: Text.Wrap; color: Theme.soft
            text: "The emulators installed on this computer. Each one opens on its own, with its own games."
        }
        delegate: Press {
            id: emu
            required property var modelData
            width: emus.width
            height: 78
            Rectangle {
                anchors.fill: parent
                radius: Theme.r
                color: Theme.card
                Image {
                    id: emuIcon
                    x: 16; anchors.verticalCenter: parent.verticalCenter
                    width: 48; height: 48
                    sourceSize: Qt.size(96, 96)
                    source: emu.modelData.art
                }
                Column {
                    anchors { left: emuIcon.right; leftMargin: 16; right: emuButtons.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    Label { width: parent.width; elide: Text.ElideRight; text: emu.modelData.name; font.pixelSize: 16 }
                    Label { visible: text !== ""; width: parent.width; elide: Text.ElideRight; text: emu.modelData.text; color: Theme.soft; font.pixelSize: 13 }
                }
                Row {
                    id: emuButtons
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    PillButton { glyph: "gear"; text: "Launch options"; onClicked: emuSheet.open(emu.modelData) }
                    PillButton { glyph: "play"; text: "Open"; strong: true; onClicked: win.play(emu.modelData) }
                }
            }
            onClicked: win.play(emu.modelData)
        }
    }

    FileSheet {
        id: files
        onPicked: path => {
            const id = Library.add(path);
            if (id === "") {
                // Not a program: a game file, if an emulator here can play it.
                if (Library.emulators.length > 0) { chooser.path = path; chooser.visible = true; Sound.play("open"); return; }
                toast.say("That file isn't a game nOS can start. Pick the game's .exe, .sh or AppImage, or install an emulator for it.");
                Sound.play("oops");
                return;
            }
            win.filter = win.tabs.some(t => t.key === "mine") ? "mine" : "all";
            const g = Library.games.find(x => x.id === id);
            if (g) win.details(g);
        }
    }
    FileSheet {
        id: pictures
        endings: ["png", "jpg", "jpeg", "webp"]
        onPicked: path => { if (!Library.setArt(win.picked.id, path)) { toast.say("That picture couldn't be used."); Sound.play("oops"); } }
    }

    // ---------- one game
    Rectangle {
        id: sheet
        anchors.fill: parent
        visible: false
        color: Qt.rgba(0, 0, 0, 0.35)
        z: 30
        onVisibleChanged: if (!visible) {
            removing.visible = false;
            if (win.picked?.source === "mine" && nameBox.text.trim() !== "" && nameBox.text !== win.picked.name) Library.rename(win.picked.id, nameBox.text);
            grid.forceActiveFocus();
        }
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: { sheet.visible = false; Sound.play("close"); } }
        Rectangle {
            anchors.centerIn: parent
            width: 640
            height: Math.max(420, about.height + 60)
            radius: Theme.rLarge
            color: Theme.card
            MouseArea { anchors.fill: parent; hoverEnabled: true }
            Cover {
                id: big
                x: 28; y: 28
                width: 220
                height: 330
                named: false
                game: win.picked ?? ({ id: "", name: "", source: "", art: "" })
                onClicked: button => { if (button === Qt.LeftButton) win.play(win.picked); }
                onMore: {}
            }
            Column {
                id: about
                anchors { left: big.right; leftMargin: 26; right: parent.right; rightMargin: 28; top: parent.top; topMargin: 30 }
                spacing: 12
                readonly property bool mine: win.picked?.source === "mine"
                Label {
                    visible: !parent.mine
                    width: parent.width; wrapMode: Text.Wrap
                    text: win.picked?.name ?? ""
                    font.pixelSize: 22; font.weight: Font.Black
                }
                FieldBox {
                    id: nameBox
                    color: Theme.well
                    visible: parent.mine
                    width: parent.width
                    maximumLength: 60
                    hint: "Its name"
                    onAccepted: Library.rename(win.picked.id, text)
                }
                Label {
                    width: parent.width; wrapMode: Text.Wrap; color: Theme.soft
                    text: {
                        const g = win.picked;
                        if (!g) return "";
                        if (g.source === "steam") return "From Steam. Steam opens to start it.";
                        if (g.source === "heroic") return "From Heroic. Heroic opens to start it.";
                        if (g.version === "steam") return "You have this from nOS Native and from Steam. Steam opens to start it.";
                        if (g.native) return "From nOS Native in the Market. " + (g.text ?? "") + (g.note ? "\n\n" + g.note : "");
                        if (g.source === "nos") return "Comes with nOS. " + (g.text ?? "");
                        if (g.missing) return "Its file isn't there any more: " + g.path;
                        const hours = Math.floor((g.seconds ?? 0) / 3600), mins = Math.round(((g.seconds ?? 0) % 3600) / 60);
                        const played = g.seconds > 0 ? "Played " + (hours > 0 ? hours + " h " : "") + mins + " min. " : "";
                        const emu = g.emu ? Library.emulators.find(e => e.id === g.emu) : null;
                        if (g.emu) return played + (emu ? "Plays with " + emu.name + "." : "The emulator it plays with isn't installed any more.");
                        return played + (Library.windowsGame(g.id) ? "Made for Windows, so it plays through Proton." : "Made for Linux.");
                    }
                }
                Column {
                    visible: !!win.picked?.twin
                    width: parent.width
                    spacing: 6
                    Label { text: "Version to play" }
                    Row {
                        spacing: 8
                        Repeater {
                            model: [{ key: "nos", text: "nOS" }, { key: "steam", text: "Steam" }]
                            Press {
                                id: kind
                                required property var modelData
                                readonly property bool on: win.picked?.version === modelData.key
                                width: 92
                                height: 40
                                ringRadius: 20
                                Accessible.name: modelData.text + " version"
                                Accessible.checked: on
                                onClicked: { Library.choose(win.picked.id, modelData.key); Sound.play("tap"); }
                                Rectangle { anchors.fill: parent; radius: 20; color: kind.on ? Theme.a : Theme.well }
                                Label { anchors.centerIn: parent; text: kind.modelData.text; color: kind.on ? Theme.onColor : Theme.ink }
                            }
                        }
                    }
                }
                PillButton { glyph: "play"; text: win.picked?.playing ? "Playing" : "Play"; strong: true; enabled: !win.picked?.playing; onClicked: { sheet.visible = false; win.play(win.picked); } }
                Flow {
                    width: parent.width
                    spacing: 8
                    PillButton { visible: parent.parent.mine; glyph: "picture"; text: "Pick a picture"; onClicked: pictures.openFile(Library.home() + "/Pictures", "A picture for " + win.picked.name) }
                    PillButton { visible: (win.picked?.total ?? 0) > 0; glyph: "check"; text: "Achievements, " + (win.picked?.got ?? 0) + " of " + (win.picked?.total ?? 0); onClicked: trophies.open(win.picked) }
                    PillButton { glyph: "files"; text: "Its files"; onClicked: Library.showFiles(win.picked.id) }
                    PillButton {
                        readonly property var emu: win.picked?.emu ? Library.emulators.find(e => e.id === win.picked.emu) : null
                        visible: !!emu
                        glyph: "gear"; text: "Launch options"
                        onClicked: { sheet.visible = false; emuSheet.open(emu); }
                    }
                    PillButton { visible: parent.parent.mine; glyph: "trash"; text: "Remove"; onClicked: { removing.visible = true; Sound.play("tap"); } }
                }
                Column {
                    id: removing
                    visible: false
                    width: parent.width
                    spacing: 10
                    Label {
                        width: parent.width; wrapMode: Text.Wrap
                        text: Library.windowsGame(win.picked?.id ?? "") ? "Take it off the list? Saves it kept in its Windows space go too. The game's own files stay." : "Take it off the list? The game's own files stay."
                    }
                    Row {
                        spacing: 10
                        PillButton { text: "Remove it"; face: Theme.stop; onClicked: { Library.remove(win.picked.id); sheet.visible = false; Sound.play("close"); } }
                        PillButton { text: "Keep it"; onClicked: removing.visible = false }
                    }
                }
            }
        }
    }

    Trophies { id: trophies }

    // ---------- Proton for Windows games
    Rectangle {
        id: askProton
        anchors.fill: parent
        visible: false
        color: Qt.rgba(0, 0, 0, 0.35)
        z: 40
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: askProton.visible = false }
        Rectangle {
            anchors.centerIn: parent
            width: 480
            height: protonCol.height + 56
            radius: Theme.rLarge
            color: Theme.card
            MouseArea { anchors.fill: parent; hoverEnabled: true }
            Column {
                id: protonCol
                anchors.centerIn: parent
                width: parent.width - 56
                spacing: 16
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: "This game needs Proton"; font.pixelSize: 20; font.weight: Font.Black }
                Label {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.soft
                    text: "Proton is what lets games made for Windows play here. Installing it needs the password of someone who can change nOS, and the internet."
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    PillButton { glyph: "download"; text: "Install Proton"; strong: true; onClicked: { askProton.visible = false; Library.get("proton", win.waiting); } }
                    PillButton { text: "Not now"; onClicked: askProton.visible = false }
                }
            }
        }
    }

    // ---------- a Windows game's first time
    Rectangle {
        id: first
        property bool hidden: false
        anchors.fill: parent
        visible: Library.preparing && !hidden
        color: Qt.rgba(0, 0, 0, 0.35)
        z: 48
        Connections { target: Library; function onPlayingChanged() { if (!Library.preparing) first.hidden = false; } }
        MouseArea { anchors.fill: parent; hoverEnabled: true }
        Rectangle {
            anchors.centerIn: parent
            width: 480
            height: firstCol.height + 56
            radius: Theme.rLarge
            color: Theme.card
            Column {
                id: firstCol
                anchors.centerIn: parent
                width: parent.width - 56
                spacing: 16
                Label {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; font.pixelSize: 20; font.weight: Font.Black
                    text: "Getting " + (Library.games.find(g => g.id === Library.playing)?.name ?? "it") + " ready"
                }
                Label {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.soft
                    text: "Only the first time. The very first Windows game also downloads Proton, which can take several minutes. The game opens by itself when it's ready."
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            width: 14; height: 14; radius: 7
                            color: Theme.a
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                running: Theme.med > 0 && first.visible
                                PauseAnimation { duration: index * 160 }
                                NumberAnimation { from: 0.25; to: 1; duration: 320 }
                                NumberAnimation { from: 1; to: 0.25; duration: 320 }
                                PauseAnimation { duration: (3 - index) * 160 }
                            }
                        }
                    }
                }
                PillButton { anchors.horizontalCenter: parent.horizontalCenter; text: "Hide"; onClicked: first.hidden = true }
            }
        }
    }

    // ---------- putting something in
    Rectangle {
        anchors.fill: parent
        visible: Library.getting !== ""
        color: Qt.rgba(0, 0, 0, 0.35)
        z: 50
        MouseArea { anchors.fill: parent; hoverEnabled: true }
        Rectangle {
            anchors.centerIn: parent
            width: 460
            height: 200
            radius: Theme.rLarge
            color: Theme.card
            Column {
                anchors.centerIn: parent
                width: parent.width - 56
                spacing: 16
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Library.getting === "steam" ? "Installing Steam" : "Installing Proton"; font.pixelSize: 20; font.weight: Font.Black }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.soft; text: "Downloading it with the drivers games need. It can take a few minutes; nOS updates itself at the same time." }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            width: 14; height: 14; radius: 7
                            color: Theme.a
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                running: Theme.med > 0 && Library.getting !== ""
                                PauseAnimation { duration: index * 160 }
                                NumberAnimation { from: 0.25; to: 1; duration: 320 }
                                NumberAnimation { from: 1; to: 0.25; duration: 320 }
                                PauseAnimation { duration: (3 - index) * 160 }
                            }
                        }
                    }
                }
            }
        }
    }

    EmuSheet { id: emuSheet; onToast: text => toast.say(text) }

    // ---------- which emulator plays this file?
    Rectangle {
        id: chooser
        property string path
        anchors.fill: parent
        visible: false
        color: Qt.rgba(0, 0, 0, 0.35)
        z: 40
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: chooser.visible = false }
        Rectangle {
            anchors.centerIn: parent
            width: 520
            height: Math.min(chooserCol.height + 56, win.height - 60)
            radius: Theme.rLarge
            color: Theme.card
            clip: true
            MouseArea { anchors.fill: parent; hoverEnabled: true }
            Column {
                id: chooserCol
                anchors.centerIn: parent
                width: parent.width - 56
                spacing: 10
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: "Which emulator plays it?"; font.pixelSize: 20; font.weight: Font.Black }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle; color: Theme.soft; text: chooser.path.split("/").pop() }
                Repeater {
                    model: Library.emulators
                    Press {
                        id: pick
                        required property var modelData
                        width: chooserCol.width
                        height: 58
                        Rectangle { anchors.fill: parent; radius: Theme.r; color: pick.hovered ? Theme.well : "transparent" }
                        Row {
                            x: 12; anchors.verticalCenter: parent.verticalCenter
                            spacing: 12
                            Image { width: 36; height: 36; sourceSize: Qt.size(72, 72); source: pick.modelData.art }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: pick.modelData.name; font.pixelSize: 16 }
                        }
                        onClicked: {
                            chooser.visible = false;
                            const id = Library.addWith(chooser.path, pick.modelData.id);
                            if (id === "") { toast.say("That file couldn't be added."); Sound.play("oops"); return; }
                            win.filter = "mine";
                            const g = Library.games.find(x => x.id === id);
                            if (g) win.details(g);
                        }
                    }
                }
                PillButton { anchors.horizontalCenter: parent.horizontalCenter; text: "Cancel"; onClicked: chooser.visible = false }
            }
        }
    }

    Toast { id: toast }
}
