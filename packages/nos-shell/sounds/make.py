#!/usr/bin/env python3
"""Synthesizes every nOS interface sound. Nothing here is sampled."""
import math, struct, sys, wave

RATE = 48000

def render(notes, path):
    total = max(t + d for _, t, d, _, _ in notes) + 0.03
    buf = [0.0] * int(total * RATE)
    for freq, start, dur, kind, vol in notes:
        for i in range(int(dur * RATE)):
            t = i / RATE
            phase = (freq * t) % 1
            s = math.sin(2 * math.pi * phase) if kind == "sine" else 4 * abs(phase - 0.5) - 1
            env = min(1, t / 0.006) * math.exp(-5 * t / dur) * min(1, (dur - t) / 0.004)
            buf[int(start * RATE) + i] += s * env * vol
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x)) * 32000)) for x in buf))

S, T = "sine", "triangle"
SOUNDS = {
    "tick":   [(1250, 0, .04, T, .20)],
    "tap":    [(620, 0, .07, T, .30), (930, .04, .08, T, .30)],
    "open":   [(440, 0, .14, S, .35), (660, .05, .14, S, .35), (990, .10, .16, S, .35)],
    "close":  [(700, 0, .10, S, .35), (470, .06, .12, S, .35)],
    "home":   [(523, 0, .18, S, .35), (784, .07, .22, S, .35)],
    "wall":   [(170, 0, .09, T, .40)],
    "oops":   [(392, 0, .16, T, .35), (370, .11, .16, T, .35), (294, .22, .20, T, .35)],
    "notify": [(784, 0, .16, S, .35), (1047, .09, .16, S, .35), (1319, .18, .30, S, .30)],
    "snap":   [(2100, 0, .03, T, .30), (1500, .035, .04, T, .30), (900, .07, .05, T, .22)],
    "boot":   [(392, 0, .45, S, .28), (587, .12, .45, S, .28), (494, .24, .45, S, .28), (784, .36, .45, S, .28), (1175, .48, .60, S, .28)],
}
for name, notes in SOUNDS.items():
    render(notes, f"{sys.argv[1]}/{name}.wav")
