import QtQuick
import Nos.Core
import Nos.System

Column {
    id: page
    spacing: 26
    property string note
    property string open     // whose row shows its choices
    property string asking   // "remove" or "password", for that row
    Component.onCompleted: People.reload()

    Connections {
        target: People
        function onDone(ok, text) {
            Sound.play(ok ? "open" : "oops");
            page.note = text;
            if (ok) { page.open = ""; page.asking = ""; name.text = ""; pw.text = ""; pw2.text = ""; one.text = ""; two.text = ""; }
        }
    }

    Section {
        title: "Everyone on this computer"
        hint: "Changes here need the password of someone who can change nOS."
        Repeater {
            model: People.list
            Rectangle {
                id: row
                required property var modelData
                readonly property bool mine: modelData.user === People.me
                readonly property bool here: page.open === modelData.user
                width: parent.width
                height: col.height + 24
                radius: Theme.r
                color: Theme.card
                Column {
                    id: col
                    x: 14
                    y: 12
                    width: parent.width - 28
                    spacing: 12
                    Item {
                        width: parent.width
                        height: 60
                        Avatar { id: face; width: 60; height: 60; shape: row.modelData.shape; skin: row.modelData.color; face: row.modelData.face; picture: row.modelData.picture ?? "" }
                        Column {
                            anchors { left: face.right; leftMargin: 16; verticalCenter: parent.verticalCenter }
                            Label { text: row.modelData.name + (row.mine ? " (you)" : ""); font.pixelSize: 17 }
                            Label { text: row.modelData.admin ? "Can change nOS for everyone" : "Can change their own things"; color: Theme.soft; font.pixelSize: 14 }
                        }
                        PillButton {
                            visible: !row.mine
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            text: row.here ? "Done" : "Change"
                            onClicked: { page.open = row.here ? "" : row.modelData.user; page.asking = ""; page.note = ""; Sound.play("tap"); }
                        }
                    }
                    Flow {
                        visible: row.here && page.asking === ""
                        width: parent.width
                        spacing: 10
                        PillButton { glyph: "gear"; text: row.modelData.admin ? "Only their own things" : "Let them change nOS"; enabled: !People.busy; onClicked: People.setAdmin(row.modelData.user, !row.modelData.admin) }
                        PillButton { glyph: "lock"; text: "New password"; onClicked: { page.asking = "password"; Sound.play("tap"); Qt.callLater(one.take); } }
                        PillButton { glyph: "trash"; text: "Remove"; onClicked: { page.asking = "remove"; Sound.play("tap"); } }
                    }
                    Column {
                        visible: row.here && page.asking === "password"
                        width: parent.width
                        spacing: 10
                        FieldBox { id: one; secret: true; hint: "Their new password"; onAccepted: two.take() }
                        FieldBox { id: two; secret: true; hint: "Again"; onAccepted: setPw.clicked(Qt.LeftButton) }
                        Row {
                            spacing: 10
                            PillButton {
                                id: setPw
                                text: "Change it"
                                strong: true
                                enabled: !People.busy && one.text !== ""
                                onClicked: {
                                    if (!enabled) return;
                                    if (one.text !== two.text) { page.note = "The two don't match."; Sound.play("wall"); return; }
                                    People.setPassword(row.modelData.user, one.text);
                                }
                            }
                            PillButton { text: "Never mind"; onClicked: { page.asking = ""; one.text = ""; two.text = ""; } }
                        }
                    }
                    Column {
                        visible: row.here && page.asking === "remove"
                        width: parent.width
                        spacing: 10
                        Label { width: parent.width; wrapMode: Text.Wrap; text: "Remove " + row.modelData.name + "? Their files, pictures and settings are deleted too, and can't be brought back." }
                        Row {
                            spacing: 10
                            PillButton { text: "Yes, remove " + row.modelData.name; face: Theme.stop; enabled: !People.busy; onClicked: People.remove(row.modelData.user) }
                            PillButton { text: "No"; onClicked: page.asking = "" }
                        }
                    }
                }
            }
        }
        Label { visible: page.note !== "" && page.open !== ""; width: parent.width; wrapMode: Text.Wrap; text: page.note }
    }

    Section {
        title: "Add someone"
        hint: "They pick their own look the first time they sign in."
        FieldBox { id: name; maximumLength: 24; hint: "Their name"; onAccepted: pw.take() }
        FieldBox { id: pw; secret: true; hint: "A password for them"; onAccepted: pw2.take() }
        FieldBox { id: pw2; secret: true; hint: "The password again"; onAccepted: add.clicked(Qt.LeftButton) }
        SwitchRow { id: boss; text: "Let them change nOS"; hint: "Install apps, update, and add or remove people. Only for people you trust."; onToggled: v => on = v }
        Row {
            spacing: 14
            PillButton {
                id: add
                glyph: "plus"
                text: People.busy ? "One moment" : "Add"
                strong: true
                enabled: !People.busy && name.text.trim() !== "" && pw.text !== ""
                onClicked: {
                    if (!enabled) return;
                    if (pw.text !== pw2.text) { page.open = ""; page.note = "The two passwords don't match."; Sound.play("wall"); return; }
                    page.open = "";
                    People.add(name.text.trim(), pw.text, boss.on);
                }
            }
            Label { visible: page.open === ""; anchors.verticalCenter: parent.verticalCenter; width: 420; wrapMode: Text.Wrap; text: page.note }
        }
    }
}
