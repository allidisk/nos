import QtQuick
import Nos.Core
import Sounds

// What is playing, large: the visuals, what comes next, and the toys.
Item {
    id: page
    property string tab: "toys"
    property string visual: String(Music.setting("visual", "blocks"))
    readonly property var engine: Music.engine
    readonly property var now: Music.now
    signal closed()
    function take() { forceActiveFocus(); }
    onVisualChanged: Music.setSetting("visual", visual)
    onVisibleChanged: engine.watching = visible && page.Window.window.visibility !== Window.Minimized
    Keys.onEscapePressed: closed()
    Keys.onLeftPressed: engine.seek(engine.position - 5)
    Keys.onRightPressed: engine.seek(engine.position + 5)

    Rectangle { anchors.fill: parent; color: Theme.bg }
    GlyphButton { x: 16; y: 14; glyph: "back"; label: "Back to the list"; onClicked: page.closed() }
    Label { x: 74; y: 14; width: panel.x - 250; text: page.now.title ?? ""; font.pixelSize: 20; font.weight: Font.Black }
    Label { x: 74; y: 40; width: panel.x - 250; text: [page.now.artist, page.now.album].filter(t => t).join(", "); color: Theme.soft }
    Row {
        anchors { right: panel.left; rightMargin: 16 }
        y: 14
        spacing: 6
        Repeater {
            model: [["blocks", "grid", "Blocks"], ["pond", "target", "Pond"], ["ribbon", "ribbon", "Ribbon"], ["hop", "up", "Hop"]]
            GlyphButton { required property var modelData; glyph: modelData[1]; label: modelData[2]; on: page.visual === modelData[0]; onClicked: { page.visual = modelData[0]; Sound.play("tap"); } }
        }
    }
    Visual {
        anchors { left: parent.left; right: panel.left; top: parent.top; bottom: parent.bottom; margins: 24; topMargin: 82 }
        kind: page.visual
        visible: page.visible
    }

    Rectangle {
        id: panel
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 14 }
        width: 316
        radius: Theme.rLarge
        color: Theme.card
        Row {
            id: tabs
            x: 14
            y: 14
            spacing: 8
            Repeater {
                model: [["toys", "Play with it"], ["next", "Up next"]]
                Press {
                    id: tb
                    required property var modelData
                    width: 140
                    height: 44
                    Accessible.name: modelData[1]
                    onClicked: { page.tab = modelData[0]; Sound.play("tap"); }
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: page.tab === tb.modelData[0] ? Theme.a : Theme.well; Label { anchors.centerIn: parent; text: tb.modelData[1]; color: page.tab === tb.modelData[0] ? Theme.onColor : Theme.ink } }
                }
            }
        }
        Flickable {
            visible: page.tab === "toys"
            anchors { left: parent.left; right: parent.right; top: tabs.bottom; topMargin: 14; bottom: foot.top; bottomMargin: 8 }
            contentHeight: toys.height + 10
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: toys
                x: 17
                width: 282
                spacing: 10
                component Dial: Column {
                    id: dial
                    property string text
                    property string shown
                    property real value       // 0 to 1
                    signal moved(real value)
                    width: 282
                    Item { width: parent.width; height: 24; Label { text: dial.text } Label { anchors.right: parent.right; text: dial.shown; color: Theme.soft; font.pixelSize: 13 } }
                    SlideBar { width: parent.width; name: dial.text; value: dial.value; step: 0.025; onMoved: v => dial.moved(Math.abs(v - 0.5) < 0.025 ? 0.5 : v) }
                }
                Dial {
                    text: "Speed"
                    shown: page.engine.speed === 1 ? "Normal" : page.engine.speed.toFixed(2) + "x"
                    value: 0.5 + Math.log2(page.engine.speed) / 2
                    onMoved: v => page.engine.speed = Math.pow(2, (v - 0.5) * 2)
                }
                Dial {
                    text: "Pitch"
                    shown: Math.abs(page.engine.pitch) < 0.05 ? "Normal" : (page.engine.pitch > 0 ? "+" : "") + page.engine.pitch.toFixed(0)
                    value: 0.5 + page.engine.pitch / 24
                    onMoved: v => page.engine.pitch = Math.round((v - 0.5) * 24)
                }
                Item {
                    width: 282
                    height: 34
                    Label { anchors.verticalCenter: parent.verticalCenter; text: "Flavor" }
                    Press {
                        anchors.right: parent.right
                        width: 130
                        height: 34
                        ringRadius: 12
                        Accessible.role: Accessible.CheckBox
                        Accessible.name: "Backwards"
                        Accessible.checked: page.engine.backwards
                        onClicked: { page.engine.backwards = !page.engine.backwards; Sound.play("tap"); }
                        Rectangle { anchors.fill: parent; radius: 12; color: page.engine.backwards ? Theme.a : Theme.well; Row { anchors.centerIn: parent; spacing: 8; Glyph { anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; name: "behind"; color: page.engine.backwards ? Theme.onColor : Theme.ink } Label { text: "Backwards"; font.pixelSize: 14; color: page.engine.backwards ? Theme.onColor : Theme.ink } } }
                    }
                }
                Grid {
                    columns: 3
                    spacing: 8
                    Repeater {
                        model: page.engine.flavors
                        Press {
                            id: fl
                            required property string modelData
                            required property int index
                            readonly property bool here: page.engine.flavor === index
                            width: 88
                            height: 56
                            Accessible.name: modelData
                            onClicked: { page.engine.flavor = index; Sound.play("tap"); }
                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.r
                                color: fl.here ? Theme.a : Theme.well
                                Glyph { anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 20; height: 20; name: ["note", "sound", "radio", "drop", "target", "robot", "ribbon", "grid", "restart"][fl.index]; color: fl.here ? Theme.onColor : Theme.ink }
                                Label { anchors.horizontalCenter: parent.horizontalCenter; y: 31; text: fl.modelData; font.pixelSize: 13; color: fl.here ? Theme.onColor : Theme.ink }
                            }
                        }
                    }
                }
            }
        }
        Row {
            id: foot
            visible: page.tab === "toys"
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
            spacing: 8
            PillButton { height: 44; text: "Plain"; enabled: !page.engine.plain; onClicked: { page.engine.calm(); Sound.play("close"); } }
            PillButton { height: 44; text: busy ? "Saving..." : "Keep as a sound"; strong: true; enabled: !page.engine.plain && !busy && page.now.path !== undefined; property bool busy: false; onClicked: { busy = true; Music.keepVersion(page.now.path); }
                Connections { target: Music; function onKept() { foot.children[1].busy = false; } } }
        }
        ListView {
            id: nextList
            visible: page.tab === "next"
            anchors { fill: parent; margins: 14; topMargin: 72 }
            clip: true
            spacing: 4
            model: visible ? Music.upNext : []
            boundsBehavior: Flickable.StopAtBounds
            delegate: Press {
                id: up
                required property var modelData
                required property int index
                width: nextList.width
                height: 56
                lift: 1
                Accessible.name: modelData.title
                onClicked: Music.jump(index)
                Rectangle { anchors.fill: parent; radius: Theme.r; color: up.hovered ? Theme.well : "transparent" }
                Cover { x: 6; anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; path: up.modelData.path; seed: up.modelData.album || up.modelData.path; sound: up.modelData.sound }
                Label { x: 60; y: 9; width: parent.width - 68; text: up.modelData.title }
                Label { x: 60; y: 30; width: parent.width - 68; text: up.modelData.artist; color: Theme.soft; font.pixelSize: 13 }
            }
        }
        Label { visible: page.tab === "next" && Music.upNext.length === 0; anchors.centerIn: parent; text: "Nothing after this one."; color: Theme.soft }
    }
}
