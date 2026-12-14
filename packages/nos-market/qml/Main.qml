import QtQuick
import Nos.Core
import Market

Window {
    id: win
    width: 1040
    height: 640
    minimumWidth: 760
    minimumHeight: 480
    visible: true
    color: Theme.bg
    title: "nOS Market"

    // Where we are: { page: "home" | "list" | "app" | "installed", ... }
    property var here: ({ page: "home" })
    property var past: []
    property string toast
    readonly property var cats: [
        { name: "Games", glyph: "game", color: "#cbb8ff", ids: ["Game"] },
        { name: "Create", glyph: "rename", color: "#ffa9bd", ids: ["Graphics", "AudioVideo", "Audio", "Video"] },
        { name: "Internet", glyph: "wifi", color: "#a9c8ff", ids: ["Network"] },
        { name: "Work", glyph: "doc", color: "#ffd25e", ids: ["Office"] },
        { name: "Learn", glyph: "info", color: "#b9e28a", ids: ["Education", "Science"] },
        { name: "Tools", glyph: "gear", color: "#c9ced8", ids: ["Utility", "System", "Settings"] },
        { name: "Build", glyph: "code", color: "#6fd3c5", ids: ["Development"] }]

    function go(to) { if (["home", "installed", "native"].includes(to.page) || (to.page === "list" && to.query === undefined)) box.text = ""; past = past.concat([here]).slice(-40); here = to; Sound.play("tap"); }
    function back() { if (!past.length) return; here = past[past.length - 1]; past = past.slice(0, -1); Sound.play("close"); }
    function openApp(id) { go({ page: "app", id: id }); }
    function openNative(id) { go({ page: "nativeGame", id: id }); }
    function say(text) { toast = text; toastTimer.restart(); }

    Connections {
        target: Flatpak
        function onCatalogReady(dir) { Catalog.load(dir); }
        function onDone(action, id, ok, error) {
            const name = Catalog.brief(id).name || Flatpak.installed[id]?.name || id || "Everything";
            if (error === "cancelled") { win.say("Stopped."); return; }
            Sound.play(ok ? "open" : "oops");
            if (!ok) win.say((id ? name + ": " : "") + error);
            else if (action === "install") win.say(name + " is ready.");
            else if (action === "remove") win.say(name + " is gone.");
            else win.say(id ? name + " is up to date." : "Everything is up to date.");
        }
    }

    Connections {
        target: Native
        function onDone(action, id, ok, error) {
            const name = Native.game(id).name || id;
            if (error === "cancelled") { win.say("Stopped."); return; }
            Sound.play(ok ? "open" : "oops");
            win.say(!ok ? (error.includes(name) ? error : name + ": " + error) : action === "install" ? name + " is ready. It's in the Game Manager too." : action === "remove" ? name + " is gone." : name + " is up to date.");
        }
    }
    // Steam may have been installed, or a game may have updated itself, while we were away.
    onActiveChanged: if (active) Native.look(false)

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: win.back()
        Keys.onPressed: e => {
            if ((e.modifiers & Qt.AltModifier && e.key === Qt.Key_Left) || e.key === Qt.Key_Back) { win.back(); e.accepted = true; }
            else if (e.modifiers & Qt.ControlModifier && e.key === Qt.Key_F) { box.take(); e.accepted = true; }
        }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton; z: 20; onClicked: win.back() }

        Rectangle {
            id: side
            width: 218
            height: parent.height
            color: Theme.card
            component Tab: Press {
                id: tab
                property string text
                property string glyph
                property color tile
                property bool here: false
                property int count: 0
                width: 194
                height: 46
                lift: 1
                Accessible.name: text
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.r
                    color: tab.here ? Theme.a : tab.hovered ? Theme.well : "transparent"
                    Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 9; color: tab.tile; Glyph { anchors.centerIn: parent; width: 17; height: 17; name: tab.glyph } }
                    Label { x: 48; width: parent.width - 90; anchors.verticalCenter: parent.verticalCenter; text: tab.text; color: tab.here ? Theme.onColor : Theme.ink }
                    Rectangle { visible: tab.count > 0; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } width: Math.max(26, n.width + 14); height: 26; radius: 13; color: Theme.b; Label { id: n; anchors.centerIn: parent; text: tab.count; color: Theme.onColor; font.pixelSize: 13 } }
                }
            }
            Column {
                x: 12
                y: 12
                spacing: 4
                Tab { text: "Discover"; glyph: "store"; tile: "#6fd3c5"; here: win.here.page === "home"; onClicked: win.go({ page: "home" }) }
                Tab { text: "Installed"; glyph: "check"; tile: "#ffbf9b"; here: win.here.page === "installed"; count: Flatpak.updates.length + Native.updates; onClicked: win.go({ page: "installed" }) }
                Tab { text: "nOS Native"; glyph: "play"; tile: "#ffd25e"; here: win.here.page === "native" || win.here.page === "nativeGame"; onClicked: win.go({ page: "native" }) }
                Item { width: 1; height: 10 }
                Repeater {
                    model: win.cats
                    Tab { required property var modelData; text: modelData.name; glyph: modelData.glyph; tile: modelData.color; here: win.here.page === "list" && win.here.title === modelData.name; onClicked: win.go({ page: "list", title: modelData.name, ids: modelData.ids }) }
                }
            }
            Label { anchors { left: parent.left; bottom: parent.bottom; margins: 16 } width: 186; color: Theme.soft; font.pixelSize: 13; text: Catalog.ready ? Catalog.count + " apps, from Flathub" : "" }
        }

        Item {
            id: top
            anchors { left: side.right; right: parent.right; top: parent.top }
            height: 70
            Press {
                id: backBtn
                visible: win.past.length > 0
                x: 20
                anchors.verticalCenter: parent.verticalCenter
                width: 42
                height: 42
                Accessible.name: "Back"
                onClicked: win.back()
                Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.card; Glyph { anchors.centerIn: parent; width: 20; height: 20; name: "back"; color: Theme.ink } }
            }
            FieldBox {
                id: box
                anchors { left: parent.left; leftMargin: backBtn.visible ? 74 : 24; right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
                glyph: "search"
                hint: "Find an app"
                enabled: Catalog.ready
                onEdited: searchSoon.restart()
                onAccepted: searchSoon.now()
            }
            Timer {
                id: searchSoon
                interval: 180
                function now() { stop(); triggered(); }
                onTriggered: {
                    const q = box.text.trim();
                    if (q.length < 2) return;
                    const to = { page: "list", title: "Results", query: q };
                    if (win.here.page === "list" && win.here.query !== undefined) win.here = to; else win.go(to);
                }
            }
        }
        Loader {
            id: body
            anchors { left: side.right; right: parent.right; top: top.bottom; bottom: parent.bottom }
            visible: Catalog.ready || ["installed", "native", "nativeGame"].includes(win.here.page)
            readonly property var key: win.here
            source: ({ home: "HomePage.qml", list: "ListPage.qml", app: "DetailPage.qml", installed: "InstalledPage.qml", native: "NativePage.qml", nativeGame: "NativeDetail.qml" })[win.here.page]
            onLoaded: { item.market = win; item.at = Qt.binding(() => win.here); rise.restart(); }
            NumberAnimation { id: rise; target: body; property: "opacity"; from: Theme.med ? 0 : 1; to: 1; duration: Theme.med }
        }
        Column {
            visible: !body.visible
            anchors.centerIn: body
            width: body.width - 120
            spacing: 14
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 24; font.weight: Font.Black; text: Flatpak.problem ? "Can't open the market" : "Stocking the shelves" }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 4; color: Theme.soft; text: Flatpak.problem || (Flatpak.starting ? "Fetching the list of apps. This happens once a day." : "Nearly there.") }
            Rectangle {
                visible: !Flatpak.problem
                anchors.horizontalCenter: parent.horizontalCenter
                width: 320
                height: 14
                radius: 7
                color: Theme.line
                Rectangle { width: Math.max(14, parent.width * (Flatpak.starting ? Flatpak.startPercent : 100) / 100); height: 14; radius: 7; color: Theme.a; Behavior on width { NumberAnimation { duration: Theme.med } } }
            }
            PillButton { visible: Flatpak.problem !== ""; anchors.horizontalCenter: parent.horizontalCenter; text: "Try again"; strong: true; onClicked: Flatpak.retry() }
        }
        Rectangle {
            anchors { horizontalCenter: body.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
            width: Math.min(body.width - 60, tt.implicitWidth + 44)
            height: 48
            radius: 24
            color: Theme.ink
            opacity: toastTimer.running ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.med } }
            Label { id: tt; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 30); color: Theme.card; text: win.toast }
            Timer { id: toastTimer; interval: 4500 }
        }
    }
}
