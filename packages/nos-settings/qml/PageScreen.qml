import QtQuick
import Nos.Core
import Nos.System

Column {
    id: page
    spacing: 26
    Component.onCompleted: Display.reload()

    Rectangle {
        visible: Display.pending
        width: parent.width
        height: 122
        radius: Theme.r
        color: Theme.b
        Label { x: 20; y: 18; width: parent.width - 40; color: Theme.onColor; font.pixelSize: 17; text: "Keep this? It goes back in " + Display.secondsLeft + "." }
        Row {
            x: 20
            y: 58
            spacing: 10
            PillButton { text: "Go back"; onClicked: { Display.revert(); Sound.play("close"); } }
            PillButton { text: "Keep it"; strong: true; onClicked: { Display.keep(); Sound.play("open"); } }
        }
    }
    Label { visible: Display.screens.length === 0; text: "Looking for screens"; color: Theme.soft }
    Repeater {
        model: Display.screens
        Column {
            id: scr
            required property var modelData
            readonly property var cur: modelData.modes.find(m => m.id === modelData.mode) ?? null
            // One entry per size, best refresh rate first.
            readonly property var sizes: { const seen = {}; return modelData.modes.filter(m => { const k = m.width + "x" + m.height; if (seen[k] || m.width < 800) return false; seen[k] = true; return true; }); }
            readonly property var rates: cur ? modelData.modes.filter(m => m.width === cur.width && m.height === cur.height) : []
            property bool more: false
            width: page.width
            spacing: 22
            Section {
                title: "Size of everything"
                Row {
                    spacing: 10
                    Repeater {
                        model: [[1, "Normal"], [1.25, "Bigger"], [1.5, "Big"], [2, "Huge"]]
                        PillButton { required property var modelData; text: modelData[1]; strong: Math.abs(scr.modelData.scale - modelData[0]) < 0.01; onClicked: { Display.apply(scr.modelData.name, scr.modelData.mode, modelData[0]); Sound.play("tap"); } }
                    }
                }
            }
            Section {
                title: "Resolution"
                hint: scr.modelData.name
                Repeater {
                    model: scr.more ? scr.sizes : scr.sizes.filter((m, i) => i < 5 || (scr.cur && m.width === scr.cur.width && m.height === scr.cur.height))
                    PickRow {
                        required property var modelData
                        text: modelData.width + " x " + modelData.height
                        detail: modelData.hz + " Hz"
                        on: scr.cur !== null && scr.cur.width === modelData.width && scr.cur.height === modelData.height
                        onClicked: if (!on) { Display.apply(scr.modelData.name, modelData.id, scr.modelData.scale); Sound.play("tap"); }
                    }
                }
                PillButton { visible: scr.sizes.length > 5; text: scr.more ? "Show fewer" : "Show all " + scr.sizes.length; onClicked: { scr.more = !scr.more; Sound.play("tap"); } }
            }
            Section {
                visible: scr.rates.length > 1
                title: "Smoothness"
                Flow {
                    width: parent.width
                    spacing: 10
                    Repeater { model: scr.rates; PillButton { required property var modelData; text: modelData.hz + " Hz"; strong: modelData.id === scr.modelData.mode; onClicked: { Display.apply(scr.modelData.name, modelData.id, scr.modelData.scale); Sound.play("tap"); } } }
                }
            }
        }
    }
}
