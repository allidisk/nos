import QtQuick
import Quickshell.Io
import Nos.Core

// RGB lights: fans, memory, the motherboard, keyboards and strips. /usr/lib/nos/lighting does the work, through OpenRGB.
Column {
    id: page
    spacing: 26
    property var info: ({})
    readonly property string choice: busy.running ? want : (info.choice ?? "nos")
    readonly property var devices: info.devices ?? []
    property string want: ""
    FileView {
        id: file
        path: "/run/nos/lighting.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { page.info = JSON.parse(text()); } catch (e) { page.info = {}; } }
    }
    Process {
        id: busy
        onExited: file.reload()
    }
    function pick(c) {
        if (busy.running || c === choice) return;
        want = c;
        Sound.play("tap");
        busy.command = ["pkexec", "/usr/lib/nos/lighting", "set", c];
        busy.running = true;
    }
    Section {
        title: "Colours"
        hint: "For RGB lights inside and around the computer. They are set each time it starts and wakes up."
        PickRow { text: "nOS colours"; detail: "Teal and yellow"; on: page.choice === "nos"; onClicked: page.pick("nos") }
        PickRow { text: "Off"; detail: "Dark"; on: page.choice === "off"; onClicked: page.pick("off") }
        PickRow { text: "Leave them alone"; detail: "As the hardware does it"; on: page.choice === "leave"; onClicked: page.pick("leave") }
        Label { visible: page.choice === "leave"; width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; text: "nOS doesn't touch the lights. They may keep their last colours until the computer is turned off." }
        Label { visible: busy.running; text: "Changing the lights..."; color: Theme.soft }
    }
    Section {
        title: "Found"
        Repeater { model: page.devices; Label { required property var modelData; width: parent.width; text: modelData.name + (modelData.type ? "  ·  " + modelData.type : ""); elide: Text.ElideRight } }
        Label { visible: page.devices.length === 0; text: page.choice === "leave" ? "nOS doesn't look for lights while they are left alone." : "No RGB lights found."; color: Theme.soft; width: parent.width; wrapMode: Text.Wrap }
    }
}
