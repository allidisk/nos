pragma Singleton
import QtQuick

// The board: a loop of 30 spaces round an island, with two short cuts (stepping stones over the pond,
// and a path over the hill) that are quicker but riskier. Positions are in scene units on the ground (x, z).
QtObject {
    id: trail
    // Kinds along the main loop, from Start. S sticker, D two stickers, G gust, T trade, C card, U surprise.
    readonly property string loop: "SSTSDCSGSUSTSDSCGSSUSDTSCSGSDU"
    readonly property string cutA: "DGDC"      // over the pond, from 5 to 11
    readonly property string cutB: "GDUD"      // over the hill, from 18 to 25
    readonly property var kindOf: ({ S: "sticker", D: "two", G: "gust", T: "trade", C: "card", U: "surprise" })
    readonly property int startSpace: 0

    // Every space: { id, x, y, z, kind, next: [ids], cut: "" | "pond" | "hill" }
    readonly property var spaces: build()

    function build() {
        const out = [];
        const n = loop.length;
        for (let i = 0; i < n; ++i) {
            const t = i / n * 2 * Math.PI;
            // A rounded oblong with a gentle wobble, so it doesn't look drawn with a compass.
            const x = 880 * Math.sin(t) + 40 * Math.sin(3 * t);
            const z = 560 * Math.cos(t) + 30 * Math.cos(5 * t);
            out.push({ id: i, x: x, y: 0, z: z, kind: i === 0 ? "start" : kindOf[loop[i]], next: [(i + 1) % n], cut: "" });
        }
        const cut = (from, to, kinds, name, pull) => {
            const a = out[from], b = out[to];
            const first = out.length;
            for (let k = 0; k < kinds.length; ++k) {
                const f = (k + 1) / (kinds.length + 1);
                const mx = a.x + (b.x - a.x) * f, mz = a.z + (b.z - a.z) * f;
                const bow = Math.sin(f * Math.PI) * pull;      // bend in towards the middle of the island
                out.push({ id: out.length, x: mx * (1 - bow), y: name === "hill" ? 70 * Math.sin(f * Math.PI) : 0, z: mz * (1 - bow), kind: kindOf[kinds[k]], next: [out.length + 1], cut: name });
            }
            out[out.length - 1].next = [to];
            out[from].next = [from + 1, first];
        };
        cut(5, 11, cutA, "pond", 0.55);
        cut(18, 25, cutB, "hill", 0.5);
        // Stand the hill path on the hill: BoardScene draws it as a rounded mound 560 by 420 across and 75 high,
        // in the middle of these spaces.
        const hill = out.filter(s => s.cut === "hill");
        const hx = hill.reduce((a, s) => a + s.x, 0) / hill.length, hz = hill.reduce((a, s) => a + s.z, 0) / hill.length;
        for (const s of hill) s.y = 75 * Math.sqrt(Math.max(0, 1 - ((s.x - hx) / 280) ** 2 - ((s.z - hz) / 210) ** 2)) + 2;
        return out;
    }
    function space(id) { return spaces[id]; }
    // How many steps from a space to another, going forwards the short way; for the computer players.
    function stepsTo(from, to) {
        const seen = { [from]: 0 }, queue = [from];
        while (queue.length) {
            const s = queue.shift();
            if (s === to) return seen[s];
            for (const n of spaces[s].next) if (seen[n] === undefined) { seen[n] = seen[s] + 1; queue.push(n); }
        }
        return 99;
    }
}
