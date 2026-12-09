import QtQuick

// What every minigame is built on. The host sets players and teams, shows the rules and counts down,
// then sets running. The game calls finish() with its result once:
//   everyone for themselves: { ranks: [place of each player, 0 first; ties share a place] }
//   teams: { winner: 0 or 1 (index into teams), or -1 for a draw }
Item {
    id: mini
    property var players: Game.players
    property var teams: []
    property bool running: false
    property real length: 30            // seconds, for games that run against the clock
    property real elapsed: 0           // seconds played so far
    property real timeLeft: length
    property bool over: false
    property bool noClock: false        // games that end by themselves, not by the clock
    signal finished(var result)
    function finish(result) { if (over) return; over = true; running = false; finished(result); }
    // Places from scores, highest first, ties sharing a place.
    function ranksFrom(scores) { return scores.map(s => scores.filter(t => t > s).length); }
    function teamOf(i) { return teams.length ? teams.findIndex(t => t.includes(i)) : -1; }
    function color(i) { return Look.seat[players[i].seat]; }
    // How the computer plays: a small delay and some wobble by level.
    function level(i) { return players[i].level ?? 1; }
    function axis(i) { return Seats.axis(players[i].seat); }
    // One of three values by the computer's level: easy, normal, hard.
    function byLevel(i, easy, normal, hard) { return [easy, normal, hard][level(i)]; }
    // Where player i wants to go this frame, as { x, z } up to length 1: a person's stick, or for the computer
    // a step from p toward (tx, tz) at its level's pace. A computer with no target (tx null) stands still.
    function steer(i, p, tx, tz) {
        if (!players[i].cpu) {
            const a = axis(i), d = Math.hypot(a.x, a.y);
            return d > 1 ? { x: a.x / d, z: a.y / d } : { x: a.x, z: a.y };
        }
        if (tx === null || tx === undefined) return { x: 0, z: 0 };
        const dx = tx - p.x, dz = tz - p.z, d = Math.hypot(dx, dz);
        if (d < 6) return { x: 0, z: 0 };
        const s = byLevel(i, 0.65, 0.85, 1) * Math.min(1, d / 40);
        return { x: dx / d * s, z: dz / d * s };
    }
    // Push things (anything with x and z) apart so they don't stand inside each other.
    function apart(list, gap) {
        for (let i = 0; i < list.length; ++i) for (let j = i + 1; j < list.length; ++j) {
            const a = list[i], b = list[j];
            if (!a || !b || a.gone || b.gone) continue;
            const dx = b.x - a.x, dz = b.z - a.z, d = Math.hypot(dx, dz);
            if (d < gap && d > 0.01) { const k = (gap - d) / 2; a.x -= dx / d * k; a.z -= dz / d * k; b.x += dx / d * k; b.z += dz / d * k; }
        }
    }
    // Keep p on a round floor of radius r, or a square one of half-size h.
    function inRound(p, r) { const d = Math.hypot(p.x, p.z); if (d > r) { p.x *= r / d; p.z *= r / d; } }
    function inBox(p, hx, hz) { p.x = Math.max(-hx, Math.min(hx, p.x)); p.z = Math.max(-hz, Math.min(hz, p.z)); }
    // Called each frame while running, with the time since the last one (seconds).
    signal tick(real dt)
    // A button press from a person playing (never the computer), while the game runs.
    signal pressed(int i, string btn)
    Connections {
        target: Seats
        function onPress(seat, btn) {
            if (!mini.running) return;
            const i = mini.players.findIndex(p => p.seat === seat && !p.cpu);
            if (i >= 0) mini.pressed(i, btn);
        }
    }
    // For trying things out: --speed 4 runs minigames four times as fast.
    readonly property real speed: { const a = Qt.application.arguments, k = a.indexOf("--speed"); return k >= 0 ? Number(a[k + 1]) : 1; }
    function hop(t) { if (t) { t.figure.action = ""; t.figure.action = "hop"; } }
    FrameAnimation {
        running: mini.running
        onTriggered: {
            // Small steps, so a slow computer drawing few frames still plays at the right speed.
            let left = Math.min(0.5, frameTime) * mini.speed;
            while (left > 0 && mini.running) {
                const dt = Math.min(0.04, left);
                left -= dt;
                mini.elapsed += dt;
                mini.timeLeft = Math.max(0, mini.timeLeft - dt);
                mini.tick(dt);
            }
        }
    }
}
