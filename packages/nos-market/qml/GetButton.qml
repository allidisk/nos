import QtQuick
import Nos.Core
import Market

// Get, wait, or open. One button that always says what it will do.
Press {
    id: b
    property string app
    property string ref
    property bool big: false
    readonly property var job: Flatpak.jobs[app] ?? null
    readonly property bool have: Flatpak.installed[app] !== undefined
    readonly property bool update: have && Flatpak.updates.includes(app)
    readonly property int pct: job ? Math.max(0, job.percent) : 0
    readonly property string words: job ? (job.stopping ? "Stopping" : job.percent < 0 ? "Waiting" : job.action === "remove" ? "Removing" : pct + "%") : update ? "Update" : have ? "Open" : "Get"
    width: big ? 150 : 96
    height: big ? 50 : 40
    Accessible.name: words
    onClicked: {
        if (job && job.stopping) return;
        if (job) { Flatpak.cancel(ref || Flatpak.installed[app]?.ref); Sound.play("close"); }
        else if (update) { Flatpak.update(Flatpak.installed[app].ref); Sound.play("tap"); }
        else if (have) { Flatpak.open(app); Sound.play("open"); }
        else { Flatpak.install(ref); Sound.play("tap"); }
    }
    Rectangle {
        anchors.fill: parent
        radius: Theme.r
        clip: true
        color: b.job ? Theme.line : b.have && !b.update ? Theme.well : Theme.a
        border.width: b.have && !b.update && !b.job ? 2 : 0
        border.color: Theme.line
        Rectangle { visible: b.job !== null && b.job.percent >= 0; radius: Theme.r; height: parent.height; width: Math.max(28, parent.width * b.pct / 100); color: Theme.a; Behavior on width { NumberAnimation { duration: Theme.med } } }
        Label { anchors.centerIn: parent; text: b.job && b.hovered && !b.job.stopping ? "Stop" : b.words; font.pixelSize: b.big ? 17 : 15; font.weight: Font.ExtraBold; color: b.have && !b.update && !b.job ? Theme.ink : Theme.onColor }
    }
}
