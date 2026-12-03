//@ pragma AppId org.nos.Controllers
//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Nos.Core
import Nos.Windows
import Nos.Pads

ShellRoot {
    id: root
    settings.watchFiles: false   // an update replaces these files while we run
    readonly property bool ready: Windows.available
    property string view: "add"         // add, test or join
    property string chosen               // the event device being tested

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var nearby: adapter ? adapter.devices.values : []
    function looksLikePad(d) { return d.icon === "input-gaming" || /controller|gamepad|joystick|joy-con|wii remote|rvl-cnt/i.test(d.name); }
    readonly property var padsNearby: nearby.filter(d => looksLikePad(d))

    readonly property var shown: Pads.pads.filter(p => !p.inPair)
    readonly property var lefts: Pads.pads.filter(p => p.kind === "left" && !p.inPair)
    readonly property var rights: Pads.pads.filter(p => p.kind === "right" && !p.inPair)
    readonly property var current: Pads.pads.find(p => p.node === chosen) ?? null

    function nameOf(p) {
        if (p.kind === "joined") return "Two Joy-Con as one";
        return p.name;
    }
    function detailOf(p) {
        const how = p.kind === "joined" ? "Joined" : p.bus === "bluetooth" ? "Bluetooth" : p.bus === "usb" ? "Cable" : "";
        const power = p.battery !== undefined ? p.battery + "%" : p.level ? ({ Full: "Full", High: "Battery high", Normal: "Battery fine", Low: "Battery low", Critical: "Battery almost empty" })[p.level] ?? "" : "";
        return [how, power, p.charging ? "charging" : ""].filter(s => s !== "").join(", ");
    }
    function btFor(p) { return p && p.uniq ? nearby.find(d => d.address.toLowerCase() === p.uniq) ?? null : null; }
    // Once paired it should come back on its own next time: trust it, then connect.
    property var waiting: null
    Connections {
        target: root.waiting
        function onPairedChanged() { if (root.waiting?.paired) { root.waiting.trusted = true; root.waiting.connect(); root.waiting = null; } }
    }

    // A controller that turns up while the add page is open gets tested straight away.
    property int seen: 0
    Connections {
        target: Pads
        function onChanged() {
            if (root.shown.length > root.seen && root.view === "add") { root.chosen = root.shown[root.shown.length - 1].node; root.view = "test"; Sound.play("open"); }
            if (root.view === "test" && !root.current) { if (root.shown.length > 0) root.chosen = root.shown[0].node; else root.view = "add"; }
            root.seen = root.shown.length;
        }
    }
    Component.onCompleted: { seen = shown.length; if (shown.length > 0) { chosen = shown[0].node; view = "test"; } }

    IpcHandler {
        target: "controllers"
        function show(): void { Windows.list.find(w => w.appId === "org.nos.Controllers")?.activate(); }
    }

    FloatingWindow {
        id: win
        title: "Controller Setup"
        implicitWidth: 1000
        implicitHeight: 660
        minimumSize: Qt.size(820, 540)
        color: Theme.bg
        onClosed: Qt.quit()

        // ---------- the controllers here
        Rectangle {
            id: side
            width: 290
            height: parent.height
            color: Theme.card
            Column {
                x: 16; y: 20
                width: parent.width - 32
                spacing: 8
                Row {
                    spacing: 12
                    bottomPadding: 10
                    Image { width: 40; height: 40; sourceSize: Qt.size(80, 80); source: Quickshell.iconPath("org.nos.Controllers", true) }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: "Controllers"; font.pixelSize: 20; font.weight: Font.Black }
                }
                Label {
                    visible: root.shown.length === 0
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: Theme.soft
                    text: "None yet. Plug one in with a cable, or add one over Bluetooth."
                }
                Repeater {
                    model: root.shown
                    Press {
                        id: row
                        required property var modelData
                        readonly property bool here: root.view === "test" && root.chosen === modelData.node
                        width: parent.width
                        height: 60
                        lift: 1
                        Accessible.name: root.nameOf(modelData)
                        onClicked: { root.chosen = modelData.node; root.view = "test"; Sound.play("tap"); }
                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.r
                            color: row.here ? Theme.a : row.hovered ? Theme.well : "transparent"
                            Glyph { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: row.modelData.kind === "joined" ? "people" : "game"; color: row.here ? Theme.onColor : Theme.ink }
                            Column {
                                x: 46; width: parent.width - 54
                                anchors.verticalCenter: parent.verticalCenter
                                Label { width: parent.width; elide: Text.ElideRight; text: root.nameOf(row.modelData); color: row.here ? Theme.onColor : Theme.ink }
                                Label { width: parent.width; elide: Text.ElideRight; text: root.detailOf(row.modelData); visible: text !== ""; font.pixelSize: 13; color: row.here ? Theme.onColor : Theme.soft }
                            }
                        }
                    }
                }
                Item { width: 1; height: 8 }
                PillButton { glyph: "plus"; text: "Add a controller"; strong: root.view !== "add"; onClicked: { root.view = "add"; Sound.play("tap"); } }
                PillButton {
                    visible: root.lefts.length > 0 || root.rights.length > 0 || Pads.pairs.length > 0
                    glyph: "people"
                    text: "Two Joy-Con as one"
                    onClicked: { root.view = "join"; Sound.play("tap"); }
                }
            }
        }

        Flickable {
            id: scroll
            anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            contentHeight: body.height + 60
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Column {
                id: body
                x: 32; y: 26
                width: scroll.width - 64
                spacing: 18

                // ---------- trying one out
                Column {
                    visible: root.view === "test" && root.current !== null
                    width: parent.width
                    spacing: 16
                    Tester { id: tester; node: root.view === "test" ? root.chosen : "" }
                    Label { width: parent.width; elide: Text.ElideRight; text: root.current ? root.nameOf(root.current) : ""; font.pixelSize: 28; font.weight: Font.Black }
                    Label {
                        width: parent.width
                        wrapMode: Text.Wrap
                        color: Theme.soft
                        text: tester.problem !== "" ? tester.problem
                            : root.current?.kind === "left" || root.current?.kind === "right" ? "One Joy-Con on its own, held sideways. To use a left and a right together, choose Two Joy-Con as one."
                            : "Press its buttons and move its sticks: each lights up here."
                    }
                    PadPicture { anchors.horizontalCenter: parent.horizontalCenter; now: tester.state; has: tester.has }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: tester.last !== "" ? "Last pressed: " + tester.last : " "; color: Theme.soft }
                    Flow {
                        visible: tester.extras.length > 0
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: tester.extras
                            Rectangle {
                                required property var modelData
                                width: chip.width + 24; height: 32; radius: 16
                                color: modelData.down ? Theme.a : Theme.well
                                Label { id: chip; anchors.centerIn: parent; text: parent.modelData.name; font.pixelSize: 13; color: parent.modelData.down ? Theme.onColor : Theme.ink }
                            }
                        }
                    }
                    Flow {
                        width: parent.width
                        spacing: 8
                        PillButton { visible: tester.canRumble; glyph: "ribbon"; text: "Rumble"; onClicked: tester.rumble() }
                        PillButton {
                            visible: root.current?.kind === "joined"
                            glyph: "cut"
                            text: "Take them apart"
                            onClicked: { Pads.split(root.current.uniq.split("+")[0]); Sound.play("close"); }
                        }
                        PillButton {
                            readonly property var bt: root.btFor(root.current)
                            visible: bt !== null && bt.connected
                            glyph: "power"
                            text: "Turn it off"
                            onClicked: { bt.disconnect(); Sound.play("close"); }
                        }
                        PillButton {
                            readonly property var bt: root.btFor(root.current)
                            visible: bt !== null && bt.paired
                            glyph: "trash"
                            text: "Forget it"
                            onClicked: { bt.forget(); toast.say("Forgotten. Pair it again to use it without a cable."); Sound.play("close"); }
                        }
                    }
                }

                // ---------- adding one over Bluetooth
                Column {
                    id: add
                    visible: root.view === "add"
                    width: parent.width
                    spacing: 16
                    // Look for controllers only while this page is open.
                    readonly property bool looking: visible && root.adapter !== null && root.adapter.enabled
                    onLookingChanged: if (root.adapter) root.adapter.discovering = looking
                    Component.onDestruction: if (root.adapter) root.adapter.discovering = false

                    Label { text: "Add a controller"; font.pixelSize: 28; font.weight: Font.Black }
                    Label {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: "With a cable: plug it in. It shows up on the left."
                    }
                    Label {
                        visible: root.adapter === null
                        width: parent.width
                        wrapMode: Text.Wrap
                        color: Theme.soft
                        text: "This computer has no Bluetooth, or it's switched off in the computer's own setup. A USB Bluetooth adapter adds it."
                    }
                    SwitchRow {
                        visible: root.adapter !== null
                        width: parent.width
                        text: "Bluetooth"
                        on: root.adapter?.enabled ?? false
                        onToggled: v => root.adapter.enabled = v
                    }
                    Column {
                        visible: add.looking
                        width: parent.width
                        spacing: 10
                        Label {
                            width: parent.width
                            wrapMode: Text.Wrap
                            text: "Without a cable: find the controller's small pairing button and hold it until its lights flash quickly. It is often on the top edge, beside the charging port, or under the battery cover."
                        }
                        Row {
                            spacing: 10
                            Rectangle {
                                width: 10; height: 10; radius: 5; color: Theme.a
                                anchors.verticalCenter: parent.verticalCenter
                                SequentialAnimation on opacity { loops: Animation.Infinite; running: add.looking; NumberAnimation { to: 0.2; duration: 700 } NumberAnimation { to: 1; duration: 700 } }
                            }
                            Label { text: "Looking for controllers…"; color: Theme.soft }
                        }
                        Repeater {
                            model: root.padsNearby.filter(d => !d.paired || !d.connected)
                            Rectangle {
                                id: found
                                required property var modelData
                                width: parent.width
                                height: 64
                                radius: Theme.r
                                color: Theme.card
                                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; name: "game" }
                                Column {
                                    x: 52
                                    anchors.verticalCenter: parent.verticalCenter
                                    Label { text: found.modelData.name }
                                    Label {
                                        font.pixelSize: 13
                                        color: Theme.soft
                                        text: found.modelData.pairing ? "Pairing…" : found.modelData.state === BluetoothDeviceState.Connecting ? "Connecting…" : found.modelData.paired ? "Paired before" : "Found"
                                    }
                                }
                                PillButton {
                                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    strong: true
                                    enabled: !found.modelData.pairing
                                    text: found.modelData.paired ? "Connect" : "Pair"
                                    onClicked: {
                                        Sound.play("tap");
                                        if (found.modelData.paired) { found.modelData.trusted = true; found.modelData.connect(); }
                                        else { root.waiting = found.modelData; found.modelData.pair(); }
                                    }
                                }
                            }
                        }
                    }
                    PillButton {
                        glyph: "gear"
                        text: "Headphones and other things: Settings, Bluetooth"
                        onClicked: { Sound.play("tap"); Quickshell.execDetached(["nos-settings", "bluetooth"]); }
                    }
                }

                // ---------- a left and a right as one
                Column {
                    id: join
                    visible: root.view === "join"
                    width: parent.width
                    spacing: 16
                    property string pickL
                    property string pickR
                    onVisibleChanged: if (visible) {
                        pickL = root.lefts.length === 1 ? root.lefts[0].uniq : "";
                        pickR = root.rights.length === 1 ? root.rights[0].uniq : "";
                    }

                    Label { text: "Two Joy-Con as one"; font.pixelSize: 28; font.weight: Font.Black }
                    Label {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: "Games then see a left and a right Joy-Con as one controller. nOS remembers them and joins them again each time both are on."
                    }
                    Label {
                        width: parent.width
                        wrapMode: Text.Wrap
                        color: Theme.soft
                        text: "Steam can join them by itself too. If you only play through Steam, you can leave them apart."
                    }
                    Label { visible: root.lefts.length + root.rights.length > 0; text: "Left"; font.pixelSize: 16; font.weight: Font.Bold }
                    Label { visible: root.lefts.length === 0 && root.rights.length > 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: "No left Joy-Con is on. Connect it first, from Add a controller." }
                    Repeater {
                        model: root.lefts
                        PickRow { required property var modelData; glyph: "game"; text: modelData.name; detail: root.detailOf(modelData); on: join.pickL === modelData.uniq; onClicked: { join.pickL = modelData.uniq; Sound.play("tap"); } }
                    }
                    Label { visible: root.lefts.length + root.rights.length > 0; text: "Right"; font.pixelSize: 16; font.weight: Font.Bold }
                    Label { visible: root.rights.length === 0 && root.lefts.length > 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: "No right Joy-Con is on. Connect it first, from Add a controller." }
                    Label { visible: root.lefts.length === 0 && root.rights.length === 0 && Pads.pairs.length === 0; width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: "No Joy-Con is on. Connect a left and a right first, from Add a controller." }
                    Repeater {
                        model: root.rights
                        PickRow { required property var modelData; glyph: "game"; text: modelData.name; detail: root.detailOf(modelData); on: join.pickR === modelData.uniq; onClicked: { join.pickR = modelData.uniq; Sound.play("tap"); } }
                    }
                    PillButton {
                        visible: root.lefts.length > 0 && root.rights.length > 0
                        strong: true
                        enabled: join.pickL !== "" && join.pickR !== ""
                        glyph: "people"
                        text: "Join them"
                        onClicked: {
                            const l = root.lefts.find(p => p.uniq === join.pickL), r = root.rights.find(p => p.uniq === join.pickR);
                            Pads.join(join.pickL, join.pickR, l.name, r.name);
                            Sound.play("open");
                            toast.say("Joined. They show up as one controller in a moment.");
                        }
                    }
                    Label { visible: Pads.pairs.length > 0; text: "Joined before"; font.pixelSize: 16; font.weight: Font.Bold }
                    Repeater {
                        model: Pads.pairs
                        Rectangle {
                            id: pairRow
                            required property var modelData
                            required property int index
                            width: parent.width
                            height: 60
                            radius: Theme.r
                            color: Theme.card
                            Column {
                                x: 16
                                anchors.verticalCenter: parent.verticalCenter
                                Label { text: Pads.pairs.length > 1 ? "Left and right, pair " + (pairRow.index + 1) : "A left and a right" }
                                Label { font.pixelSize: 13; color: Theme.soft; text: pairRow.modelData.on ? "Joined now" : "Joins when both are on" }
                            }
                            PillButton {
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                glyph: "cut"
                                text: "Take apart"
                                onClicked: { Pads.split(pairRow.modelData.left); Sound.play("close"); }
                            }
                        }
                    }
                }
            }
        }
        Rectangle {
            visible: scroll.visibleArea.heightRatio < 1
            x: parent.width - 8
            y: scroll.visibleArea.yPosition * scroll.height
            height: Math.max(30, scroll.visibleArea.heightRatio * scroll.height)
            width: 5
            radius: 3
            color: Theme.line
        }
        Toast { id: toast }
    }
}
