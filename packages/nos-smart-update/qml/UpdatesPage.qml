import QtQuick
import Nos.Core
import SmartUpdate

// Everything that can be updated from inside nOS, with what was checked first.
Flickable {
    id: page
    property var app
    property bool read: false        // Arch's news was looked at
    property string open: ""         // the group that is spread out
    readonly property var job: System.job
    readonly property bool running: job.state === "running"
    readonly property bool done: job.state === "done" && job.changed > 0
    readonly property var f: System.found
    readonly property var stops: (f.checks ?? []).filter(c => !c.ok && (c.hard || (c.id === "news" && !page.read)))
    readonly property var groups: [
        { id: "nos", name: "nOS programs", glyph: "app", color: "#ffd25e" },
        { id: "drivers", name: "Drivers and firmware files", glyph: "drive", color: "#a9c8ff" },
        { id: "kernel", name: "Kernel", glyph: "gear", color: "#ffa9bd" },
        { id: "system", name: "Everything else", glyph: "archive", color: "#c9ced8" }]
    contentHeight: col.height + 60
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: col
        x: 28
        y: 24
        width: page.width - 56
        spacing: 14
        Label { text: "Updates"; font.pixelSize: 28; font.weight: Font.Black }
        TryBanner {}
        Card {
            visible: !System.installed
            title: "This is the live disc"
            line: "Updates are for an installed nOS. Install nOS is in the dock."
            glyph: "info"
        }
        Rectangle {
            visible: System.installed && !System.trying && (page.done || System.found.restart === true) && !page.running
            width: col.width
            height: 76
            radius: Theme.rLarge
            color: Theme.a
            Label { x: 22; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 220; wrapMode: Text.Wrap; color: Theme.onColor; font.weight: Font.Black; font.pixelSize: 17; text: "Restart to finish updating. Until then, some things use the old parts." }
            PillButton { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: "Restart"; glyph: "restart"; onClicked: { Sound.play("tap"); System.restart(); } }
        }

        // --- nOS and everything from Arch, in one go
        Card {
            visible: System.installed && !System.trying
            glyph: "download"
            tile: "#6fd3c5"
            title: page.running ? ({ look: "Looking for updates", download: "Downloading", snapshot: "Taking a snapshot", install: "Updating", finish: "Finishing up" })[page.job.step] ?? "Updating"
                : page.job.state === "failed" ? "The update stopped"
                : System.looking || !System.looked ? "Looking for updates"
                : System.error === "offline" ? "Can't look for updates"
                : System.error === "conflict" ? "Arch is in the middle of a change"
                : System.updates.length ? System.updates.length + (System.updates.length === 1 ? " update" : " updates") + " for nOS"
                : "nOS is up to date"
            line: page.running ? (page.job.step === "install" || page.job.step === "finish" ? "Please don't turn the computer off." : "You can close this window. It carries on.")
                : page.job.state === "failed" ? (page.job.touched ? "Some of it was already installed. If nOS misbehaves, go back to the newest snapshot." : "Nothing was changed.")
                : System.looking || !System.looked ? "Checking what is new, and whether now is a good time."
                : System.error === "offline" ? "Check your connection."
                : System.error === "conflict" ? "Some packages don't fit together yet. Try again in a few hours."
                : System.updates.length ? (System.size ? System.size + " to download. " : "") + "They go in together, after a snapshot."
                : "Programs, drivers and the kernel all come through here."
            action: PillButton {
                visible: !page.running
                readonly property bool ready: System.looked && !System.looking && !System.error && System.updates.length > 0
                enabled: System.busy === "" && !System.looking && (!ready || page.stops.length === 0)
                strong: ready
                face: Theme.well
                glyph: ready ? "download" : "loop"
                text: ready ? "Update" : "Look again"
                onClicked: { Sound.play("tap"); if (ready) System.act("update"); else System.look(); }
            }
            Label { visible: page.job.state === "failed" && !page.running; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 5; text: page.job.why ?? "" }
            Rectangle {
                visible: page.running
                width: parent.width
                height: 16
                radius: 8
                color: Theme.line
                clip: true
                Rectangle {
                    id: bar
                    readonly property bool known: page.job.part >= 0
                    height: 16
                    radius: 8
                    color: Theme.a
                    width: known ? Math.max(16, parent.width * page.job.part) : 140
                    Behavior on width { NumberAnimation { duration: Theme.med } }
                    SequentialAnimation on x {
                        running: page.running && !bar.known && Theme.med > 0
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) bar.x = 0
                        NumberAnimation { to: bar.parent.width - 140; duration: 900; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0; duration: 900; easing.type: Easing.InOutSine }
                    }
                }
            }
            // What was checked
            Repeater {
                model: !page.running && System.updates.length ? (page.f.checks ?? []) : []
                Row {
                    required property var modelData
                    spacing: 10
                    width: parent.width
                    Rectangle { width: 22; height: 22; radius: 11; color: modelData.ok || (modelData.id === "news" && page.read) ? "#b9e28a" : modelData.hard ? "#ff9d8d" : "#ffd25e"; Glyph { anchors.centerIn: parent; width: 13; height: 13; name: modelData.ok || (modelData.id === "news" && page.read) ? "check" : "info" } }
                    Label { width: parent.width - 32; wrapMode: Text.Wrap; font.pixelSize: 14; text: modelData.id === "news" && page.read ? "You read Arch's news." : modelData.text }
                }
            }
            // Arch's news, to read first
            Repeater {
                model: !page.running && !page.read && System.updates.length ? (page.f.news ?? []) : []
                Press {
                    id: item
                    required property var modelData
                    width: parent.width
                    height: 40
                    lift: 1
                    Accessible.name: modelData.title
                    onClicked: { System.openLink(modelData.link); Sound.play("open"); }
                    Rectangle { anchors.fill: parent; radius: Theme.rSmall; color: item.hovered ? Theme.line : Theme.well
                        Glyph { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; name: "globe" }
                        Label { x: 38; width: parent.width - 50; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; font.pixelSize: 14; text: item.modelData.title } }
                }
            }
            PillButton { visible: !page.running && !page.read && (page.f.news ?? []).length > 0 && System.updates.length > 0; face: Theme.well; text: "I've read it"; glyph: "check"; onClicked: { page.read = true; Sound.play("tap"); } }
            // What is in it, by kind
            Repeater {
                model: !page.running && System.updates.length ? page.groups : []
                Column {
                    id: grp
                    required property var modelData
                    readonly property var list: System.updates.filter(u => u.group === modelData.id)
                    visible: list.length > 0
                    width: parent.width
                    spacing: 4
                    Press {
                        width: parent.width
                        height: 44
                        lift: 1
                        Accessible.name: grp.modelData.name
                        onClicked: { page.open = page.open === grp.modelData.id ? "" : grp.modelData.id; Sound.play("tap"); }
                        Rectangle { anchors.fill: parent; radius: Theme.r; color: parent.hovered ? Theme.well : "transparent"
                            Rectangle { x: 6; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 9; color: grp.modelData.color; Glyph { anchors.centerIn: parent; width: 16; height: 16; name: grp.modelData.glyph } }
                            Label { x: 48; anchors.verticalCenter: parent.verticalCenter; text: grp.modelData.name + ": " + grp.list.length; font.weight: Font.ExtraBold }
                            Glyph { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } width: 16; height: 16; name: page.open === grp.modelData.id ? "up" : "dots"; color: Theme.soft } }
                    }
                    Repeater {
                        model: page.open === grp.modelData.id ? grp.list : []
                        Item {
                            required property var modelData
                            width: grp.width
                            height: 24
                            Label { x: 48; width: parent.width * 0.42; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; font.pixelSize: 14; text: modelData.name }
                            Label { x: parent.width * 0.48; width: parent.width * 0.52; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; color: Theme.soft; font.pixelSize: 13; text: (modelData.old ? modelData.old + "  to  " : "New, ") + modelData.new }
                        }
                    }
                }
            }
        }

        // --- Graphics
        Card {
            id: gfx
            visible: System.installed && !System.trying && (page.f.cards ?? []).length > 0
            readonly property var lack: page.f.graphics?.missingMakers ?? []
            readonly property bool missing: lack.length > 0
            readonly property var who: ({ nvidia: "NVIDIA", amd: "AMD", intel: "Intel" })
            glyph: "desktop"
            tile: "#a9c8ff"
            title: "Graphics"
            line: missing ? "Some of the " + lack.map(m => who[m]).join(" and ") + " drivers aren't in yet: " + (lack.includes("nvidia") ? "NVIDIA's own driver, " : "") + "Vulkan for games, and video played on the card." : "Drivers come with the updates above, matched to the kernel."
            action: PillButton { visible: gfx.missing; strong: true; enabled: System.busy === "" && !page.running; text: System.busy === "graphics" ? "Installing them" : "Install them"; glyph: "download"; onClicked: { Sound.play("tap"); System.act("graphics"); } }
            Repeater {
                model: page.f.cards ?? []
                Item {
                    required property var modelData
                    width: parent.width
                    height: 26
                    Label { width: parent.width * 0.6; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: modelData.name }
                    Label { x: parent.width * 0.62; anchors.verticalCenter: parent.verticalCenter; color: Theme.soft; font.pixelSize: 14; text: ({ nvidia: "NVIDIA driver", nouveau: "Open driver (basic)", amdgpu: "AMD driver", i915: "Intel driver", xe: "Intel driver", "": "No driver" })[modelData.driver] ?? modelData.driver }
                }
            }
        }

        // --- Device firmware
        Card {
            visible: System.installed && !System.trying
            glyph: "drive"
            tile: "#ffbf9b"
            title: !System.firmwareLooked ? "Looking for firmware" : System.firmware.length ? System.firmware.length + (System.firmware.length === 1 ? " device has" : " devices have") + " new firmware" : "Device firmware is up to date"
            line: "From the makers, for the computer itself, disks, docks and mice. Keep it plugged in while it updates."
            action: PillButton { visible: System.firmwareLooked; face: Theme.well; text: "Look again"; glyph: "loop"; enabled: System.firmwareBusy === ""; onClicked: { Sound.play("tap"); System.lookFirmware(); } }
            Repeater {
                model: System.firmware
                Item {
                    required property var modelData
                    width: parent.width
                    height: 52
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 170
                        Label { width: parent.width; elide: Text.ElideRight; text: modelData.name; font.weight: Font.ExtraBold }
                        Label { width: parent.width; elide: Text.ElideRight; color: Theme.soft; font.pixelSize: 13; text: (modelData.old ? modelData.old + " to " : "New, ") + modelData.new + (modelData.what ? ". " + modelData.what : "") }
                    }
                    PillButton { anchors { right: parent.right; verticalCenter: parent.verticalCenter } face: Theme.well; enabled: System.firmwareBusy === ""; text: System.firmwareBusy === modelData.id ? "Updating" : "Update"; onClicked: { Sound.play("tap"); System.updateFirmware(modelData.id); } }
                }
            }
        }

        // --- Apps from Flathub
        Card {
            visible: System.installed && !System.trying
            glyph: "store"
            tile: "#cbb8ff"
            title: System.apps ? System.apps + (System.apps === 1 ? " app has" : " apps have") + " an update" : "Apps are up to date"
            line: "Apps and games you got from the Market."
            action: PillButton { visible: System.apps > 0 || System.appsBusy; face: Theme.well; strong: true; enabled: !System.appsBusy; text: System.appsBusy ? "Updating" : "Update apps"; glyph: "download"; onClicked: { Sound.play("tap"); System.updateApps(); } }
        }

        // --- Without the internet
        Card {
            visible: System.installed && !System.trying && !page.running
            glyph: "files"
            tile: "#c9ced8"
            title: "From an nOS image"
            line: "No internet? A newer nOS image brings its programs along. They show up in the list above."
            action: PillButton { face: Theme.well; enabled: System.busy === ""; text: System.busy === "from-image" ? "Reading it" : "Pick the file"; glyph: "files"; onClicked: page.app.pickImage() }
        }
    }
}
