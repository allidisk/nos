import QtQuick
import Nos.Core
import Nos.Ulings

// What the desktop buddy does: stands above the dock, now and then strolls somewhere, waves, hops or spins.
// Tapping it makes it hop or wave. With Motion off in Settings it stands still.
Item {
    id: s
    property alias hit: body
    readonly property var me: Ulings.revision >= 0 && Ulings.me !== "" ? Ulings.get(Ulings.me) : null
    readonly property bool lively: Settings.motion
    visible: me !== null && me.id !== undefined

    property real facing: 0
    Behavior on facing { NumberAnimation { duration: 280; easing.type: Easing.InOutQuad } }

    Item {
        id: body
        width: 200; height: 240
        y: s.height - 92 - height          // feet just above the dock
        x: s.width - width - 320
        UlingView {
            id: view
            anchors.fill: parent
            uling: s.me ?? ({})
            still: !s.lively
            turnable: false
            tilt: -4
            turn: s.facing
        }
        TapHandler {
            onTapped: {
                stroll.stop();
                s.facing = 0;
                view.action = "";
                view.action = Math.random() < 0.5 ? "hop" : "wave";
                Sound.play("tap");
            }
        }
    }

    NumberAnimation {
        id: stroll
        target: body; property: "x"
        easing.type: Easing.InOutSine
        onFinished: { s.facing = 0; view.action = ""; }
    }
    // Keep the legs going for as long as it's walking somewhere.
    Connections { target: view.figure; function onActionDone() { if (stroll.running) view.action = "walk"; } }

    Timer {
        id: idle
        interval: 6000
        repeat: true
        running: s.visible && s.lively
        onTriggered: s.somethingToDo()
    }
    function somethingToDo() {
        idle.interval = 9000 + Math.random() * 16000;
        if (stroll.running || view.action !== "") return;
        const r = Math.random();
        if (r < 0.45) {
            // Somewhere along the bottom of the screen, not too near the edges.
            const lo = 140, hi = Math.max(lo, s.width - body.width - 140);
            let to = lo + Math.random() * (hi - lo);
            if (Math.abs(to - body.x) < 120) to = body.x > (lo + hi) / 2 ? body.x - 200 : body.x + 200;
            to = Math.max(lo, Math.min(hi, to));
            s.facing = to > body.x ? 70 : -70;
            stroll.to = to;
            stroll.duration = Math.abs(to - body.x) / 55 * 1000;
            view.action = "walk";
            stroll.start();
        } else if (r < 0.65) view.action = "wave";
        else if (r < 0.8) view.action = "hop";
        else if (r < 0.88) view.action = "spin";
        // otherwise: just stand there for a while
    }
    onLivelyChanged: if (!lively) { stroll.stop(); s.facing = 0; view.action = ""; }
}
