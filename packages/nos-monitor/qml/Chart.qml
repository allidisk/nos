import QtQuick
import Nos.Core

// The last minute, as a filled line. values are 0 to 1 unless ceiling is given; a second line (more) shares the scale.
Item {
    id: c
    property var values: []
    property var more: []
    property real ceiling: 1            // 0 means: fit to the highest value
    property color color: Theme.a
    property color moreColor: Theme.b
    readonly property real peak: ceiling > 0 ? ceiling : Math.max(1, ...values, ...more) * 1.15
    implicitHeight: 90
    onValuesChanged: canvas.requestPaint()
    onMoreChanged: canvas.requestPaint()
    Rectangle { anchors.fill: parent; radius: Theme.rSmall; color: Theme.well }
    Canvas {
        id: canvas
        anchors.fill: parent
        anchors.margins: 2
        onPaint: {
            const g = getContext("2d");
            g.reset();
            const draw = (list, colour) => {
                if (!list || list.length < 2) return;
                const n = 60, step = width / (n - 1), y = v => height - Math.min(1, v / c.peak) * (height - 4) - 2;
                const x0 = width - (list.length - 1) * step;
                g.beginPath();
                g.moveTo(x0, height);
                for (let i = 0; i < list.length; i++) g.lineTo(x0 + i * step, y(list[i]));
                g.lineTo(width, height);
                g.closePath();
                g.globalAlpha = 0.28;
                g.fillStyle = colour;
                g.fill();
                g.beginPath();
                for (let i = 0; i < list.length; i++) (i ? g.lineTo : g.moveTo).call(g, x0 + i * step, y(list[i]));
                g.globalAlpha = 1;
                g.lineWidth = 2.5;
                g.lineJoin = "round";
                g.strokeStyle = colour;
                g.stroke();
            };
            draw(c.values, c.color);
            draw(c.more, c.moreColor);
        }
    }
}
