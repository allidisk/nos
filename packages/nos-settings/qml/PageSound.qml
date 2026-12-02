import QtQuick
import Quickshell.Services.Pipewire
import Nos.Core

Column {
    id: page
    spacing: 26
    readonly property var devices: Pipewire.nodes.values.filter(n => n.audio && !n.isStream)
    readonly property var outs: devices.filter(n => n.isSink)
    readonly property var ins: devices.filter(n => !n.isSink)
    function label(n) { return n.description || n.nickname || n.name; }
    PwObjectTracker { objects: page.devices }

    component Level: Row {
        id: lv
        property var node
        property string name
        readonly property bool ok: !!(node && node.ready && node.audio)
        width: parent.width
        spacing: 14
        visible: ok
        Press {
            width: 46
            height: 46
            Accessible.name: lv.node?.audio?.muted ? "Unmute" : "Mute"
            onClicked: { lv.node.audio.muted = !lv.node.audio.muted; Sound.play("tap"); }
            Rectangle { anchors.fill: parent; radius: Theme.r; color: lv.node?.audio?.muted ? Theme.b : Theme.card; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: lv.node?.audio?.muted ? "mute" : "sound"; color: lv.node?.audio?.muted ? Theme.onColor : Theme.ink } }
        }
        SlideBar { width: parent.width - 130; anchors.verticalCenter: parent.verticalCenter; name: lv.name; value: lv.ok ? lv.node.audio.volume : 0; onMoved: v => { lv.node.audio.muted = false; lv.node.audio.volume = v; } }
        Label { width: 50; anchors.verticalCenter: parent.verticalCenter; text: Math.round((lv.ok ? lv.node.audio.volume : 0) * 100) + "%" }
    }
    Section {
        title: "Speakers and headphones"
        Level { node: Pipewire.defaultAudioSink; name: "Volume" }
        Repeater { model: page.outs; PickRow { required property var modelData; text: page.label(modelData); glyph: "sound"; on: modelData === Pipewire.defaultAudioSink; onClicked: { Pipewire.preferredDefaultAudioSink = modelData; Sound.play("tap"); } } }
        Label { visible: page.outs.length === 0; text: "No speakers found."; color: Theme.soft }
        PillButton { text: "Play a test sound"; glyph: "note"; enabled: page.outs.length > 0 && Settings.sound; onClicked: Sound.play("boot") }
    }
    Section {
        title: "Microphone"
        Level { node: Pipewire.defaultAudioSource; name: "Microphone level" }
        Repeater { model: page.ins; PickRow { required property var modelData; text: page.label(modelData); on: modelData === Pipewire.defaultAudioSource; onClicked: { Pipewire.preferredDefaultAudioSource = modelData; Sound.play("tap"); } } }
        Label { visible: page.ins.length === 0; text: "No microphone found."; color: Theme.soft }
    }
    Section { SwitchRow { text: "Interface sounds"; hint: "Little clicks and chimes."; on: Settings.sound; onToggled: v => Settings.sound = v } }
}
