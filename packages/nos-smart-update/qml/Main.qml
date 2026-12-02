import QtQuick
import Nos.Core
import SmartUpdate

Window {
    id: win
    width: 1000
    height: 680
    minimumWidth: 760
    minimumHeight: 500
    visible: true
    color: Theme.bg
    title: "nOS Smart Update"

    property string page: Qt.application.arguments.includes("--snapshots") ? "snapshots" : "updates"
    property string toast
    function say(text) { toast = text; toastTimer.restart(); }
    function pickImage() { sheet.openFile(System.home() + "/Downloads", "Pick an nOS image"); }
    Component.onCompleted: if (System.installed && !System.trying) { System.look(); System.lookFirmware(); System.lookApps(); }

    Connections {
        target: System
        function onFinished(what, ok, why) {
            if (why === "cancelled") return;
            Sound.play(ok ? "open" : "oops");
            if (!ok) win.say(why || "That did not work.");
            else if (what === "take") win.say("Snapshot taken.");
            else if (what === "drop") win.say("Snapshot removed.");
            else if (what === "from-image") { win.say("Got it. The new nOS programs are in the list now."); System.look(); }
            else if (what === "keep") win.say("Done. Restarting.");
            else if (what === "graphics") { win.say("The graphics drivers are in. Restart to use them."); System.look(); }
            else if (what === "firmware") win.say("Firmware updated. Some devices finish when the computer restarts.");
            else if (what === "apps") win.say("Apps are up to date.");
        }
    }

    Item {
        anchors.fill: parent
        focus: true
        Rectangle {
            id: side
            width: 218
            height: parent.height
            color: Theme.card
            component Tab: Press {
                id: tab
                property string text
                property string glyph
                property color tile
                property bool here: false
                property int count: 0
                width: 194
                height: 46
                lift: 1
                Accessible.name: text
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.r
                    color: tab.here ? Theme.a : tab.hovered ? Theme.well : "transparent"
                    Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 9; color: tab.tile; Glyph { anchors.centerIn: parent; width: 17; height: 17; name: tab.glyph } }
                    Label { x: 48; width: parent.width - 90; anchors.verticalCenter: parent.verticalCenter; text: tab.text; color: tab.here ? Theme.onColor : Theme.ink }
                    Rectangle { visible: tab.count > 0; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } width: Math.max(26, n.width + 14); height: 26; radius: 13; color: Theme.b; Label { id: n; anchors.centerIn: parent; text: tab.count; color: Theme.onColor; font.pixelSize: 13 } }
                }
            }
            Column {
                x: 12
                y: 12
                spacing: 4
                Item {
                    width: 194
                    height: 64
                    Rectangle { id: logo; x: 6; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: 13; color: "#ffd25e"; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "loop" } }
                    Column { anchors { left: logo.right; leftMargin: 12; verticalCenter: parent.verticalCenter } Label { text: "Smart Update"; font.pixelSize: 17; font.weight: Font.Black } Label { text: "for nOS"; color: Theme.soft; font.pixelSize: 13 } }
                }
                Tab { text: "Updates"; glyph: "download"; tile: "#6fd3c5"; here: win.page === "updates"; count: System.updates.length + System.firmware.length + System.apps; onClicked: { win.page = "updates"; Sound.play("tap"); } }
                Tab { text: "Snapshots"; glyph: "undo"; tile: "#cbb8ff"; here: win.page === "snapshots"; onClicked: { win.page = "snapshots"; Sound.play("tap"); } }
            }
            Label { anchors { left: parent.left; bottom: parent.bottom; margins: 16 } width: 186; wrapMode: Text.Wrap; color: Theme.soft; font.pixelSize: 13; text: "A snapshot is taken before every change to nOS." }
        }
        Loader {
            id: body
            anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            source: win.page === "snapshots" ? "SnapshotsPage.qml" : "UpdatesPage.qml"
            onLoaded: { item.app = win; rise.restart(); }
            NumberAnimation { id: rise; target: body; property: "opacity"; from: Theme.med ? 0 : 1; to: 1; duration: Theme.med }
        }
        FileSheet { id: sheet; endings: ["iso"]; onPicked: path => System.act("from-image", path) }
        Rectangle {
            anchors { horizontalCenter: body.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
            width: Math.min(body.width - 60, tt.implicitWidth + 44)
            height: 48
            radius: 24
            color: Theme.ink
            opacity: toastTimer.running ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.med } }
            Label { id: tt; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 30); elide: Text.ElideRight; color: Theme.card; text: win.toast }
            Timer { id: toastTimer; interval: 5000 }
        }
    }
}
