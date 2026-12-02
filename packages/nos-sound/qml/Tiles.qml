import QtQuick
import Nos.Core
import Sounds

// Albums or artists.
Item {
    id: page
    property bool people: false
    signal opened(var item)
    readonly property var items: !visible ? [] : Music.revision < 0 ? [] : people ? Music.artists() : Music.albums()
    property int at: 0
    property bool keyed: false
    function take() { keys.forceActiveFocus(); }
    function move(to) {
        keyed = true;
        to = Math.max(0, Math.min(items.length - 1, to));
        if (to === at) { Sound.play("wall"); return; }
        at = to;
        grid.positionViewAtIndex(at, GridView.Contain);
        Sound.play("tick");
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            e.accepted = true;
            if (e.key === Qt.Key_Left) page.move(page.at - 1);
            else if (e.key === Qt.Key_Right) page.move(page.at + 1);
            else if (e.key === Qt.Key_Up) page.move(page.at - grid.columns);
            else if (e.key === Qt.Key_Down) page.move(page.at + grid.columns);
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && page.at < page.items.length) page.opened(page.items[page.at]);
            else e.accepted = false;
        }
    }
    GridView {
        id: grid
        readonly property int columns: Math.max(2, Math.floor(width / 180))
        anchors { fill: parent; leftMargin: 24; rightMargin: 12 }
        clip: true
        cellWidth: Math.floor(width / columns)
        cellHeight: cellWidth + 46
        topMargin: 8
        bottomMargin: 16
        boundsBehavior: Flickable.StopAtBounds
        model: page.items
        delegate: Press {
            id: card
            required property var modelData
            required property int index
            width: grid.cellWidth - 16
            height: grid.cellHeight - 8
            lift: 1.02
            ring: false
            activeFocusOnTab: false
            Accessible.name: modelData.name
            onClicked: { page.at = index; page.opened(modelData); }
            Cover { id: pic; width: card.width; height: card.width; path: card.modelData.cover; seed: card.modelData.name }
            Rectangle { visible: page.keyed && page.at === card.index; anchors.fill: pic; anchors.margins: -5; radius: pic.width * 0.14 + 5; color: "transparent"; border.width: 4; border.color: Theme.a }
            Label { y: pic.height + 8; width: card.width; text: card.modelData.name }
            Label { y: pic.height + 28; width: card.width; text: page.people ? (card.modelData.many === 1 ? "1 song" : card.modelData.many + " songs") : card.modelData.artist; color: Theme.soft; font.pixelSize: 13 }
        }
    }
    Column {
        visible: Music.ready && page.visible && page.items.length === 0
        anchors.centerIn: parent
        spacing: 12
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 92; height: 92; radius: 27; color: page.people ? "#a9c8ff" : "#ffa9bd"; Glyph { anchors.centerIn: parent; width: 50; height: 50; name: page.people ? "person" : "grid" } }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: Music.query ? "Nothing like that here" : page.people ? "No artists yet" : "No albums yet"; font.pixelSize: 24; font.weight: Font.Black }
    }
}
