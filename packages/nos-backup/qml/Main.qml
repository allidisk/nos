import QtQuick
import Nos.Core
import NosBackup

Window {
    id: win
    width: 900
    height: 660
    minimumWidth: 700
    minimumHeight: 480
    visible: true
    color: Theme.bg
    title: "nOS Backup"

    readonly property var job: Backup.job
    readonly property bool running: job.state === "running" || job.state === "restoring" || Backup.busy === "now" || Backup.busy === "restore"
    readonly property var chosen: Backup.disks.find(d => d.uuid && d.uuid === Backup.conf.uuid)
    readonly property bool set: !!Backup.conf.uuid
    property string toast
    property string sure: ""         // a disk to prepare, or a backup to put back
    property string pick: ""         // the backup to put back
    function say(t) { toast = t; toastTimer.restart(); }

    Connections {
        target: Backup
        function onFinished(what, ok, why) {
            if (why === "cancelled") return;
            Sound.play(ok ? "open" : "oops");
            if (!ok) win.say(why || "That did not work.");
            else if (what === "now") win.say("Everyone's files are backed up.");
            else if (what === "use" || what === "prepare") win.say("Backups go there now, every day.");
            else if (what === "restore") win.say("Your files are back.");
            else if (what === "open") { if (Backup.list.length) win.pick = Backup.list[Backup.list.length - 1]; }
        }
    }

    component Card: Rectangle {
        default property alias inner: holder.data
        width: col.width
        height: holder.height + 44
        radius: Theme.rLarge
        color: Theme.card
        Column { id: holder; x: 22; y: 22; width: parent.width - 44; spacing: 12 }
    }
    component Chip: Press {
        id: chip
        property string text
        property bool on: false
        width: ct.width + 28
        height: 38
        lift: 1
        Accessible.name: text
        Rectangle { anchors.fill: parent; radius: 12; color: chip.on ? Theme.a : chip.hovered ? Theme.line : Theme.well; Label { id: ct; anchors.centerIn: parent; text: chip.text; font.pixelSize: 14; color: chip.on ? Theme.onColor : Theme.ink } }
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
                Rectangle { width: 48; height: 48; radius: 15; color: "#b9e28a"; Glyph { anchors.centerIn: parent; width: 26; height: 26; name: "drive" } }
                Label { anchors.verticalCenter: parent.verticalCenter; text: "nOS Backup"; font.pixelSize: 28; font.weight: Font.Black }
            }
            Card {
                visible: !Backup.installed
                Label { text: "This is the live disc"; font.pixelSize: 19; font.weight: Font.Black }
                Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: "Backups are for an installed nOS." }
            }
            // --- How it stands
            Card {
                visible: Backup.installed
                Item {
                    width: parent.width
                    height: 56
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 220
                        spacing: 2
                        Label {
                            width: parent.width
                            font.pixelSize: 20
                            font.weight: Font.Black
                            text: win.job.state === "restoring" ? "Putting files back" : win.running ? "Backing up" : !win.set ? "No backups yet"
                                : win.job.state === "failed" ? "The last backup didn't work" : Backup.conf.last ? "Backed up " + Backup.when(Backup.conf.last) : "Not backed up yet"
                        }
                        Label {
                            width: parent.width
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            color: Theme.soft
                            text: win.running ? (win.job.who ? "Files of " + win.job.who + ". " : "") + "You can keep working, and close this window."
                                : !win.set ? "Pick a disk below. Every day, everyone's files are copied there."
                                : win.job.state === "failed" ? win.job.why ?? ""
                                : !win.chosen ? "The backup disk isn't connected. Backups carry on when it is."
                                : Backup.conf.on === false ? "Daily backups are off." : "Every day, as long as the disk is connected."
                        }
                    }
                    PillButton {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        visible: win.set && !win.running
                        enabled: Backup.busy === "" && !!win.chosen
                        strong: true
                        glyph: "copy"
                        text: "Back up now"
                        onClicked: { Sound.play("tap"); Backup.act("now"); }
                    }
                }
                Rectangle {
                    visible: win.running
                    width: parent.width
                    height: 16
                    radius: 8
                    color: Theme.line
                    clip: true
                    Rectangle {
                        id: bar
                        readonly property bool known: (win.job.part ?? -1) >= 0
                        height: 16
                        radius: 8
                        color: Theme.a
                        width: known ? Math.max(16, parent.width * win.job.part) : 140
                        Behavior on width { NumberAnimation { duration: Theme.med } }
                        SequentialAnimation on x {
                            running: win.running && !bar.known && Theme.med > 0
                            loops: Animation.Infinite
                            onRunningChanged: if (!running) bar.x = 0
                            NumberAnimation { to: bar.parent.width - 140; duration: 900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 0; duration: 900; easing.type: Easing.InOutSine }
                        }
                    }
                }
                SwitchRow {
                    visible: win.set
                    width: parent.width
                    text: "Back up every day"
                    hint: "Only when the disk is connected. A backup that was cut off is finished next time."
                    on: Backup.conf.on !== false
                    onToggled: v => Backup.act(v ? "on" : "off")
                }
            }

            // --- Getting files back
            Card {
                visible: Backup.installed && win.set
                Label { text: "Getting files back"; font.pixelSize: 18; font.weight: Font.Black }
                Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: Backup.list.length ? "Each backup is a folder of plain files. Open one and copy back what you need, or put all your files back as they were." : "Backups are plain folders. Windows can open them too." }
                Flow {
                    visible: Backup.list.length > 0
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: Backup.list.slice(-10).reverse()
                        Chip { required property string modelData; text: Backup.named(modelData); on: win.pick === modelData; onClicked: { win.pick = modelData; win.sure = ""; Sound.play("tap"); } }
                    }
                }
                Row {
                    spacing: 10
                    PillButton {
                        face: Theme.well
                        enabled: Backup.busy === "" && !win.running && !!win.chosen
                        glyph: "files"
                        text: Backup.busy === "open" ? "Opening" : Backup.list.length ? "Show this backup" : "Open backups"
                        onClicked: { Sound.play("tap"); if (Backup.list.length && win.pick) Backup.show(win.pick + "/home/" + Backup.me()); else Backup.act("open"); }
                    }
                    PillButton {
                        visible: Backup.list.length > 0 && win.pick !== ""
                        face: Theme.well
                        enabled: Backup.busy === "" && !win.running
                        glyph: "undo"
                        text: "Put my files back"
                        onClicked: { win.sure = "restore"; Sound.play("wall"); }
                    }
                }
                Item {
                    visible: win.sure === "restore"
                    width: parent.width
                    height: 52
                    Label { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 330; wrapMode: Text.Wrap; maximumLineCount: 3; font.pixelSize: 14; text: "Files you changed since " + Backup.named(win.pick) + " go back to how they were then. New files stay." }
                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        PillButton { face: Theme.well; text: "Cancel"; onClicked: { win.sure = ""; Sound.play("close"); } }
                        PillButton { strong: true; text: "Put them back"; onClicked: { win.sure = ""; Sound.play("tap"); Backup.act("restore", [win.pick, Backup.me()]); } }
                    }
                }
            }

            // --- Where they go
            Item {
                visible: Backup.installed
                width: col.width
                height: 50
                Label { anchors { left: parent.left; bottom: parent.bottom; bottomMargin: 8 } text: "Where backups go"; font.pixelSize: 20; font.weight: Font.Black }
                PillButton { anchors { right: parent.right; bottom: parent.bottom } face: Theme.card; glyph: "loop"; text: "Look again"; enabled: !Backup.looking; onClicked: { Sound.play("tap"); Backup.look(); } }
            }
            Label { visible: Backup.installed && Backup.disks.length === 0 && !Backup.looking; width: col.width; wrapMode: Text.Wrap; color: Theme.soft; text: "No other disk was found. Plug in a USB disk, or add one to the computer." }
            Repeater {
                model: Backup.installed ? Backup.disks : []
                Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool here: !!modelData.uuid && modelData.uuid === Backup.conf.uuid
                    readonly property bool asking: win.sure === (modelData.disk ?? "-")
                    width: col.width
                    height: asking ? 138 : 78
                    radius: Theme.r
                    color: Theme.card
                    clip: true
                    Behavior on height { NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
                    Rectangle { x: 14; y: 16; width: 46; height: 46; radius: 15; color: row.here ? Theme.a : row.modelData.usb ? "#ffbf9b" : "#c9ced8"; Glyph { anchors.centerIn: parent; width: 24; height: 24; name: row.modelData.usb ? "eject" : "drive" } }
                    Column {
                        x: 76
                        y: 16
                        width: parent.width - 76 - 210
                        spacing: 2
                        Label { width: parent.width; elide: Text.ElideRight; text: row.modelData.name; font.pixelSize: 16; font.weight: Font.Black }
                        Label {
                            width: parent.width
                            elide: Text.ElideRight
                            color: Theme.soft
                            font.pixelSize: 13
                            text: Backup.size(row.modelData.size) + (row.modelData.empty ? ", empty" : row.modelData.free !== null && row.modelData.free !== undefined ? ", " + Backup.size(row.modelData.free) + " free" : "")
                                + (row.modelData.why ? ". " + row.modelData.why : row.modelData.has ? ". Has nOS backups" : row.modelData.links === false ? ". Every backup is a full copy here" : "")
                        }
                    }
                    PillButton {
                        visible: !row.asking
                        anchors { right: parent.right; rightMargin: 14 }
                        y: 16
                        face: Theme.well
                        enabled: Backup.busy === "" && !win.running && !row.here && !row.modelData.why
                        strong: row.here
                        text: row.here ? "In use" : row.modelData.empty ? "Get it ready" : "Use this"
                        onClicked: { Sound.play("tap"); if (row.modelData.empty) { win.sure = row.modelData.disk; Sound.play("wall"); } else Backup.act("use", [row.modelData.uuid]); }
                    }
                    Item {
                        visible: row.asking
                        x: 76
                        y: 76
                        width: parent.width - 90
                        height: 48
                        Label { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 300; wrapMode: Text.Wrap; maximumLineCount: 3; font.pixelSize: 14; text: "This disk is empty. It gets one part for backups that Windows can read too." }
                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 8
                            PillButton { face: Theme.well; text: "Cancel"; onClicked: { win.sure = ""; Sound.play("close"); } }
                            PillButton { strong: true; text: "Get it ready"; onClicked: { win.sure = ""; Sound.play("tap"); Backup.act("prepare", [row.modelData.disk, row.modelData.fingerprint]); } }
                        }
                    }
                }
            }
            Label { visible: Backup.installed; width: col.width; wrapMode: Text.Wrap; color: Theme.soft; font.pixelSize: 13; text: "Backed up: everyone's own folder, with settings and saves. Left out: caches, the trash, and apps (they come back from the Market). nOS itself has snapshots instead." }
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
        Timer { id: toastTimer; interval: 5000 }
    }
}
