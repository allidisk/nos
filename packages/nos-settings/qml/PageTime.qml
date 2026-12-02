import QtQuick
import Nos.Core
import Nos.System

Column {
    id: page
    spacing: 26
    property string find
    property string note
    function choose(z) { note = ""; search.text = ""; find = ""; Clock.setZone(z); Sound.play("tap"); }
    function pretty(z) { return z.split("/").slice(-1)[0].replace(/_/g, " "); }
    function area(z) { return z.split("/").slice(0, -1).join(", ").replace(/_/g, " "); }
    Connections { target: Clock; function onFailed(why) { page.note = why; Sound.play("oops"); } }

    BigClock {}
    Label { visible: page.note !== ""; text: page.note }
    Section { SwitchRow { text: "Set the time automatically"; hint: "Uses the internet to stay exact."; on: Clock.automatic; onToggled: v => { page.note = ""; Clock.setAutomatic(v); } } }
    Section {
        title: "Where you are"
        PickRow { on: true; text: page.pretty(Clock.zone); detail: page.area(Clock.zone) }
        FieldBox { id: search; width: 320; glyph: "search"; hint: "Find your city"; onEdited: page.find = text }
        Repeater {
            model: page.find.trim().length < 2 ? [] : Clock.zones.filter(z => z.replace(/_/g, " ").toLowerCase().includes(page.find.trim().toLowerCase()) && z !== Clock.zone).slice(0, 8)
            PickRow { required property string modelData; text: page.pretty(modelData); detail: page.area(modelData); onClicked: page.choose(modelData) }
        }
    }
}
