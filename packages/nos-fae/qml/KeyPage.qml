import QtQuick
import Nos.Core
import FaeApp

// The first time, or after a key stopped working: where to get a key, and a place to type it.
Flickable {
    id: p
    contentHeight: Math.max(height, col.height + 60)
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    function take() { field.take(); }
    Column {
        id: col
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(24, (p.height - height) / 2)
        width: Math.min(500, p.width - 60)
        spacing: 16
        Buttercup { anchors.horizontalCenter: parent.horizontalCenter; size: 170; mood: Fae.state === "checking" ? "thinking" : Fae.trouble ? "oops" : "idle" }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Hi, I'm Fae!"; font.pixelSize: 30; font.weight: Font.Black }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            lineHeight: 1.25
            color: Theme.soft
            text: "I think with Claude, made by Anthropic. To talk to Claude I need an API key from your own Anthropic account. What we say is sent to Anthropic, and each question costs a little: usually a few cents or less. It's billed apart from any Claude plan."
        }
        SecretField {
            id: field
            width: parent.width
            hint: "Your API key (sk-ant-...)"
            enabled: Fae.state !== "checking"
            onAccepted: typed => Fae.useKey(typed)
        }
        Label {
            visible: text !== ""
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: Fae.state === "checking" ? "Checking the key..." : Fae.trouble
        }
        PillButton { anchors.horizontalCenter: parent.horizontalCenter; text: "Get a key"; glyph: "globe"; onClicked: Fae.openLink("https://platform.claude.com/settings/keys") }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Theme.soft; font.pixelSize: 13; text: "The key goes in your keyring on this computer, and is only ever sent to Anthropic. You can set a spending limit in the Claude Console." }
    }
    Connections { target: Fae; function onStateChanged() { if (Fae.state === "ready") field.text = ""; } }
}
