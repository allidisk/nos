import QtQuick
import org.kde.kscreenlocker
import Nos.Core

// nOS look for KWin's screen locker. The password is checked by the locker, not here.
// Qt.quit() is what unlocks, so it is reachable only after the locker reports success.
Item {
    id: lock
    property bool locked: false
    property string notification
    signal clearPassword()

    readonly property bool passed: authenticator.unlocked   // only the locker can set this
    property string message: ""
    // After an answer the old prompt stays up, but that check is over: a new one has to start before anything typed counts.
    property bool spent: false
    readonly property bool asking: (authenticator.promptForSecret !== "" || authenticator.prompt !== "") && !spent

    function leave() { if (passed) Qt.quit(); }
    onClearPassword: field.text = ""

    Connections {
        target: authenticator
        function onSucceeded() {
            authenticator.stopAuthenticating();
            if (authenticator.hadPrompt) lock.leave(); // a password was really typed
        }
        function onFailed(kind) {
            if (kind !== undefined && kind != 0) return; // fingerprint or card, not the password
            lock.message = "That's not it. Try again.";
            field.wrong();
            again.restart();
        }
        function onPromptForSecretChanged() { if (authenticator.promptForSecret !== "") field.take(); }
    }
    // The checker needs a moment to start, and again after a wrong answer. Asking while it is busy does nothing.
    Timer { interval: 400; repeat: true; triggeredOnStart: true; running: !lock.passed && !lock.asking && !lock.spent && !authenticator.busy; onTriggered: authenticator.startAuthenticating() }
    Timer { id: again; interval: 1500; onTriggered: { lock.spent = false; authenticator.startAuthenticating(); } }
    Component.onCompleted: field.take()

    Backdrop { anchors.fill: parent }
    BigClock { x: 44; y: 36 }
    // Can only be quieted from here; nothing about it opens the lock.
    RingCard { anchors { right: parent.right; rightMargin: 44 } y: 36; z: 2 }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.34
        spacing: 22
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 168
            height: 196
            radius: Theme.rLarge
            color: Theme.card
            Avatar { anchors.horizontalCenter: parent.horizontalCenter; y: 20; width: 116; height: 116 }
            Label { anchors.horizontalCenter: parent.horizontalCenter; y: 148; width: 148; horizontalAlignment: Text.AlignHCenter; text: Settings.name; font.pixelSize: 20; font.weight: Font.Black }
        }
        SecretField {
            id: field
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !lock.passed
            enabled: lock.asking && !authenticator.busy
            secret: authenticator.prompt === ""
            onEnabledChanged: if (enabled) take()
            onAccepted: t => { if (!lock.asking) return; lock.message = ""; text = ""; lock.spent = true; authenticator.respond(t); }
        }
        // No password on this account: nothing to type, but still a deliberate step.
        Press {
            id: enter
            anchors.horizontalCenter: parent.horizontalCenter
            visible: lock.passed
            width: 220
            height: 54
            ringRadius: 27
            Accessible.name: "Come back in"
            onVisibleChanged: if (visible) forceActiveFocus()
            onClicked: lock.leave()
            Rectangle { anchors.fill: parent; radius: 27; color: Theme.a; Label { anchors.centerIn: parent; text: "Come back in"; color: Theme.onColor; font.pixelSize: 17; font.weight: Font.Black } }
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: lock.message || authenticator.errorMessage || authenticator.infoMessage || ""
        }
    }
}
