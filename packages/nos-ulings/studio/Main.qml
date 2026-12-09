import QtCore
import QtQuick
import Nos.Core
import Nos.Ulings

Window {
    id: win
    required property string appName
    width: 1180
    height: 760
    minimumWidth: 980
    minimumHeight: 620
    visible: true
    color: Theme.bg
    title: appName

    // ---------- the Uling being changed
    property string id: ""
    property var cur: ({})
    function open(uid) { saveNow(); id = uid; cur = Ulings.get(uid); }
    function set(key, value) {
        const next = Object.assign({}, cur);
        next[key] = value;
        cur = next;
        saving.restart();
    }
    function make() {
        saveNow();
        const u = Ulings.random();
        id = Ulings.save(u);
        cur = Ulings.get(id);
        snap.take(id);
        Sound.play("open");
    }
    function saveNow() {
        if (!saving.running || id === "") return;
        saving.stop();
        Ulings.save(cur);
        snap.take(id);
    }
    // Save a moment after the last change, then take its picture.
    Timer { id: saving; interval: 500; onTriggered: { Ulings.save(win.cur); snap.take(win.id); } }
    Component.onCompleted: {
        const all = Ulings.list;
        if (all.length === 0) make();
        else open(Ulings.me !== "" ? Ulings.me : all[all.length - 1].id);
    }
    onClosing: saveNow()
    Shortcut { sequences: ["Ctrl+N"]; onActivated: win.make() }

    // Standing still, out of sight: what "Save as 3D model" writes out.
    UlingView { id: posed; width: 64; height: 64; still: true; turnable: false; uling: win.cur }
    function exportNow() {
        const docs = String(StandardPaths.writableLocation(StandardPaths.DocumentsLocation)).replace(/^file:\/\//, "");
        const name = (win.cur.name || "Uling").replace(/[\/\\:*?"<>|]/g, "").trim() || "Uling";
        if (Ulings.exportModel(posed.figure, docs + "/Ulings/" + name + ".glb")) {
            Sound.play("open");
            toast.say("Saved " + name + ".glb in Documents, Ulings.", "Show", () => Qt.openUrlExternally("file://" + docs + "/Ulings"));
        } else {
            Sound.play("oops");
            toast.say("That did not work.");
        }
    }

    // The picture of each Uling: drawn from the front, still, out of sight under the side panel.
    UlingView {
        id: snap
        width: 320; height: 320
        still: true; turnable: false
        property string who: ""
        property var queue: []
        uling: who === "" ? ({}) : (who === win.id ? win.cur : Ulings.get(who))
        function take(uid) { if (!queue.includes(uid)) queue = queue.concat([uid]); if (!shooting.running && who === "") next(); }
        function next() { if (queue.length === 0) { who = ""; return; } who = queue[0]; queue = queue.slice(1); shooting.start(); }
        Timer {
            id: shooting; interval: 400
            onTriggered: { const uid = snap.who; snap.grabToImage(r => { r.saveToFile(Ulings.picturePath(uid)); Ulings.pictureSaved(uid); if (uid === Ulings.me) Settings.avatarRev = Settings.avatarRev + 1; snap.next(); }); }
        }
    }

    // ---------- shared pieces
    readonly property var palette: ["#ffc833", "#ffa64d", "#ff7a66", "#ff7fb0", "#e08cff", "#a98bff", "#7db8ff", "#8ae0ff",
                                    "#5fd0c0", "#8fd15b", "#c9e86a", "#f3e9d2", "#ffffff", "#b9bcc4", "#6b6f7a", "#2c2f36"]
    readonly property var hairPalette: ["#2c2f36", "#5a3e2b", "#8a5a35", "#c98e4a", "#f0d27a", "#e9e4da", "#ff7a66", "#a98bff", "#7db8ff", "#5fd0c0"]
    component Heading: Label { font.pixelSize: 17; topPadding: 10 }
    // A row of choices shown as words.
    component Words: Flow {
        id: words
        property var names: []
        property string key
        width: parent.width
        spacing: 8
        Repeater {
            model: words.names
            PillButton {
                required property int index
                required property string modelData
                text: modelData
                strong: (win.cur[words.key] ?? 0) === index
                onClicked: { win.set(words.key, index); Sound.play("tap"); }
            }
        }
    }
    // A row of choices shown as small drawings.
    component Drawings: Flow {
        id: drawings
        property int count: 0
        property string key
        property var draw                 // index -> SVG inside a 40 x 28 view centred on 0, 0
        property var names: []
        width: parent.width
        spacing: 8
        Repeater {
            model: drawings.count
            Press {
                id: tile
                required property int index
                readonly property bool on: (win.cur[drawings.key] ?? 0) === index
                width: 74; height: 56
                Accessible.name: drawings.names[index] ?? ("Choice " + (index + 1))
                onClicked: { win.set(drawings.key, index); Sound.play("tap"); }
                Rectangle {
                    anchors.fill: parent; radius: Theme.r
                    color: tile.on ? Theme.a : tile.hovered ? Theme.well : Theme.card
                    border.width: 0
                    Image {
                        anchors.centerIn: parent; width: 60; height: 42
                        sourceSize: Qt.size(120, 84)
                        source: Settings.drawing('<svg xmlns="http://www.w3.org/2000/svg" viewBox="-20 -14 40 28"><g fill="#26282e" stroke="none">' + drawings.draw(tile.index) + '</g></svg>')
                    }
                    Label { visible: drawings.draw(tile.index) === ""; anchors.centerIn: parent; text: "None"; font.pixelSize: 13; color: tile.on ? Theme.onColor : Theme.soft }
                }
            }
        }
    }
    component Swatches: Flow {
        id: sw
        property string key
        property string fallback: "#ffc833"
        property var colors: win.palette
        width: parent.width
        spacing: 7
        Repeater {
            model: sw.colors
            Press {
                id: dot
                required property string modelData
                readonly property bool on: String(win.cur[sw.key] ?? sw.fallback).toLowerCase() === modelData
                width: 34; height: 34; ringRadius: 17
                Accessible.name: "Color " + modelData
                onClicked: { win.set(sw.key, modelData); Sound.play("tap"); }
                Rectangle {
                    anchors.fill: parent; radius: 17; color: dot.modelData
                    border.width: dot.on ? 3 : 1
                    border.color: dot.on ? Theme.ink : Theme.line
                }
            }
        }
    }
    // A slider for a value from -1 to 1 (or 0 to 1 when half).
    component Slide: Row {
        id: sl
        property string key
        property string text
        property bool half: false
        spacing: 12
        Label { width: 118; text: sl.text; anchors.verticalCenter: parent.verticalCenter; color: Theme.soft }
        SlideBar {
            width: 220; name: sl.text
            value: sl.half ? (win.cur[sl.key] ?? 0.5) : ((win.cur[sl.key] ?? 0) + 1) / 2
            onMoved: v => win.set(sl.key, sl.half ? v : v * 2 - 1)
        }
    }

    // ---------- the collection
    Rectangle {
        id: side
        width: 220; height: parent.height
        color: Theme.card
        z: 2
        Label { x: 20; y: 22; text: "Your Ulings"; font.pixelSize: 20 }
        GridView {
            id: grid
            x: 12; y: 62
            width: parent.width - 24; height: parent.height - y - 80
            cellWidth: width / 2; cellHeight: 120
            clip: true
            model: Ulings.list
            delegate: Press {
                id: cell
                required property var modelData
                readonly property bool here: modelData.id === win.id
                width: grid.cellWidth - 6; height: grid.cellHeight - 6
                Accessible.name: modelData.name || "A Uling"
                onClicked: { win.open(modelData.id); Sound.play("tap"); }
                Rectangle {
                    anchors.fill: parent; radius: Theme.r
                    color: cell.here ? Theme.a : cell.hovered ? Theme.well : "transparent"
                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter; y: 4
                        width: 80; height: 80; sourceSize: Qt.size(160, 160)
                        source: Ulings.revision >= 0 ? Ulings.picture(cell.modelData.id) : ""
                        cache: false
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter; y: 88
                        width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: (cell.modelData.name || "Uling") + (cell.modelData.id === Ulings.me ? " (me)" : "")
                        font.pixelSize: 13; color: cell.here ? Theme.onColor : Theme.ink
                    }
                }
            }
        }
        PillButton { x: 20; y: parent.height - 64; width: parent.width - 40; glyph: "plus"; text: "New Uling"; strong: true; onClicked: win.make() }
    }

    // ---------- the Uling, big
    Item {
        id: stage
        x: side.width; width: parent.width - side.width - panel.width; height: parent.height
        z: 1
        Rectangle { anchors.fill: parent; color: Theme.bg }
        FieldBox {
            id: nameBox
            x: 24; y: 20; width: Math.min(300, parent.width - 220)
            hint: "Name"
            maximumLength: 24
            text: win.cur.name ?? ""
            onEdited: win.set("name", text)
        }
        PillButton {
            anchors.right: parent.right; anchors.rightMargin: 24; y: 22
            text: Ulings.me === win.id ? "This is me" : "Make this me"
            glyph: "person"
            strong: Ulings.me === win.id
            onClicked: { win.saveNow(); Ulings.setMe(win.id); Settings.avatarRev = Settings.avatarRev + 1; Sound.play("open"); toast.say((win.cur.name || "This Uling") + " is you now.", Settings.avatarUling ? "" : "Use as my picture", () => Settings.avatarUling = true); }
        }
        PillButton {
            x: 24; y: 70; z: 2
            text: "Save as 3D model"
            onClicked: win.exportNow()
        }
        PillButton {
            visible: Ulings.me === win.id
            anchors.right: parent.right; anchors.rightMargin: 24; y: 70
            z: 2
            text: "Use as my picture"
            strong: Settings.avatarUling
            onClicked: { Settings.avatarUling = !Settings.avatarUling; Sound.play("tap"); }
        }
        PillButton {
            visible: Ulings.me === win.id
            anchors.right: parent.right; anchors.rightMargin: 24; y: 118
            z: 2
            text: "On my desktop"
            strong: Settings.buddy
            onClicked: { Settings.buddy = !Settings.buddy; Sound.play("tap"); }
        }
        UlingView {
            id: big
            anchors.fill: parent; anchors.topMargin: 76; anchors.bottomMargin: 84
            uling: win.cur
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - 66
            spacing: 10
            Repeater {
                model: [["wave", "Wave"], ["hop", "Hop"], ["spin", "Spin"], ["walk", "Walk"]]
                PillButton { required property var modelData; text: modelData[1]; onClicked: { big.action = ""; big.action = modelData[0]; Sound.play("tap"); } }
            }
            PillButton {
                text: "Remove"
                onClicked: toast.say("Remove " + (win.cur.name || "this Uling") + "? This can't be undone.", "Remove", () => {
                    saving.stop();
                    Ulings.remove(win.id);
                    const all = Ulings.list;
                    if (all.length === 0) win.make(); else { win.id = ""; win.open(all[all.length - 1].id); }
                    Sound.play("close");
                })
            }
        }
    }

    // ---------- the choices
    Rectangle {
        id: panel
        anchors.right: parent.right
        width: 430; height: parent.height
        color: Theme.card
        z: 2
        property string tab: "body"
        Flow {
            id: tabs
            x: 18; y: 18; width: parent.width - 36
            spacing: 6
            Repeater {
                model: [["body", "Body"], ["face", "Face"], ["extras", "Glasses and hair"], ["top", "On top"], ["wear", "Clothes"], ["limbs", "Arms and legs"], ["mood", "Mood"]]
                PillButton { required property var modelData; text: modelData[1]; strong: panel.tab === modelData[0]; onClicked: { panel.tab = modelData[0]; Sound.play("tap"); } }
            }
        }
        Flickable {
            id: flick
            x: 24; y: tabs.y + tabs.height + 14
            width: parent.width - 48; height: parent.height - y - 16
            contentHeight: page.height + 20
            clip: true
            Column {
                id: page
                width: flick.width
                spacing: 10
                // Body
                Column { visible: panel.tab === "body"; width: parent.width; spacing: 10
                    Heading { text: "Shape" }
                    Words { key: "body"; names: ["Round", "Bean", "Block", "Gumdrop", "Pear", "Tower"] }
                    Slide { key: "tall"; text: "Height"; half: true }
                    Slide { key: "wide"; text: "Width"; half: true }
                    Heading { text: "Color" }
                    Swatches { key: "color" }
                    Heading { text: "Pattern" }
                    Words { key: "pattern"; names: ["Plain", "Belly", "Spots", "Stripes", "Top", "Patches"] }
                    Heading { text: "Second color"; visible: (win.cur.pattern ?? 0) > 0 || (win.cur.legs ?? 1) > 0 }
                    Swatches { key: "second"; fallback: "#ffffff" }
                }
                // Face
                Column { visible: panel.tab === "face"; width: parent.width; spacing: 10
                    Heading { text: "Eyes" }
                    Drawings { key: "eyes"; count: big.figure.eyeShapes.length
                        names: ["Dots", "Big and shiny", "Tall", "Sleepy", "Happy", "Calm", "Small", "Lashes"]
                        draw: i => ['<g transform="translate(-8 0)">', big.figure.eyeShapes[i](true, -1), '</g><g transform="translate(8 0)">', big.figure.eyeShapes[i](true, 1), '</g>'].join("") }
                    Slide { key: "eyeHeight"; text: "Up and down" }
                    Slide { key: "eyeGap"; text: "Apart" }
                    Slide { key: "eyeSize"; text: "Size" }
                    Heading { text: "Mouth" }
                    Drawings { key: "mouth"; count: big.figure.mouthShapes.length
                        names: ["Smile", "Grin", "Oh", "Straight", "Little smile", "Tongue", "Wavy", "None"]
                        draw: i => big.figure.mouthShapes[i] === "" ? "" : '<g transform="translate(0 2)">' + big.figure.mouthShapes[i] + '</g>' }
                    Slide { key: "mouthHeight"; text: "Up and down" }
                    Slide { key: "mouthSize"; text: "Size" }
                    Heading { text: "Eyebrows" }
                    Drawings { key: "brows"; count: big.figure.browShapes.length
                        names: ["None", "Straight", "Arched", "Worried", "Cross", "Thick"]
                        draw: i => i === 0 ? "" : '<g transform="translate(-9 0)">' + big.figure.browShapes[i](-1) + '</g><g transform="translate(9 0)">' + big.figure.browShapes[i](1) + '</g>' }
                    Heading { text: "Cheeks" }
                    Row { spacing: 8
                        PillButton { text: "Plain"; strong: !(win.cur.blush ?? false); onClicked: { win.set("blush", false); Sound.play("tap"); } }
                        PillButton { text: "Rosy"; strong: win.cur.blush ?? false; onClicked: { win.set("blush", true); Sound.play("tap"); } } }
                }
                // Glasses and facial hair
                Column { visible: panel.tab === "extras"; width: parent.width; spacing: 10
                    Heading { text: "Glasses" }
                    Drawings { key: "glasses"; count: big.figure.glassShapes.length
                        names: ["None", "Round", "Square", "Big", "Dark"]
                        draw: i => i === 0 ? "" : '<g fill="none" stroke="#26282e" stroke-width="1.6">' + big.figure.glassShapes[i](6, 8) + '</g>' }
                    Heading { text: "Frame color"; visible: (win.cur.glasses ?? 0) > 0 && (win.cur.glasses ?? 0) < 4 }
                    Swatches { key: "glassColor"; fallback: "#26282e"; visible: (win.cur.glasses ?? 0) > 0 && (win.cur.glasses ?? 0) < 4 }
                    Heading { text: "Facial hair" }
                    Drawings { key: "hair"; count: big.figure.hairShapes.length
                        names: ["None", "Curly moustache", "Little moustache", "Beard", "Whiskers", "Tuft"]
                        draw: i => i === 0 ? "" : '<g transform="translate(0 -2) scale(.7)" stroke="#26282e">' + big.figure.hairShapes[i] + '</g>' }
                    Heading { text: "Hair color"; visible: (win.cur.hair ?? 0) > 0 }
                    Swatches { key: "hairColor"; fallback: "#5a3e2b"; colors: win.hairPalette; visible: (win.cur.hair ?? 0) > 0 }
                }
                // On top
                Column { visible: panel.tab === "top"; width: parent.width; spacing: 10
                    Heading { text: "On top" }
                    Words { key: "top"; names: ["Nothing", "Round ears", "Long ears", "Horns", "Antennae", "Sprout", "Crest"] }
                }
                // Clothes
                Column { visible: panel.tab === "wear"; width: parent.width; spacing: 10
                    Heading { text: "Hat" }
                    Words { key: "hat"; names: ["None", "Beanie", "Tall hat", "Flowers", "Bow"] }
                    Heading { text: "Round the middle" }
                    Words { key: "neck"; names: ["Nothing", "Scarf", "Bow tie", "Beads"] }
                    Heading { text: "Clothes color" }
                    Swatches { key: "wear"; fallback: "#7db8ff" }
                }
                // Arms and legs
                Column { visible: panel.tab === "limbs"; width: parent.width; spacing: 10
                    Heading { text: "Arms" }
                    Words { key: "arms"; names: ["None", "Nubs", "Long", "Wings"] }
                    Heading { text: "Legs" }
                    Words { key: "legs"; names: ["None", "Stubby", "Long", "Four feet"] }
                    Heading { text: "Tail" }
                    Words { key: "tail"; names: ["None", "Bobble", "Curl", "Long", "Fin"] }
                }
                // Mood
                Column { visible: panel.tab === "mood"; width: parent.width; spacing: 10
                    Heading { text: "How it moves" }
                    Words { key: "mood"; names: ["Bouncy", "Calm", "Wiggly", "Sleepy"] }
                    Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: "Mood sets how lively your Uling is when it's standing around: how fast it breathes and sways, and whether it blinks." }
                }
            }
        }
    }

    Toast { id: toast; z: 10 }
}
