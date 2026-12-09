import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Greetd
import Nos.Core

// User select and login. Passwords go to greetd, which checks them; nothing is decided here.
ShellRoot {
    settings.watchFiles: false   // an update replaces these files while we run
    id: root
    property var users: Users.list
    property int at: 0
    property bool chosen: false        // a user is picked and signing in
    property bool needsText: false     // greetd wants an answer
    property bool secret: true
    property string message: ""
    property bool trouble: false
    property int tries: 0              // attempts to ask again after a wrong answer
    readonly property var who: users[at] ?? null

    function wear(i) { // the screen dresses in that person's colors
        at = i;
        const u = users[i];
        if (u) { Settings.duo = u.duo; Settings.dark = u.dark; }
    }
    function choose(i) {
        if (chosen || !users[i]) return;
        wear(i);
        chosen = true;
        message = "";
        trouble = false;
        tries = 0;
        needsText = false;
        Greetd.createSession(users[i].user);
    }
    function backOut() {
        if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
        chosen = false;
        needsText = false;
        message = "";
        trouble = false;
    }
    Component.onCompleted: wear(Math.max(0, users.findIndex(u => u.duo === Settings.duo)))

    Connections {
        target: Greetd
        function onAuthMessage(text, error, responseRequired, echoResponse) {
            if (responseRequired) { root.tries = 0; root.secret = !echoResponse; root.needsText = true; }
            else if (text) { root.message = text; root.trouble = error; }
        }
        function onAuthFailure(text) { if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession(); root.needsText = false; root.message = "That's not it. Try again."; root.trouble = true; retry.restart(); }
        function onError(text) {
            // greetd may still be closing the failed attempt: wait a little and ask again.
            if (root.chosen && root.trouble && root.tries < 5) { root.tries++; retry.restart(); return; }
            root.backOut(); root.message = "Something went wrong signing in."; root.trouble = true; }
        function onReadyToLaunch() { root.message = ""; leaving.visible = true; launch.start(); }
    }
    Timer { id: retry; interval: 700; onTriggered: if (root.chosen && root.who) Greetd.createSession(root.who.user) }
    Timer { id: launch; interval: 250; onTriggered: Greetd.launch(["nos-session"]) }
    QtObject { id: leaving; property bool visible: false }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            readonly property bool main: modelData === Quickshell.screens[0]
            screen: modelData
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "nos-greeter"
            WlrLayershell.keyboardFocus: main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: Theme.bg

            Backdrop { anchors.fill: parent }
            Item {
                anchors.fill: parent
                visible: win.main
                opacity: leaving.visible ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 200 } }
                BigClock { x: 44; y: 36 }

                Item {
                    id: stage
                    anchors.fill: parent
                    focus: true
                    Component.onCompleted: forceActiveFocus()
                    Keys.onLeftPressed: if (!root.chosen) { const i = Math.max(0, root.at - 1); if (i !== root.at) root.wear(i); }
                    Keys.onRightPressed: if (!root.chosen) { const i = Math.min(root.users.length - 1, root.at + 1); if (i !== root.at) root.wear(i); }
                    Keys.onReturnPressed: root.choose(root.at)
                    Keys.onEnterPressed: root.choose(root.at)
                    Keys.onSpacePressed: root.choose(root.at)
                    Keys.onEscapePressed: root.backOut()

                    Label {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: cards.top; bottomMargin: 34 }
                        text: root.chosen ? "Hi, " + (root.who?.name ?? "") + "!" : root.users.length > 1 ? "Who's here?" : "Welcome back"
                        font.pixelSize: 34
                        font.weight: Font.Black
                    }
                    Row {
                        id: cards
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height * 0.36
                        spacing: 20
                        Repeater {
                            model: root.users
                            Press {
                                id: card
                                required property var modelData
                                required property int index
                                readonly property bool mine: index === root.at
                                visible: !root.chosen || mine
                                width: 168
                                height: 206
                                ring: false
                                lift: 1.05
                                activeFocusOnTab: false
                                Accessible.name: modelData.name
                                onClicked: { stage.forceActiveFocus(); root.choose(index); }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: Theme.rLarge
                                    color: Theme.card
                                    border.width: card.mine && !root.chosen ? 4 : 0
                                    border.color: Theme.a
                                    Avatar { anchors.horizontalCenter: parent.horizontalCenter; y: 20; width: 116; height: 116; shape: card.modelData.shape; skin: card.modelData.color; face: card.modelData.face; picture: card.modelData.picture ?? "" }
                                    Label { anchors.horizontalCenter: parent.horizontalCenter; y: 146; width: 148; horizontalAlignment: Text.AlignHCenter; text: card.modelData.name; font.pixelSize: 19; font.weight: Font.Black }
                                    Label { anchors.horizontalCenter: parent.horizontalCenter; y: 173; width: 148; horizontalAlignment: Text.AlignHCenter; text: card.modelData.user; color: Theme.soft; font.pixelSize: 13 }
                                }
                            }
                        }
                    }
                    SecretField {
                        id: field
                        anchors { horizontalCenter: parent.horizontalCenter; top: cards.bottom; topMargin: 26 }
                        visible: root.chosen && (root.needsText || root.trouble)
                        enabled: root.needsText
                        secret: root.secret
                        hint: root.secret ? "Password" : "Answer"
                        onVisibleChanged: { text = ""; if (visible) take(); else stage.forceActiveFocus(); }
                        onEnabledChanged: if (enabled && visible) { if (root.trouble) wrong(); else take(); }
                        onAccepted: t => { if (!root.needsText) return; root.needsText = false; root.trouble = false; root.message = ""; Greetd.respond(t); text = ""; }
                        onEscaped: root.backOut()
                    }
                    Label {
                        anchors { horizontalCenter: parent.horizontalCenter; top: field.bottom; topMargin: 14 }
                        text: root.message
                        color: Theme.ink
                    }
                }
                Row {
                    anchors { right: parent.right; bottom: parent.bottom; margins: 24 }
                    spacing: 12
                    Repeater {
                        model: [["restart", "Restart", ["systemctl", "reboot"]], ["power", "Turn off", ["systemctl", "poweroff"]]]
                        Press {
                            id: pw
                            required property var modelData
                            width: 116
                            height: 48
                            Accessible.name: modelData[1]
                            onClicked: Quickshell.execDetached(modelData[2])
                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.r
                                color: Theme.card
                                Row { anchors.centerIn: parent; spacing: 8; Glyph { width: 18; height: 18; anchors.verticalCenter: parent.verticalCenter; name: pw.modelData[0]; color: Theme.ink } Label { text: pw.modelData[1]; font.pixelSize: 14 } }
                            }
                        }
                    }
                }
            }
        }
    }
}
