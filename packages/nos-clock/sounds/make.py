#!/usr/bin/env python3
"""Synthesizes the nOS Clock tunes. Nothing here is sampled, and the little melodies are our own."""
import math, struct, sys, wave

RATE = 48000

def voice(kind, freq, t, dur):
    """One sample of one note, t seconds in."""
    w = 2 * math.pi * freq * t
    if kind == "soft":
        return (math.sin(w) + 0.3 * math.sin(2 * w)) * min(1, t / 0.04) * math.exp(-2.6 * t / dur)
    if kind == "wood":
        return (math.sin(w) + 0.5 * math.sin(3.93 * w) * math.exp(-40 * t)) * min(1, t / 0.002) * math.exp(-14 * t)
    if kind == "box":
        return (math.sin(w) + 0.35 * math.sin(3 * w) * math.exp(-6 * t) + 0.15 * math.sin(5.4 * w) * math.exp(-12 * t)) * min(1, t / 0.002) * math.exp(-3.2 * t)
    if kind == "bubble":
        return math.sin(2 * math.pi * (freq * t + freq * 2.2 * t * t)) * min(1, t / 0.005) * math.exp(-13 * t)
    if kind == "pluck":
        phase = (freq * t) % 1
        return (4 * abs(phase - 0.5) - 1) * min(1, t / 0.003) * math.exp(-7 * t)
    return math.sin(w) * min(1, t / 0.004)  # beep

def render(notes, length, path):
    buf = [0.0] * int(length * RATE)
    for kind, midi, start, dur, vol in notes:
        freq = 440 * 2 ** ((midi - 69) / 12)
        first = int(start * RATE)
        for i in range(int(dur * RATE)):
            if first + i >= len(buf):
                break
            t = i / RATE
            buf[first + i] += voice(kind, freq, t, dur) * vol * min(1, (dur - t) / 0.01)
    peak = max(abs(x) for x in buf) or 1
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(x / peak * 24000)) for x in buf))

def line(kind, beat, dur, vol, notes, offset=0):
    return [(kind, n, offset + i * beat, dur, vol) for i, n in enumerate(notes) if n]

TUNES = {
    "sunrise": (line("soft", .5, 1.6, .5, [60, 0, 67, 65, 0, 72, 0, 69, 62, 0, 69, 67, 0, 74, 0, 0]) + line("soft", 2, 2.4, .35, [48, 53, 50, 55]), 8.6),
    "woodblocks": (line("wood", .16, .4, .6, [72, 0, 79, 72, 0, 76, 0, 81, 0, 79, 0, 72, 74, 0, 0, 0, 72, 0, 79, 72, 0, 76, 0, 83, 0, 81, 0, 76, 69, 0, 0, 0]), 5.4),
    "musicbox": (line("box", .34, 1.8, .5, [81, 76, 73, 78, 0, 74, 71, 76, 0, 73, 69, 74, 76, 0, 78, 0]) + line("box", 1.36, 2, .3, [57, 59, 54, 52]), 6.4),
    "bubbles": (line("bubble", .21, .35, .6, [60, 0, 67, 64, 0, 0, 72, 0, 69, 0, 62, 0, 0, 65, 74, 0, 70, 0, 0, 0]), 4.6),
    "skip": (line("pluck", .2, .6, .5, [67, 0, 70, 74, 0, 72, 70, 0, 65, 0, 69, 72, 0, 70, 0, 0]) + line("pluck", .8, .7, .45, [43, 46, 41, 46]), 3.5),
    "beeps": ([("beep", 84, g * 1.0 + i * .16, .1, .5) for g in range(3) for i in range(3)], 3.3),
    "timer": ([("box", n, g * 1.1 + i * .12, .9, .5) for g in range(2) for i, n in enumerate([79, 83, 86, 91])], 2.5),
}
for name, (notes, length) in TUNES.items():
    render(notes, length, f"{sys.argv[1]}/{name}.wav")
