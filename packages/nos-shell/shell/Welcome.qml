import QtQuick
import Quickshell
import Quickshell.Wayland
import Nos.Core

// The first few moments with nOS. Shown once per person.
PanelWindow {
    id: w
    property int step: 0
    property bool leaving: false
    screen: Quickshell.screens[0] ?? null
    // Recovery is for repairs, not for making a computer yours.
    readonly property bool recovery: Quickshell.env("NOS_RECOVERY") === "1"
    visible: (!Settings.welcomed && !recovery) || leaving
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nos-welcome"
    WlrLayershell.keyboardFocus: visible && !leaving ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    function go(n) {
        if (n > 4) { leaving = true; Settings.welcomed = true; Sound.play("boot"); bye.start(); return; }
        step = Math.max(0, n);
        Sound.play("tap");
        rise.restart();
        Qt.callLater(() => { if (step === 2) { name.forceActiveFocus(); name.selectAll(); } else next.forceActiveFocus(); });
    }
    SequentialAnimation {
        id: bye
        ParallelAnimation {
            NumberAnimation { target: page; property: "opacity"; to: 0; duration: 350 }
            NumberAnimation { target: page; property: "scale"; to: 1.06; duration: 350 }
        }
        ScriptAction { script: w.leaving = false }
    }

    component Pick: Press {
        property bool on: false
        width: 64
        height: 64
        Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.well; border.width: parent.parent.on ? 4 : 0; border.color: Theme.ink }
    }

    Rectangle {
        id: page
        anchors.fill: parent
        color: Theme.card
        Component.onCompleted: next.forceActiveFocus()
        Keys.onEscapePressed: if (w.step > 0) w.go(w.step - 1)

        Column {
            id: col
            anchors.centerIn: parent
            width: 700
            spacing: 28
            ParallelAnimation {
                id: rise
                NumberAnimation { target: col; property: "opacity"; from: Theme.med ? 0 : 1; to: 1; duration: Theme.med }
                NumberAnimation { target: col; property: "anchors.verticalCenterOffset"; from: Theme.med ? 24 : 0; to: 0; duration: Theme.med; easing.type: Theme.out }
            }

            // 0: hello
            Row {
                visible: w.step === 0
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                Repeater {
                    model: [["n", 26], ["O", 46], ["S", 26]]
                    Rectangle {
                        id: block
                        required property var modelData
                        required property int index
                        width: 92
                        height: 92
                        radius: modelData[1]
                        color: [Theme.a, Theme.b, Theme.ink][index]
                        Label { anchors.centerIn: parent; text: block.modelData[0]; font.pixelSize: 54; font.weight: Font.Black; color: block.index === 2 ? Theme.card : Theme.onColor }
                        SequentialAnimation on y {
                            running: Theme.med > 0
                            PropertyAction { value: -160 }
                            PauseAnimation { duration: 150 + block.index * 140 }
                            NumberAnimation { to: 0; duration: 600; easing.type: Easing.OutBounce }
                        }
                    }
                }
            }
            // 1: face
            Avatar { visible: w.step === 1; anchors.horizontalCenter: parent.horizontalCenter; width: 140; height: 140 }
            // 2 and 3 also show you
            Avatar { visible: w.step === 2 || w.step === 4; anchors.horizontalCenter: parent.horizontalCenter; width: 120; height: 120 }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                font.pixelSize: 36
                font.weight: Font.Black
                text: ["Hello there!", "Who's this?", "What should we call you?", "Pick your pair", "You're all set, " + Settings.name + "!"][w.step]
            }
            Label {
                visible: text !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.soft
                font.pixelSize: 17
                text: ["Let's make this computer yours. It takes a minute.", "", "", "These colors follow you everywhere.", ""][w.step]
            }

            Column {
                visible: w.step === 1
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14
                Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 12; Repeater { model: 4; Pick { id: s; required property int index; on: Settings.avatarShape === index; Accessible.name: "Shape " + (index + 1); onClicked: { Settings.avatarShape = index; Sound.play("tap"); } Avatar { anchors.centerIn: parent; width: 46; height: 46; shape: s.index; picture: "" } } } }
                Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 12; Repeater { model: 4; Pick { id: f; required property int index; on: Settings.avatarFace === index; Accessible.name: "Face " + (index + 1); onClicked: { Settings.avatarFace = index; Sound.play("tap"); } Avatar { anchors.centerIn: parent; width: 46; height: 46; face: f.index; picture: "" } } } }
                Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 12; Repeater { model: 6; Pick { id: c; required property int index; on: Settings.avatarColor === index; Accessible.name: "Color " + (index + 1); onClicked: { Settings.avatarColor = index; Sound.play("tap"); } Avatar { anchors.centerIn: parent; width: 46; height: 46; skin: c.index; picture: "" } } } }
            }

            Rectangle {
                visible: w.step === 2
                anchors.horizontalCenter: parent.horizontalCenter
                width: 340
                height: 62
                radius: Theme.r
                color: Theme.well
                border.width: name.activeFocus ? 4 : 0
                border.color: Theme.a
                TextInput {
                    id: name
                    anchors.fill: parent
                    anchors.margins: 12
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    maximumLength: 14
                    clip: true
                    text: Settings.name
                    color: Theme.ink
                    selectionColor: Theme.a
                    selectedTextColor: Theme.onColor
                    font { family: Theme.font; pixelSize: 25; weight: Font.ExtraBold }
                    Accessible.name: "Your name"
                    onAccepted: w.next()
                }
            }

            Row {
                visible: w.step === 3
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 20
                Repeater {
                    model: Theme.duos
                    Press {
                        id: duo
                        required property var modelData
                        required property int index
                        width: 92
                        height: 60
                        ringRadius: 30
                        lift: 1.08
                        Accessible.name: modelData[0]
                        onClicked: { Settings.duo = index; Sound.play("open"); }
                        DuoPill { anchors.fill: parent; pair: duo.modelData }
                        Rectangle { visible: Settings.duo === duo.index; anchors.horizontalCenter: parent.horizontalCenter; y: 68; width: 26; height: 5; radius: 3; color: Theme.ink }
                    }
                }
            }
            Press {
                visible: w.step === 3
                anchors.horizontalCenter: parent.horizontalCenter
                width: 190
                height: 48
                Accessible.name: "Dark mode"
                Accessible.checked: Settings.dark
                onClicked: { Settings.dark = !Settings.dark; Sound.play("tap"); }
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.r
                    color: Settings.dark ? Theme.a : Theme.well
                    Row { anchors.centerIn: parent; spacing: 10; Glyph { width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter; name: "moon"; color: Settings.dark ? Theme.onColor : Theme.ink } Label { text: "Dark mode"; color: Settings.dark ? Theme.onColor : Theme.ink } }
                }
            }

            Column {
                visible: w.step === 4
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                Repeater {
                    model: [["Super", "opens Home, with all your apps"], ["Super + A", "opens quick settings"], ["Super + L", "locks the screen"]]
                    Row {
                        id: tip
                        required property var modelData
                        spacing: 14
                        Rectangle { width: 120; height: 34; radius: 10; color: Theme.ink; Label { anchors.centerIn: parent; color: Theme.card; text: tip.modelData[0] } }
                        Label { height: 34; verticalAlignment: Text.AlignVCenter; text: tip.modelData[1]; font.pixelSize: 17 }
                    }
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                Press {
                    visible: w.step > 0
                    width: 110
                    height: 50
                    Accessible.name: "Back"
                    onClicked: w.go(w.step - 1)
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.well; Label { anchors.centerIn: parent; text: "Back"; font.weight: Font.ExtraBold } }
                }
                Press {
                    id: next
                    width: 150
                    height: 50
                    Accessible.name: label.text
                    onClicked: w.next()
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.a; Label { id: label; anchors.centerIn: parent; text: ["Let's go", "Next", "Next", "Next", "Start"][w.step]; color: Theme.onColor; font.weight: Font.ExtraBold } }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Repeater { model: 5; Rectangle { required property int index; width: index === w.step ? 30 : 10; height: 10; radius: 5; color: index === w.step ? Theme.a : Theme.line; Behavior on width { NumberAnimation { duration: Theme.med; easing.type: Theme.out } } } }
            }
        }
    }
    function next() { if (step === 2) Settings.name = name.text.trim() || "Player"; go(step + 1); }
}
