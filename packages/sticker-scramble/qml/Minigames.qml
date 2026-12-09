pragma Singleton
import QtQuick

// The minigames, and choosing the next one. kind: "ffa" everyone for themselves, "2v2" two teams of two,
// "1v3" one against three. Teams are lists of player indices.
QtObject {
    readonly property var list: [
        { id: "HatRain", name: "Hat Rain", kind: "ffa", rules: "Catch the falling hats. Gold ones are worth three." },
        { id: "IceRink", name: "Ice Rink", kind: "ffa", rules: "Bump the others off the slippery rink. It melts smaller as you go. Last one on wins." },
        { id: "SnackStack", name: "Snack Stack", kind: "ffa", rules: "Press act to drop each snack. Build the tallest stack." },
        { id: "BubblePop", name: "Bubble Pop", kind: "ffa", rules: "Run into the bubbles in your color to pop them." },
        { id: "EchoBeat", name: "Echo Beat", kind: "ffa", rules: "Watch the tune of arrows, then play it back. A miss is out." },
        { id: "SnowballRoll", name: "Snowball Roll", kind: "ffa", rules: "Roll your snowball round the snow to make it bigger; bigger is slower. Bump someone hard to knock snow off theirs. Biggest wins." },
        { id: "LilyHop", name: "Lily Hop", kind: "ffa", rules: "Hop from lily pad to lily pad. Each pad sinks a moment after someone lands on it. Last one dry wins." },
        { id: "FireflyJar", name: "Firefly Jar", kind: "ffa", rules: "Touch a firefly while it glows to catch it. Dark ones slip past. Most in your jar wins." },
        { id: "StickerSnap", name: "Sticker Snap", kind: "ffa", rules: "Press act the moment your sticker shows on the big card: first in gets 2, anyone else 1. Wrong card loses a point." },
        { id: "PaintPatch", name: "Paint Patch", kind: "2v2", rules: "Walk over the tiles to paint them your team's color." },
        { id: "BeachBall", name: "Beach Ball", kind: "2v2", rules: "Push the big ball into the other team's goal." },
        { id: "RopePull", name: "Rope Pull", kind: "2v2", rules: "Press act when the ring is full to pull together." },
        { id: "RaftRace", name: "Raft Race", kind: "2v2", rules: "Press act to paddle; take turns with your partner to go faster. Steer round the rocks. First raft home wins." },
        { id: "FruitBasket", name: "Fruit Basket", kind: "2v2", rules: "Press act by a tree to shake fruit down, walk over it to pick it up, and carry it to your basket. Most fruit wins." },
        { id: "SnowballFort", name: "Snowball Fort", kind: "2v2", rules: "Press act to throw snowballs at the other team's wall. A hit on a player freezes them. Knock their wall down to win." },
        { id: "RollingFruit", name: "Rolling Fruit", kind: "1v3", rules: "One rolls fruit down the lanes and wins by hitting all three. The three dodge until time runs out." },
        { id: "Spotlight", name: "Spotlight", kind: "1v3", rules: "One sweeps the light. Three cross the yard; if two get across, they win. Anyone caught moving in the light goes back." },
        { id: "HideAndSeek", name: "Hide and Seek", kind: "1v3", rules: "Three hide in the bushes; a bush rustles if you move in it. The seeker presses act by a bush to look in. Find all three to win." },
        { id: "SheepRoundup", name: "Sheep Round-up", kind: "1v3", rules: "One is the sheepdog, three are sheep. Sheep run from the dog; the dog wins by getting all three into the pen through its gate." },
        { id: "HoneyHunt", name: "Honey Hunt", kind: "1v3", rules: "One is a bee guarding the honey. Three take honey from the pots and carry it home; a tagged carrier drops it. Bring 7 home to win." }]
    property var recent: []
    property var current: null      // the chosen one, with teams

    function byId(id) { return list.find(g => g.id === id); }
    function choose(onlyId) {
        let pool = list.filter(g => !recent.includes(g.id));
        if (pool.length === 0) pool = list;
        const g = Object.assign({}, onlyId ? byId(onlyId) : pool[Math.floor(Math.random() * pool.length)]);
        recent = recent.concat([g.id]).slice(-5);
        const n = Game.players.length;
        const order = Game.standings();
        if (g.kind === "2v2") g.teams = [[order[0], order[3]], [order[1], order[2]]];       // first and last together
        else if (g.kind === "1v3") { const solo = order[Math.floor(Math.random() * n)]; g.teams = [[solo], order.filter(i => i !== solo)]; }
        else g.teams = [];
        current = g;
        return g;
    }
    function teamText(g) {
        const name = i => Game.players[i].name;
        if (g.kind === "2v2") return name(g.teams[0][0]) + " and " + name(g.teams[0][1]) + " against " + name(g.teams[1][0]) + " and " + name(g.teams[1][1]) + ".";
        if (g.kind === "1v3") return name(g.teams[0][0]) + " against everyone!";
        return "Everyone for themselves!";
    }
    // Stickers for each player from a result: ffa gives 3, 2, 1, 0 by place (ties share the better place);
    // two teams: winners 2 each, a draw 1 each; one against three: the one wins 3, or the three win 1 each.
    function prizes(g, result) {
        const n = Game.players.length;
        const out = new Array(n).fill(0);
        if (g.kind === "ffa") for (let i = 0; i < n; ++i) out[i] = [3, 2, 1, 0][result.ranks[i]] ?? 0;
        else if (g.kind === "2v2") {
            if (result.winner < 0) for (let i = 0; i < n; ++i) out[i] = 1;
            else for (const i of g.teams[result.winner]) out[i] = 2;
        } else {
            if (result.winner === 0) out[g.teams[0][0]] = 3;
            else for (const i of g.teams[1]) out[i] = 1;
        }
        if (Game.lastRound) for (let i = 0; i < n; ++i) out[i] *= 2;
        return out;
    }
}
