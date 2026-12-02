import QtQuick
import QMLTermWidget
import Nos.Core
import Tinker

// One terminal. The core does the terminal work; this adds the mouse, the scroll mark and our colors.
Item {
    id: t
    property bool first: false        // the first tab runs what was asked for on the command line
    property string startIn: Helper.folder
    property int fontSize: 12
    // The terminal core does not announce these, so look now and then.
    property bool busy: false
    property string running: ""
    property string folder: startIn
    function look() { busy = session.hasActiveProcess; running = session.foregroundProcessName; folder = session.currentDir || startIn; }
    Timer { interval: 700; repeat: true; running: t.Window.window?.active ?? false; onTriggered: t.look() }
    readonly property string title: {
        if (busy && running) return running;
        const f = folder.replace(/\/+$/, "");
        return f.split("/").pop() || "/";
    }
    signal ended()
    signal menuWanted(real x, real y)

    function take() { term.forceActiveFocus(); }
    function copy() { term.copyClipboard(); Sound.play("tap"); }
    function paste() { term.pasteClipboard(); }
    function clear() { session.clearScreen(); }
    function type(text) { session.sendText(text); }

    Rectangle { anchors.fill: parent; color: Theme.dark ? "#1d1f24" : "#ffffff" }
    QMLTermWidget {
        id: term
        anchors { fill: parent; leftMargin: 14; topMargin: 10; rightMargin: 10; bottomMargin: 8 }
        font { family: "JetBrains Mono"; pointSize: t.fontSize }
        colorScheme: Theme.dark ? "NosDark" : "NosLight"
        fullCursorHeight: true
        blinkingCursor: true
        antialiasText: true
        session: QMLTermSession {
            id: session
            initialWorkingDirectory: t.startIn
            shellProgram: t.first && Helper.program ? Helper.program : Helper.shell
            shellProgramArgs: t.first && Helper.program ? Helper.arguments : []
            onFinished: t.ended()
        }
        Component.onCompleted: { session.startShellProgram(); if (t.visible) forceActiveFocus(); }
    }
    MouseArea {
        anchors.fill: term
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.IBeamCursor
        // Programs that use the mouse get it; holding Shift always selects.
        readonly property bool theirs: term.terminalUsesMouse
        onPressed: m => {
            t.take();
            if (m.button === Qt.RightButton && (!theirs || m.modifiers & Qt.ShiftModifier)) { const p = mapToItem(null, m.x, m.y); t.menuWanted(p.x, p.y); return; }
            term.simulateMousePress(m.x, m.y, m.button, m.buttons, m.modifiers);
        }
        onReleased: m => { if (m.button !== Qt.RightButton || theirs) term.simulateMouseRelease(m.x, m.y, m.button, m.buttons, m.modifiers); }
        onPositionChanged: m => term.simulateMouseMove(m.x, m.y, m.button, m.buttons, m.modifiers)
        onDoubleClicked: m => term.simulateMouseDoubleClick(m.x, m.y, m.button, m.buttons, m.modifiers)
        onWheel: w => {
            if (w.modifiers & Qt.ControlModifier) { t.zoomed(w.angleDelta.y > 0 ? 1 : -1); return; }
            term.simulateWheel(w.x, w.y, w.buttons, w.modifiers, w.angleDelta);
        }
    }
    signal zoomed(int by)
    Rectangle {
        readonly property int total: term.lines + term.scrollbarMaximum
        visible: term.scrollbarMaximum > 0
        anchors { right: parent.right; rightMargin: 4 }
        y: 8 + (term.height - 16) * term.scrollbarCurrentValue / Math.max(1, total)
        height: Math.max(24, (term.height - 16) * term.lines / Math.max(1, total))
        width: 5
        radius: 3
        color: Theme.line
    }
}
