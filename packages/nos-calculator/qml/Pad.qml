import QtQuick
import Nos.Core
import Sums

// The sum, its answer, and the keys.
Item {
    id: pad
    signal said(string text)
    property bool more: Desk.setting("more", false)
    property bool fresh: false            // the sum is the answer to the last one
    property string problem: ""
    readonly property var now: { Desk.degrees; return Desk.look(input.text); }
    onMoreChanged: Desk.setSetting("more", more)
    function take() { input.forceActiveFocus(); }

    // Types at the cursor. An operator goes on from an answer, anything else starts over.
    function put(t, back) {
        problem = "";
        if (fresh && !input.selectedText && !/^[+\-×÷^!%²³]|^ mod/.test(t)) input.text = "";
        fresh = false;
        if (input.selectedText) input.remove(input.selectionStart, input.selectionEnd);
        input.insert(input.cursorPosition, t);
        if (back) input.cursorPosition -= back;
        take();
    }
    function wipe() { problem = ""; fresh = false; input.text = ""; take(); }
    function erase() {
        problem = "";
        if (fresh) { wipe(); return; }
        if (input.selectedText) input.remove(input.selectionStart, input.selectionEnd);
        else if (input.cursorPosition > 0) {
            // A whole name goes at once
            const m = input.text.slice(0, input.cursorPosition).match(/(asin|acos|atan|sin|cos|tan|log|ln|abs| mod |exp)\(?$/);
            input.remove(input.cursorPosition - (m ? m[0].length : 1), input.cursorPosition);
        }
        take();
    }
    function finish() {
        if (!input.text.trim()) { Sound.play("wall"); return; }
        const r = Desk.finish(input.text);
        if (r.error) { problem = r.error; Sound.play("oops"); return; }
        input.text = r.plain;
        fresh = true;
        Sound.play("open");
    }

    readonly property bool side: width >= 640
    Item {
        id: main
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; leftMargin: 14; bottomMargin: 14 }
        width: pad.side ? parent.width - 14 - 264 : parent.width - 28
        Rectangle {
            id: screen
            width: parent.width
            height: Math.max(128, Math.min(170, main.height * 0.28))
            radius: Theme.rLarge
            color: Theme.card
            border.width: input.activeFocus ? 3 : 0
            border.color: Theme.a
            MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: pad.take() }
            Flickable {
                id: strip
                x: 20
                y: 14
                width: parent.width - 40
                height: 44
                contentWidth: Math.max(width, input.contentWidth + 6)
                clip: true
                interactive: false
                TextInput {
                    id: input
                    width: strip.contentWidth
                    height: 44
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignRight
                    color: Theme.ink
                    selectionColor: Theme.a
                    selectedTextColor: Theme.onColor
                    selectByMouse: true
                    maximumLength: 900
                    font { family: Theme.font; pixelSize: 26; weight: Font.Bold; features: ({ "tnum": 1 }) }
                    Accessible.name: "Sum"
                    onCursorRectangleChanged: { const x = cursorRectangle.x; if (x < strip.contentX + 10) strip.contentX = Math.max(0, x - 30); else if (x > strip.contentX + strip.width - 10) strip.contentX = Math.min(strip.contentWidth - strip.width, x + 30 - strip.width); }
                    onTextEdited: {
                        pad.problem = "";
                        const t = Desk.tidy(text);
                        if (t !== text) { const c = cursorPosition; text = t; cursorPosition = c; }
                        pad.fresh = false;
                    }
                    Keys.onPressed: e => {
                        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || (e.text === "=" && !(e.modifiers & Qt.ControlModifier))) { pad.finish(); e.accepted = true; }
                        else if (e.key === Qt.Key_Escape) { if (text) { pad.wipe(); Sound.play("close"); } e.accepted = true; }
                        else if (pad.fresh && e.text.length === 1 && e.text > " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier)) && !selectedText) {
                            // Going on from an answer, or starting over
                            const c = e.text;
                            if (/[+\-*\/^!%×÷]/.test(c)) { cursorPosition = text.length; pad.fresh = false; } else { text = ""; pad.fresh = false; }
                        }
                        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right || e.key === Qt.Key_Home || e.key === Qt.Key_End) pad.fresh = false;
                        else if (e.key === Qt.Key_Up && Desk.history.length && !text) { text = Desk.history[0].sum; e.accepted = true; }
                        else if (e.matches(StandardKey.Copy) && !selectedText && pad.now.answer) { Desk.copy(pad.now.answer); pad.said("Copied"); e.accepted = true; }
                    }
                }
            }
            Label { visible: !input.text; x: 20; y: 24; width: parent.width - 44; horizontalAlignment: Text.AlignRight; text: "Type a sum"; color: Theme.soft; font.pixelSize: 20 }
            Press {
                id: result
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14; bottomMargin: 10 }
                height: parent.height - 72
                lift: 1
                ring: false
                quiet: true
                activeFocusOnTab: false
                enabled: !!pad.now.answer
                Accessible.name: "Copy the answer"
                onClicked: { Desk.copy(pad.now.answer); Sound.play("tap"); pad.said("Copied"); pad.take(); }
                readonly property string words: pad.problem ? pad.problem : pad.now.answer ? pad.now.answer : input.text && !pad.now.unfinished ? pad.now.error : ""
                readonly property bool good: !pad.problem && !!pad.now.answer
                Rectangle { anchors.fill: parent; radius: Theme.r; color: result.hovered && result.good ? Theme.well : "transparent" }
                Text {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    horizontalAlignment: Text.AlignRight
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.PlainText
                    text: result.good && !pad.fresh ? "= " + result.words : result.words
                    color: result.good ? Theme.ink : Theme.soft
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 13
                    font { family: Theme.font; pixelSize: result.good ? Math.min(50, result.height * 0.75) : 18; weight: result.good ? Font.Black : Font.Bold; features: ({ "tnum": 1 }) }
                    wrapMode: result.good ? Text.NoWrap : Text.Wrap
                }
            }
        }
        // Keys
        component Key: Press {
            id: key
            property string face
            property string type: face
            property string glyph
            property color paint: Theme.card
            property color ink: Theme.ink
            property bool big: true
            property var run: null
            lift: 1.03
            quiet: true
            activeFocusOnTab: false
            Accessible.name: face || glyph
            onClicked: { Sound.play("tick"); if (run) run(); else pad.put(type, 0); }
            Rectangle { anchors.fill: parent; radius: Theme.r; color: key.paint }
            Label { visible: key.glyph === ""; anchors.centerIn: parent; text: key.face; color: key.ink; font.pixelSize: key.big ? Math.max(18, Math.min(26, key.height * 0.42)) : Math.max(14, Math.min(18, key.height * 0.32)); font.weight: Font.Black }
            Glyph { visible: key.glyph !== ""; anchors.centerIn: parent; width: 22; height: 22; name: key.glyph; color: key.ink }
        }
        Item {
            id: keys
            anchors { left: parent.left; right: parent.right; top: screen.bottom; bottom: parent.bottom; topMargin: 10 }
            readonly property int gap: 8
            readonly property int rows: pad.more ? 8 : 5
            readonly property real kh: (height - 46 - gap * rows) / rows
            readonly property real kw: (width - gap * 3) / 4
            Row {
                id: strip2
                spacing: keys.gap
                height: 46
                Press {
                    width: keys.kw * 2 + keys.gap
                    height: 46
                    lift: 1.02
                    activeFocusOnTab: false
                    Accessible.name: pad.more ? "Fewer keys" : "More keys"
                    onClicked: { pad.more = !pad.more; Sound.play(pad.more ? "open" : "close"); pad.take(); }
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.well; border.width: 2; border.color: Theme.line; Label { anchors.centerIn: parent; text: pad.more ? "Fewer keys" : "More keys" } }
                }
                Press {
                    width: keys.kw
                    height: 46
                    lift: 1.02
                    activeFocusOnTab: false
                    visible: pad.more
                    Accessible.name: "Degrees or radians"
                    onClicked: { Desk.degrees = !Desk.degrees; Sound.play("tap"); pad.take(); }
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.well; border.width: 2; border.color: Theme.line; Label { anchors.centerIn: parent; text: Desk.degrees ? "Degrees" : "Radians"; font.pixelSize: 14 } }
                }
                Item { visible: !pad.more; width: keys.kw; height: 46 }
                Press {
                    width: keys.kw
                    height: 46
                    lift: 1.02
                    activeFocusOnTab: false
                    Accessible.name: "Erase"
                    onClicked: { Sound.play("tick"); pad.erase(); }
                    Rectangle { anchors.fill: parent; radius: Theme.r; color: Theme.well; border.width: 2; border.color: Theme.line; Glyph { anchors.centerIn: parent; width: 22; height: 22; name: "erase"; color: Theme.ink } }
                }
            }
            Grid {
                y: 46 + keys.gap
                columns: 4
                spacing: keys.gap
                Repeater {
                    model: (pad.more ? [["sin", "sin("], ["cos", "cos("], ["tan", "tan("], ["√", "√("], ["ln", "ln("], ["log", "log("], ["x²", "²"], ["xʸ", "^"], ["π", "π"], ["e", "e"], ["n!", "!"], ["mod", " mod "]] : [])
                    Key { required property var modelData; width: keys.kw; height: keys.kh; face: modelData[0]; type: modelData[1]; big: false; paint: Theme.dark ? "#3c4049" : "#f8f8f9" }
                }
                Repeater {
                    model: [["C"], ["( )"], ["%"], ["÷"], ["7"], ["8"], ["9"], ["×"], ["4"], ["5"], ["6"], ["−"], ["1"], ["2"], ["3"], ["+"], ["0"], [Desk.point], ["1/x"], ["="]]
                    Key {
                        required property var modelData
                        required property int index
                        readonly property bool op: ["÷", "×", "−", "+"].includes(modelData[0])
                        width: keys.kw
                        height: keys.kh
                        face: modelData[0]
                        big: modelData[0] !== "1/x"
                        paint: modelData[0] === "=" ? Theme.a : op ? Theme.b : modelData[0] === "C" ? Theme.stop : Theme.card
                        ink: modelData[0] === "=" || op || modelData[0] === "C" ? Theme.onColor : Theme.ink
                        run: modelData[0] === "C" ? () => pad.wipe() : modelData[0] === "=" ? () => { pad.finish(); pad.take(); } : modelData[0] === "−" ? () => pad.put("-", 0)
                            : modelData[0] === "( )" ? () => pad.bracket() : modelData[0] === "1/x" ? () => pad.over() : null
                    }
                }
            }
        }
    }
    // Opens or closes, whichever makes sense here
    function bracket() {
        if (fresh) { input.text = ""; fresh = false; }
        const before = input.text.slice(0, input.cursorPosition), open = (before.match(/\(/g) ?? []).length - (before.match(/\)/g) ?? []).length;
        put(open > 0 && /[\d.)!%²³πe]$/.test(before) ? ")" : "(", 0);
    }
    function over() {
        if (!input.text.trim()) { put("1÷", 0); return; }
        // Keeps the answer whole: 1/(answer) of the sum as it stands
        const t = input.text;
        fresh = false;
        input.text = "1÷(" + t + ")";
        take();
    }
    Rectangle {
        visible: pad.side
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; rightMargin: 14; bottomMargin: 14 }
        width: 238
        radius: Theme.rLarge
        color: Theme.card
        Label { x: 18; y: 16; text: "Before"; font.pixelSize: 17; font.weight: Font.Black }
        GlyphButton { visible: Desk.history.length > 0; anchors { right: parent.right; rightMargin: 8 } y: 6; width: 38; height: 38; face: "transparent"; mark: Theme.soft; glyph: "trash"; label: "Forget these"; activeFocusOnTab: false; onClicked: { Desk.clearHistory(); Sound.play("close"); pad.take(); } }
        ListView {
            anchors { fill: parent; margins: 8; topMargin: 50 }
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: Desk.history
            currentIndex: -1
            delegate: Press {
                id: old
                required property var modelData
                required property int index
                width: ListView.view.width
                height: 64
                lift: 1
                quiet: true
                activeFocusOnTab: false
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                Accessible.name: modelData.sum + " = " + modelData.answer
                // The answer, or with the other button the sum itself
                onClicked: b => {
                    Sound.play("tap");
                    pad.problem = "";
                    if (b === Qt.RightButton) { input.text = modelData.sum; pad.fresh = false; }
                    else if (input.text && !pad.fresh && pad.now.unfinished) input.insert(input.cursorPosition, modelData.plain.startsWith("-") ? "(" + modelData.plain + ")" : modelData.plain);
                    else { Desk.use(index); input.text = modelData.plain; pad.fresh = true; }
                    pad.take();
                }
                Rectangle { anchors.fill: parent; radius: Theme.r; color: old.hovered ? Theme.well : "transparent" }
                Label { x: 12; y: 8; width: parent.width - 24; horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft; text: old.modelData.sum; color: Theme.soft; font.pixelSize: 14 }
                Text { x: 12; y: 28; width: parent.width - 24; height: 28; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter; textFormat: Text.PlainText; text: old.modelData.answer; color: Theme.ink; fontSizeMode: Text.Fit; minimumPixelSize: 11; font { family: Theme.font; pixelSize: 20; weight: Font.Black } }
            }
        }
        Label { visible: Desk.history.length === 0; anchors.centerIn: parent; text: "Nothing yet"; color: Theme.soft }
    }
}
