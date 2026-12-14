import QtQuick
import Nos.Core
import Market

// Download, wait, or play. The same as GetButton, for the games under nOS Native.
Press {
    id: b
    property string app
    property bool big: false
    readonly property var g: Native.games.find(x => x.id === app) ?? ({})
    readonly property var job: Native.jobs[app] ?? null
    readonly property bool have: g.installed ?? false
    readonly property bool update: g.update ?? false
    readonly property int pct: job ? Math.max(0, job.percent) : 0
    readonly property string words: job ? (job.stopping ? "Stopping" : job.percent < 0 ? "Waiting" : job.action === "remove" ? "Removing" : pct + "%") : update ? "Update" : have ? "Play" : "Download"
    width: big ? 150 : 112
    height: big ? 50 : 40
    Accessible.name: words + " " + (g.name ?? "")
    onClicked: {
        if (job && (job.stopping || job.action === "remove")) return;
        if (job) { Native.cancel(app); Sound.play("close"); }
        else if (have && !update) { Native.open(app); Sound.play("open"); }
        else { Native.run(have ? "update" : "install", app); Sound.play("tap"); }
    }
    Rectangle {
        anchors.fill: parent
        radius: Theme.r
        clip: true
        color: b.job ? Theme.line : b.have && !b.update ? Theme.well : Theme.a
        border.width: b.have && !b.update && !b.job ? 2 : 0
        border.color: Theme.line
        Rectangle { visible: b.job !== null && b.job.percent >= 0; radius: Theme.r; height: parent.height; width: Math.max(28, parent.width * b.pct / 100); color: Theme.a; Behavior on width { NumberAnimation { duration: Theme.med } } }
        Label { anchors.centerIn: parent; text: b.job && b.hovered && !b.job.stopping && b.job.action !== "remove" ? "Stop" : b.words; font.pixelSize: b.big ? 17 : 15; font.weight: Font.ExtraBold; color: b.have && !b.update && !b.job ? Theme.ink : Theme.onColor }
    }
}
