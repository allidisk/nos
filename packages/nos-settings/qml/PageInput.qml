import QtQuick
import Nos.Core
import Nos.System

Column {
    id: page
    spacing: 26
    property string find
    function add(id) { search.text = ""; find = ""; Input.setLayouts(Array.from(Input.layouts).concat([id]).slice(0, 4)); Sound.play("open"); }
    function first(i) { const l = Array.from(Input.layouts), x = l.splice(i, 1); Input.setLayouts(x.concat(l)); Sound.play("tap"); }
    function remove(i) { Input.setLayouts(Array.from(Input.layouts).filter((x, k) => k !== i)); Sound.play("close"); }
    function nameOf(id) { return Input.allLayouts.find(l => l.id === id)?.name ?? id; }

    Section {
        title: "Keyboard"
        hint: Input.layouts.length > 1 ? "The first one is used when you sign in. Super + Alt + K switches." : "Add another if you type in more than one language."
        Repeater {
            model: Input.layouts
            Row {
                id: lay
                required property string modelData
                required property int index
                spacing: 10
                Rectangle { width: 320; height: 46; radius: Theme.r; color: Theme.card; Label { x: 16; width: parent.width - 30; anchors.verticalCenter: parent.verticalCenter; text: page.nameOf(lay.modelData) } }
                PillButton { visible: lay.index > 0; glyph: "up"; text: "First"; onClicked: page.first(lay.index) }
                PillButton { visible: Input.layouts.length > 1; glyph: "x"; text: "Remove"; onClicked: page.remove(lay.index) }
            }
        }
        FieldBox { id: search; width: 320; glyph: "search"; hint: "Add a layout"; onEdited: page.find = text }
        Repeater {
            model: page.find.trim().length < 2 ? [] : Input.allLayouts.filter(l => (l.name + " " + l.id).toLowerCase().includes(page.find.trim().toLowerCase()) && !Input.layouts.includes(l.id)).slice(0, 6)
            PickRow { required property var modelData; glyph: "plus"; text: modelData.name; detail: modelData.id; onClicked: page.add(modelData.id) }
        }
        FieldBox { width: 320; hint: "Try typing here" }
    }
    Section {
        title: "Pointer"
        Label { text: "Speed"; color: Theme.soft }
        Row {
            spacing: 14
            Label { text: "Slow"; anchors.verticalCenter: parent.verticalCenter }
            SlideBar { width: 320; name: "Pointer speed"; value: (Input.speed + 1) / 2; onMoved: v => Input.speed = v * 2 - 1 }
            Label { text: "Fast"; anchors.verticalCenter: parent.verticalCenter }
        }
        SwitchRow { text: "Mouse acceleration"; hint: "The pointer goes further when you move the mouse quickly. Turn it off for games, so the same move always goes the same distance."; on: Input.acceleration; onToggled: v => Input.acceleration = v }
        SwitchRow { text: "Natural scrolling"; hint: "The page moves with your fingers."; on: Input.naturalScroll; onToggled: v => Input.naturalScroll = v }
        SwitchRow { visible: Input.hasTouchpad; text: "Tap to click"; on: Input.tapToClick; onToggled: v => Input.tapToClick = v }
    }
}
