import QtQuick
import Nos.Core
import Clocks

// Every alarm, and the page to change one.
Item {
    id: page
    property date now
    signal said(string text)
    readonly property var alarms: (Chime.state.alarms ?? []).slice().sort((x, y) => x.hour * 60 + x.minute - y.hour * 60 - y.minute)
    function take() { if (edit.visible) edit.take(); else addButton.forceActiveFocus(); }
    function timeOf(a) { return new Date(2020, 0, 1, a.hour, a.minute).toLocaleTimeString(Qt.locale(), Locale.ShortFormat); }
    function daysOf(days) {
        if (!days) return "Once";
        if (days === 127) return "Every day";
        if (days === 31) return "Weekdays";
        if (days === 96) return "Weekends";
        const out = [];
        for (let i = 0; i < 7; i++) if (days & (1 << i)) out.push(Qt.locale().dayName((i + 1) % 7, Locale.ShortFormat));
        return out.join(", ");
    }
    function until(due) {
        const m = Math.max(1, Math.round((due - page.now.getTime()) / 60000)), d = Math.floor(m / 1440), h = Math.floor(m / 60) % 24;
        const part = (n, word) => n ? n + " " + word + (n === 1 ? "" : "s") : "";
        return "Rings in " + ([part(d, "day"), part(h, "hour"), d ? "" : part(m % 60, "minute")].filter(t => t).join(" and ") || "a moment");
    }
    readonly property var next: alarms.filter(a => a.snoozed || (a.on && a.due)).sort((x, y) => (x.snoozed || x.due) - (y.snoozed || y.due))[0] ?? null

    Label { x: 26; y: 20; text: "Alarms"; font.pixelSize: 24; font.weight: Font.Black }
    Label { x: 26; y: 52; width: parent.width - 240; text: page.next ? page.until(page.next.snoozed || page.next.due) : "Nothing set"; color: Theme.soft }
    PillButton { id: addButton; anchors { right: parent.right; rightMargin: 24 } y: 20; text: "New alarm"; glyph: "plus"; strong: true; onClicked: { edit.open(null); Sound.play("open"); } }

    Rectangle {
        id: warning
        visible: World.silent && page.next !== null
        x: 24
        y: 84
        width: parent.width - 48
        height: 46
        radius: Theme.r
        color: Theme.b
        Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; name: "mute" }
        Label { x: 48; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60; text: "Your sound is off, so you would not hear an alarm."; color: Theme.onColor }
    }
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: warning.visible ? 144 : 92; bottom: note.top; leftMargin: 24; rightMargin: 24; bottomMargin: 10 }
        clip: true
        spacing: 10
        topMargin: 6
        boundsBehavior: Flickable.StopAtBounds
        model: page.alarms.length
        delegate: Press {
            id: row
            required property int index
            readonly property var a: page.alarms[index] ?? ({ hour: 0, minute: 0, days: 0, label: "", on: false, snoozed: 0, due: 0 })
            readonly property bool ringing: (Chime.state.rings ?? []).some(r => r.id === a.id)
            x: 6
            width: list.width - 12
            height: 92
            lift: 1
            Accessible.name: page.timeOf(a) + " " + a.label
            onClicked: { edit.open(a); Sound.play("open"); }
            Rectangle { anchors.fill: parent; radius: Theme.rLarge; color: Theme.card }
            Label { x: 22; y: 10; text: page.timeOf(row.a); font.pixelSize: 40; font.weight: Font.Black; color: row.a.on || row.a.snoozed ? Theme.ink : Theme.soft }
            Label { x: 24; y: 60; width: parent.width - 260; color: Theme.soft; text: (row.a.label ? row.a.label + "   " : "") + (row.ringing ? "Ringing" : row.a.snoozed ? "Snoozed until " + new Date(row.a.snoozed).toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : page.daysOf(row.a.days)) }
            Row {
                anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                spacing: 14
                PillButton { visible: row.ringing || row.a.snoozed > 0; text: row.ringing ? "Stop" : "Stop snoozing"; strong: true; height: 42; onClicked: { Chime.act("stop", { id: row.a.id }); Sound.play("close"); } }
                Press {
                    visible: row.a.on || !(row.ringing || row.a.snoozed)   // an alarm that was for once is done already
                    width: 68
                    height: 40
                    anchors.verticalCenter: parent.verticalCenter
                    ringRadius: 20
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "On"
                    Accessible.checked: row.a.on
                    onClicked: { Chime.act("switch", { id: row.a.id, on: !row.a.on }); Sound.play("tap"); }
                    Rectangle {
                        anchors.fill: parent
                        radius: 20
                        color: row.a.on ? Theme.a : Theme.line
                        Behavior on color { ColorAnimation { duration: Theme.fast } }
                        Rectangle { x: row.a.on ? 33 : 5; y: 5; width: 30; height: 30; radius: 15; color: "#ffffff"; Behavior on x { NumberAnimation { duration: Theme.med; easing.type: Theme.spring } } }
                    }
                }
            }
        }
    }
    Column {
        visible: Chime.ready && page.alarms.length === 0
        anchors.centerIn: parent
        spacing: 12
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; radius: 27; color: "#ffd25e"; Glyph { anchors.centerIn: parent; width: 50; height: 50; name: "bell" } }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "No alarms yet"; font.pixelSize: 24; font.weight: Font.Black }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Sleep in, or make one."; color: Theme.soft }
    }
    Label {
        id: note
        anchors { left: parent.left; leftMargin: 26; right: parent.right; rightMargin: 26; bottom: parent.bottom; bottomMargin: 14 }
        wrapMode: Text.Wrap
        color: Theme.soft
        font.pixelSize: 13
        text: Chime.state.canWake ? "Alarms ring while you are signed in. If the computer is asleep they try to wake it." : "Alarms ring while you are signed in and the computer is awake."
    }
    AlarmEdit {
        id: edit
        anchors.fill: parent
        visible: false
        onSaved: a => { page.said("Alarm set for " + page.timeOf(a)); }
        onVisibleChanged: if (!visible) Qt.callLater(() => { if (page.visible) page.take(); })
    }
    onVisibleChanged: if (!visible) edit.close()
}
