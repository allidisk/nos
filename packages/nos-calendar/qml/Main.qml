import QtQuick
import Nos.Core
import Dates

Window {
    id: win
    required property string appName
    required property var startWith
    width: 1120
    height: 740
    minimumWidth: 820
    minimumHeight: 560
    visible: true
    color: Theme.bg
    title: appName

    readonly property var colors: ["#00b8a3", "#ffb020", "#ff6f91", "#4c8dff", "#9b7bff", "#6cc24a"]
    readonly property var repeats: [["", "Never"], ["day", "Every day"], ["week", "Every week"], ["month", "Every month"], ["year", "Every year"]]
    readonly property date today: new Date()
    property date picked: new Date(today.getFullYear(), today.getMonth(), today.getDate())
    property int year: picked.getFullYear()
    property int month: picked.getMonth()          // 0 to 11, as JavaScript counts
    readonly property var loc: Qt.locale()
    readonly property date firstCell: {
        const first = new Date(year, month, 1);
        return new Date(year, month, 1 - ((first.getDay() - loc.firstDayOfWeek + 7) % 7));
    }
    readonly property var marks: { Events.revision; return Events.marks(year, month + 1); }
    readonly property var dayList: { Events.revision; return Events.on(picked.getFullYear(), picked.getMonth() + 1, picked.getDate()); }

    function same(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }
    function pick(d) { picked = new Date(d.getFullYear(), d.getMonth(), d.getDate()); year = picked.getFullYear(); month = picked.getMonth(); }
    function step(days) { pick(new Date(picked.getFullYear(), picked.getMonth(), picked.getDate() + days)); Sound.play("tap"); }
    function stepMonth(n) {
        const last = new Date(picked.getFullYear(), picked.getMonth() + n + 1, 0).getDate();
        pick(new Date(picked.getFullYear(), picked.getMonth() + n, Math.min(picked.getDate(), last)));
        Sound.play("tap");
    }
    function clock(minute) { return loc.toString(new Date(2000, 0, 1, Math.floor(minute / 60) % 24, minute % 60), loc.timeFormat(Locale.ShortFormat)); }
    function span(e) {
        if (e.allDay) return e.days > 1 ? "All day, day " + e.dayOf + " of " + e.days : "All day";
        return clock(e.start) + " to " + (e.end >= 1440 ? "midnight" : clock(e.end));
    }
    function nearby(d) {
        const n = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(today.getFullYear(), today.getMonth(), today.getDate())) / 86400000);
        return n === 0 ? "Today" : n === 1 ? "Tomorrow" : n === -1 ? "Yesterday" : n > 1 ? "In " + n + " days" : -n + " days ago";
    }

    Component.onCompleted: { if (startWith.length) bringIn(startWith[0]); }
    function bringIn(path) {
        const n = Events.import(path);
        if (n < 0) { Sound.play("oops"); toast.say("That isn't a calendar file."); }
        else { Sound.play("open"); toast.say(n === 0 ? "There was nothing in it." : n === 1 ? "1 thing was added." : n + " things were added."); }
    }

    // ---------- the editor
    function newEvent() {
        sheet.uid = ""; title.text = ""; notes.text = "";
        sheet.allDay = false; sheet.days = 1; sheet.repeat = ""; sheet.hue = 0;
        const now = new Date();
        sheet.start = same(picked, now) ? Math.min(23 * 60, (now.getHours() + 1) * 60) : 9 * 60;
        sheet.end = sheet.start + 60;
        sheet.yy = picked.getFullYear(); sheet.mm = picked.getMonth() + 1; sheet.dd = picked.getDate();
        sheet.open();
    }
    function editEvent(e) {
        sheet.uid = e.uid; title.text = e.title; notes.text = e.notes;
        sheet.allDay = e.allDay; sheet.days = e.days; sheet.repeat = e.repeat; sheet.hue = e.color;
        sheet.start = e.start; sheet.end = e.end; sheet.yy = e.y; sheet.mm = e.m; sheet.dd = e.d;
        sheet.open();
    }
    function keep() {
        if (!title.text.trim()) { Sound.play("wall"); title.take(); return; }
        Events.save({ uid: sheet.uid, title: title.text, notes: notes.text, allDay: sheet.allDay, days: sheet.days,
                      start: sheet.start, end: sheet.end, repeat: sheet.repeat, color: sheet.hue, y: sheet.yy, m: sheet.mm, d: sheet.dd });
        sheet.visible = false;
        Sound.play("open");
    }
    function drop(uid) {
        const gone = Events.remove(uid);
        sheet.visible = false;
        Sound.play("close");
        toast.say(gone.title + " was removed.", "Bring it back", () => { Events.save(gone); Sound.play("open"); });
    }

    component Cut: Shortcut { enabled: !sheet.visible && !files.visible }
    Cut { sequence: "Left"; onActivated: win.step(-1) }
    Cut { sequence: "Right"; onActivated: win.step(1) }
    Cut { sequence: "Up"; onActivated: win.step(-7) }
    Cut { sequence: "Down"; onActivated: win.step(7) }
    Cut { sequence: "PgUp"; onActivated: win.stepMonth(-1) }
    Cut { sequence: "PgDown"; onActivated: win.stepMonth(1) }
    Cut { sequence: "T"; onActivated: { win.pick(new Date()); Sound.play("tap"); } }
    Cut { sequences: ["N", "Ctrl+N", "Return", "Enter"]; onActivated: win.newEvent() }
    Shortcut { sequence: "Escape"; enabled: sheet.visible; onActivated: { sheet.visible = false; Sound.play("close"); } }

    // ---------- top
    Rectangle {
        id: top
        width: parent.width
        height: 62
        color: Theme.card
        Row {
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 8
            Rectangle { width: 40; height: 40; radius: 13; color: "#ff9a7a"; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "calendar" } }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: 250
                text: win.loc.standaloneMonthName(win.month, Locale.LongFormat) + " " + win.year
                font.pixelSize: 22
                font.weight: Font.Black
            }
            GlyphButton { glyph: "back"; label: "Month before  (Page Up)"; onClicked: win.stepMonth(-1) }
            GlyphButton { glyph: "forward"; label: "Month after  (Page Down)"; onClicked: win.stepMonth(1) }
            PillButton { text: "Today"; enabled: !win.same(win.picked, win.today); opacity: enabled ? 1 : 0.5; onClicked: { win.pick(new Date()); Sound.play("tap"); } }
        }
        Row {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 8
            GlyphButton { glyph: "files"; label: "Bring in a calendar file"; onClicked: { files.openFile(Events.documents(), "Bring in a calendar file"); } }
            GlyphButton { glyph: "download"; label: "Save a copy of the calendar"; onClicked: { files.saveFile(Events.documents(), "Calendar.ics", "Save a copy", "ics"); } }
            PillButton { glyph: "plus"; text: "Add"; strong: true; onClicked: win.newEvent() }
        }
    }

    // ---------- the month
    Rectangle {
        id: monthCard
        anchors { top: top.bottom; bottom: parent.bottom; left: parent.left; right: side.left; margins: 14 }
        radius: Theme.rLarge
        color: Theme.card
        Row {
            id: names
            x: 10; y: 10
            width: parent.width - 20
            Repeater {
                model: 7
                Label {
                    required property int index
                    width: names.width / 7
                    height: 30
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: win.loc.dayName((win.loc.firstDayOfWeek + index) % 7, Locale.ShortFormat)
                    color: Theme.soft
                    font.pixelSize: 14
                }
            }
        }
        Grid {
            id: cells
            anchors { top: names.bottom; left: names.left; right: names.right; bottom: parent.bottom; bottomMargin: 10 }
            columns: 7
            Repeater {
                model: 42
                Press {
                    id: cell
                    required property int index
                    readonly property date day: new Date(win.firstCell.getFullYear(), win.firstCell.getMonth(), win.firstCell.getDate() + index)
                    readonly property bool inMonth: day.getMonth() === win.month
                    readonly property bool isToday: win.same(day, win.today)
                    readonly property bool isPicked: win.same(day, win.picked)
                    readonly property var dots: inMonth ? (win.marks[day.getDate() - 1] ?? []) : []
                    width: cells.width / 7
                    height: cells.height / 6
                    lift: 1
                    Accessible.name: win.loc.toString(day, Locale.LongFormat)
                    onClicked: { win.pick(day); Sound.play("tap"); }
                    Rectangle {
                        anchors { fill: parent; margins: 3 }
                        radius: Theme.r
                        color: cell.isPicked ? Theme.well : cell.hovered ? Qt.rgba(0.5, 0.5, 0.5, 0.06) : "transparent"
                        border.width: cell.isPicked ? 3 : 0
                        border.color: Theme.a
                    }
                    Rectangle {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 }
                        width: 36; height: 36; radius: 18
                        color: cell.isToday ? Theme.a : "transparent"
                        Label {
                            anchors.centerIn: parent
                            text: cell.day.getDate()
                            font.pixelSize: 17
                            color: cell.isToday ? Theme.onColor : cell.inMonth ? Theme.ink : Theme.soft
                            opacity: cell.inMonth || cell.isToday ? 1 : 0.45
                        }
                    }
                    Row {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 }
                        spacing: 5
                        Repeater {
                            model: cell.dots
                            Rectangle { required property int modelData; width: 9; height: 9; radius: 4.5; color: win.colors[modelData] }
                        }
                    }
                }
            }
        }
    }

    // ---------- the day
    Rectangle {
        id: side
        anchors { top: top.bottom; bottom: parent.bottom; right: parent.right; margins: 14 }
        width: 360
        radius: Theme.rLarge
        color: Theme.card
        Column {
            id: dayHead
            x: 20; y: 20
            width: parent.width - 40
            spacing: 2
            Label { text: win.nearby(win.picked); color: Theme.soft; font.pixelSize: 14 }
            Label { width: parent.width; wrapMode: Text.Wrap; text: win.loc.toString(win.picked, "dddd, MMMM d"); font.pixelSize: 22; font.weight: Font.Black }
        }
        ListView {
            id: list
            anchors { top: dayHead.bottom; topMargin: 16; left: parent.left; right: parent.right; bottom: addDay.top; bottomMargin: 12; leftMargin: 12; rightMargin: 12 }
            clip: true
            spacing: 8
            model: win.dayList
            delegate: Press {
                id: item
                required property var modelData
                width: list.width
                height: words.height + 24
                lift: 1
                Accessible.name: modelData.title + ", " + win.span(modelData)
                onClicked: { win.editEvent(modelData); }
                Rectangle { anchors.fill: parent; radius: Theme.r; color: item.hovered ? Theme.well : Theme.bg }
                Rectangle { x: 10; y: 12; width: 6; height: parent.height - 24; radius: 3; color: win.colors[item.modelData.color] }
                Column {
                    id: words
                    x: 28; y: 12
                    width: parent.width - 40
                    spacing: 2
                    Label { width: parent.width; wrapMode: Text.Wrap; text: item.modelData.title; font.pixelSize: 16 }
                    Label {
                        width: parent.width
                        text: win.span(item.modelData) + (item.modelData.repeat ? ", " + win.repeats.find(r => r[0] === item.modelData.repeat)[1].toLowerCase() : "")
                        color: Theme.soft; font.pixelSize: 14
                    }
                    Label { visible: item.modelData.notes !== ""; width: parent.width; maximumLineCount: 2; elide: Text.ElideRight; wrapMode: Text.Wrap; text: item.modelData.notes; color: Theme.soft; font.pixelSize: 14; font.weight: Font.DemiBold }
                }
            }
            Label {
                visible: list.count === 0
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 40 }
                text: "Nothing on this day."
                color: Theme.soft
            }
        }
        PillButton {
            id: addDay
            anchors { bottom: parent.bottom; bottomMargin: 18; horizontalCenter: parent.horizontalCenter }
            glyph: "plus"
            text: "Add something on this day"
            onClicked: win.newEvent()
        }
    }

    // ---------- adding and changing
    component Chip: Press {
        id: chip
        property string text
        property bool on: false
        width: chipWord.implicitWidth + 28
        height: 38
        lift: 1
        Accessible.name: text
        Rectangle { anchors.fill: parent; radius: 19; color: chip.on ? Theme.a : chip.hovered ? Theme.well : Theme.bg }
        Label { id: chipWord; anchors.centerIn: parent; text: chip.text; font.pixelSize: 14; color: chip.on ? Theme.onColor : Theme.ink }
    }
    component Stepper: Row {
        id: stepper
        property string text
        property string shown
        signal less()
        signal more()
        spacing: 6
        Label { width: 120; anchors.verticalCenter: parent.verticalCenter; text: stepper.text; color: Theme.soft }
        GlyphButton { glyph: "minus"; label: "Earlier"; onClicked: { stepper.less(); Sound.play("tap"); } }
        Label { width: 130; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignHCenter; text: stepper.shown; font.pixelSize: 17 }
        GlyphButton { glyph: "plus"; label: "Later"; onClicked: { stepper.more(); Sound.play("tap"); } }
    }

    Rectangle {
        id: sheet
        anchors.fill: parent
        visible: false
        color: Qt.rgba(0, 0, 0, 0.35)
        z: 30
        property string uid
        property bool allDay
        property int days: 1
        property int start
        property int end
        property string repeat
        property int hue
        property int yy
        property int mm
        property int dd
        function open() { visible = true; Sound.play("open"); Qt.callLater(title.take); }
        MouseArea { anchors.fill: parent; onClicked: { sheet.visible = false; Sound.play("close"); } }
        Rectangle {
            anchors.centerIn: parent
            width: 520
            height: form.height + 48
            radius: Theme.rLarge
            color: Theme.card
            MouseArea { anchors.fill: parent }
            Column {
                id: form
                x: 24; y: 24
                width: parent.width - 48
                spacing: 14
                Label {
                    text: (sheet.uid ? "Change it" : "Add something") + ", " + win.loc.toString(new Date(sheet.yy, sheet.mm - 1, sheet.dd), "dddd, MMMM d")
                    width: parent.width; wrapMode: Text.Wrap
                    font.pixelSize: 19; font.weight: Font.Black
                }
                FieldBox { id: title; width: parent.width; color: Theme.well; maximumLength: 120; hint: "What is it?"; onAccepted: win.keep() }
                SwitchRow { width: parent.width; text: "All day"; on: sheet.allDay; onToggled: v => sheet.allDay = v }
                Stepper {
                    visible: !sheet.allDay
                    text: "Starts"
                    shown: win.clock(sheet.start)
                    onLess: { sheet.start = Math.max(0, sheet.start - 15); }
                    onMore: { const len = sheet.end - sheet.start; sheet.start = Math.min(1425, sheet.start + 15); sheet.end = Math.min(1440, sheet.start + len); }
                }
                Stepper {
                    visible: !sheet.allDay
                    text: "Ends"
                    shown: sheet.end >= 1440 ? "Midnight" : win.clock(sheet.end)
                    onLess: sheet.end = Math.max(sheet.start + 15, sheet.end - 15)
                    onMore: sheet.end = Math.min(1440, sheet.end + 15)
                }
                Stepper {
                    visible: sheet.allDay
                    text: "Lasts"
                    shown: sheet.days === 1 ? "1 day" : sheet.days + " days"
                    onLess: sheet.days = Math.max(1, sheet.days - 1)
                    onMore: sheet.days = Math.min(60, sheet.days + 1)
                }
                Flow {
                    width: parent.width
                    spacing: 8
                    Label { height: 38; verticalAlignment: Text.AlignVCenter; text: "Happens again"; color: Theme.soft; width: 120 }
                    Repeater {
                        model: win.repeats
                        Chip { required property var modelData; text: modelData[1]; on: sheet.repeat === modelData[0]; onClicked: { sheet.repeat = modelData[0]; Sound.play("tap"); } }
                    }
                }
                Row {
                    spacing: 8
                    Label { height: 38; verticalAlignment: Text.AlignVCenter; text: "Color"; color: Theme.soft; width: 120 }
                    Repeater {
                        model: win.colors
                        Press {
                            id: swatch
                            required property string modelData
                            required property int index
                            width: 38; height: 38
                            Accessible.name: "Color " + (index + 1)
                            onClicked: { sheet.hue = index; Sound.play("tap"); }
                            Rectangle {
                                anchors.centerIn: parent
                                width: sheet.hue === swatch.index ? 36 : 28; height: width; radius: width / 2
                                color: swatch.modelData
                                border.width: sheet.hue === swatch.index ? 4 : 0
                                border.color: Theme.ink
                            }
                        }
                    }
                }
                FieldBox { id: notes; width: parent.width; color: Theme.well; maximumLength: 2000; hint: "Notes, if you want"; onAccepted: win.keep() }
                Item { width: 1; height: 4 }
                Item {
                    width: parent.width
                    height: 46
                    PillButton { visible: sheet.uid !== ""; glyph: "trash"; text: "Remove"; face: Theme.stop; onClicked: win.drop(sheet.uid) }
                    Row {
                        anchors.right: parent.right
                        spacing: 10
                        PillButton { text: "Cancel"; onClicked: { sheet.visible = false; Sound.play("close"); } }
                        PillButton { text: "Save"; strong: true; onClicked: win.keep() }
                    }
                }
            }
        }
    }

    FileSheet {
        id: files
        endings: ["ics"]
        onPicked: path => {
            if (!saving) { win.bringIn(path); return; }
            const wrong = Events.exportTo(path);
            if (wrong) { Sound.play("oops"); toast.say(wrong); } else { Sound.play("tap"); toast.say("Saved a copy"); }
        }
    }

    Toast { id: toast }
}
