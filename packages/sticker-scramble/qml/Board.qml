import QtQuick
import Nos.Ulings

// The board screen: runs each round. Everyone in turn plays a card and moves; the space they stop on does
// its thing; then a minigame. The computer players choose here too.
Item {
    id: b
    signal minigame(string name)
    signal finished()
    signal quit()

    property string phase: ""         // round, pick, fork, swap, moving, land, intro, book
    property int pick: 0               // the highlighted card
    property int forkPick: 0           // 0 along the trail, 1 the short cut
    property int target: 0             // for Swap: an index into others
    property int stepsLeft: 0
    property bool pinching: false
    property string banner: ""
    property string bannerSmall: ""
    property string note: ""
    property var noteStickers: []
    readonly property var me: Game.players[Game.turn] ?? null
    readonly property bool cpuTurn: me ? me.cpu : false
    readonly property var swapChoices: Game.others(Game.turn)

    function later(ms, f) {
        const t = Qt.createQmlObject('import QtQuick; import Scramble; Timer { running: !Game.paused }', b);
        t.interval = ms;
        t.triggered.connect(() => { t.destroy(); f(); });
    }
    function show(big, small, ms) { banner = big; bannerSmall = small ?? ""; if (ms) later(ms, () => { if (banner === big) banner = ""; }); }
    function tell(text, stickers) { note = text; noteStickers = stickers ?? []; }

    // ---------- the round
    Component.onCompleted: later(400, () => Game.round > Game.rounds ? b.finished() : startRound())
    function startRound() {
        phase = "round";
        scene.zoomOut = 1;
        tell("");
        show("Round " + Game.round, Game.lastRound ? "Last round! The minigame's stickers count double." : "of " + Game.rounds, 1800);
        Sfx.play(Game.lastRound ? "lastround" : "round");
        later(Game.round > 1 ? 3400 : 2000, () => startTurn(0));
    }
    function startTurn(i) {
        Game.turn = i;
        Game.changed();
        scene.follow = i;
        scene.zoomOut = 0;
        pick = 0;
        tell("");
        show(Game.players[i].name + "'s turn", Game.players[i].cpu ? "" : "Pick a card", 1200);
        Sfx.play("turn");
        phase = "pick";
        if (Game.players[i].cpu) later(1300, () => cpuPick());
    }
    function playCard(index) {
        if (phase !== "pick") return;
        const c = Game.play(Game.turn, index);
        Sfx.play("play");
        if (c.special === "swap") { phase = "swap"; target = 0; tell("Swap: trade places with someone."); if (cpuTurn) later(1000, () => doSwap(cpuSwapTarget())); return; }
        pinching = c.special === "pinch";
        stepsLeft = Game.stepsOf(c);
        tell(Game.cardHint(c));
        phase = "moving";
        later(350, step);
    }
    function step() {
        if (stepsLeft <= 0) { land(); return; }
        const sp = Trail.space(me.at);
        if (sp.next.length > 1) {
            phase = "fork";
            forkPick = 0;
            tell("Which way? The short cut " + (Trail.space(sp.next[1]).cut === "pond" ? "over the pond" : "over the hill") + " is quicker but riskier.");
            if (cpuTurn) later(900, () => takeFork(cpuFork()));
            return;
        }
        moveTo(sp.next[0]);
    }
    function takeFork(which) {
        if (phase !== "fork") return;
        phase = "moving";
        Sfx.play("tap");
        moveTo(Trail.space(me.at).next[which]);
    }
    function moveTo(id) {
        const from = Trail.space(me.at), to = Trail.space(id);
        const tok = scene.token(Game.turn);
        if (tok) { tok.facing = Math.atan2(to.x - from.x, to.z - from.z) * 180 / Math.PI; tok.figure.action = ""; tok.figure.action = "hop"; }
        Sfx.play("step");
        me.at = id;
        Game.changed();
        --stepsLeft;
        if (pinching) {
            const there = Game.others(Game.turn).find(j => Game.players[j].at === id && Game.players[j].stickers.length > 0);
            if (there !== undefined) {
                pinching = false;
                const s = Game.pinch(there, Game.turn);
                Sfx.play("pinch");
                tell(me.name + " pinched " + Stickers.nameOf(s) + " from " + Game.players[there].name + "!", [s]);
            }
        }
        later(340, step);
    }
    function doSwap(k) {
        if (phase !== "swap") return;
        const other = swapChoices[k];
        const mine = me.at;
        me.at = Game.players[other].at;
        Game.players[other].at = mine;
        Game.changed();
        Sfx.play("swap");
        tell(me.name + " swapped places with " + Game.players[other].name + ".");
        phase = "moving";
        later(900, land);
    }
    // What the space does.
    function land() {
        phase = "land";
        const who = Game.turn, p = me;
        const kind = Trail.space(p.at).kind;
        tokFace();
        if (kind === "sticker" || kind === "start") { const s = Game.give(who, 1); tell(p.name + " found a sticker: " + Stickers.nameOf(s[0]) + ".", s); Sfx.play("sticker"); }
        else if (kind === "two") { const s = Game.give(who, 2); tell(p.name + " found two stickers!", s); Sfx.play("two"); }
        else if (kind === "gust") {
            const s = Game.takeRandom(who);
            tell(s ? "A gust blew " + p.name + "'s " + Stickers.nameOf(s) + " away!" : "A gust! But " + p.name + " has nothing to blow away.", s ? [s] : []);
            Sfx.play("gust");
        } else if (kind === "trade") {
            const o = Game.nearest(who);
            if (o >= 0 && p.stickers.length && Game.players[o].stickers.length) {
                const a = Game.takeRandom(who), c = Game.takeRandom(o);
                p.stickers.push(c); Game.players[o].stickers.push(a); Game.changed();
                tell(p.name + " traded " + Stickers.nameOf(a) + " for " + Game.players[o].name + "'s " + Stickers.nameOf(c) + ".", [a, c]);
            } else tell("Trade: nobody near enough has a sticker to swap.");
            Sfx.play("swap");
        } else if (kind === "card") {
            const c = Game.drawCard(true);
            let low = 0;
            p.hand.forEach((h, i) => { if (!h.special && (p.hand[low].special || h.n < p.hand[low].n)) low = i; });
            p.hand[low] = c;
            Game.changed();
            tell(p.name + " got a " + Game.cardName(c) + " card: " + Game.cardHint(c) + ".");
            Sfx.play("card");
        } else if (kind === "surprise") surprise();
        later(2200, nextTurn);
    }
    function tokFace() { const t = scene.token(Game.turn); if (t) t.facing = 0; return t; }
    function surprise() {
        const n = Game.players.length;
        const pickOne = Math.floor(Math.random() * 4);
        if (pickOne === 0) { for (let i = 0; i < n; ++i) Game.give(i, 1); tell("Surprise! Stickers for everyone."); }
        else if (pickOne === 1) {
            const moving = Game.players.map((q, i) => Game.takeRandom(i));
            moving.forEach((s, i) => { if (s) Game.players[(i + 1) % n].stickers.push(s); });
            Game.changed();
            tell("Surprise! Everyone passes a sticker to the next player.");
        } else if (pickOne === 2) {
            for (const q of Game.players) q.hand = [Game.drawCard(false), Game.drawCard(false), Game.drawCard(false)];
            Game.changed();
            tell("Surprise! Everyone gets a new hand of cards.");
        } else { const s = Game.give(Game.turn, 3); tell("Surprise! " + me.name + " finds a little pile of stickers.", s); }
        Sfx.play("surprise");
    }
    function nextTurn() {
        if (Game.turn + 1 < Game.players.length) { startTurn(Game.turn + 1); return; }
        phase = "intro";
        scene.zoomOut = 1;
        const g = Minigames.choose();
        tell("");
        show(g.name, Minigames.teamText(g) + "  " + g.rules, 0);
        later(3400, () => { b.banner = ""; b.minigame(g.id); });
    }

    // ---------- the computer
    function value(kind) { return ({ sticker: 1, start: 1, two: 2, gust: -1.2, trade: 0.3, card: 0.7, surprise: 0.6 })[kind] ?? 0; }
    function ends(from, n) { if (n <= 0) return [from]; let out = []; for (const x of Trail.space(from).next) out = out.concat(ends(x, n - 1)); return out; }
    function best(from, n) { return Math.max(...ends(from, n).map(e => value(Trail.space(e).kind))); }
    function cardValue(c) {
        if (c.special === "swap") return Math.max(...swapChoices.map(o => value(Trail.space(Game.players[o].at).kind))) - 0.4;
        let v = best(me.at, Game.stepsOf(c));
        if (c.special === "pinch") {
            const near = Game.others(Game.turn).some(o => Game.players[o].stickers.length && Trail.stepsTo(me.at, Game.players[o].at) <= 3);
            v += near ? 1.8 : -0.5;
        }
        if (c.special === "echo") v -= 0.2;
        return v;
    }
    function smart() { const l = me.level; return Math.random() < [0.35, 0.75, 0.97][l]; }
    function cpuPick() {
        if (phase !== "pick") return;
        const vals = me.hand.map(c => cardValue(c));
        let k = vals.indexOf(Math.max(...vals));
        if (!smart()) k = Math.floor(Math.random() * me.hand.length);
        pick = k;
        later(700, () => playCard(k));
    }
    function cpuFork() {
        const sp = Trail.space(me.at);
        const v = sp.next.map(n => best(n, stepsLeft - 1));
        return smart() ? (v[1] > v[0] ? 1 : 0) : Math.floor(Math.random() * 2);
    }
    function cpuSwapTarget() {
        const v = swapChoices.map(o => value(Trail.space(Game.players[o].at).kind));
        return smart() ? v.indexOf(Math.max(...v)) : Math.floor(Math.random() * v.length);
    }

    // ---------- controls
    Connections {
        target: Seats
        function onPress(seat, btn) {
            if (Game.paused) return;
            if (!b.me || b.me.cpu || b.me.seat !== seat) return;
            if (b.phase === "pick") {
                if (btn === "left") { b.pick = (b.pick + b.me.hand.length - 1) % b.me.hand.length; Sfx.play("pick"); }
                else if (btn === "right") { b.pick = (b.pick + 1) % b.me.hand.length; Sfx.play("pick"); }
                else if (btn === "a") b.playCard(b.pick);
            } else if (b.phase === "fork") {
                if (btn === "left" || btn === "right") { b.forkPick = 1 - b.forkPick; Sfx.play("tap"); }
                else if (btn === "a") b.takeFork(b.forkPick);
            } else if (b.phase === "swap") {
                if (btn === "left") { b.target = (b.target + b.swapChoices.length - 1) % b.swapChoices.length; Sfx.play("tap"); }
                else if (btn === "right") { b.target = (b.target + 1) % b.swapChoices.length; Sfx.play("tap"); }
                else if (btn === "a") b.doSwap(b.target);
            }
        }
    }

    // ---------- what's on screen
    BoardScene { id: scene; anchors.fill: parent }

    // Stickers fly from a Uling to its panel when it gets them, and the panel shakes when it loses one. This
    // watches everyone's count, so it catches every way of getting or losing a sticker.
    property var counts: Game.players.map(p => p.stickers.length)
    Connections {
        target: Game
        function onRevisionChanged() {
            const now = Game.players.map(p => p.stickers.length);
            now.forEach((n, i) => {
                if (n > b.counts[i]) b.fly(i, Game.players[i].stickers.slice(b.counts[i]));
                else if (n < b.counts[i]) { const pn = panels.itemAt(i); if (pn) pn.shake(); }
            });
            b.counts = now;
        }
    }
    function fly(i, ids) {
        const t = scene.token(i), pn = panels.itemAt(i);
        if (!pn) return;
        const from = t ? scene.mapFrom3DScene(t.scenePosition.plus(Qt.vector3d(0, 60, 0))) : Qt.vector3d(b.width / 2, b.height / 2, 0);
        ids.forEach((id, k) => flyer.createObject(b, { sid: id, fromX: from.x, fromY: from.y, toX: pn.x + 56, toY: pn.y + 56, delay: k * 140, panel: pn }));
    }
    Component {
        id: flyer
        Image {
            id: f
            property string sid
            property real fromX; property real fromY; property real toX; property real toY
            property int delay
            property var panel
            property real u: 0
            source: Stickers.url(sid)
            width: 124; height: 124; sourceSize: Qt.size(248, 248)
            z: 10
            // Up out of the Uling, then over to the panel in an arc.
            x: fromX + (toX - fromX) * u - width / 2
            y: fromY + (toY - fromY) * u - 160 * Math.sin(Math.PI * u) - height / 2
            scale: 1.3 - 0.7 * u
            rotation: 30 * Math.sin(Math.PI * 2 * u)
            opacity: 0
            SequentialAnimation {
                running: true
                PauseAnimation { duration: f.delay }
                PropertyAction { target: f; property: "opacity"; value: 1 }
                PauseAnimation { duration: 250 }
                NumberAnimation { target: f; property: "u"; to: 1; duration: 750; easing.type: Easing.InOutCubic }
                ScriptAction { script: { if (f.panel) f.panel.bump(); f.destroy(); } }
            }
        }
    }

    // Players, one in each corner.
    Repeater {
        id: panels
        model: Game.players.length
        Rectangle {
            id: panel
            required property int index
            readonly property var p: Game.players[index]
            readonly property bool now: Game.turn === index && b.phase !== "intro" && b.phase !== "round"
            function bump() { pop.restart(); }
            function shake() { wobble.restart(); }
            SequentialAnimation { id: pop
                NumberAnimation { target: panel; property: "scale"; to: 1.08; duration: 90 }
                NumberAnimation { target: panel; property: "scale"; to: 1; duration: 160; easing.type: Easing.OutBack } }
            SequentialAnimation { id: wobble
                NumberAnimation { target: panel; property: "rotation"; to: -4; duration: 60 }
                NumberAnimation { target: panel; property: "rotation"; to: 4; duration: 90 }
                NumberAnimation { target: panel; property: "rotation"; to: -2; duration: 80 }
                NumberAnimation { target: panel; property: "rotation"; to: 0; duration: 70 } }
            width: 290; height: 124; radius: 24
            x: index % 2 === 0 ? 20 : b.width - width - 20
            y: index < 2 ? 20 : b.height - height - 20
            color: "white"
            border.width: now ? 6 : 3
            border.color: now ? Look.ink : Look.seat[p.seat]
            Rectangle { x: 8; y: 8; width: 96; height: 96; radius: 20; color: Look.seat[panel.p.seat] }
            UlingView { x: 8; y: 6; width: 96; height: 100; still: true; turnable: false; uling: panel.p.uling }
            Column {
                x: 116; y: 10; width: parent.width - 126
                Words { width: parent.width; elide: Text.ElideRight; text: panel.p.name + (panel.p.cpu ? "  (computer)" : ""); font.pixelSize: 19 }
                Row {
                    spacing: 8
                    Words { text: Game.score(panel.index); font.pixelSize: 44; font.weight: Font.Black; color: Look.seat[panel.p.seat] }
                    Words { anchors.bottom: parent.bottom; anchors.bottomMargin: 8; text: "points"; font.pixelSize: 16; color: Look.soft }
                }
                Words { text: (Game.revision, panel.p.stickers.length) + " stickers · " + Game.sets(panel.index) + (Game.sets(panel.index) === 1 ? " full set" : " full sets"); font.pixelSize: 15; color: Look.soft }
            }
        }
    }
    // Round
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 20; width: roundText.implicitWidth + 40; height: 46; radius: 23
        color: "white"; border.width: 3; border.color: Look.ink
        Words { id: roundText; anchors.centerIn: parent; text: "Round " + Math.min(Game.round, Game.rounds) + " of " + Game.rounds + "   ·   Start or Esc: pause"; font.pixelSize: 18 }
    }
    // Big words across the middle
    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -120
        visible: b.banner !== ""
        spacing: 6
        Words { anchors.horizontalCenter: parent.horizontalCenter; text: b.banner; font.pixelSize: 72; font.weight: Font.Black; color: "white"; style: Text.Outline; styleColor: Look.ink }
        Words { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, b.width - 120); wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                text: b.bannerSmall; font.pixelSize: 26; color: "white"; style: Text.Outline; styleColor: Look.ink; visible: text !== "" }
    }
    // Who's ahead, between rounds
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 60
        visible: b.phase === "round" && Game.round > 1
        spacing: 16
        Repeater {
            model: (Game.revision, Game.standings())
            Rectangle {
                required property int modelData
                required property int index
                readonly property var p: Game.players[modelData]
                width: 200; height: 120; radius: 24
                color: "white"; border.width: index === 0 ? 6 : 3; border.color: Look.seat[p.seat]
                Column {
                    anchors.centerIn: parent
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: ["1st", "2nd", "3rd", "4th"][index]; font.pixelSize: 22; color: Look.soft }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: p.name; font.pixelSize: 26; font.weight: Font.Black }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: Game.score(modelData) + " points"; font.pixelSize: 22; color: Look.seat[p.seat] }
                }
            }
        }
    }
    // What just happened
    Rectangle {
        visible: b.note !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: b.height - 140 - (cards.visible ? 230 : choices.visible ? 70 : 0)
        width: Math.min(b.width - 700, noteRow.implicitWidth + 48); height: 76; radius: 38
        color: "white"; border.width: 3; border.color: Look.ink
        Row {
            id: noteRow
            anchors.centerIn: parent
            spacing: 10
            Repeater { model: b.noteStickers; Image { required property string modelData; source: Stickers.url(modelData); width: 54; height: 54; sourceSize: Qt.size(108, 108) } }
            Words { anchors.verticalCenter: parent.verticalCenter; text: b.note; font.pixelSize: 20; width: Math.min(implicitWidth, b.width - 820); elide: Text.ElideRight }
        }
    }
    // The hand of cards
    Row {
        id: cards
        visible: b.phase === "pick" && b.me !== null && !b.cpuTurn
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 30
        spacing: 18
        Repeater {
            model: b.me ? (Game.revision, b.me.hand) : []
            Rectangle {
                id: c
                required property var modelData
                required property int index
                readonly property bool lit: b.pick === index
                width: 130; height: 180; radius: 18
                color: modelData.special ? "#f3ecff" : "white"
                border.width: lit ? 6 : 3; border.color: lit ? Look.seat[b.me.seat] : Look.ink
                y: lit ? -22 : 0
                Behavior on y { NumberAnimation { duration: 120 } }
                Words { anchors.centerIn: parent; anchors.verticalCenterOffset: -10; text: Game.cardName(c.modelData); font.pixelSize: c.modelData.special ? 30 : 84; font.weight: Font.Black; color: c.modelData.special ? "#7a52e0" : Look.ink }
                Words { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 12; text: c.modelData.special ? "special" : "move"; font.pixelSize: 15; color: Look.soft }
                MouseArea { anchors.fill: parent; enabled: !b.cpuTurn; onClicked: { if (b.pick === c.index) b.playCard(c.index); else { b.pick = c.index; Sfx.play("tap"); } } }
            }
        }
    }
    Rectangle {
        visible: cards.visible && b.me && b.me.hand[b.pick]
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: cards.top; anchors.bottomMargin: 34
        width: hint.implicitWidth + 40; height: 46; radius: 23
        color: Look.ink
        Words { id: hint; anchors.centerIn: parent; text: parent.visible ? Game.cardHint(b.me.hand[b.pick]) : ""; font.pixelSize: 21; color: "white" }
    }
    // Which way, and who to swap with
    Row {
        id: choices
        visible: b.phase === "fork" || b.phase === "swap"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 40
        spacing: 20
        Repeater {
            model: b.phase === "fork" ? ["Along the trail", "Short cut"] : b.swapChoices.map(o => Game.players[o].name)
            Button3 {
                required property string modelData
                required property int index
                text: modelData
                lit: b.phase === "fork" ? b.forkPick === index : b.target === index
                tint: b.phase === "swap" ? Look.seat[Game.players[b.swapChoices[index]].seat] : Look.card
                onClicked: if (!b.cpuTurn) { if (b.phase === "fork") b.takeFork(index); else b.doSwap(index); }
            }
        }
    }
}
