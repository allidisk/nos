import QtQuick
import Nos.Core
import Busy

Window {
    id: win
    required property string appName
    width: 1040
    height: 680
    minimumWidth: 820
    minimumHeight: 560
    visible: true
    color: Theme.bg
    title: appName

    readonly property var loc: Qt.locale()
    property date today: new Date()
    Timer { interval: 60000; repeat: true; running: true; onTriggered: win.today = new Date() }

    property int weekOffset: 0          // 0 is this week, -1 the one before
    property int chosen: -1             // which day of the week is shown on the right; -1 picks one
    onWeekOffsetChanged: chosen = -1

    readonly property date weekStart: {
        const back = (today.getDay() - loc.firstDayOfWeek + 7) % 7;
        return new Date(today.getFullYear(), today.getMonth(), today.getDate() - back + 7 * weekOffset);
    }
    function pad(n) { return n < 10 ? "0" + n : "" + n; }
    function key(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()); }
    function same(a, b) { return key(a) === key(b); }
    function sum(apps) { let s = 0; for (const k in apps) s += apps[k]; return s; }
    readonly property var week: {
        const out = [];
        for (let i = 0; i < 7; i++) {
            const d = new Date(weekStart.getFullYear(), weekStart.getMonth(), weekStart.getDate() + i);
            const rec = Diary.days[key(d)] ?? {};
            out.push({ date: d, apps: rec.apps ?? {}, hours: rec.hours ?? [], secs: sum(rec.apps ?? {}), later: d > today && !same(d, today) });
        }
        return out;
    }
    readonly property int total: week.reduce((s, d) => s + d.secs, 0)
    readonly property int most: Math.max(1, ...week.map(d => d.secs))
    readonly property int big: total ? week.findIndex(d => d.secs === most) : -1
    readonly property int todayIndex: week.findIndex(d => same(d.date, today))
    readonly property int shown: chosen >= 0 ? chosen : todayIndex >= 0 ? todayIndex : Math.max(0, big)
    readonly property var day: week[shown]
    readonly property string topApp: {
        const all = {};
        for (const d of week) for (const k in d.apps) all[k] = (all[k] ?? 0) + d.apps[k];
        let best = "", n = 0;
        for (const k in all) if (all[k] > n) { best = k; n = all[k]; }
        return best;
    }
    function spoken(s) {
        const m = Math.round(s / 60);
        if (m < 1) return "less than a minute";
        if (m < 60) return m + (m === 1 ? " minute" : " minutes");
        const h = Math.floor(m / 60), r = m % 60;
        return h + (h === 1 ? " hour" : " hours") + (r ? " " + r + (r === 1 ? " minute" : " minutes") : "");
    }
    function brief(s) {
        const m = Math.round(s / 60);
        if (m < 60) return m + "m";
        return (m / 60).toFixed(m < 600 ? 1 : 0).replace(/\.0$/, "") + "h";
    }
    function dayName(d) { return loc.dayName(d.getDay(), Locale.LongFormat); }
    function nearby(d) {
        const n = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(today.getFullYear(), today.getMonth(), today.getDate())) / 86400000);
        return n === 0 ? "Today" : n === -1 ? "Yesterday" : dayName(d);
    }
    readonly property bool twelveHour: loc.toString(new Date(2000, 0, 1, 13, 0), loc.timeFormat(Locale.ShortFormat)).indexOf("13") < 0
    function hourName(h) { return twelveHour ? ((h % 12 || 12) + (h < 12 ? " AM" : " PM")) : pad(h) + ":00"; }

    Shortcut { sequence: "Left"; enabled: !ask.visible; onActivated: { if (win.weekOffset > -57) { win.weekOffset--; Sound.play("tap"); } } }
    Shortcut { sequence: "Right"; enabled: !ask.visible; onActivated: { if (win.weekOffset < 0) { win.weekOffset++; Sound.play("tap"); } } }
    Shortcut { sequence: "Escape"; enabled: ask.visible; onActivated: { ask.visible = false; Sound.play("close"); } }

    // ---------- top
    Rectangle {
        id: top
        width: parent.width
        height: 62
        color: Theme.card
        Row {
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 8
            Rectangle { width: 40; height: 40; radius: 13; color: "#f7b2e0"; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "activity" } }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: 300
                text: win.weekOffset === 0 ? "This week" : win.weekOffset === -1 ? "Last week"
                    : win.loc.toString(win.weekStart, "MMMM d") + " to " + win.loc.toString(new Date(win.weekStart.getFullYear(), win.weekStart.getMonth(), win.weekStart.getDate() + 6), "MMMM d")
                font.pixelSize: 22
                font.weight: Font.Black
            }
        }
        Row {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 8
            GlyphButton { glyph: "back"; label: "Week before"; enabled: win.weekOffset > -57; opacity: enabled ? 1 : 0.4; onClicked: { win.weekOffset--; Sound.play("tap"); } }
            GlyphButton { glyph: "forward"; label: "Week after"; enabled: win.weekOffset < 0; opacity: enabled ? 1 : 0.4; onClicked: { win.weekOffset++; Sound.play("tap"); } }
            PillButton { text: "This week"; enabled: win.weekOffset !== 0; opacity: enabled ? 1 : 0.5; onClicked: { win.weekOffset = 0; Sound.play("tap"); } }
        }
    }

    // ---------- the week
    Rectangle {
        id: weekCard
        anchors { top: top.bottom; bottom: parent.bottom; left: parent.left; right: side.left; margins: 14 }
        radius: Theme.rLarge
        color: Theme.card
        Column {
            id: head
            x: 28; y: 26
            width: parent.width - 56
            spacing: 6
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                font.pixelSize: 26
                font.weight: Font.Black
                text: win.total === 0 ? (win.weekOffset === 0 ? "Nothing yet this week" : "Nothing that week")
                    : win.big === win.todayIndex ? "Today is your big day"
                    : win.dayName(win.week[win.big].date) + " was your big day"
            }
            Label {
                width: parent.width
                wrapMode: Text.Wrap
                color: Theme.soft
                text: !Settings.tracking ? "Activity isn't keeping track right now. Turn it back on to see more."
                    : win.total === 0 ? "Activity counts the minutes an app is in front while you're at the computer."
                    : win.spoken(win.total) + (win.weekOffset === 0 ? " this week" : " that week") + ", mostly in " + Diary.appName(win.topApp) + "."
            }
        }
        // The bars, one for each day.
        Row {
            id: bars
            anchors { top: head.bottom; topMargin: 24; left: head.left; right: head.right; bottom: when.top; bottomMargin: 28 }
            Repeater {
                model: 7
                Press {
                    id: col
                    required property int index
                    readonly property var d: win.week[index]
                    readonly property bool isBig: index === win.big
                    readonly property bool isShown: index === win.shown
                    width: bars.width / 7
                    height: bars.height
                    lift: 1
                    enabled: !d.later
                    Accessible.name: win.dayName(d.date) + ", " + win.spoken(d.secs)
                    onClicked: { win.chosen = index; Sound.play("tap"); }
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.r
                        color: col.isShown ? Theme.well : col.hovered ? Qt.rgba(0.5, 0.5, 0.5, 0.05) : "transparent"
                    }
                    Label {
                        id: amount
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: bar.top; bottomMargin: 6 }
                        visible: col.d.secs > 0
                        text: win.brief(col.d.secs)
                        font.pixelSize: 14
                        color: col.isBig ? Theme.ink : Theme.soft
                    }
                    Rectangle {
                        id: bar
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: name.top; bottomMargin: 10 }
                        width: Math.min(46, parent.width - 24)
                        readonly property real room: parent.height - name.height - 64
                        height: col.d.secs > 0 ? Math.max(width, room * col.d.secs / win.most) : 8
                        radius: Math.min(14, width / 2)
                        color: col.isBig ? Theme.a : col.d.later ? "transparent" : Theme.line
                        border.width: col.d.later ? 2 : 0
                        border.color: Theme.line
                        Behavior on height { NumberAnimation { duration: Theme.med; easing.type: Theme.spring } }
                    }
                    Label {
                        id: name
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 }
                        text: win.loc.dayName(col.d.date.getDay(), Locale.ShortFormat)
                        font.pixelSize: 15
                        font.weight: col.isShown ? Font.Black : Font.Bold
                        color: col.d.later ? Theme.line : Theme.ink
                    }
                }
            }
        }
        // When in the day, for the day on the right.
        Column {
            id: when
            anchors { left: head.left; right: head.right; bottom: parent.bottom; bottomMargin: 24 }
            spacing: 8
            readonly property var hours: win.day.hours
            readonly property int peak: Math.max(1, ...(hours.length ? hours : [0]))
            Label { text: "Hour by hour"; color: Theme.soft; font.pixelSize: 14 }
            Row {
                id: strip
                width: parent.width
                height: 54
                Repeater {
                    model: 24
                    Item {
                        required property int index
                        width: strip.width / 24
                        height: strip.height
                        Rectangle {
                            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                            width: Math.max(4, parent.width - 5)
                            readonly property int secs: when.hours[index] ?? 0
                            height: secs > 0 ? Math.max(6, parent.height * secs / when.peak) : 4
                            radius: 3
                            color: secs > 0 ? Theme.b : Theme.well
                            Behavior on height { NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
                        }
                    }
                }
            }
            Item {
                width: parent.width
                height: 18
                Repeater {
                    model: [0, 6, 12, 18]
                    Label {
                        required property int modelData
                        x: strip.width / 24 * modelData
                        text: win.hourName(modelData)
                        color: Theme.soft
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    // ---------- the day, app by app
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
            Label { text: win.loc.toString(win.day.date, "MMMM d"); color: Theme.soft; font.pixelSize: 14 }
            Label { text: win.nearby(win.day.date); font.pixelSize: 22; font.weight: Font.Black }
            Label { text: win.day.secs ? win.spoken(win.day.secs) : ""; visible: text !== ""; color: Theme.soft }
        }
        ListView {
            id: list
            anchors { top: dayHead.bottom; topMargin: 14; left: parent.left; right: parent.right; bottom: keep.top; bottomMargin: 8; leftMargin: 12; rightMargin: 12 }
            clip: true
            spacing: 6
            model: Object.keys(win.day.apps).sort((a, b) => win.day.apps[b] - win.day.apps[a])
            readonly property int most: count ? win.day.apps[model[0]] : 1
            delegate: Item {
                id: row
                required property string modelData
                readonly property int secs: win.day.apps[modelData]
                readonly property string icon: Settings.iconFile(Diary.appIcon(modelData))
                width: list.width
                height: 58
                Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.bg }
                Rectangle {
                    id: tile
                    x: 10; anchors.verticalCenter: parent.verticalCenter
                    width: 38; height: 38; radius: 12
                    color: row.icon ? "transparent" : Theme.tiles[Math.abs(row.modelData.split("").reduce((h, c) => (h * 31 + c.charCodeAt(0)) | 0, 0)) % Theme.tiles.length]
                    Image { anchors.fill: parent; visible: row.icon !== ""; source: row.icon; sourceSize: Qt.size(76, 76) }
                    Label { anchors.centerIn: parent; visible: row.icon === ""; text: Diary.appName(row.modelData).charAt(0).toUpperCase(); color: Theme.onColor }
                }
                Column {
                    anchors { left: tile.right; leftMargin: 12; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 5
                    Item {
                        width: parent.width
                        height: appLabel.height
                        Label { id: appLabel; width: parent.width - spent.width - 8; elide: Text.ElideRight; text: Diary.appName(row.modelData); font.pixelSize: 15 }
                        Label { id: spent; anchors.right: parent.right; text: win.brief(row.secs); color: Theme.soft; font.pixelSize: 14 }
                    }
                    Rectangle {
                        width: parent.width; height: 6; radius: 3; color: Theme.well
                        Rectangle { width: Math.max(6, parent.width * row.secs / list.most); height: 6; radius: 3; color: Theme.a }
                    }
                }
            }
            Label {
                visible: list.count === 0
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 30 }
                width: parent.width - 40
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: win.day.later ? "That hasn't happened yet." : "Nothing on this day."
                color: Theme.soft
            }
        }
        Column {
            id: keep
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
            spacing: 6
            SwitchRow {
                width: parent.width
                text: "Keep track"
                hint: "Stays on this computer. Nothing is sent anywhere."
                on: Settings.tracking
                onToggled: v => Settings.tracking = v
            }
            PillButton {
                anchors.horizontalCenter: parent.horizontalCenter
                glyph: "trash"
                text: "Forget all of it"
                enabled: Object.keys(Diary.days).length > 0
                opacity: enabled ? 1 : 0.5
                onClicked: { ask.visible = true; Sound.play("open"); }
            }
        }
    }

    // ---------- forget?
    Rectangle {
        id: ask
        anchors.fill: parent
        visible: false
        color: Qt.rgba(0, 0, 0, 0.35)
        z: 30
        MouseArea { anchors.fill: parent; onClicked: { ask.visible = false; Sound.play("close"); } }
        Rectangle {
            anchors.centerIn: parent
            width: 440
            height: inner.height + 56
            radius: Theme.r * 2
            color: Theme.card
            MouseArea { anchors.fill: parent }
            Column {
                id: inner
                anchors.centerIn: parent
                width: parent.width - 56
                spacing: 18
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Forget everything?"; font.pixelSize: 20; font.weight: Font.Black }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: "Every day Activity has kept is cleared, and can't be brought back."; color: Theme.soft }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    PillButton { text: "Forget it"; face: Theme.stop; onClicked: { Diary.forget(); ask.visible = false; Sound.play("close"); } }
                    PillButton { text: "Cancel"; onClicked: { ask.visible = false; Sound.play("close"); } }
                }
            }
        }
    }
}
