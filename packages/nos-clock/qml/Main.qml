import QtQuick
import Nos.Core
import Clocks

Window {
    id: win
    required property string appName
    required property string startPage
    width: 1000
    height: 660
    minimumWidth: 760
    minimumHeight: 560
    visible: true
    color: Theme.bg
    title: appName
    property string view: "alarms"
    readonly property var pages: ({ alarms: alarms, timer: timers, stopwatch: watch, world: world })
    readonly property var page: pages[view]
    // One beat for everything on screen that shows the time.
    property date now: new Date()
    Timer { interval: 1000 - (win.now.getTime() % 1000) + 5; running: win.visible; repeat: true; onTriggered: win.now = new Date() }

    function go(to) { if (!pages[to]) return; view = to; page.take(); }
    Component.onCompleted: { if (startPage) go(startPage); else page.take(); World.checkSound(); }
    onActiveChanged: if (active) World.checkSound()
    Connections {
        target: Door
        function onAsked(to) { if (to) win.go(to); if (win.visibility === Window.Minimized) win.showNormal(); win.raise(); win.requestActivate(); }
    }
    Connections { target: Chime; function onRefused() { Sound.play("oops"); toast.say("That did not work."); } }
    Shortcut { sequences: ["Ctrl+1"]; onActivated: win.go("alarms") }
    Shortcut { sequences: ["Ctrl+2"]; onActivated: win.go("timer") }
    Shortcut { sequences: ["Ctrl+3"]; onActivated: win.go("stopwatch") }
    Shortcut { sequences: ["Ctrl+4"]; onActivated: win.go("world") }

    Rectangle {
        id: side
        width: 208
        height: parent.height
        color: Theme.card
        component Tab: Press {
            id: tab
            property string text
            property string glyph
            property color tile
            property string to
            readonly property bool here: win.view === to
            width: 184
            height: 46
            lift: 1
            Accessible.name: text
            onClicked: { win.go(to); Sound.play("tap"); }
            Rectangle {
                anchors.fill: parent
                radius: Theme.r
                color: tab.here ? Theme.a : tab.hovered ? Theme.well : "transparent"
                Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 9; color: tab.tile; Glyph { anchors.centerIn: parent; width: 17; height: 17; name: tab.glyph } }
                Label { x: 48; anchors.verticalCenter: parent.verticalCenter; text: tab.text; color: tab.here ? Theme.onColor : Theme.ink }
            }
        }
        Column {
            x: 12
            y: 12
            spacing: 4
            Tab { text: "Alarms"; glyph: "bell"; tile: "#ffd25e"; to: "alarms" }
            Tab { text: "Timer"; glyph: "timer"; tile: "#ffa9bd"; to: "timer" }
            Tab { text: "Stopwatch"; glyph: "watch"; tile: "#b9e28a"; to: "stopwatch" }
            Tab { text: "World"; glyph: "globe"; tile: "#a9c8ff"; to: "world" }
        }
        Dial {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 64 }
            width: 132
            height: 132
            face: Theme.well
            hour: win.now.getHours()
            minute: win.now.getMinutes()
            second: win.now.getSeconds()
        }
        Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 } text: win.now.toLocaleDateString(Qt.locale(), "dddd, MMMM d"); color: Theme.soft; font.pixelSize: 14 }
    }
    Item {
        anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
        Alarms { id: alarms; anchors.fill: parent; visible: win.view === "alarms"; now: win.now; onSaid: t => toast.say(t) }
        Timers { id: timers; anchors.fill: parent; visible: win.view === "timer"; onSaid: t => toast.say(t) }
        Stopwatch { id: watch; anchors.fill: parent; visible: win.view === "stopwatch" }
        WorldPage { id: world; anchors.fill: parent; visible: win.view === "world"; now: win.now; onSaid: t => toast.say(t) }
        Rectangle {
            anchors.fill: parent
            visible: !Chime.ready && win.view !== "world" && slow.done
            color: Theme.bg
            Label { anchors.centerIn: parent; text: "The clock is not answering."; color: Theme.soft; font.pixelSize: 18 }
        }
        Timer { id: slow; property bool done: false; interval: 3000; running: true; onTriggered: done = true }
    }
    Toast { id: toast }
}
