import QtQuick
import Nos.Core
import Gauge

Window {
    id: win
    required property string appName
    width: 1040
    height: 700
    minimumWidth: 780
    minimumHeight: 520
    visible: true
    color: Theme.bg
    title: appName

    property string page: "overview"
    function size(b) {
        if (b === undefined || b < 0) return "";
        if (b >= 1e12) return (b / 1e12).toFixed(1) + " TB";
        if (b >= 1e9) return (b / 1e9).toFixed(b >= 1e11 ? 0 : 1) + " GB";
        if (b >= 1e6) return (b / 1e6).toFixed(b >= 1e8 ? 0 : 1) + " MB";
        if (b >= 1e3) return Math.round(b / 1e3) + " KB";
        return Math.round(b) + " B";
    }
    function rate(b) { return b < 1000 ? "0 KB/s" : size(b) + "/s"; }
    function pct(v) { return Math.round(v * 100) + "%"; }
    function share(v) { return v < 0.005 ? "0%" : v < 0.1 ? (v * 100).toFixed(1) + "%" : Math.round(v * 100) + "%"; }
    function since(s) {
        const m = Math.floor(s / 60), h = Math.floor(m / 60), d = Math.floor(h / 24);
        return d ? d + (d === 1 ? " day" : " days") + (h % 24 ? ", " + h % 24 + " h" : "") : h ? h + " h " + m % 60 + " min" : m + " min";
    }
    readonly property var busiest: Meter.programs.slice().sort((a, b) => b.cpu - a.cpu)[0] ?? null

    Shortcut { sequence: "Ctrl+1"; onActivated: win.page = "overview" }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.page = "programs" }

    // ---------- top
    Rectangle {
        id: top
        width: parent.width
        height: 62
        color: Theme.card
        Row {
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 10
            Rectangle { width: 40; height: 40; radius: 13; color: "#b9e28a"; Image { anchors.centerIn: parent; width: 40; height: 40; source: "image://icon/org.nos.Monitor"; sourceSize: Qt.size(80, 80) } }
            Label { anchors.verticalCenter: parent.verticalCenter; text: win.appName; font.pixelSize: 22; font.weight: Font.Black }
        }
        Row {
            anchors.centerIn: parent
            spacing: 6
            Repeater {
                model: [["overview", "How it's doing"], ["programs", "What's running"]]
                Press {
                    id: tab
                    required property var modelData
                    readonly property bool here: win.page === modelData[0]
                    width: tabText.implicitWidth + 36
                    height: 42
                    lift: 1
                    Accessible.name: modelData[1]
                    onClicked: { win.page = modelData[0]; Sound.play("tap"); }
                    Rectangle { anchors.fill: parent; radius: 21; color: tab.here ? Theme.a : tab.hovered ? Theme.well : "transparent" }
                    Label { id: tabText; anchors.centerIn: parent; text: tab.modelData[1]; color: tab.here ? Theme.onColor : Theme.ink; font.weight: Font.Black }
                }
            }
        }
        Label { anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } text: "On for " + win.since(Meter.uptime); color: Theme.soft; font.pixelSize: 14 }
    }

    // ---------- a card on the overview
    component Card: Rectangle {
        id: card
        property string title
        property string glyph
        property color tile: Theme.a
        property string big
        property string note
        default property alias content: more.data
        width: (grid.width - grid.spacing) / 2
        height: inner.height + 40
        radius: Theme.rLarge
        color: Theme.card
        Column {
            id: inner
            x: 20; y: 20
            width: parent.width - 40
            spacing: 12
            Row {
                spacing: 12
                Rectangle { width: 36; height: 36; radius: 11; color: card.tile; Glyph { anchors.centerIn: parent; width: 20; height: 20; name: card.glyph } }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: card.title; font.weight: Font.Black }
                    Label { visible: text !== ""; text: card.note; color: Theme.soft; font.pixelSize: 13; width: inner.width - 50; elide: Text.ElideRight }
                }
            }
            Label { visible: text !== ""; text: card.big; font.pixelSize: 30; font.weight: Font.Black; width: parent.width; elide: Text.ElideRight }
            Column { id: more; width: parent.width; spacing: 10 }
        }
    }
    component Bar: Item {
        property real value: 0
        property color color: Theme.a
        height: 10
        Rectangle { anchors.fill: parent; radius: 5; color: Theme.well }
        Rectangle { width: Math.max(parent.height, parent.width * Math.min(1, parent.value)); height: parent.height; radius: 5; color: parent.color; visible: parent.value > 0.002; Behavior on width { NumberAnimation { duration: Theme.med } } }
    }
    component Key: Row {
        property color color
        property string text
        spacing: 6
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: parent.color }
        Label { text: parent.text; font.pixelSize: 14 }
    }

    // ---------- How it's doing
    Flickable {
        id: overview
        visible: win.page === "overview"
        anchors { top: top.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        contentHeight: grid.height + 28
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Flow {
            id: grid
            x: 14; y: 14
            width: overview.width - 28
            spacing: 14
            Card {
                title: "Processor"
                glyph: "activity"
                tile: "#ffd25e"
                note: (Meter.cpu.name ?? "") + (Meter.cpu.temp > 0 ? "  ·  " + Math.round(Meter.cpu.temp) + "°C" : "")
                big: win.pct(Meter.cpu.use ?? 0) + " busy"
                Chart { width: parent.width; values: Meter.cpu.history ?? []; color: "#e0a800" }
                Row {
                    id: coreRow
                    width: parent.width
                    spacing: 3
                    readonly property var cores: Meter.cpu.cores ?? []
                    Repeater {
                        model: coreRow.cores.length
                        Item {
                            required property int index
                            width: (coreRow.width - 3 * (coreRow.cores.length - 1)) / Math.max(1, coreRow.cores.length)
                            height: 26
                            Rectangle { anchors.fill: parent; radius: 4; color: Theme.well }
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Math.max(2, parent.height * (coreRow.cores[index] ?? 0)); radius: 4; color: "#ffd25e"; Behavior on height { NumberAnimation { duration: Theme.med } } }
                        }
                    }
                }
                Label { width: parent.width; color: Theme.soft; font.pixelSize: 14; text: (Meter.cpu.cores ?? []).length + " cores, one bar each." + (win.busiest && win.busiest.cpu >= 0.02 ? " Busiest: " + win.busiest.name + ", " + win.share(win.busiest.cpu) + "." : "") }
            }
            Card {
                title: "Memory"
                glyph: "box"
                tile: "#cbb8ff"
                note: "What programs are using right now"
                big: win.size(Meter.memory.used) + " of " + win.size(Meter.memory.total)
                Chart { width: parent.width; values: Meter.memory.history ?? []; color: "#8f6cff" }
                Bar { width: parent.width; value: Meter.memory.total ? Meter.memory.used / Meter.memory.total : 0; color: "#cbb8ff" }
                Label {
                    visible: (Meter.memory.swapTotal ?? 0) > 0
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: Theme.soft
                    font.pixelSize: 14
                    text: (Meter.memory.swapUsed > 1e6 ? "Packed away to make room: " + win.size(Meter.memory.swapUsed) + " of " + win.size(Meter.memory.swapTotal) + "." : "Nothing packed away.") + " When memory runs short, nOS squeezes what isn't being used to make room."
                }
            }
            Repeater {
                model: Meter.gpus.length
                Card {
                    required property int index
                    readonly property var modelData: Meter.gpus[index] ?? ({})
                    title: "Graphics"
                    glyph: "desktop"
                    tile: "#a9c8ff"
                    note: modelData.name + (modelData.temp > 0 ? "  ·  " + Math.round(modelData.temp) + "°C" : "")
                    big: modelData.busy >= 0 ? win.pct(modelData.busy) + " busy" : ""
                    Chart { visible: modelData.busy >= 0; width: parent.width; values: modelData.history; color: "#4f8cff" }
                    Label { visible: modelData.busy < 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: "This card doesn't say how busy it is." }
                    Label { visible: modelData.total > 0; text: "Its own memory: " + win.size(modelData.used) + " of " + win.size(modelData.total); font.pixelSize: 14 }
                    Bar { visible: modelData.total > 0; width: parent.width; value: modelData.total > 0 ? modelData.used / modelData.total : 0; color: "#a9c8ff" }
                }
            }
            Card {
                title: "Network"
                glyph: "wifi"
                tile: "#6fd3c5"
                note: "Everything going in and out"
                big: "↓ " + win.rate(Meter.network.down ?? 0) + "   ↑ " + win.rate(Meter.network.up ?? 0)
                Chart { width: parent.width; ceiling: 0; values: Meter.network.downHistory ?? []; more: Meter.network.upHistory ?? []; color: "#00a693"; moreColor: "#e0a800" }
                Row { spacing: 18; Key { color: "#00a693"; text: "Coming in" } Key { color: "#e0a800"; text: "Going out" } }
            }
            Repeater {
                model: Meter.disks.length
                Card {
                    required property int index
                    readonly property var modelData: Meter.disks[index] ?? ({})
                    title: modelData.removable ? "Removable disk" : "Disk"
                    glyph: "drive"
                    tile: "#ffbf9b"
                    note: modelData.name + "  ·  " + win.size(modelData.size)
                    big: "Reading " + win.rate(modelData.read) + ", writing " + win.rate(modelData.write)
                    Chart { width: parent.width; ceiling: 0; values: modelData.readHistory; more: modelData.writeHistory; color: "#ff8a5c"; moreColor: "#4f8cff" }
                    Row { spacing: 18; Key { color: "#ff8a5c"; text: "Reading" } Key { color: "#4f8cff"; text: "Writing" } }
                    Repeater {
                        id: spaces
                        readonly property var all: modelData.spaces ?? []
                        model: all.length
                        Column {
                            required property int index
                            readonly property var modelData: spaces.all[index] ?? ({})
                            width: parent.width
                            spacing: 4
                            Label { text: modelData.at + ": " + win.size(modelData.used) + " used of " + win.size(modelData.total); font.pixelSize: 14 }
                            Bar { width: parent.width; value: modelData.used / modelData.total; color: modelData.used / modelData.total > 0.9 ? Theme.stop : "#ffbf9b" }
                        }
                    }
                }
            }
        }
    }

    // ---------- What's running
    property var asked: ({})      // pid: when it was asked to close
    property int sure: 0          // the program whose End is waiting for a yes
    Timer { interval: 1000; repeat: true; running: Object.keys(win.asked).length > 0; onTriggered: win.asked = Object.assign({}, win.asked) }
    function stuck(pid) { return win.asked[pid] !== undefined && Date.now() - win.asked[pid] > 3500 && Meter.alive(pid); }

    component Row1: Rectangle {
        id: row
        property var item
        property bool endable: false
        readonly property bool closing: win.asked[item.pid] !== undefined
        width: list.width
        height: 58
        radius: Theme.r
        color: Theme.card
        Image {
            id: icon
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 30; height: 30
            sourceSize: Qt.size(60, 60)
            source: row.item.icon ? "image://icon/" + row.item.icon : ""
            visible: status === Image.Ready
        }
        Rectangle { visible: !icon.visible; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 10; color: Theme.well; Glyph { anchors.centerIn: parent; width: 16; height: 16; name: "app" } }
        Label { x: 58; width: parent.width - 58 - 380; anchors.verticalCenter: parent.verticalCenter; text: row.item.name; elide: Text.ElideRight }
        Label { x: parent.width - 370; width: 80; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: win.share(row.item.cpu); color: row.item.cpu > 0.25 ? Theme.ink : Theme.soft; font.weight: row.item.cpu > 0.25 ? Font.Black : Font.Bold }
        Label { x: parent.width - 280; width: 90; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: win.size(row.item.memory); color: Theme.soft }
        Row {
            visible: row.endable
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 6
            Label { visible: row.closing && !win.stuck(row.item.pid); anchors.verticalCenter: parent.verticalCenter; text: "Closing..."; color: Theme.soft; rightPadding: 8 }
            PillButton { visible: win.stuck(row.item.pid); height: 40; strong: true; face: Theme.stop; text: "Force quit"; onClicked: { Meter.end(row.item.pid, true); Sound.play("close"); } }
            PillButton { visible: !row.closing && win.sure !== row.item.pid; height: 40; face: Theme.well; text: "End"; onClicked: { win.sure = row.item.pid; Sound.play("tap"); } }
            PillButton { visible: !row.closing && win.sure === row.item.pid; height: 40; face: Theme.well; text: "Keep"; onClicked: { win.sure = 0; Sound.play("tap"); } }
            PillButton {
                visible: !row.closing && win.sure === row.item.pid
                height: 40
                strong: true
                text: "End it"
                onClicked: {
                    win.sure = 0;
                    if (Meter.end(row.item.pid, false)) { const a = Object.assign({}, win.asked); a[row.item.pid] = Date.now(); win.asked = a; Sound.play("close"); }
                }
            }
        }
    }
    component Heading: Column {
        property string text
        property string hint
        width: list.width
        topPadding: 10
        spacing: 2
        Label { text: parent.text; font.pixelSize: 18; font.weight: Font.Black }
        Label { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; text: parent.hint; color: Theme.soft; font.pixelSize: 14 }
    }
    property bool showOthers: false
    Flickable {
        id: running
        visible: win.page === "programs"
        anchors { top: top.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        contentHeight: list.height + 40
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Column {
            id: list
            x: 24; y: 14
            width: running.width - 48
            spacing: 6
            Item {
                width: parent.width
                height: 24
                Label { x: parent.width - 370; width: 80; horizontalAlignment: Text.AlignRight; text: "Processor"; color: Theme.soft; font.pixelSize: 13 }
                Label { x: parent.width - 280; width: 90; horizontalAlignment: Text.AlignRight; text: "Memory"; color: Theme.soft; font.pixelSize: 13 }
            }
            Heading { text: "Programs"; hint: "Ending one closes it straight away: anything not saved in it is lost." }
            Repeater { id: progs; readonly property var all: Meter.programs.slice().sort((a, b) => a.name.localeCompare(b.name) || a.pid - b.pid); model: all.length; Row1 { required property int index; item: progs.all[index] ?? ({}); endable: true } }
            Label { visible: Meter.programs.length === 0; text: "No programs are open."; color: Theme.soft }
            Heading { visible: Meter.background.length > 0; text: "Helping in the background"; hint: "Small helpers for sound, controllers and the like. nOS needs most of them, so they can't be ended here." }
            Repeater { model: Meter.background.length; Row1 { required property int index; item: Meter.background[index] ?? ({}) } }
            Press {
                width: parent.width
                height: 52
                lift: 1
                Accessible.name: win.showOthers ? "Hide nOS itself" : "Show nOS itself"
                onClicked: { win.showOthers = !win.showOthers; Sound.play("tap"); }
                Label { y: 18; text: "nOS itself and other people: " + Meter.others.length; font.pixelSize: 18; font.weight: Font.Black }
                Glyph { anchors { right: parent.right; rightMargin: 14 } y: 18; width: 18; height: 18; name: win.showOthers ? "up" : "list" }
            }
            Repeater { model: win.showOthers ? Meter.others.length : 0; Row1 { required property int index; item: Meter.others[index] ?? ({}) } }
        }
    }
}
