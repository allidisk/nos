import QtQuick
import Nos.Core
import Nos.System

Column {
    id: page
    spacing: 26
    property string note
    property bool good: false

    component Pick: Press {
        property bool on: false
        width: 56
        height: 56
        Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.card; border.width: parent.parent.on ? 4 : 0; border.color: Theme.ink }
    }
    Row {
        spacing: 28
        Avatar { width: 150; height: 150 }
        Column {
            spacing: 10
            Row { spacing: 10; Repeater { model: 4; Pick { id: s; required property int index; on: Settings.avatarShape === index; Accessible.name: "Shape " + (index + 1); onClicked: { Settings.avatarShape = index; Sound.play("tap"); } Avatar { anchors.centerIn: parent; width: 40; height: 40; shape: s.index; picture: "" } } } }
            Row { spacing: 10; Repeater { model: 4; Pick { id: f; required property int index; on: Settings.avatarFace === index; Accessible.name: "Face " + (index + 1); onClicked: { Settings.avatarFace = index; Sound.play("tap"); } Avatar { anchors.centerIn: parent; width: 40; height: 40; face: f.index; picture: "" } } } }
            Row { spacing: 10; Repeater { model: 6; Pick { id: c; required property int index; on: Settings.avatarColor === index; Accessible.name: "Color " + (index + 1); onClicked: { Settings.avatarColor = index; Sound.play("tap"); } Avatar { anchors.centerIn: parent; width: 40; height: 40; skin: c.index; picture: "" } } } }
            SwitchRow { width: 360; text: "Use my Uling"; hint: "Your Uling from Uling Studio, instead of the shape face."; on: Settings.avatarUling; onToggled: v => Settings.avatarUling = v }
            SwitchRow { width: 360; text: "Uling on my desktop"; hint: "Your Uling stands above the dock and does small things now and then."; on: Settings.buddy; onToggled: v => Settings.buddy = v }
        }
    }
    Section {
        title: "Your name"
        Row {
            spacing: 10
            FieldBox { id: name; text: Settings.name; maximumLength: 14; hint: "Your name"; onAccepted: save.clicked(Qt.LeftButton) }
            PillButton { id: save; text: "Save"; strong: true; enabled: name.text.trim() !== "" && name.text.trim() !== Settings.name; onClicked: if (enabled) { Settings.name = name.text.trim(); Sound.play("open"); } }
        }
    }
    Section {
        title: "Password"
        hint: "Used to sign in and to unlock the screen."
        FieldBox { id: now; secret: true; hint: "Current password"; onAccepted: fresh.take() }
        FieldBox { id: fresh; secret: true; hint: "New password"; onAccepted: again.take() }
        FieldBox { id: again; secret: true; hint: "New password again"; onAccepted: change.clicked(Qt.LeftButton) }
        Row {
            spacing: 14
            PillButton {
                id: change
                text: Password.busy ? "One moment" : "Change password"
                strong: true
                enabled: !Password.busy && fresh.text !== ""
                onClicked: {
                    if (!enabled) return;
                    if (fresh.text !== again.text) { page.good = false; page.note = "The two new ones don't match."; Sound.play("wall"); return; }
                    page.note = "";
                    Password.change(now.text, fresh.text);
                }
            }
            Label { anchors.verticalCenter: parent.verticalCenter; text: page.note; color: page.good ? Theme.ink : Theme.ink }
        }
        Connections {
            target: Password
            function onDone(ok, text) { page.good = ok; page.note = text; Sound.play(ok ? "open" : "oops"); if (ok) { now.text = ""; fresh.text = ""; again.text = ""; } }
        }
    }
}
