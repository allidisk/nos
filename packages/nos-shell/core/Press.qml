import QtQuick
import Nos.Core

// Anything you can press: mouse, touch, keyboard, with the bounce, the ring and the click sound.
Item {
    id: press
    property alias hovered: mouse.containsMouse
    property alias acceptedButtons: mouse.acceptedButtons
    property real lift: 1.04
    property int ringRadius: Theme.r
    property bool ring: true
    property bool quiet: false
    default property alias content: box.data
    signal clicked(int button)
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.onPressAction: press.clicked(Qt.LeftButton)

    Keys.onReturnPressed: press.clicked(Qt.LeftButton)
    Keys.onEnterPressed: press.clicked(Qt.LeftButton)
    Keys.onSpacePressed: press.clicked(Qt.LeftButton)
    // Arrow keys (and a controller's d-pad) move to the next or previous one, unless arrows is turned off.
    property bool arrows: true
    Keys.onUpPressed: e => step(e, false)
    Keys.onLeftPressed: e => step(e, false)
    Keys.onDownPressed: e => step(e, true)
    Keys.onRightPressed: e => step(e, true)
    function step(e, forward) {
        const next = arrows ? nextItemInFocusChain(forward) : null;
        if (next && next !== press) next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason);
        else e.accepted = false;
    }
    // Moved to by keys or a controller: scroll it into view.
    onActiveFocusChanged: if (activeFocus) Qt.callLater(reveal)
    function reveal() {
        for (let p = parent; p; p = p.parent) {
            if (p.contentY === undefined || p.contentHeight === undefined || !p.contentItem) continue;
            const top = press.mapToItem(p.contentItem, 0, 0).y, gap = 24;
            if (top - gap < p.contentY) p.contentY = Math.max(0, top - gap);
            else if (top + press.height + gap > p.contentY + p.height)
                p.contentY = Math.min(Math.max(0, p.contentHeight - p.height), top + press.height + gap - p.height);
            return;
        }
    }

    // Under the content on purpose: a button inside a clickable row must get its own clicks.
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: if (!press.quiet) Sound.play("tick")
        onClicked: e => press.clicked(e.button)
    }
    Item {
        id: box
        anchors.fill: parent
        scale: mouse.pressed ? 0.94 : (mouse.containsMouse || (press.activeFocus && press.ring) ? press.lift : 1)
        Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Theme.spring } }
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: -5
        scale: box.scale
        visible: press.ring && press.activeFocus
        color: "transparent"
        radius: press.ringRadius + 5
        border.width: 4
        border.color: Theme.a
        SequentialAnimation on border.color {
            running: press.ring && press.activeFocus && Theme.med > 0
            loops: Animation.Infinite
            ColorAnimation { to: Theme.b; duration: 900 }
            ColorAnimation { to: Theme.a; duration: 900 }
        }
    }
}
