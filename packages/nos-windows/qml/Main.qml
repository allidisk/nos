import QtQuick
import Nos.Core
import Wineish

Window {
    id: win
    required property string appName
    required property string startWith          // a program to run, or "" for the list
    readonly property bool running: startWith !== ""
    width: running ? 520 : 820
    height: running ? (Wine.state === "failed" ? 460 : 300) : 600
    minimumWidth: running ? 520 : 640
    minimumHeight: running ? 300 : 440
    visible: true
    color: Theme.bg
    title: running ? Wine.name : appName

    Component.onCompleted: if (running) Wine.open(startWith)
    Connections {
        target: Wine
        function onRunning() { win.visible = false; }
        function onStateChanged() { if (Wine.state === "failed") { win.visible = true; Sound.play("oops"); } }
    }

    // ---------- opening one program
    Item {
        visible: win.running
        anchors.fill: parent
        Column {
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 28 }
            spacing: 16
            Row {
                spacing: 14
                Rectangle { width: 52; height: 52; radius: 16; color: Wine.state === "failed" ? Theme.stop : "#9fd3f2"; Glyph { anchors.centerIn: parent; width: 26; height: 26; name: Wine.state === "failed" ? "info" : "window" } }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 380
                    Label {
                        width: parent.width; wrapMode: Text.Wrap
                        text: Wine.state === "failed" ? Wine.name : "Opening " + Wine.name
                        font.pixelSize: 19; font.weight: Font.Black
                    }
                    Label {
                        width: parent.width; wrapMode: Text.Wrap; color: Theme.soft
                        text: Wine.state === "preparing" ? "Getting Windows support ready for it. Only the first time, and it can take a minute."
                            : Wine.state === "failed" ? "Some Windows programs don't work here. A newer version, or the same program for Linux, may."
                            : "It's a Windows program, so it can take a moment."
                    }
                }
            }
            // A row of dots that take turns, while waiting.
            Row {
                visible: Wine.state !== "failed"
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
                            running: Theme.med > 0 && win.visible
                            PauseAnimation { duration: index * 160 }
                            NumberAnimation { from: 0.25; to: 1; duration: 320 }
                            NumberAnimation { from: 1; to: 0.25; duration: 320 }
                            PauseAnimation { duration: (3 - index) * 160 }
                        }
                    }
                }
            }
            Rectangle {
                visible: Wine.state === "failed" && Wine.details !== ""
                width: parent.width
                height: 190
                radius: Theme.r
                color: Theme.card
                clip: true
                Flickable {
                    id: said
                    anchors { fill: parent; margins: 12 }
                    contentHeight: words.height
                    clip: true
                    Text { id: words; width: said.width; text: Wine.details; wrapMode: Text.WrapAnywhere; color: Theme.soft; font.family: "monospace"; font.pixelSize: 12 }
                }
            }
        }
        Row {
            anchors { right: parent.right; bottom: parent.bottom; margins: 24 }
            spacing: 10
            PillButton { visible: Wine.state === "failed"; text: "Close"; strong: true; onClicked: Qt.quit() }
        }
    }

    // ---------- the list
    Item {
        visible: !win.running
        anchors.fill: parent
        Rectangle {
            id: top
            width: parent.width
            height: 62
            color: Theme.card
            Row {
                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 10
                Rectangle { width: 40; height: 40; radius: 13; color: "#9fd3f2"; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "window" } }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: win.appName; font.pixelSize: 16; font.weight: Font.Black }
                    Label { text: "Each one in a space of its own"; color: Theme.soft; font.pixelSize: 13 }
                }
            }
            PillButton {
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                glyph: "plus"; text: "Open a Windows program"; strong: true
                onClicked: files.openFile(Wine.downloads(), "Open a Windows program")
            }
        }
        ListView {
            id: list
            anchors { top: top.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
            clip: true
            spacing: 8
            model: Wine.programs
            delegate: Rectangle {
                id: row
                required property var modelData
                width: list.width
                height: 76
                radius: Theme.r
                color: Theme.card
                Rectangle {
                    id: tile
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    width: 46; height: 46; radius: 14
                    color: Theme.tiles[Math.abs(row.modelData.id.split("").reduce((h, c) => (h * 31 + c.charCodeAt(0)) | 0, 0)) % Theme.tiles.length]
                    Label { anchors.centerIn: parent; text: row.modelData.name.charAt(0).toUpperCase(); color: Theme.onColor; font.pixelSize: 20 }
                }
                Column {
                    anchors { left: tile.right; leftMargin: 14; right: buttons.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    Label { width: parent.width; elide: Text.ElideRight; text: row.modelData.name; font.pixelSize: 16 }
                    Label { width: parent.width; elide: Text.ElideMiddle; text: row.modelData.from ? "From " + row.modelData.from.replace(/^\/home\/[^\/]+/, "Home") : ""; color: Theme.soft; font.pixelSize: 13 }
                }
                Row {
                    id: buttons
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    GlyphButton { glyph: "files"; label: "Its files"; onClicked: Wine.showFiles(row.modelData.id) }
                    GlyphButton { glyph: "gear"; label: "Wine settings for it"; onClicked: Wine.settings(row.modelData.id) }
                    GlyphButton { glyph: "trash"; label: "Remove"; onClicked: { ask.target = row.modelData; ask.visible = true; Sound.play("open"); } }
                }
            }
            Column {
                visible: list.count === 0
                anchors.centerIn: parent
                width: Math.min(parent.width - 60, 460)
                spacing: 8
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "No Windows programs yet"; font.pixelSize: 20; font.weight: Font.Black }
                Label {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.soft
                    text: "Open a program made for Windows (an .exe or .msi file) and it runs here. Games are better off in Steam or the Game Manager."
                }
            }
        }
    }

    FileSheet {
        id: files
        endings: ["exe", "msi", "bat"]
        onPicked: path => { Qt.openUrlExternally("file://" + path); }
    }

    // ---------- remove?
    Rectangle {
        id: ask
        property var target: ({ name: "", id: "" })
        anchors.fill: parent
        visible: false
        color: Qt.rgba(0, 0, 0, 0.35)
        z: 30
        MouseArea { anchors.fill: parent; onClicked: { ask.visible = false; Sound.play("close"); } }
        Rectangle {
            anchors.centerIn: parent
            width: 460
            height: inner.height + 56
            radius: Theme.r * 2
            color: Theme.card
            MouseArea { anchors.fill: parent }
            Column {
                id: inner
                anchors.centerIn: parent
                width: parent.width - 56
                spacing: 18
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: "Remove " + ask.target.name + "?"; font.pixelSize: 20; font.weight: Font.Black }
                Label {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.soft
                    text: "Everything in its space goes, including saves and settings kept there. The file you opened it from stays."
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    PillButton { text: "Remove it"; face: Theme.stop; onClicked: { Wine.remove(ask.target.id); ask.visible = false; Sound.play("close"); } }
                    PillButton { text: "Cancel"; onClicked: { ask.visible = false; Sound.play("close"); } }
                }
            }
        }
    }
}
