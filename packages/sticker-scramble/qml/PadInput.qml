import QtQuick
import Nos.Pads

// Every controller nOS knows, read for Seats. Loaded on its own so the game still starts where Nos.Pads isn't there.
Item {
    Instantiator {
        model: Pads.pads.filter(p => !p.inPair)
        delegate: Tester {
            id: pad
            required property var modelData
            node: modelData.node
            readonly property string dev: "pad:" + modelData.node
            property bool flickX: false
            property bool flickY: false
            onMoved: {
                const s = state;
                const dead = v => Math.abs(v ?? 0) < 0.25 ? 0 : v;
                let x = dead(s.lx), y = dead(s.ly);
                if (s.left) x = -1; else if (s.right) x = 1;
                if (s.up) y = -1; else if (s.down) y = 1;
                Seats.stick(dev, x, y);
                Seats.report(dev, "a", !!s.south);
                Seats.report(dev, "b", !!s.east);
                Seats.report(dev, "start", !!s.start);
                // The D-pad, or the stick pushed most of the way, gives one press each time.
                Seats.report(dev, "left", x < -0.6);
                Seats.report(dev, "right", x > 0.6);
                Seats.report(dev, "up", y < -0.6);
                Seats.report(dev, "down", y > 0.6);
            }
        }
    }
}
