import QtQuick
import Nos.Core
import Sums

// A whole number written four ways. Typing in one fills the others.
Item {
    id: page
    signal said(string text)
    property int from: 10
    property string digits: "42"
    function take() { for (let i = 0; i < rows.count; i++) if (rows.itemAt(i).base === from) rows.itemAt(i).take(); }
    Column {
        x: 14
        y: 4
        width: parent.width - 28
        spacing: 12
        Repeater {
            id: rows
            model: [[10, "Decimal", "Everyday numbers"], [16, "Hexadecimal", "0 to 9, then A to F"], [8, "Octal", "0 to 7"], [2, "Binary", "0 and 1"]]
            Rectangle {
                id: row
                required property var modelData
                readonly property int base: modelData[0]
                readonly property bool here: page.from === base
                readonly property string shown: here ? page.digits : Desk.inBase(page.digits, page.from, base)
                readonly property bool wrong: here && page.digits.trim() !== "" && Desk.inBase(page.digits, page.from, 10) === ""
                function take() { input.forceActiveFocus(); input.selectAll(); }
                width: parent.width
                height: 108
                radius: Theme.rLarge
                color: Theme.card
                border.width: input.activeFocus ? 3 : 0
                border.color: row.wrong ? Theme.stop : Theme.a
                Label { x: 20; y: 14; text: row.modelData[1]; font.pixelSize: 16; font.weight: Font.Black }
                Label { anchors { right: parent.right; rightMargin: 64 } y: 16; text: row.wrong ? "That is not a number here." : row.modelData[2]; color: Theme.soft; font.pixelSize: 13 }
                GlyphButton { anchors { right: parent.right; rightMargin: 10 } y: 6; width: 38; height: 38; face: "transparent"; mark: Theme.soft; glyph: "copy"; label: ""; activeFocusOnTab: false; Accessible.name: "Copy"; enabled: row.shown !== "" && !row.wrong; onClicked: { Desk.copy(row.shown.replace(/ /g, "")); Sound.play("tap"); page.said("Copied"); } }
                Flickable {
                    id: strip
                    x: 20
                    y: 50
                    width: parent.width - 40
                    height: 44
                    contentWidth: Math.max(width, input.contentWidth + 8)
                    clip: true
                    interactive: false
                    TextInput {
                        id: input
                        width: strip.contentWidth
                        height: 44
                        verticalAlignment: Text.AlignVCenter
                        color: Theme.ink
                        selectionColor: Theme.a
                        selectedTextColor: Theme.onColor
                        selectByMouse: true
                        maximumLength: 260
                        font { family: "JetBrains Mono"; pixelSize: 24; weight: Font.Bold }
                        activeFocusOnTab: true
                        Accessible.name: row.modelData[1]
                        onTextEdited: { page.from = row.base; page.digits = text; }
                        onActiveFocusChanged: if (!activeFocus) deselect()
                        onCursorRectangleChanged: { const x = cursorRectangle.x; if (x < strip.contentX + 10) strip.contentX = Math.max(0, x - 30); else if (x > strip.contentX + strip.width - 10) strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width, x + 30 - strip.width)); }
                        // Not while it is the one being typed in, or the cursor would jump
                        Binding { target: input; property: "text"; value: row.shown; when: !(row.here && input.activeFocus); restoreMode: Binding.RestoreNone }
                    }
                }
            }
        }
    }
}
