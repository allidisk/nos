import QtQuick
import Quickshell.Io
import Nos.Core

// Printers. Those on the network, and most USB printers, show up by themselves through CUPS; older ones that need
// a driver are found and added by /usr/lib/nos/printers.
Column {
    id: page
    spacing: 26
    property var info: ({})             // /run/nos/printers.json, from the last look for older printers
    property string said: ""
    readonly property var added: info.added ?? []
    readonly property bool scanning: (info.scanning ?? false) || helper.running
    Component.onCompleted: Printers.watching = true
    Component.onDestruction: Printers.watching = false
    FileView {
        id: file
        path: "/run/nos/printers.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { page.info = JSON.parse(text()); } catch (e) { page.info = {}; } }
    }
    Process {
        id: helper
        onExited: (code) => { file.reload(); Printers.refresh(); if (code !== 0 && page.said === "") { page.said = "That didn't work."; Sound.play("oops"); } }
    }
    function root(args) {
        if (helper.running) return;
        said = "";
        helper.command = ["pkexec", "/usr/lib/nos/printers"].concat(args);
        helper.running = true;
    }
    Connections {
        target: Printers
        function onSent(ok, message) { page.said = ok ? "Test page sent." : message; Sound.play(ok ? "tap" : "oops"); }
    }
    function stateOf(p) {
        if (p.state === "stopped") return "Stopped" + (p.reason ? ": " + p.reason : "");
        if (p.state === "printing") return "Printing";
        if (p.waiting > 0) return p.waiting === 1 ? "1 thing waiting" : p.waiting + " things waiting";
        return "Ready";
    }

    Section {
        title: "Printers"
        hint: "Printers on your network show up here by themselves, and so do most USB printers. Turn the printer on and give it a moment."
        Label { visible: Printers.list.length === 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.soft
                text: Printers.looking ? "Looking for printers..." : !Printers.working ? "Printing isn't running on this computer. Restarting usually fixes it." : "No printers found." }
        Repeater {
            model: Printers.list
            Rectangle {
                id: pr
                required property var modelData
                width: page.width
                height: 64
                radius: Theme.r
                color: Theme.well
                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: "print" }
                Column {
                    x: 52; width: parent.width - 52 - buttons.width - 20
                    anchors.verticalCenter: parent.verticalCenter
                    Label { width: parent.width; elide: Text.ElideRight; text: pr.modelData.label + (pr.modelData.isDefault ? "  ·  The one you use" : "") }
                    Label { width: parent.width; elide: Text.ElideRight; text: page.stateOf(pr.modelData); font.pixelSize: 13; color: pr.modelData.state === "stopped" ? Theme.ink : Theme.soft }
                }
                Row {
                    id: buttons
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    PillButton { visible: pr.modelData.state === "stopped"; strong: true; text: "Start it again"; onClicked: { Sound.play("tap"); page.root(["resume", pr.modelData.name]); } }
                    PillButton { visible: !pr.modelData.isDefault; text: "Use this one"; onClicked: { Sound.play("tap"); Printers.setDefault(pr.modelData.name); } }
                    PillButton { text: "Test page"; onClicked: { Sound.play("tap"); page.said = "Sending a test page..."; Printers.testPage(pr.modelData.name); } }
                    PillButton { visible: page.added.includes(pr.modelData.name); glyph: "trash"; text: "Remove"; onClicked: { Sound.play("close"); page.root(["remove", pr.modelData.name]); } }
                }
            }
        }
        Label { visible: page.said !== ""; width: parent.width; wrapMode: Text.Wrap; text: page.said; color: Theme.soft }
    }
    Section {
        visible: Printers.jobs.length > 0
        title: "Waiting to print"
        Repeater {
            model: Printers.jobs
            Rectangle {
                id: jb
                required property var modelData
                width: page.width
                height: 60
                radius: Theme.r
                color: Theme.well
                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: "doc" }
                Column {
                    x: 52; width: parent.width - 200
                    anchors.verticalCenter: parent.verticalCenter
                    Label { width: parent.width; elide: Text.ElideRight; text: jb.modelData.title }
                    Label { width: parent.width; elide: Text.ElideRight; font.pixelSize: 13; color: Theme.soft
                            text: (Printers.list.find(p => p.name === jb.modelData.printer)?.label ?? jb.modelData.printer.replace(/_/g, " ")) }
                }
                PillButton {
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    text: "Cancel"
                    onClicked: { Sound.play("close"); Printers.cancel(jb.modelData.id); }
                }
            }
        }
    }
    Section {
        title: "Older printers"
        hint: "Some older printers, mostly ones plugged in with USB, need a driver before they can print. Plug the printer in and turn it on, then look for it."
        PillButton { strong: true; glyph: "search"; enabled: !page.scanning; text: page.scanning ? "Looking..." : "Look for printers to set up"; onClicked: { Sound.play("tap"); page.root(["scan"]); } }
        Label { visible: !page.scanning && page.info.at !== undefined && (page.info.found ?? []).length === 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.soft
                text: "Nothing needs setting up. If your printer isn't in the list above, check that it's on and plugged in, or connected to the same network." }
        Repeater {
            model: page.scanning ? [] : (page.info.found ?? [])
            Rectangle {
                id: fd
                required property var modelData
                width: page.width
                height: 64
                radius: Theme.r
                color: Theme.well
                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: "print" }
                Column {
                    x: 52; width: parent.width - 200
                    anchors.verticalCenter: parent.verticalCenter
                    Label { width: parent.width; elide: Text.ElideRight; text: fd.modelData.label }
                    Label { width: parent.width; elide: Text.ElideRight; font.pixelSize: 13; color: Theme.soft
                            text: fd.modelData.driver ? (fd.modelData.uri.startsWith("usb:") ? "USB" : "Network") + "  ·  " + fd.modelData.driverName : "nOS has no driver for this printer." }
                }
                PillButton {
                    visible: fd.modelData.driver !== ""
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    strong: true
                    enabled: !helper.running
                    text: "Add it"
                    onClicked: { Sound.play("tap"); page.root(["add", fd.modelData.uri, fd.modelData.driver, fd.modelData.label]); }
                }
            }
        }
    }
}
