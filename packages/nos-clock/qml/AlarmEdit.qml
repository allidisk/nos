import QtQuick
import Nos.Core
import Clocks

// One alarm, being made or changed.
Rectangle {
    id: edit
    color: Theme.bg
    property string ident: ""
    property int hour: 7
    property int minute: 0
    property int days: 0
    property string tune: "sunrise"
    readonly property bool twelve: /a/i.test(Qt.locale().timeFormat(Locale.ShortFormat))
    signal saved(var alarm)
    readonly property var names: ({ sunrise: "Sunrise", woodblocks: "Wood blocks", musicbox: "Music box", bubbles: "Bubbles", skip: "Skip", beeps: "Plain beeps" })
    function open(a) {
        const soon = new Date(Date.now() + 3600000);
        ident = a?.id ?? "";
        hour = a?.hour ?? soon.getHours();
        minute = a?.minute ?? 0;
        days = a?.days ?? 0;
        tune = a?.tune ?? "sunrise";
        label.text = a?.label ?? "";
        sheet.contentY = 0;
        visible = true;
        Qt.callLater(take);
    }
    function take() { hours.forceActiveFocus(); }
    function close() { if (World.trying) World.tryTune(""); visible = false; }
    function save() {
        const a = { hour: hour, minute: minute, days: days, label: label.text, tune: tune };
        if (ident) a.id = ident;
        Chime.act("alarm", a);
        saved(a);
        Sound.play("open");
        close();
    }
    Keys.onEscapePressed: { Sound.play("close"); close(); }
    Keys.onReturnPressed: save()
    Keys.onEnterPressed: save()
    MouseArea { anchors.fill: parent; onWheel: w => w.accepted = true }

    GlyphButton { x: 20; y: 16; glyph: "back"; label: "Back"; onClicked: { Sound.play("close"); edit.close(); } }
    Label { x: 76; y: 22; text: edit.ident ? "Change alarm" : "New alarm"; font.pixelSize: 24; font.weight: Font.Black }
    Row {
        anchors { right: parent.right; rightMargin: 24 }
        y: 14
        spacing: 10
        GlyphButton { visible: edit.ident !== ""; width: 46; height: 46; glyph: "trash"; label: "Delete"; onClicked: { Chime.act("drop", { id: edit.ident }); Sound.play("close"); edit.close(); } }
        PillButton { text: "Set alarm"; strong: true; onClicked: edit.save() }
    }
    Flickable {
        id: sheet
        anchors { fill: parent; topMargin: 76 }
        contentHeight: col.height + 30
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 26
            y: 6
            width: edit.width - 52
            spacing: 20
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                Wheel {
                    id: hours
                    name: "Hour"
                    pad: !edit.twelve
                    from: edit.twelve ? 1 : 0
                    to: edit.twelve ? 12 : 23
                    value: edit.twelve ? (edit.hour % 12 || 12) : edit.hour
                    onMoved: v => {
                        if (!edit.twelve) { edit.hour = v; return; }
                        // Going past twelve turns the half of the day over too.
                        const was = edit.hour % 12 || 12, half = edit.hour >= 12, over = (was === 11 && v === 12) || (was === 12 && v === 11);
                        edit.hour = v % 12 + ((over && typed === "" ? !half : half) ? 12 : 0);
                    }
                }
                Label { anchors.verticalCenter: parent.verticalCenter; text: ":"; font.pixelSize: 52; font.weight: Font.Black }
                Wheel { name: "Minute"; value: edit.minute; onMoved: v => edit.minute = v }
                Column {
                    visible: edit.twelve
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Repeater {
                        model: [Qt.locale().amText, Qt.locale().pmText]
                        Press {
                            id: half
                            required property string modelData
                            required property int index
                            readonly property bool here: (edit.hour >= 12) === (index === 1)
                            width: 72
                            height: 60
                            Accessible.name: modelData
                            onClicked: { edit.hour = edit.hour % 12 + index * 12; Sound.play("tap"); }
                            Rectangle { anchors.fill: parent; radius: Theme.r; color: half.here ? Theme.a : Theme.card; Label { anchors.centerIn: parent; text: half.modelData; font.pixelSize: 18; font.weight: Font.Black; color: half.here ? Theme.onColor : Theme.ink } }
                        }
                    }
                }
            }
            Column {
                width: parent.width
                spacing: 8
                Label { text: edit.days ? "Repeats on" : "Rings once. Pick days to repeat it."; color: Theme.soft }
                Row {
                    spacing: 8
                    Repeater {
                        model: 7
                        Press {
                            id: day
                            required property int index
                            readonly property int bit: (index + Qt.locale().firstDayOfWeek + 6) % 7     // from the day this country's week starts on
                            readonly property bool on: edit.days & (1 << bit)
                            width: (col.width - 48) / 7
                            height: 50
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: Qt.locale().dayName((bit + 1) % 7)
                            Accessible.checked: on
                            onClicked: { edit.days ^= 1 << bit; Sound.play("tap"); }
                            Rectangle { anchors.fill: parent; radius: Theme.r; color: day.on ? Theme.a : Theme.card; Label { anchors.centerIn: parent; text: Qt.locale().dayName((day.bit + 1) % 7, Locale.ShortFormat); color: day.on ? Theme.onColor : Theme.ink } }
                        }
                    }
                }
            }
            FieldBox { id: label; width: parent.width; hint: "What is it for? (optional)"; maximumLength: 60; onAccepted: edit.save() }
            Column {
                width: parent.width
                spacing: 8
                Label { text: "Tune"; color: Theme.soft }
                Grid {
                    columns: 3
                    spacing: 8
                    Repeater {
                        model: Object.keys(edit.names)
                        Press {
                            id: tn
                            required property string modelData
                            readonly property bool here: edit.tune === modelData
                            width: (col.width - 16) / 3
                            height: 50
                            lift: 1.02
                            Accessible.name: edit.names[modelData]
                            onClicked: { edit.tune = modelData; World.tryTune(modelData); }
                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.r
                                color: tn.here ? Theme.a : Theme.card
                                Glyph { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: World.trying === tn.modelData ? "pause" : "note"; color: tn.here ? Theme.onColor : Theme.ink }
                                Label { x: 42; width: parent.width - 48; anchors.verticalCenter: parent.verticalCenter; text: edit.names[tn.modelData]; color: tn.here ? Theme.onColor : Theme.ink }
                            }
                        }
                    }
                }
            }
            Row {
                spacing: 10
                Label { anchors.verticalCenter: parent.verticalCenter; width: 150; text: "Snooze, all alarms"; color: Theme.soft }
                Repeater {
                    model: [5, 10, 15, 20]
                    Press {
                        id: sn
                        required property int modelData
                        readonly property bool here: Chime.state.snooze === modelData
                        width: 84
                        height: 42
                        Accessible.name: modelData + " minutes"
                        onClicked: { Chime.act("snoozing", { minutes: modelData }); Sound.play("tap"); }
                        Rectangle { anchors.fill: parent; radius: Theme.r; color: sn.here ? Theme.a : Theme.card; Label { anchors.centerIn: parent; text: sn.modelData + " min"; color: sn.here ? Theme.onColor : Theme.ink } }
                    }
                }
            }
        }
    }
}
