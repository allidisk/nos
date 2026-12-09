pragma Singleton
import QtQuick

// The rules and the state of one game. Screens read it and call its functions; the board screen runs the turns.
QtObject {
    id: game
    // Each player: { seat, cpu, level (0 easy, 1 normal, 2 hard), uling (map), name, color, at (space id),
    //                hand: [cards], stickers: [ids], fromGames (stickers won in minigames) }
    // A card: { n: 1-6 } or { special: "swap" | "pinch" | "echo" }
    property var players: []
    property int rounds: 10
    property int round: 1
    property int turn: 0              // whose turn, an index into players
    property int lastMove: 3          // for Echo
    property int revision: 0          // goes up on every change, for bindings
    property var log: []              // what just happened, newest last, for the board's message line
    property bool paused: false       // the pause menu is open: the board and minigames stop
    readonly property bool lastRound: round === rounds

    function changed() { ++revision; }
    function say(text) { log = log.concat([text]).slice(-4); changed(); }

    function start(seated, roundCount) {
        players = seated.map((p, i) => ({
            seat: p.seat, cpu: p.cpu, level: p.level ?? 1, uling: p.uling, name: p.uling.name || Look.seatName[p.seat],
            color: Look.seat[p.seat], at: Trail.startSpace, hand: [drawCard(false), drawCard(false), drawCard(false)],
            stickers: [], fromGames: 0 }));
        rounds = roundCount;
        round = 1;
        turn = 0;
        lastMove = 3;
        log = [];
        changed();
    }

    // Mostly numbers; now and then a special card. Card spaces always give a special one.
    function drawCard(special) {
        if (special || Math.random() < 0.12) return { special: ["swap", "pinch", "echo"][Math.floor(Math.random() * 3)] };
        return { n: 1 + Math.floor(Math.random() * 6) };
    }
    function cardName(c) { return c.special ? ({ swap: "Swap", pinch: "Pinch", echo: "Echo" })[c.special] : String(c.n); }
    function cardHint(c) {
        if (!c.special) return "Move " + c.n;
        return ({ swap: "Trade places with someone", pinch: "Move 3, and take a sticker from the first player you pass",
                  echo: "Move as far as the last card played (" + lastMove + ")" })[c.special];
    }
    // How far a card moves you.
    function stepsOf(c) { return c.special === "swap" ? 0 : c.special === "pinch" ? 3 : c.special === "echo" ? lastMove : c.n; }

    function play(who, index) {
        const p = players[who];
        const c = p.hand[index];
        p.hand.splice(index, 1);
        p.hand.push(drawCard(false));
        if (!c.special || c.special !== "swap") lastMove = stepsOf(c);
        changed();
        return c;
    }

    // Stickers
    function give(who, count, why) {
        const got = [];
        for (let i = 0; i < count; ++i) { const s = Stickers.random(); players[who].stickers.push(s); got.push(s); }
        changed();
        return got;
    }
    function takeRandom(who) {
        const list = players[who].stickers;
        if (list.length === 0) return "";
        const s = list.splice(Math.floor(Math.random() * list.length), 1)[0];
        changed();
        return s;
    }
    // Take the sticker the taker would like most (for Pinch); the taken loses it.
    function pinch(from, to) {
        const list = players[from].stickers;
        if (list.length === 0) return "";
        let best = 0, bestWorth = -1;
        for (let i = 0; i < list.length; ++i) {
            const w = Stickers.worth(players[to].stickers, list[i]) * 10 - Stickers.worth(list.filter((_, j) => j !== i), list[i]);
            if (w > bestWorth) { bestWorth = w; best = i; }
        }
        const s = list.splice(best, 1)[0];
        players[to].stickers.push(s);
        changed();
        return s;
    }
    function score(who) { revision; return Stickers.score(players[who].stickers); }
    function sets(who) { revision; return Stickers.fullSets(players[who].stickers); }

    // Placings: the winner first. Ties keep the order of who has more full sets, then more stickers.
    function standings() {
        revision;
        return players.map((p, i) => i).sort((a, b) => score(b) - score(a) || sets(b) - sets(a) || players[b].stickers.length - players[a].stickers.length);
    }
    function others(who) { return players.map((p, i) => i).filter(i => i !== who); }
    function nearest(who) {
        let best = -1, bestD = 1e9;
        for (const i of others(who)) {
            const a = Trail.space(players[who].at), b = Trail.space(players[i].at);
            const d = Math.hypot(a.x - b.x, a.z - b.z);
            if (d < bestD) { bestD = d; best = i; }
        }
        return best;
    }
}
