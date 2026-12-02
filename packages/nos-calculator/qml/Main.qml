import QtQuick
import Nos.Core
import Sums

Window {
    id: win
    required property string appName
    width: 720
    height: 640
    minimumWidth: 400
    minimumHeight: 560
    visible: true
    color: Theme.bg
    title: appName
    property string view: "sums"
    readonly property var page: view === "sums" ? pad : view === "convert" ? conv : bases
    function go(v) { view = v; Desk.setSetting("view", v); page.take(); }
    Component.onCompleted: { const v = String(Desk.setting("view", "sums")); if (["sums", "convert", "bases"].includes(v)) view = v; page.take(); }
    Connections { target: Door; function onAsked() { if (win.visibility === Window.Minimized) win.showNormal(); win.raise(); win.requestActivate(); } }
    Shortcut { sequence: "Ctrl+1"; onActivated: win.go("sums") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.go("convert") }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.go("bases") }
    Row {
        id: tabs
        x: 14
        y: 14
        spacing: 8
        Repeater {
            model: [["sums", "Calculate", "calc"], ["convert", "Convert", "shuffle"], ["bases", "Number bases", "code"]]
            Press {
                id: tab
                required property var modelData
                readonly property bool here: win.view === modelData[0]
                width: label.implicitWidth + 58
                height: 44
                activeFocusOnTab: false
                Accessible.name: modelData[1]
                onClicked: { win.go(modelData[0]); Sound.play("tap"); }
                Rectangle { anchors.fill: parent; radius: Theme.r; color: tab.here ? Theme.a : Theme.card }
                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: tab.modelData[2]; color: tab.here ? Theme.onColor : Theme.ink }
                Label { id: label; x: 42; anchors.verticalCenter: parent.verticalCenter; text: tab.modelData[1]; color: tab.here ? Theme.onColor : Theme.ink }
            }
        }
    }
    Item {
        anchors { fill: parent; topMargin: 70 }
        Pad { id: pad; anchors.fill: parent; visible: win.view === "sums"; onSaid: t => toast.say(t) }
        Convert { id: conv; anchors.fill: parent; visible: win.view === "convert"; onSaid: t => toast.say(t) }
        Bases { id: bases; anchors.fill: parent; visible: win.view === "bases"; onSaid: t => toast.say(t) }
    }
    Toast { id: toast }
}
