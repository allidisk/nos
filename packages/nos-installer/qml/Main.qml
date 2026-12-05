import QtQuick
import Nos.Core
import Install

Window {
    id: win
    width: 940
    height: 660
    minimumWidth: 820
    minimumHeight: 600
    visible: true
    color: Theme.bg
    title: "Install nOS"
    property string page: "hello"       // hello, disk, you, place, sure, work, done, oops
    property var disk: null
    property string mode: ""
    property var hole: null
    property string zone: ""
    property string keyboard: Helper.keyboard()
    property string locale: "en_US"
    property bool lights: true
    property string why: ""
    readonly property var found: Helper.found
    readonly property bool windowsStays: (found.disks ?? []).some(d => d.windows && (mode !== "replace" || d.path !== disk?.path))
    readonly property bool ok: found.disks !== undefined && found.uefi && found.source
    function go(p) { page = p; Sound.play("tap"); Qt.callLater(focusPage); }
    function focusPage() { if (page === "you") name.take(); else if (page === "place") zoneBox.take(); else if (page === "hello") next0.forceActiveFocus(); }
    Component.onCompleted: { Helper.look(); Qt.callLater(focusPage); }
    onClosing: e => { if (Helper.working) { e.accepted = false; Sound.play("wall"); } }
    Connections {
        target: Helper
        function onFoundChanged() { if (win.zone === "" && win.found.zone && win.found.zone !== "UTC") win.zone = win.found.zone; }
        function onDone() { win.page = "done"; Sound.play("boot"); restart.forceActiveFocus(); }
        function onFailed(why) { win.why = why; win.page = "oops"; Sound.play("oops"); }
    }
    // What the chosen disk looks like now, and will look like
    function pieces(d, after) {
        if (!d) return [];
        const out = [], start = [{ what: "nOS start", label: "", size: 1.6e9 }, { what: "nOS recovery", label: "Recovery", size: 5.4e9 }];
        if (after && (mode === "erase" || mode === "replace")) return start.concat([{ what: "nOS", label: "nOS", size: d.size - 7e9 }]);
        let at = 0;
        const gap = to => { if (to - at > 2e9) { if (after && hole && hole.start * (hole.size / hole.sectors) >= at - 2e6 && hole.start * (hole.size / hole.sectors) < to) out.push(...start, { what: "nOS", label: "nOS", size: hole.size - 7e9 }); else out.push({ what: "Free", label: "Free", size: to - at }); } };
        for (const p of d.parts) { gap(p.start); out.push(p); at = p.start + p.size; }
        gap(d.size);
        return out;
    }
    readonly property var steps: ["hello", "disk", "you", "place", "sure"]

    Rectangle {
        id: side
        width: 218
        height: parent.height
        color: Theme.card
        Column {
            x: 18
            y: 24
            spacing: 4
            Label { text: "Install nOS"; font.pixelSize: 22; font.weight: Font.Black; bottomPadding: 16 }
            Repeater {
                model: [["hello", "Hello"], ["disk", "Where"], ["you", "You"], ["place", "Place"], ["sure", "Check"], ["work", "Install"]]
                Row {
                    id: st
                    required property var modelData
                    required property int index
                    readonly property int here: win.page === "done" || win.page === "oops" ? 5 : ["hello", "disk", "you", "place", "sure", "work"].indexOf(win.page)
                    height: 42
                    spacing: 12
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 14; color: st.index === st.here ? Theme.a : st.index < st.here ? Theme.b : Theme.well; Glyph { visible: st.index < st.here; anchors.centerIn: parent; width: 14; height: 14; name: "check" } Label { visible: st.index >= st.here; anchors.centerIn: parent; text: st.index + 1; font.pixelSize: 13; color: st.index === st.here ? Theme.onColor : Theme.soft } }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: st.modelData[1]; color: st.index === st.here ? Theme.ink : Theme.soft; font.weight: st.index === st.here ? Font.Black : Font.Bold }
                }
            }
        }
    }
    Item {
        id: body
        anchors { left: side.right; right: parent.right; top: parent.top; bottom: foot.top; margins: 32; bottomMargin: 8 }
        component Title: Label { font.pixelSize: 30; font.weight: Font.Black; width: body.width; wrapMode: Text.Wrap }
        component Words: Label { font.pixelSize: 16; color: Theme.soft; width: body.width; wrapMode: Text.Wrap; lineHeight: 1.15 }

        // --- Hello
        Column {
            visible: win.page === "hello"
            width: parent.width
            spacing: 18
            Title { text: "Let's install nOS on this computer." }
            Words { text: "You choose where it goes, and nothing is written until the very end. If this computer also has Windows, Windows is left alone and you can pick either one when it starts, unless you choose to replace it." }
            Words { text: "It takes about ten minutes. It does not need the internet. Keep a laptop plugged in." }
            Rectangle {
                visible: !!win.found.error || (win.found.disks !== undefined && (!win.found.uefi || !win.found.source || win.found.secureboot))
                width: parent.width
                height: warn.height + 32
                radius: Theme.r
                color: Theme.b
                Label {
                    id: warn
                    x: 18
                    y: 16
                    width: parent.width - 36
                    wrapMode: Text.Wrap
                    color: Theme.onColor
                    text: win.found.error ? win.found.error : !win.found.uefi ? "This computer was not started the UEFI way. Restart, and in its startup menu pick the disc or USB stick with UEFI in front of it."
                        : !win.found.source ? "nOS is not running from its disc, so there is nothing to install from." : "Secure Boot is on. An installed nOS cannot start with it on: turn it off in this computer's setup first. If Windows uses BitLocker, have its recovery key at hand before you do."
                }
            }
        }
        // --- Where
        Item {
            visible: win.page === "disk"
            anchors.fill: parent
            Title { id: diskTitle; text: "Where should it go?" }
            ListView {
                anchors { fill: parent; topMargin: 56 }
                clip: true
                spacing: 12
                boundsBehavior: Flickable.StopAtBounds
                model: win.found.disks ?? []
                currentIndex: -1
                delegate: Rectangle {
                    id: card
                    required property var modelData
                    readonly property var d: modelData
                    readonly property bool chosen: win.disk !== null && win.disk.path === d.path
                    readonly property bool usable: d.erasable || d.replaceable === true || d.free.length > 0
                    width: ListView.view.width
                    height: inner.height + 36
                    radius: Theme.rLarge
                    color: Theme.card
                    border.width: chosen ? 4 : 0
                    border.color: Theme.a
                    opacity: usable ? 1 : 0.65
                    Column {
                        id: inner
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 10
                        Item {
                            width: parent.width
                            height: 26
                            Label { text: card.d.name; font.pixelSize: 18; font.weight: Font.Black }
                            Label { anchors.right: parent.right; text: Helper.size(card.d.size) + (card.d.removable || card.d.bus === "usb" ? ", can be unplugged" : ""); color: Theme.soft }
                        }
                        DiskBar { width: parent.width; total: card.d.size; pieces: win.pieces(card.d, false) }
                        Label {
                            width: parent.width
                            wrapMode: Text.Wrap
                            color: Theme.soft
                            text: card.d.why ? card.d.why : card.d.windows ? "Windows starts from this one. It stays, unless you choose to replace it." + (card.d.free.length ? "" : " To keep Windows and use part of this disk, first make some free space in Windows, with Disk Management.")
                                : card.d.small ? "Too small. nOS needs 40 GB or more." : ""
                            visible: text !== ""
                        }
                        Flow {
                            width: parent.width
                            spacing: 8
                            visible: card.usable
                            component Way: Press {
                                id: way
                                property string text
                                property bool on
                                width: wayText.implicitWidth + 40
                                height: 46
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: text
                                Rectangle { anchors.fill: parent; radius: Theme.r; color: way.on ? Theme.a : Theme.well; Label { id: wayText; anchors.centerIn: parent; text: way.text; color: way.on ? Theme.onColor : Theme.ink } }
                            }
                            Way { visible: card.d.erasable; text: card.d.parts.length ? "Erase it all and use it" : "Use all of it"; on: card.chosen && win.mode === "erase"; onClicked: { win.disk = card.d; win.mode = "erase"; win.hole = null; Sound.play("tap"); } }
                            Way { visible: card.d.replaceable === true; text: "Replace Windows with nOS"; on: card.chosen && win.mode === "replace"; onClicked: win.askReplace(card.d) }
                            Repeater {
                                model: card.d.parts.length ? card.d.free : []
                                Way { required property var modelData; text: "Use the free " + Helper.size(modelData.size) + ", keep the rest"; on: card.chosen && win.mode === "free" && win.hole?.start === modelData.start; onClicked: { win.disk = card.d; win.mode = "free"; win.hole = modelData; Sound.play("tap"); } }
                            }
                        }
                    }
                }
                Label { visible: (win.found.disks ?? []).length === 0; anchors.centerIn: parent; text: Helper.looking ? "Looking..." : "No disks were found."; color: Theme.soft }
            }
        }
        // --- You
        Column {
            id: you
            visible: win.page === "you"
            width: parent.width
            spacing: 22
            property bool typedUser: false
            property bool typedHost: false
            readonly property string problem: name.text.trim() === "" ? "name" : !/^[a-z][a-z0-9_-]{0,30}$/.test(user.text) || ["root", "player", "greeter", "nobody"].includes(user.text) ? "user" : pw.text.length < 1 ? "pw" : pw.text !== pw2.text ? "pw2" : !/^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,30}[a-zA-Z0-9])?$/.test(host.text) ? "host" : ""
            Title { text: "Who is it for?" }
            Row {
                spacing: 24
                Field { id: name; label: "Your name"; text: Settings.name === "Player" ? "" : Settings.name; maximumLength: 40; onEdited: { if (!you.typedUser) user.text = Helper.userFor(text); if (!you.typedHost) host.text = user.text ? user.text + "-nos" : ""; } onAccepted: user.take(); Component.onCompleted: edited() }
                Field { id: user; label: "Account name"; maximumLength: 31; note: "Small letters and numbers"; wrong: text !== "" && you.problem === "user"; onEdited: { you.typedUser = true; text = text.toLowerCase(); if (!you.typedHost) host.text = text ? text + "-nos" : ""; } onAccepted: pw.take() }
            }
            Row {
                spacing: 24
                Field { id: pw; label: "Password"; secret: true; maximumLength: 100; note: "You need it to sign in and to change the system."; onAccepted: pw2.take() }
                Field { id: pw2; label: "Password again"; secret: true; maximumLength: 100; wrong: text !== "" && text !== pw.text; note: wrong ? "These are not the same yet." : ""; onAccepted: host.take() }
            }
            Field { id: host; label: "Name for this computer"; maximumLength: 32; note: "How it shows up on the network"; wrong: text !== "" && you.problem === "host"; onEdited: you.typedHost = true; onAccepted: if (forward.enabled) forward.clicked(Qt.LeftButton) }
        }
        // --- Place
        Item {
            visible: win.page === "place"
            anchors.fill: parent
            Title { id: placeTitle; text: "Where are you?" }
            Row {
                anchors { fill: parent; topMargin: 56 }
                spacing: 24
                Column {
                    width: 250
                    height: parent.height
                    spacing: 8
                    Label { text: win.zone ? "Time zone: " + win.zone.replace(/_/g, " ").replace(/\//g, ", ") : "Time zone: type your city"; font.weight: Font.Black; width: parent.width }
                    FieldBox { id: zoneBox; width: parent.width; hint: "A big city near you"; glyph: "search"; onAccepted: if (zones.count) { win.zone = zones.model[0]; text = ""; Sound.play("tap"); } }
                    ListView {
                        id: zones
                        width: parent.width
                        height: parent.height - 84
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        currentIndex: -1
                        model: { const t = zoneBox.text.trim().toLowerCase(); return t.length < 2 ? [] : Helper.zones.filter(z => z.replace(/_/g, " ").toLowerCase().includes(t)).slice(0, 40); }
                        delegate: Press {
                            id: zn
                            required property string modelData
                            width: zones.width
                            height: 42
                            lift: 1
                            quiet: true
                            Accessible.name: modelData
                            onClicked: { win.zone = modelData; zoneBox.text = ""; Sound.play("tap"); }
                            Rectangle { anchors.fill: parent; radius: Theme.r; color: zn.hovered || zn.activeFocus ? Theme.card : "transparent" }
                            Label { x: 14; anchors.verticalCenter: parent.verticalCenter; text: zn.modelData.replace(/^.*\//, "").replace(/_/g, " ") }
                            Label { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: zn.modelData.replace(/\/.*$/, ""); color: Theme.soft; font.pixelSize: 13 }
                        }
                    }
                }
                Column {
                    width: parent.width - 344
                    spacing: 10
                    component Choice: Flow {
                        id: ch
                        property var options
                        property string value
                        signal picked(string value)
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: ch.options
                            Press {
                                id: op
                                required property var modelData
                                readonly property bool here: ch.value === modelData[0]
                                width: opText.implicitWidth + 26
                                height: 38
                                quiet: true
                                Accessible.name: modelData[1]
                                onClicked: { ch.picked(modelData[0]); Sound.play("tap"); }
                                Rectangle { anchors.fill: parent; radius: 12; color: op.here ? Theme.a : Theme.card; Label { id: opText; anchors.centerIn: parent; text: op.modelData[1]; font.pixelSize: 14; color: op.here ? Theme.onColor : Theme.ink } }
                            }
                        }
                    }
                    Label { text: "Dates and numbers like in"; font.weight: Font.Black }
                    Choice { options: [["en_US", "United States"], ["en_CA", "Canada"], ["en_GB", "United Kingdom"], ["en_IE", "Ireland"], ["en_AU", "Australia"], ["en_NZ", "New Zealand"], ["fr_CA", "Québec"], ["fr_FR", "France"], ["de_DE", "Germany"], ["es_ES", "Spain"], ["es_MX", "Mexico"], ["it_IT", "Italy"], ["nl_NL", "Netherlands"], ["ja_JP", "Japan"]]; value: win.locale; onPicked: v => win.locale = v }
                    Item { width: 1; height: 2 }
                    Label { text: "Keyboard"; font.weight: Font.Black }
                    Choice { options: [["us", "US"], ["gb", "UK"], ["ca", "Canadian"], ["fr", "French"], ["de", "German"], ["es", "Spanish"], ["latam", "Latin American"], ["it", "Italian"], ["pt", "Portuguese"], ["br", "Brazilian"], ["se", "Swedish"], ["no", "Norwegian"], ["dk", "Danish"], ["pl", "Polish"], ["jp", "Japanese"]]; value: win.keyboard; onPicked: v => win.keyboard = v }
                    Item { width: 1; height: 2; visible: lightsRow.visible }
                    Label { visible: lightsRow.visible; text: "Lights"; font.weight: Font.Black }
                    SwitchRow {
                        id: lightsRow
                        readonly property var found: win.found.lights ?? []
                        visible: found.length > 0
                        text: "RGB lights in nOS colours"
                        hint: "Found: " + found.join(", ") + ". Can be changed later in Settings."
                        on: win.lights
                        onToggled: v => win.lights = v
                    }
                }
            }
        }
        // --- Check
        Column {
            visible: win.page === "sure"
            width: parent.width
            spacing: 14
            Title { text: "Is this right?" }
            Label { text: (win.disk?.name ?? "") + ", " + Helper.size(win.disk?.size ?? 0); font.pixelSize: 18; font.weight: Font.Black }
            Label { text: "Now"; color: Theme.soft }
            DiskBar { width: parent.width; total: win.disk?.size ?? 1; pieces: win.page === "sure" ? win.pieces(win.disk, false) : [] }
            Label { text: "Afterwards"; color: Theme.soft }
            DiskBar { width: parent.width; total: win.disk?.size ?? 1; pieces: win.page === "sure" ? win.pieces(win.disk, true) : [] }
            Rectangle {
                width: parent.width
                height: sure.height + 32
                radius: Theme.r
                color: (win.mode === "erase" || win.mode === "replace") && win.disk?.parts.length ? Theme.stop : Theme.b
                Label {
                    id: sure
                    x: 18
                    y: 16
                    width: parent.width - 36
                    wrapMode: Text.Wrap
                    color: Theme.onColor
                    text: win.mode === "replace" ? "Windows and everything else on this disk is erased and cannot come back: " + win.disk.parts.map(p => (p.label ? p.label + " (" : "") + (p.what.startsWith("Windows") ? p.what : p.what.toLowerCase()) + ", " + Helper.size(p.size) + (p.label ? ")" : "")).join("; ") + "." : win.mode === "free" ? "Only the free space is used. Everything already on this disk stays." : win.disk?.parts.length ? "Everything on this disk is erased and cannot come back: " + win.disk.parts.map(p => (p.label ? p.label + " (" : "") + (p.what.startsWith("Windows") ? p.what : p.what.toLowerCase()) + ", " + Helper.size(p.size) + (p.label ? ")" : "")).join("; ") + "." : "This disk looks empty. All of it is used."
                }
            }
            Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: name.text.trim() + " signs in as " + user.text + " on " + host.text + ". Time zone " + win.zone.replace(/_/g, " ") + ". " + ((win.found.graphics?.makers ?? []).length ? "Graphics drivers for " + win.found.graphics.cards.filter(c => c.maker).map(c => c.name).join(" and ") + " are installed." : "") + (win.windowsStays ? " Windows stays, and can be picked when the computer starts." : "") }
        }
        // --- Working
        Item {
            visible: win.page === "work"
            anchors.fill: parent
            readonly property var all: ({ check: [0, 1, "Having one more look"], partition: [1, 2, "Making room"], format: [2, 4, "Getting the disk ready"], copy: [4, 62, "Copying nOS"], settings: [62, 66, "Setting things up"], person: [66, 68, "Making your account"],
                drivers: [68, 78, "Installing drivers"], recovery: [78, 90, "Saving a recovery copy"], startup: [90, 98, "Making it start"], finish: [98, 100, "Finishing"], done: [100, 100, "Done"] })
            readonly property var now: all[Helper.step] ?? [0, 0, ""]
            readonly property real whole: (now[0] + (now[1] - now[0]) * (Helper.part >= 0 ? Helper.part : 0.3)) / 100
            id: work
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 26
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 16
                    Repeater {
                        model: 5
                        Item {
                            id: hop
                            required property int index
                            width: 60
                            height: 120
                            Rectangle {
                                width: 60
                                height: 60
                                y: 60
                                radius: hop.index % 2 ? 18 : 30
                                color: [Theme.a, Theme.b, "#ffa9bd", "#a9c8ff", "#cbb8ff"][hop.index]
                                SequentialAnimation on y {
                                    running: win.page === "work" && Theme.med > 0
                                    loops: Animation.Infinite
                                    PauseAnimation { duration: hop.index * 130 }
                                    NumberAnimation { to: 14; duration: 260; easing.type: Easing.OutQuad }
                                    NumberAnimation { to: 60; duration: 260; easing.type: Easing.InQuad }
                                    PauseAnimation { duration: 1100 - hop.index * 130 }
                                }
                            }
                        }
                    }
                }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: work.now[2]; font.pixelSize: 24; font.weight: Font.Black }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(520, parent.width)
                    height: 20
                    radius: 10
                    color: Theme.line
                    Rectangle { width: 20 + work.whole * (parent.width - 20); height: 20; radius: 10; color: Theme.a; Behavior on width { NumberAnimation { duration: Theme.med } } }
                }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Please don't turn the computer off."; color: Theme.soft }
            }
        }
        // --- Done
        Column {
            visible: win.page === "done"
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: 18
            Rectangle { width: 96; height: 96; radius: 28; color: Theme.a; Glyph { anchors.centerIn: parent; width: 54; height: 54; name: "check" } }
            Title { text: "nOS is installed." }
            Words { text: "Restart, and take the disc or USB stick out when the screen goes dark." + (win.windowsStays ? " A menu lets you pick nOS or Windows for a few seconds each time the computer starts." : "") }
        }
        Column {
            visible: win.page === "oops"
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: 18
            Rectangle { width: 96; height: 96; radius: 28; color: Theme.stop; Glyph { anchors.centerIn: parent; width: 54; height: 54; name: "x" } }
            Title { text: "That did not work." }
            Words { text: win.why }
            Words { text: "You can look at the disks again and try once more." }
        }
    }
    Item {
        id: foot
        anchors { left: side.right; right: parent.right; bottom: parent.bottom }
        height: 86
        readonly property int at: win.steps.indexOf(win.page)
        PillButton { x: 32; y: 14; height: 52; visible: foot.at > 0; text: "Back"; onClicked: win.go(win.steps[foot.at - 1]) }
        Row {
            anchors { right: parent.right; rightMargin: 32 }
            y: 14
            spacing: 10
            PillButton { visible: win.page === "disk"; height: 52; text: Helper.looking ? "Looking..." : "Look again"; enabled: !Helper.looking; onClicked: { win.disk = null; win.mode = ""; Helper.look(); Sound.play("tap"); } }
            PillButton { id: next0; visible: win.page === "hello"; height: 52; strong: true; text: Helper.looking ? "Looking..." : "Begin"; enabled: win.ok && !Helper.looking; onClicked: win.go("disk") }
            PillButton {
                id: forward
                visible: ["disk", "you", "place"].includes(win.page)
                height: 52
                strong: true
                text: "Next"
                enabled: win.page === "disk" ? win.disk !== null && win.mode !== "" : win.page === "you" ? you.problem === "" : win.zone !== ""
                onClicked: win.go(win.steps[foot.at + 1])
            }
            // Held for a moment, so it is never an accident
            Press {
                id: hold
                visible: win.page === "sure"
                width: 260
                height: 52
                lift: 1
                property real full: 0
                Accessible.name: "Hold to install"
                Keys.onPressed: e => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { e.accepted = true; if (!e.isAutoRepeat) fill.start(); } }
                Keys.onReleased: e => { if (!e.isAutoRepeat && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space)) { fill.stop(); full = 0; } }
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.r
                    color: Theme.line
                    clip: true
                    Rectangle { width: parent.width * hold.full; height: parent.height; radius: Theme.r; color: Theme.a }
                    Label { anchors.centerIn: parent; text: hold.full > 0 ? "Keep holding..." : "Hold to install"; font.weight: Font.Black }
                }
                MouseArea { anchors.fill: parent; onPressed: { hold.forceActiveFocus(); fill.start(); } onReleased: { fill.stop(); hold.full = 0; } onCanceled: { fill.stop(); hold.full = 0; } }
                NumberAnimation { id: fill; target: hold; property: "full"; from: 0; to: 1; duration: 2000; onFinished: hold.begin() }
                function begin() {
                    full = 0;
                    Sound.play("open");
                    win.page = "work";
                    Helper.install({ disk: win.disk.path, fingerprint: win.disk.fingerprint, mode: win.mode, start: win.hole ? win.hole.start : null, user: user.text, fullname: name.text.trim(), password: pw.text, host: host.text, zone: win.zone, locale: win.locale, keyboard: win.keyboard, lighting: win.lights ? "nos" : "leave",
                        look: { duo: Settings.duo, dark: Settings.dark, sound: Settings.sound, motion: Settings.motion, shape: Settings.avatarShape, color: Settings.avatarColor, face: Settings.avatarFace } });
                    pw.text = pw2.text = "";
                }
            }
            PillButton { visible: win.page === "oops"; height: 52; text: "Close"; onClicked: win.close() }
            PillButton { visible: win.page === "oops"; height: 52; strong: true; text: "Look at the disks again"; onClicked: { win.disk = null; win.mode = ""; Helper.look(); win.go("disk"); } }
            PillButton { id: restart; visible: win.page === "done"; height: 52; strong: true; text: "Restart"; onClicked: Helper.restart() }
        }
    }
    // --- Replacing Windows: two warnings, and the second makes you wait before it lets you say yes
    property int danger: 0                // 0 none, 1 first question, 2 second question
    property var replacing: null        // the disk that would be erased
    property int holdOff: 0
    function askReplace(d) { win.replacing = d; win.danger = 1; Sound.play("oops"); Qt.callLater(() => warnNo.forceActiveFocus()); }
    function stopReplace() { win.danger = 0; win.replacing = null; countdown.stop(); Sound.play("close"); }
    Timer { id: countdown; interval: 1000; repeat: true; onTriggered: { win.holdOff -= 1; if (win.holdOff <= 0) stop(); } }
    Rectangle {
        anchors.fill: parent
        visible: win.danger > 0
        z: 100
        color: "#b8121418"
        MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }
        Keys.onEscapePressed: win.stopReplace()
        Rectangle {
            anchors.centerIn: parent
            width: 560
            height: warnCol.height + 64
            radius: Theme.rLarge
            color: Theme.card
            Column {
                id: warnCol
                x: 32
                y: 32
                width: parent.width - 64
                spacing: 18
                Rectangle { width: 64; height: 64; radius: 20; color: Theme.stop; Glyph { anchors.centerIn: parent; width: 34; height: 34; name: "trash" } }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    font.pixelSize: 20
                    font.weight: Font.Black
                    text: win.danger === 1 ? "This will erase your Windows installation and all your personal files. Are you sure you want to continue?"
                        : "Information and personal files deleted by this installer cannot be recovered. Are you absolutely sure?"
                }
                Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; visible: win.replacing !== null; text: win.replacing ? "Disk: " + win.replacing.name + ", " + Helper.size(win.replacing.size) + ". Everything on it goes, not only Windows." : "" }
                Row {
                    spacing: 12
                    PillButton {
                        id: warnNo
                        height: 52
                        text: "No"
                        face: Theme.well
                        onClicked: win.stopReplace()
                    }
                    PillButton {
                        id: warnYes
                        height: 52
                        enabled: win.danger === 1 || win.holdOff <= 0
                        text: win.danger === 1 ? "Yes" : win.holdOff > 0 ? "Yes, erase my drive (" + win.holdOff + ")" : "Yes, erase my drive"
                        face: Theme.stop
                        onClicked: {
                            if (win.danger === 1) { win.danger = 2; win.holdOff = 10; countdown.restart(); Sound.play("oops"); warnNo.forceActiveFocus(); return; }
                            win.disk = win.replacing; win.mode = "replace"; win.hole = null; win.danger = 0; win.replacing = null; Sound.play("tap");
                        }
                    }
                }
            }
        }
    }
}
