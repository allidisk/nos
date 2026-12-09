import QtQuick
import Nos.Core
import Nos.System

Column {
    id: page
    spacing: 26
    Component.onCompleted: Display.reload()
    readonly property var screen: Display.screens[0] ?? null

    component Choice: Row {
        id: ch
        property var choices: []      // [value, words]
        property var value
        signal picked(var value)
        spacing: 10
        Repeater {
            model: ch.choices
            PillButton { required property var modelData; text: modelData[1]; strong: ch.value === modelData[0]; onClicked: { ch.picked(modelData[0]); Sound.play("tap"); } }
        }
    }
    component Note: Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; textFormat: Text.StyledText }

    // ---------- seeing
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
    Section {
        title: "Seeing"
        SwitchRow { text: "Stronger contrast"; hint: "Darker words and lines, and a background that stands out from the cards."; on: Settings.contrast; onToggled: v => Settings.contrast = v }
        Label { visible: page.screen !== null; text: "Size of everything"; topPadding: 6 }
        Choice {
            visible: page.screen !== null
            choices: [[1, "Normal"], [1.25, "Bigger"], [1.5, "Big"], [2, "Huge"]]
            value: { const s = page.screen?.scale ?? 1; return [1, 1.25, 1.5, 2].find(v => Math.abs(v - s) < 0.01) ?? -1; }
            onPicked: v => Display.apply(page.screen.name, page.screen.mode, v)
        }
        Label { text: "Size of the pointer"; topPadding: 6 }
        Choice {
            choices: [[24, "Normal"], [36, "Bigger"], [48, "Big"], [64, "Huge"]]
            value: Access.pointer
            onPicked: v => Access.pointer = v
        }
        Label { text: "Colors"; topPadding: 6 }
        Note { text: "For colors that are hard to tell apart. It changes the colors of the whole screen." }
        Choice {
            choices: [[0, "As they are"], [1, "Red and green"], [2, "Blue and yellow"]]
            value: Access.filter
            onPicked: v => Access.filter = v
        }
    }
    Section {
        title: "Zoom"
        hint: "Make part of the screen bigger for a closer look. The zoomed part follows the pointer."
        Note { text: "<b>Super + =</b> zooms in, <b>Super + -</b> zooms out, and <b>Super + 0</b> goes back to normal." }
    }
    Section {
        title: "Movement"
        SwitchRow { text: "Motion"; hint: "Bounces and slides. Turn it off if movement bothers you."; on: Settings.motion; onToggled: v => Settings.motion = v }
    }

    // ---------- keyboard
    Section {
        title: "Keyboard"
        SwitchRow { text: "One key at a time"; hint: "Press Ctrl, Shift, Alt or Super, let go, then press the next key, instead of holding them together."; on: Access.sticky; onToggled: v => Access.sticky = v }
        SwitchRow { text: "Hold keys to type them"; hint: "A key only types after it's held down for a moment, so brushing past one doesn't count."; on: Access.slow; onToggled: v => Access.slow = v }
        SwitchRow { text: "Ignore quick repeats"; hint: "A key pressed twice in a row by accident only types once."; on: Access.bounce; onToggled: v => Access.bounce = v }
    }

    // ---------- the screen reader
    Section {
        title: "Screen reader"
        hint: "Reads out what is on the screen as you move around it with the keyboard."
        SwitchRow { visible: Access.hasReader; text: "Read the screen aloud"; hint: "Super + Alt + S turns it on and off from anywhere."; on: Access.reader; onToggled: v => Access.reader = v }
        Note { visible: !Access.hasReader; text: "The screen reader isn't on this computer." }
        Note { visible: Access.hasReader; text: "The reader is Orca. <b>Insert</b> (or <b>Caps Lock</b>) with other keys gives it commands, and <b>Insert + H</b> lets you press keys to hear what they do. Firefox and most apps work well with it; parts of nOS's own apps don't say everything yet." }
    }
}
