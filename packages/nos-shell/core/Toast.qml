import QtQuick
import Nos.Core

// A short message at the bottom of a window, with at most one thing to press.
Rectangle {
    id: t
    property string text
    property string button
    property var run
    property bool show: false
    property int lift: 26
    function say(words, label, action) {
        text = words;
        button = label ?? "";
        run = action ?? null;
        hide.interval = button ? 9000 : 3600;
        show = true;
        hide.restart();
    }
    anchors { horizontalCenter: parent?.horizontalCenter; bottom: parent?.bottom; bottomMargin: lift }
    width: row.width + 40
    height: 52
    radius: 26
    color: Theme.dark ? "#f3f4f6" : "#26282e"
    z: 45
    visible: opacity > 0
    opacity: show ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    Timer { id: hide; onTriggered: t.show = false }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 14
        Label { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, Math.max(120, (t.parent?.width ?? 600) - 220)); text: t.text; color: Theme.dark ? "#26282e" : "#ffffff" }
        Press {
            visible: t.button !== ""
            width: word.implicitWidth + 28
            height: 36
            ringRadius: 18
            Accessible.name: t.button
            onClicked: { t.show = false; if (t.run) t.run(); }
            Rectangle { anchors.fill: parent; radius: 18; color: Theme.a; Label { id: word; anchors.centerIn: parent; text: t.button; color: Theme.onColor } }
        }
    }
}
