import QtQuick
import Nos.Core
import Toadstool

Item {
    id: bar
    property var folder
    property var window
    readonly property bool searching: box.activeFocus
    height: 68
    function focusSearch() { box.forceActiveFocus(); box.selectAll(); }

    Row {
        id: nav
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        RoundButton { glyph: "back"; label: "Back"; enabled: bar.window.past.length > 0; onClicked: bar.window.back() }
        RoundButton { glyph: "forward"; label: "Forward"; enabled: bar.window.future.length > 0; onClicked: bar.window.forward() }
    }
    // Where you are
    Flickable {
        anchors { left: nav.right; leftMargin: 10; right: tools.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
        height: 44
        clip: true
        contentWidth: crumbs.width
        contentX: Math.max(0, crumbs.width - width)
        acceptedButtons: Qt.NoButton
        Row {
            id: crumbs
            height: parent.height
            spacing: 2
            Repeater {
                id: trail
                model: { bar.folder.url; return bar.folder.crumbs(); }
                Row {
                    required property var modelData
                    required property int index
                    height: crumbs.height
                    Glyph { visible: parent.index > 0; width: 12; height: 12; anchors.verticalCenter: parent.verticalCenter; name: "forward"; color: Theme.soft }
                    Press {
                        id: crumb
                        readonly property bool last: parent.index === trail.count - 1
                        width: t.implicitWidth + 20
                        height: 36
                        anchors.verticalCenter: parent.verticalCenter
                        lift: 1
                        ringRadius: 12
                        Accessible.name: parent.modelData.name
                        onClicked: bar.window.go(parent.modelData.url)
                        Rectangle { anchors.fill: parent; radius: 12; color: crumb.hovered || drop.containsDrag ? Theme.card : "transparent" }
                        Label { id: t; anchors.centerIn: parent; elide: Text.ElideNone; text: crumb.parent.modelData.name; color: crumb.last ? Theme.ink : Theme.soft; font.pixelSize: crumb.last ? 20 : 15; font.weight: crumb.last ? Font.Black : Font.Bold }
                        DropArea { id: drop; anchors.fill: parent; enabled: !crumb.last; onDropped: d => { if (d.hasUrls) { Engine.drop(d.urls, crumb.parent.modelData.url, d.proposedAction === Qt.CopyAction); d.accept(); } } }
                    }
                }
            }
        }
    }
    Row {
        id: tools
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        spacing: 8
        Rectangle {
            width: box.activeFocus || box.text ? 180 : 130
            height: 40
            radius: 20
            color: Theme.card
            border.width: box.activeFocus ? 3 : 0
            border.color: Theme.a
            Behavior on width { NumberAnimation { duration: Theme.med; easing.type: Theme.out } }
            Glyph { x: 13; anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; name: "search"; color: Theme.soft }
            TextInput {
                id: box
                anchors { fill: parent; leftMargin: 38; rightMargin: 12 }
                verticalAlignment: Text.AlignVCenter
                clip: true
                color: Theme.ink
                selectionColor: Theme.a
                selectedTextColor: Theme.onColor
                font { family: Theme.font; pixelSize: 15; weight: Font.Bold }
                Accessible.name: "Find in this folder"
                onTextEdited: bar.folder.query = text
                Keys.onEscapePressed: { text = ""; bar.folder.query = ""; bar.window.focusView(); }
                onAccepted: { bar.window.focusView(); bar.window.moveTo(0, false); }
                Keys.onDownPressed: { bar.window.focusView(); bar.window.moveTo(0, false); }
                Connections { target: bar.folder; function onUrlChanged() { box.text = ""; } }
                Label { visible: !box.text; anchors.verticalCenter: parent.verticalCenter; color: Theme.soft; text: "Find here" }
            }
        }
        RoundButton {
            glyph: "sort"
            label: "Sort"
            onClicked: {
                const p = mapToItem(null, 0, 48);
                const mk = (id, text) => [bar.folder.sortBy === id ? "check" : "", text, () => bar.window.setSort(id)];
                bar.window.showMenu(p.x, p.y, [mk("name", "By name"), mk("date", "Newest first"), mk("size", "Biggest first"), mk("kind", "By kind")]);
            }
        }
        RoundButton { glyph: bar.window.grid ? "list" : "grid"; label: bar.window.grid ? "Show as list" : "Show as tiles"; onClicked: { bar.window.grid = !bar.window.grid; Sound.play("tap"); } }
        RoundButton { visible: !bar.folder.isTrash; glyph: "plus"; label: "New folder"; on: true; onClicked: Engine.newFolder(bar.folder.url) }
        RoundButton { visible: bar.folder.isTrash; enabled: bar.folder.count > 0; glyph: "trash"; label: "Empty the trash"; on: true; onClicked: Engine.emptyTrash() }
    }
}
