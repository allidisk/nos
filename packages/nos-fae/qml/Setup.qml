import QtQuick
import Nos.Core
import FaeApp

// Fae's settings: which Claude to use, and the key.
FocusScope {
    id: s
    property bool open: false
    property bool sure: false
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    onOpenChanged: { sure = false; if (open) list.itemAt(0).forceActiveFocus(); }
    Keys.onEscapePressed: open = false
    Rectangle { anchors.fill: parent; color: Theme.shade; MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: s.open = false; onWheel: {} } }
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(520, s.width - 40)
        height: Math.min(s.height - 30, col.height + 48)
        radius: Theme.rLarge
        color: Theme.bg
        MouseArea { anchors.fill: parent }
        Flickable {
            anchors { fill: parent; margins: 24 }
            contentHeight: col.height
            boundsBehavior: Flickable.StopAtBounds
            clip: contentHeight > height
            Column {
                id: col
                width: parent.width
                spacing: 12
                Item {
                    width: parent.width
                    height: 42
                    Label { anchors.verticalCenter: parent.verticalCenter; text: "Fae's settings"; font.pixelSize: 22; font.weight: Font.Black }
                    GlyphButton { anchors.right: parent.right; glyph: "x"; label: "Close"; onClicked: s.open = false }
                }
                Label { text: "Which Claude"; color: Theme.soft; font.pixelSize: 13 }
                Repeater {
                    id: list
                    model: Fae.models
                    Press {
                        id: pick
                        required property var modelData
                        readonly property bool on: modelData.id === Fae.model
                        width: col.width
                        height: 66
                        lift: 1.01
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: modelData.name + ". " + modelData.line
                        Accessible.checked: on
                        onClicked: { Fae.model = modelData.id; Sound.play("tap"); }
                        Rectangle { anchors.fill: parent; radius: Theme.r; color: pick.on ? Theme.a : Theme.card }
                        Column {
                            anchors { left: parent.left; leftMargin: 16; right: price.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            Label { width: parent.width; text: pick.modelData.name; font.weight: Font.Black; font.pixelSize: 16; color: pick.on ? Theme.onColor : Theme.ink }
                            Label { width: parent.width; text: pick.modelData.line; font.pixelSize: 13; color: pick.on ? Theme.onColor : Theme.soft }
                        }
                        Label {
                            id: price
                            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                            text: "$" + s.money(pick.modelData.in) + " in, $" + s.money(pick.modelData.out) + " out"
                            font.pixelSize: 13
                            color: pick.on ? Theme.onColor : Theme.soft
                        }
                    }
                }
                Label { width: parent.width; wrapMode: Text.Wrap; color: Theme.soft; font.pixelSize: 13; text: "Prices are for a million tokens, roughly 750,000 words, going in and coming out. A change counts from your next question." }
                Label { topPadding: 6; text: "Your key"; color: Theme.soft; font.pixelSize: 13 }
                Rectangle {
                    width: parent.width
                    height: 66
                    radius: Theme.r
                    color: Theme.card
                    Label {
                        anchors { left: parent.left; leftMargin: 16; right: drop.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        text: Fae.standIn ? "Testing with a stand-in. No key is used." : s.sure ? "Forget it? You'll need to type a key again." : Fae.keyKept ? "Kept in your keyring" : "Kept until Fae closes"
                    }
                    PillButton {
                        id: drop
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        visible: !Fae.standIn
                        face: s.sure ? Theme.stop : Theme.well
                        text: s.sure ? "Yes, forget it" : "Forget it"
                        onClicked: { if (!s.sure) { s.sure = true; return; } Fae.forgetKey(); s.open = false; }
                    }
                }
                PillButton { text: "Costs and limits"; glyph: "globe"; onClicked: Fae.openLink("https://platform.claude.com/settings/limits") }
            }
        }
    }
    function money(n) { return n >= 1 ? n : n.toFixed(2); }
}
