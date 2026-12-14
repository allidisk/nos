import QtQuick
import Nos.Core
import FaeApp

Window {
    id: win
    required property string appName
    width: 760
    height: 760
    minimumWidth: 460
    minimumHeight: 480
    visible: true
    color: Theme.bg
    title: appName

    readonly property bool keyed: !["opening", "nokey", "checking"].includes(Fae.state)
    readonly property bool busy: Fae.state === "thinking" || Fae.state === "answering"
    readonly property string mood: Fae.trouble ? "oops" : Fae.state
    readonly property string modelName: Fae.models.find(m => m.id === Fae.model)?.name ?? ""
    onKeyedChanged: take()
    Component.onCompleted: take()
    function take() { if (keyed) box.forceActiveFocus(); else keyPage.take(); }
    function ask(words) {
        if (!words.trim() || Fae.state !== "ready") return;
        box.text = "";
        list.stick = true;
        Fae.ask(words);
        Sound.play("tap");
    }
    function startOver() { Fae.startOver(); box.text = ""; take(); Sound.play("open"); }
    Connections {
        target: Fae
        function onGiveBack(words) { if (!box.text) { box.text = words; box.cursorPosition = words.length; } }
    }
    Shortcut { sequence: "Ctrl+N"; enabled: win.keyed && !setup.open; onActivated: win.startOver() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: win.close() }

    KeyPage { id: keyPage; anchors.fill: parent; visible: Fae.state === "nokey" || Fae.state === "checking" }
    Column {
        anchors.centerIn: parent
        spacing: 10
        visible: Fae.state === "opening" && late.done
        Buttercup { anchors.horizontalCenter: parent.horizontalCenter; mood: "thinking" }
        Label { text: "Opening your keyring..."; color: Theme.soft }
        Timer { id: late; property bool done: false; running: true; interval: 500; onTriggered: done = true }
    }

    Item {
        anchors.fill: parent
        visible: win.keyed

        // ---------- the top
        Rectangle {
            id: bar
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 14 }
            height: 72
            radius: Theme.rLarge
            color: Theme.card
            Buttercup { id: small; x: 8; anchors.verticalCenter: parent.verticalCenter; size: 64; mood: win.mood; visible: Fae.talk.count > 0 }
            Column {
                anchors { left: small.visible ? small.right : parent.left; leftMargin: small.visible ? 8 : 20; right: buttons.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                Label { text: win.appName; font.pixelSize: 19; font.weight: Font.Black }
                Label {
                    width: parent.width
                    color: Theme.soft
                    font.pixelSize: 13
                    text: Fae.state === "thinking" ? "Thinking..." : Fae.state === "answering" ? "Answering..." : win.modelName + (Fae.cost > 0 ? "  ·  " + win.spent(Fae.cost) : "")
                }
            }
            Row {
                id: buttons
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 6
                GlyphButton { glyph: "plus"; label: "New conversation (Ctrl+N)"; face: Theme.well; enabled: Fae.talk.count > 0; onClicked: win.startOver() }
                GlyphButton { glyph: "gear"; label: "Fae's settings"; face: Theme.well; onClicked: setup.open = true }
            }
        }

        // ---------- nothing said yet
        Column {
            anchors { horizontalCenter: parent.horizontalCenter; top: bar.bottom; topMargin: Math.max(8, (bottomPart.y - bar.y - bar.height - height) / 2) }
            width: Math.min(560, parent.width - 48)
            spacing: 12
            visible: Fae.talk.count === 0
            Buttercup { anchors.horizontalCenter: parent.horizontalCenter; size: Math.min(200, Math.max(110, win.height - 520)); mood: win.mood }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "What can I help with?"; font.pixelSize: 26; font.weight: Font.Black }
            Flow {
                id: ideas
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, 250)
                spacing: 8
                Repeater {
                    model: ["Explain something to me simply", "Help me write a message", "Give me ideas for dinner"]
                    PillButton { required property string modelData; width: ideas.width; text: modelData; onClicked: { box.text = modelData + ": "; box.cursorPosition = box.text.length; box.forceActiveFocus(); } }
                }
            }
        }

        // ---------- the conversation
        ListView {
            id: list
            anchors { top: bar.bottom; bottom: bottomPart.top; left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14; topMargin: 6; bottomMargin: 6 }
            visible: count > 0
            clip: true
            spacing: 12
            model: Fae.talk
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 4000
            topMargin: 8
            bottomMargin: 8
            // Follow the answer as it grows, unless the reader has scrolled up.
            property bool stick: true
            onMovementEnded: stick = atYEnd
            onContentHeightChanged: if (stick) Qt.callLater(positionViewAtEnd)
            onHeightChanged: if (stick) Qt.callLater(positionViewAtEnd)
            onCountChanged: if (stick) Qt.callLater(positionViewAtEnd)
            delegate: Item {
                id: row
                required property string who
                required property string words
                required property string html
                required property bool live
                width: ListView.view.width
                height: bubble.height + (who === "fae" && !live ? 34 : 0)
                readonly property bool mine: who === "me"
                Rectangle {
                    id: bubble
                    readonly property real most: row.who === "note" ? row.width : Math.min(640, row.width - 40)
                    x: row.mine ? row.width - width : 0
                    width: row.who === "fae" ? most : Math.min(most, said.implicitWidth + 36)
                    height: said.height + 26
                    radius: Theme.rLarge
                    color: row.mine ? Theme.a : row.who === "note" ? "transparent" : Theme.card
                    TextEdit {
                        id: said
                        x: 18
                        y: 13
                        width: bubble.width - 36
                        readOnly: true
                        selectByMouse: true
                        activeFocusOnPress: true
                        textFormat: row.who === "fae" ? TextEdit.RichText : TextEdit.PlainText
                        text: row.who === "fae" ? win.styled(row.html) : row.words
                        wrapMode: TextEdit.Wrap
                        color: row.mine ? Theme.onColor : row.who === "note" ? Theme.soft : Theme.ink
                        selectionColor: row.mine ? Theme.card : Theme.a
                        selectedTextColor: row.mine ? Theme.ink : Theme.onColor
                        font { family: Theme.font; pixelSize: 16; weight: row.who === "fae" ? Font.Medium : Font.Bold }
                        Accessible.name: (row.mine ? "You: " : row.who === "fae" ? "Fae: " : "") + row.words
                        onLinkActivated: link => Fae.openLink(link)
                        HoverHandler { cursorShape: said.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
                    }
                }
                Press {
                    visible: row.who === "fae" && !row.live
                    anchors { top: bubble.bottom; topMargin: 4; left: parent.left; leftMargin: 8 }
                    width: 78
                    height: 28
                    Accessible.name: "Copy this answer"
                    onClicked: { Fae.copy(row.words); toast.say("Copied"); }
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Glyph { width: 14; height: 14; anchors.verticalCenter: parent.verticalCenter; name: "copy"; color: Theme.soft }
                        Label { text: "Copy"; color: Theme.soft; font.pixelSize: 13 }
                    }
                }
            }
            footer: Item {
                width: ListView.view.width
                height: Fae.state === "thinking" ? 46 : 0
                visible: height > 0
                Row {
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Repeater {
                        model: 3
                        Rectangle {
                            id: dot
                            required property int index
                            width: 11; height: 11; radius: 6
                            color: "#ffd23f"
                            SequentialAnimation on opacity {
                                running: Fae.state === "thinking" && Theme.med > 0
                                loops: Animation.Infinite
                                PauseAnimation { duration: dot.index * 160 }
                                NumberAnimation { to: 0.25; duration: 320 }
                                NumberAnimation { to: 1; duration: 320 }
                                PauseAnimation { duration: (2 - dot.index) * 160 }
                            }
                        }
                    }
                }
            }
        }

        // ---------- what went wrong, and the box to type in
        Column {
            id: bottomPart
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
            spacing: 8
            Rectangle {
                visible: Fae.trouble !== ""
                width: parent.width
                height: oops.height + 24
                radius: Theme.r
                color: "#ffd9cf"
                Label { id: oops; anchors { left: parent.left; right: parent.right; margins: 16; verticalCenter: parent.verticalCenter } wrapMode: Text.Wrap; color: "#16181c"; text: Fae.trouble; Accessible.role: Accessible.AlertMessage }
            }
            Rectangle {
                width: parent.width
                height: Math.min(180, Math.max(58, box.contentHeight + 34))
                radius: Theme.rLarge
                color: Theme.card
                border.width: box.activeFocus ? 3 : 0
                border.color: Theme.a
                Flickable {
                    id: typing
                    anchors { left: parent.left; leftMargin: 20; right: go.left; rightMargin: 10; top: parent.top; topMargin: 17; bottom: parent.bottom; bottomMargin: 17 }
                    contentHeight: box.contentHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: box
                        width: typing.width
                        height: Math.max(typing.height, contentHeight)
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        color: Theme.ink
                        selectByMouse: true
                        selectionColor: Theme.a
                        selectedTextColor: Theme.onColor
                        font { family: Theme.font; pixelSize: 17; weight: Font.Bold }
                        activeFocusOnTab: true
                        KeyNavigation.tab: go
                        Accessible.name: "Ask Fae"
                        onCursorRectangleChanged: {
                            if (cursorRectangle.y < typing.contentY) typing.contentY = cursorRectangle.y;
                            else if (cursorRectangle.y + cursorRectangle.height > typing.contentY + typing.height) typing.contentY = cursorRectangle.y + cursorRectangle.height - typing.height;
                        }
                        Keys.onPressed: e => {
                            if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !(e.modifiers & Qt.ShiftModifier)) { win.ask(box.text); e.accepted = true; }
                            else if (e.key === Qt.Key_Escape && win.busy) { Fae.stop(); e.accepted = true; }
                        }
                        Label { visible: !box.text && !box.preeditText; text: "Ask Fae anything"; color: Theme.soft; font.pixelSize: 17 }
                    }
                }
                GlyphButton {
                    id: go
                    anchors { right: parent.right; rightMargin: 8; bottom: parent.bottom; bottomMargin: 8 }
                    tipAbove: true
                    on: true
                    enabled: win.busy || box.text.trim() !== ""
                    glyph: win.busy ? "x" : "up"
                    label: win.busy ? "Stop (Esc)" : "Ask (Enter)"
                    onClicked: win.busy ? Fae.stop() : win.ask(box.text)
                }
            }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Theme.soft; font.pixelSize: 12; text: "Fae can be wrong. Check anything important." }
        }
    }

    Setup { id: setup; anchors.fill: parent; onOpenChanged: if (!open) win.take() }
    Toast { id: toast; lift: 110 }

    // The colors come from the theme, so they follow light and dark.
    function styled(html) {
        return html.replace("<head>", "<head><style>a { color: " + (Theme.dark ? "#6fd3c5" : "#00695c") + "; }</style>")
                   .replace(/color:#0000ff;/gi, "color:" + (Theme.dark ? "#6fd3c5" : "#00695c") + ";");
    }
    function spent(d) { return d < 0.01 ? "under 1 cent so far" : d < 1 ? "about " + Math.round(d * 100) + (Math.round(d * 100) === 1 ? " cent" : " cents") + " so far" : "about $" + d.toFixed(2) + " so far"; }
}
