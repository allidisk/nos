import QtQuick
import Nos.Core
import NosRepair

// Tools for an installed nOS that won't start or acts up. Runs from Recovery or the live disc.
Window {
    id: win
    width: 920
    height: 680
    minimumWidth: 720
    minimumHeight: 500
    visible: true
    color: Theme.bg
    title: "nOS Repair"

    property int which: 0
    readonly property var sys: Repair.found[which] ?? null
    property string sure: ""          // a snapshot to go back to
    property bool restartNow: false   // something was changed that only shows after a restart
    property string toast
    property bool showAll: false
    function say(t) { toast = t; toastTimer.restart(); }

    Connections {
        target: Repair
        function onFinished(what, ok, why) {
            Sound.play(ok ? "open" : "oops");
            if (!ok) { win.say(why || "That did not work."); return; }
            if (what === "back") { win.restartNow = true; win.say("Done. Restart to use it."); }
            else if (what === "startup") { win.restartNow = true; win.say("Starting up is fixed. Restart and take the USB stick out."); }
            else if (what === "check") win.say("No damage found.");
            else if (what === "graphics") { win.restartNow = true; win.say("The graphics drivers are in."); }
            else if (what === "reinstall") { win.restartNow = true; win.say("nOS is in again, with everyone's files."); }
        }
    }

    component Tool: Rectangle {
        id: tool
        property string title
        property string line
        property string glyph
        property color tile
        property alias action: slot.data
        default property alias inner: more.data
        width: col.width
        height: Math.max(head.height, 46) + 40 + (more.height > 0 ? more.height + 14 : 0)
        radius: Theme.rLarge
        color: Theme.card
        Rectangle { x: 20; y: 20; width: 46; height: 46; radius: 15; color: tool.tile; Glyph { anchors.centerIn: parent; width: 24; height: 24; name: tool.glyph } }
        Column {
            id: head
            x: 80
            y: 20
            width: parent.width - 80 - slot.width - 40
            spacing: 2
            Label { width: parent.width; text: tool.title; font.pixelSize: 18; font.weight: Font.Black }
            Label { width: parent.width; text: tool.line; color: Theme.soft; wrapMode: Text.Wrap; font.pixelSize: 14 }
        }
        Item { id: slot; anchors { right: parent.right; rightMargin: 20 } y: 20; width: childrenRect.width; height: 46 }
        Column { id: more; x: 80; y: Math.max(head.height, 46) + 34; width: parent.width - 100; spacing: 8 }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: col.height + 60
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 28
            y: 24
            width: parent.width - 56
            spacing: 14
            Row {
                spacing: 14
                Rectangle { width: 48; height: 48; radius: 15; color: "#ffa9bd"; Glyph { anchors.centerIn: parent; width: 26; height: 26; name: "gear" } }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: "nOS Repair"; font.pixelSize: 28; font.weight: Font.Black }
                    Label { text: "For when nOS won't start, or acts up. Your files are never changed here."; color: Theme.soft }
                }
            }
            Rectangle {
                visible: win.restartNow && Repair.busy === ""
                width: col.width
                height: 76
                radius: Theme.rLarge
                color: Theme.a
                Label { x: 22; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 220; wrapMode: Text.Wrap; color: Theme.onColor; font.weight: Font.Black; font.pixelSize: 17; text: "Done. Restart, and nOS starts as it should." }
                PillButton { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: "Restart"; glyph: "restart"; onClicked: { Sound.play("tap"); Repair.restart(); } }
            }
            Label { visible: Repair.looking && !win.sys; text: "Looking for nOS on this computer's disks..."; color: Theme.soft }
            Tool {
                visible: !Repair.looking && Repair.found.length === 0
                title: "No installed nOS was found"
                line: "Is the disk with nOS on it connected? Install nOS is in the dock, for installing it on a disk."
                glyph: "search"
                tile: "#c9ced8"
                action: PillButton { face: Theme.well; text: "Look again"; glyph: "loop"; onClicked: Repair.look() }
            }
            // Which one, when there are several
            Flow {
                visible: Repair.found.length > 1
                width: col.width
                spacing: 8
                Repeater {
                    model: Repair.found
                    PillButton { required property var modelData; required property int index; strong: win.which === index; text: modelData.name + " on " + modelData.disk; onClicked: win.which = index }
                }
            }
            Label { visible: !!win.sys; width: col.width; color: Theme.soft; text: win.sys ? win.sys.name + ", on " + win.sys.disk + " (" + Repair.size(win.sys.size) + "). " + win.sys.people.length + (win.sys.people.length === 1 ? " person" : " people") + " on it: " + win.sys.people.join(", ") + "." : "" }

            // --- Reinstall progress, when it runs
            Tool {
                visible: Repair.busy === "reinstall"
                title: ({ check: "Getting ready", snapshot: "Keeping the old nOS as a snapshot", copy: "Copying nOS", settings: "Setting it up as it was", drivers: "Installing drivers", startup: "Getting it ready to start", finish: "Finishing up" })[Repair.step] ?? "Installing nOS again"
                line: "Please don't turn the computer off."
                glyph: "download"
                tile: "#6fd3c5"
                Rectangle {
                    width: parent.width
                    height: 16
                    radius: 8
                    color: Theme.line
                    Rectangle { height: 16; radius: 8; color: Theme.a; width: Math.max(16, parent.width * (Repair.step === "copy" && Repair.part >= 0 ? Repair.part : ["check", "snapshot"].includes(Repair.step) ? 0.02 : ["settings", "drivers"].includes(Repair.step) ? 0.8 : 0.92)); Behavior on width { NumberAnimation { duration: Theme.med } } }
                }
            }
            // --- Snapshots
            Tool {
                visible: !!win.sys && Repair.busy !== "reinstall"
                title: "Go back to a snapshot"
                line: win.sys && win.sys.snapshots.length ? "The quickest fix after an update that went wrong. nOS goes back to how it was. Files stay as they are." : "This nOS has no snapshots yet."
                glyph: "undo"
                tile: "#cbb8ff"
                Repeater {
                    model: win.sys ? (win.showAll ? win.sys.snapshots : win.sys.snapshots.slice(0, 4)) : []
                    Rectangle {
                        id: snap
                        required property var modelData
                        readonly property bool asking: win.sure === modelData.id
                        width: parent.width
                        height: asking ? 104 : 54
                        radius: Theme.r
                        color: Theme.well
                        clip: true
                        Behavior on height { NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
                        Column { x: 14; y: 8; width: parent.width - 200; Label { width: parent.width; text: Repair.when(snap.modelData.at); font.weight: Font.ExtraBold } Label { width: parent.width; text: snap.modelData.what; color: Theme.soft; font.pixelSize: 13; elide: Text.ElideRight } }
                        PillButton { visible: !snap.asking; anchors.right: parent.right; anchors.rightMargin: 6; y: 4; enabled: Repair.busy === ""; text: Repair.busy === "back" && win.sure === "" ? "Going back" : "Go back"; onClicked: { win.sure = snap.modelData.id; Sound.play("wall"); } }
                        Item {
                            visible: snap.asking
                            x: 14
                            y: 54
                            width: parent.width - 20
                            height: 46
                            Label { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 260; wrapMode: Text.Wrap; font.pixelSize: 14; text: "nOS as it is now is kept as a snapshot too." }
                            Row { anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 8
                                PillButton { text: "Cancel"; onClicked: { win.sure = ""; Sound.play("close"); } }
                                PillButton { strong: true; text: "Go back"; onClicked: { const id = win.sure; win.sure = ""; Sound.play("tap"); Repair.act("back", win.sys.root, id); } } }
                        }
                    }
                }
                PillButton { visible: !!win.sys && win.sys.snapshots.length > 4; face: Theme.well; text: win.showAll ? "Show fewer" : "Show all " + (win.sys?.snapshots.length ?? 0); onClicked: win.showAll = !win.showAll }
            }
            Tool {
                visible: !!win.sys && Repair.busy !== "reinstall"
                title: "Fix starting up"
                line: "When the computer doesn't get as far as nOS. Puts the kernel and the start-up menu back in order."
                glyph: "power"
                tile: "#ffd25e"
                action: PillButton { face: Theme.well; enabled: Repair.busy === ""; text: Repair.busy === "startup" ? "Fixing" : "Fix it"; onClicked: { Sound.play("tap"); Repair.act("startup", win.sys.root); } }
            }
            Tool {
                visible: !!win.sys && Repair.busy !== "reinstall"
                title: "Graphics drivers"
                line: "After installing a new graphics card: Vulkan for games, video played on the card, and NVIDIA's own driver. Nothing is changed if they are all there."
                glyph: "desktop"
                tile: "#a9c8ff"
                action: PillButton { face: Theme.well; enabled: Repair.busy === ""; text: Repair.busy === "graphics" ? "Installing them" : "Install them"; onClicked: { Sound.play("tap"); Repair.act("graphics", win.sys.root); } }
            }
            Tool {
                visible: !!win.sys && Repair.busy !== "reinstall"
                title: "Copy files off"
                line: "Everyone's folders, to copy to a USB disk. Nothing can be changed or deleted there."
                glyph: "files"
                tile: "#a9c8ff"
                action: PillButton { face: Theme.well; enabled: Repair.busy === ""; text: "Show files"; onClicked: { Sound.play("tap"); Repair.act("files", win.sys.root); } }
            }
            Tool {
                visible: !!win.sys && Repair.busy !== "reinstall"
                title: "Check the disk"
                line: "Reads everything on it once, to find damage. Can take a while on a big disk."
                glyph: "search"
                tile: "#b9e28a"
                action: PillButton { face: Theme.well; enabled: Repair.busy === ""; text: Repair.busy === "check" ? "Checking" : "Check"; onClicked: { Sound.play("tap"); Repair.act("check", win.sys.root); } }
            }
            Tool {
                id: again
                visible: !!win.sys && Repair.busy !== "reinstall"
                title: "Install nOS again"
                line: "When nothing else helps. nOS is installed fresh from Recovery. Everyone's files, accounts, passwords, Wi-Fi and apps from the Market stay, and the old nOS is kept as a snapshot. Programs added in the terminal need to be added again."
                glyph: "download"
                tile: "#ff9d8d"
                Press {
                    id: hold
                    width: 280
                    height: 52
                    lift: 1
                    enabled: Repair.busy === ""
                    property real full: 0
                    Accessible.name: "Hold to install nOS again"
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.r
                        color: Theme.well
                        clip: true
                        Rectangle { width: parent.width * hold.full; height: parent.height; radius: Theme.r; color: "#ff9d8d" }
                        Label { anchors.centerIn: parent; text: hold.full > 0 ? "Keep holding..." : "Hold to install nOS again"; font.weight: Font.Black }
                    }
                    MouseArea { anchors.fill: parent; enabled: hold.enabled; onPressed: fill.start(); onReleased: { fill.stop(); hold.full = 0; } onCanceled: { fill.stop(); hold.full = 0; } }
                    NumberAnimation { id: fill; target: hold; property: "full"; from: 0; to: 1; duration: 2000; onFinished: { hold.full = 0; Sound.play("open"); Repair.act("reinstall", win.sys.root); } }
                }
            }
        }
    }
    Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
        width: Math.min(parent.width - 60, tt.implicitWidth + 44)
        height: 48
        radius: 24
        color: Theme.ink
        opacity: toastTimer.running ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.med } }
        Label { id: tt; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 30); elide: Text.ElideRight; color: Theme.card; text: win.toast }
        Timer { id: toastTimer; interval: 6000 }
    }
}
