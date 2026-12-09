#!/usr/bin/env python3
"""Makes Sticker Scramble's music and sounds from scratch: every tune is written out below as notes, and every
sound is built from sine waves and noise. Nothing is sampled. Run it to remake data/sounds:

    python3 tools/make-sounds.py data/sounds

Music is written as WAV and turned into Ogg Vorbis with ffmpeg; short sounds stay WAV, which Qt plays at once.
Plain Python on purpose, so it runs anywhere with no extra modules. It takes a minute or so.
"""
import math, os, random, struct, subprocess, sys, wave

SR = 32000
TAU = 2 * math.pi
NAMES = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
         "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def hz(note):
    """'A4' -> 440.0"""
    name, octave = note[:-1], int(note[-1])
    return 440.0 * 2 ** ((NAMES[name] + 12 * (octave + 1) - 69) / 12)


def midi(note):
    return NAMES[note[:-1]] + 12 * (int(note[-1]) + 1)


def from_midi(m):
    return 440.0 * 2 ** ((m - 69) / 12)


# ---------- instruments: each gives a list of samples for one note

def env_ar(t, d, a=0.005, r=0.06):
    """Attack, hold to the note's length d, then release."""
    if t < a:
        return t / a
    if t > d:
        return max(0.0, 1 - (t - d) / r)
    return 1.0


def marimba(f, d, v=1.0):
    n = int((min(d, 0.6) + 0.5) * SR)
    out = []
    for i in range(n):
        t = i / SR
        e = math.exp(-t * 7) * min(1, t / 0.002)
        s = math.sin(TAU * f * t) + 0.22 * math.sin(TAU * f * 4 * t) * math.exp(-t * 30) + 0.1 * math.sin(TAU * f * 10 * t) * math.exp(-t * 80)
        out.append(s * e * v)
    return out


def bell(f, d, v=1.0):
    n = int((d + 0.8) * SR)
    out = []
    for i in range(n):
        t = i / SR
        e = math.exp(-t * 4.5) * min(1, t / 0.002)
        s = math.sin(TAU * f * t) + 0.45 * math.sin(TAU * f * 2.76 * t) * math.exp(-t * 6) + 0.25 * math.sin(TAU * f * 5.4 * t) * math.exp(-t * 12)
        out.append(s * e * v * 0.7)
    return out


def bass(f, d, v=1.0):
    n = int((d + 0.08) * SR)
    out = []
    for i in range(n):
        t = i / SR
        e = env_ar(t, d, 0.006, 0.07) * (0.55 + 0.45 * math.exp(-t * 4))
        p = TAU * f * t
        s = math.sin(p) - math.sin(3 * p) / 9 + math.sin(5 * p) / 25 + 0.3 * math.sin(2 * p) * math.exp(-t * 10)
        out.append(s * e * v)
    return out


def lead(f, d, v=1.0):
    """A soft square-ish voice with a little vibrato once the note settles, through a gentle low-pass."""
    n = int((d + 0.08) * SR)
    out, ph, lp = [], 0.0, 0.0
    for i in range(n):
        t = i / SR
        vib = 1 + 0.005 * math.sin(TAU * 5.5 * t) * min(1, max(0, (t - 0.15) / 0.2))
        ph += TAU * f * vib / SR
        s = math.sin(ph) + math.sin(3 * ph) / 3.5 + math.sin(5 * ph) / 7 + math.sin(2 * ph) / 6
        lp += (s - lp) * 0.35
        e = env_ar(t, d, 0.012, 0.07) * (0.8 + 0.2 * math.exp(-t * 6))
        out.append(lp * e * v * 0.6)
    return out


def pad(f, d, v=1.0):
    n = int((d + 0.3) * SR)
    out = []
    for i in range(n):
        t = i / SR
        e = env_ar(t, d, 0.15, 0.3)
        s = math.sin(TAU * f * t) + 0.5 * math.sin(TAU * f * 1.003 * 2 * t) + 0.25 * math.sin(TAU * f * 0.998 * 3 * t)
        out.append(s * e * v * 0.4)
    return out


_noise = random.Random(7)


def noise():
    return _noise.uniform(-1, 1)


def kick(v=1.0):
    out, ph = [], 0.0
    for i in range(int(0.28 * SR)):
        t = i / SR
        f = 45 + 95 * math.exp(-t * 30)
        ph += TAU * f / SR
        out.append(math.sin(ph) * math.exp(-t * 14) * v)
    return out


def snare(v=1.0):
    out, hp = [], 0.0
    for i in range(int(0.2 * SR)):
        t = i / SR
        x = noise()
        out.append((0.55 * (x - hp) * math.exp(-t * 22) + 0.5 * math.sin(TAU * 185 * t) * math.exp(-t * 35)) * v)
        hp = x
    return out


def hat(v=1.0):
    out, last = [], 0.0
    for i in range(int(0.06 * SR)):
        t = i / SR
        x = noise()
        out.append((x - last) * 0.5 * math.exp(-t * 70) * v)
        last = x
    return out


def shaker(v=1.0):
    out, last = [], 0.0
    for i in range(int(0.09 * SR)):
        t = i / SR
        x = noise()
        out.append((x - last) * 0.35 * min(1, t / 0.02) * math.exp(-t * 40) * v)
        last = x
    return out


# ---------- arranging

CHORDS = {"": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "maj7": [0, 4, 7, 11], "sus": [0, 5, 7]}


def chord_notes(name, octave):
    root = name[:2] if len(name) > 1 and name[1] in "#b" else name[:1]
    quality = name[len(root):]
    base = NAMES[root] + 12 * (octave + 1)
    return [base + k for k in CHORDS[quality]]


class Track:
    def __init__(self, bpm, bars, loop=True, beats=4):
        self.beat = 60 / bpm
        self.length = int(round(bars * beats * self.beat * SR))
        self.buf = [0.0] * self.length
        self.loop = loop

    def put(self, at_beats, samples, gain=1.0):
        start = int(round(at_beats * self.beat * SR))
        n = self.length
        buf = self.buf
        for k, s in enumerate(samples):
            j = start + k
            if j >= n:
                if not self.loop:
                    break
                j %= n          # tails wrap round to the start, so the loop joins without a click
            buf[j] += s * gain

    def melody(self, notes, voice, gain, start=0.0, transpose=0):
        """notes: (note or None for a rest, length in beats), one after another."""
        at = start
        for note, length in notes:
            if note:
                f = from_midi(midi(note) + transpose)
                self.put(at, voice(f, length * self.beat * 0.92), gain)
            at += length
        return at

    def samples(self):
        return self.buf


def finish(buf, peak=0.85):
    top = max(1e-9, max(abs(x) for x in buf))
    k = peak / top
    out = []
    for x in buf:
        y = x * k
        out.append(math.tanh(y * 1.2) / math.tanh(1.2))   # a soft limit, so nothing clips harshly
    return out


def write_wav(path, buf):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x)) * 32000)) for x in buf))


# ---------- the music

def backing(tr, chords, style, beats=4):
    """chords: one chord name per bar, or (name, beats) pairs."""
    at = 0.0
    seq = [(c, beats) if isinstance(c, str) else c for c in chords]
    for name, length in seq:
        tones = chord_notes(name, 3)
        root = tones[0] - 12 if tones[0] >= midi("E3") else tones[0]
        fifth = root + 7
        steps = int(length * 2)
        for k in range(steps):           # eighth notes
            b = at + k * 0.5
            on_beat = k % 2 == 0
            if style == "calm":
                if k == 0:
                    tr.put(b, bass(from_midi(root), length * tr.beat * 0.95), 0.5)
                    for m in tones:
                        tr.put(b, pad(from_midi(m + 12), length * tr.beat * 0.95), 0.12)
                if on_beat:
                    arp = [tones[0] + 12, tones[1] + 12, tones[2] + 12, tones[1] + 12]
                    tr.put(b, marimba(from_midi(arp[(k // 2) % 4]), 0.4), 0.22)
                tr.put(b, shaker(), 0.12 if on_beat else 0.08)
            elif style == "bounce":
                if k % 4 == 0:
                    tr.put(b, bass(from_midi(root if k % 8 == 0 else fifth), tr.beat * 0.8), 0.55)
                if k % 4 == 2:
                    tr.put(b, bass(from_midi(root + 12), tr.beat * 0.3), 0.3)
                arp = [tones[0] + 12, tones[2] + 12, tones[1] + 12, tones[2] + 12]
                tr.put(b, marimba(from_midi(arp[k % 4]), 0.25), 0.16 if on_beat else 0.11)
                if k % 4 == 0:
                    tr.put(b, kick(), 0.5)
                if k % 4 == 2:
                    tr.put(b, snare(), 0.18)
                if not on_beat:
                    tr.put(b, hat(), 0.22)
            elif style == "drive":
                tr.put(b, bass(from_midi(root if k % 4 != 3 else fifth), tr.beat * 0.42), 0.5)
                if on_beat:
                    tr.put(b, kick(), 0.55)
                if k % 4 == 2:
                    tr.put(b, snare(), 0.35)
                tr.put(b, hat(), 0.3 if not on_beat else 0.15)
                if not on_beat:
                    for m in tones:
                        tr.put(b, marimba(from_midi(m + 12), 0.15), 0.07)
            elif style == "party":
                if on_beat:
                    tr.put(b, bass(from_midi(root if (k // 2) % 2 == 0 else fifth), tr.beat * 0.6), 0.55)
                if k % 4 == 0:
                    tr.put(b, kick(), 0.5)
                if k % 4 == 2:
                    tr.put(b, snare(), 0.3)
                tr.put(b, hat(), 0.2 if on_beat else 0.28)
                arp = [tones[0] + 12, tones[1] + 12, tones[2] + 12, tones[0] + 24]
                tr.put(b, marimba(from_midi(arp[k % 4]), 0.25), 0.14)
        at += length


def song_title():
    tr = Track(96, 8)
    backing(tr, ["C", "Am", "F", "G", "C", "Am", ("F", 2), ("G", 2), "C"], "calm")
    tr.melody([("E5", 2), ("G5", 1), ("E5", 1), ("C5", 2), ("A4", 2), ("F5", 1.5), ("E5", 0.5), ("D5", 1), ("C5", 1),
               ("D5", 3), (None, 1), ("E5", 2), ("G5", 1), ("C6", 1), ("B5", 1), ("A5", 1), ("E5", 2),
               ("F5", 1), ("A5", 1), ("G5", 1), ("D5", 1), ("C5", 3), (None, 1)], bell, 0.32)
    return tr.samples()


def song_board():
    tr = Track(100, 16)
    backing(tr, ["F", "Dm", "Bb", "C", "F", "Am", "Bb", "C", "Dm", "Bb", "F", "C", "Bb", "C", "F", "F"], "bounce")
    tr.melody([("A4", 1), ("C5", 0.5), ("A4", 0.5), ("F4", 1), ("G4", 1),
               ("A4", 1.5), ("F4", 0.5), ("D4", 2),
               ("D5", 1), ("C5", 0.5), ("Bb4", 0.5), ("A4", 1), ("G4", 1),
               ("E4", 0.5), ("F4", 0.5), ("G4", 1), ("C5", 2),
               ("A4", 1), ("C5", 0.5), ("A4", 0.5), ("F5", 1), ("E5", 0.5), ("D5", 0.5),
               ("C5", 1.5), ("A4", 0.5), ("E4", 2),
               ("F4", 0.5), ("G4", 0.5), ("A4", 0.5), ("Bb4", 0.5), ("D5", 1), ("C5", 1),
               ("G4", 1), ("A4", 0.5), ("G4", 0.5), ("E4", 2),
               ("F4", 1), ("A4", 1), ("D5", 1.5), ("C5", 0.5),
               ("Bb4", 1), ("D5", 1), ("F5", 2),
               ("E5", 0.5), ("F5", 0.5), ("E5", 0.5), ("C5", 0.5), ("A4", 1), ("C5", 1),
               ("G4", 3), (None, 1),
               ("D5", 1), ("Bb4", 1), ("F4", 1), ("Bb4", 1),
               ("C5", 1), ("E5", 1), ("G5", 1.5), ("E5", 0.5),
               ("F5", 1), ("C5", 1), ("A4", 1), ("C5", 1),
               ("F4", 2), (None, 2)], lead, 0.34)
    return tr.samples()


def song_game():
    tr = Track(140, 16)
    part = ["G", "Em", "C", "D", "G", "Em", ("C", 2), ("D", 2), "G"]
    backing(tr, part + part, "drive")
    tune = [("G4", 0.5), ("B4", 0.5), ("D5", 0.5), ("B4", 0.5), ("G5", 1), ("D5", 1),
            ("E5", 0.5), ("D5", 0.5), ("B4", 0.5), ("G4", 0.5), ("E4", 1), ("G4", 1),
            ("C5", 0.5), ("E5", 0.5), ("G5", 0.5), ("E5", 0.5), ("C5", 0.5), ("E5", 0.5), ("G5", 1),
            ("F#5", 1), ("E5", 0.5), ("D5", 0.5), ("A4", 2),
            ("B4", 0.5), ("D5", 0.5), ("G5", 0.5), ("D5", 0.5), ("B4", 1), ("G4", 1),
            ("B4", 0.5), ("G4", 0.5), ("E4", 0.5), ("G4", 0.5), ("B4", 1), ("E5", 1),
            ("E5", 0.5), ("E5", 0.5), ("C5", 1), ("F#5", 0.5), ("F#5", 0.5), ("D5", 1),
            ("G5", 1.5), ("D5", 0.5), ("G4", 2)]
    end = tr.melody(tune, lead, 0.3)
    tr.melody(tune, marimba, 0.34, start=end, transpose=12)
    return tr.samples()


def song_end():
    tr = Track(120, 8)
    backing(tr, ["D", "Bm", "G", "A", "D", "G", "A", "D"], "party")
    tr.melody([("F#5", 0.5), ("A5", 0.5), ("D6", 1), ("A5", 0.5), ("F#5", 0.5), ("D5", 1),
               ("F#5", 1), ("D5", 0.5), ("B4", 0.5), ("F#4", 2),
               ("G4", 0.5), ("B4", 0.5), ("D5", 0.5), ("G5", 0.5), ("B5", 1), ("G5", 1),
               ("A5", 1), ("G5", 0.5), ("F#5", 0.5), ("E5", 2),
               ("F#5", 0.5), ("A5", 0.5), ("D6", 1), ("A5", 0.5), ("F#5", 0.5), ("D5", 1),
               ("G5", 1), ("B5", 1), ("D6", 1), ("B5", 1),
               ("C#6", 1), ("B5", 0.5), ("A5", 0.5), ("G5", 0.5), ("F#5", 0.5), ("E5", 1),
               ("D5", 3), (None, 1)], lead, 0.3, transpose=-12)
    return tr.samples()


# ---------- short tunes

def jingle(bpm, notes, voice, chord=None, chord_at=0.0, chord_len=2.0, gain=0.5, tail=1.0):
    beats = sum(l for _, l in notes) + tail
    tr = Track(bpm, beats, loop=False, beats=1)
    end = tr.melody(notes, voice, gain)
    if chord:
        for m in chord_notes(chord, 4):
            tr.put(chord_at, pad(from_midi(m), chord_len * tr.beat), 0.2)
            tr.put(chord_at, marimba(from_midi(m), 0.4), 0.18)
        tr.put(chord_at, bass(from_midi(chord_notes(chord, 2)[0]), chord_len * tr.beat), 0.4)
    return tr.samples()


def fade_out(buf, secs=0.05):
    n = int(secs * SR)
    for k in range(min(n, len(buf))):
        buf[-1 - k] *= k / n
    return buf


# ---------- sounds

def gen(secs, f):
    return [f(i / SR, i) for i in range(int(secs * SR))]


def sweep(f0, f1, secs, shape=lambda t: t, voice=lambda p: math.sin(p), decay=8.0, attack=0.004):
    out, ph = [], 0.0
    for i in range(int(secs * SR)):
        t = i / SR
        f = f0 + (f1 - f0) * shape(t / secs)
        ph += TAU * f / SR
        out.append(voice(ph) * math.exp(-t * decay) * min(1, t / attack))
    return out


def mix(*parts):
    """parts: (start seconds, samples, gain)"""
    n = max(int(s * SR) + len(p) for s, p, _ in parts)
    out = [0.0] * n
    for s, p, g in parts:
        o = int(s * SR)
        for k, x in enumerate(p):
            out[o + k] += x * g
    return out


def filtered_noise(secs, cutoff, gain_env):
    """Noise through a one-pole low-pass whose cutoff (0-1) and loudness follow functions of t (0-1)."""
    out, lp = [], 0.0
    n = int(secs * SR)
    for i in range(n):
        u = i / n
        lp += (noise() - lp) * cutoff(u)
        out.append(lp * gain_env(u))
    return out


def sounds():
    s = {}
    s["tap"] = gen(0.05, lambda t, i: (math.sin(TAU * 1700 * t) * 0.8 + noise() * 0.15) * math.exp(-t * 90))
    s["pick"] = marimba(hz("G5"), 0.12)[: int(0.3 * SR)]
    s["open"] = mix((0, bell(hz("C6"), 0.05), 0.6), (0.07, bell(hz("G6"), 0.1), 0.5))[: int(0.7 * SR)]
    s["close"] = mix((0, bell(hz("G5"), 0.05), 0.5), (0.07, bell(hz("C5"), 0.1), 0.5))[: int(0.7 * SR)]
    s["play"] = mix((0, filtered_noise(0.12, lambda u: 0.1 + 0.5 * u, lambda u: math.sin(math.pi * u)), 0.5),
                    (0.06, marimba(hz("C6"), 0.1), 0.6))[: int(0.5 * SR)]
    s["step"] = gen(0.09, lambda t, i: (math.sin(TAU * 880 * t) + 0.5 * math.sin(TAU * 1390 * t)) * math.exp(-t * 55) * min(1, t / 0.001))
    s["sticker"] = mix(*[(k * 0.06, bell(hz(n), 0.05), 0.45) for k, n in enumerate(["C6", "E6", "G6", "C7"])])
    s["two"] = mix(*[(k * 0.055, bell(hz(n), 0.05), 0.4) for k, n in enumerate(["C6", "E6", "G6", "C7", "E7", "G7"])])
    s["gust"] = filtered_noise(1.0, lambda u: 0.02 + 0.18 * math.sin(math.pi * u) ** 2, lambda u: math.sin(math.pi * u) ** 1.5 * 1.6)
    s["swap"] = mix((0, sweep(380, 760, 0.25, decay=4), 0.45), (0, sweep(760, 380, 0.25, decay=4), 0.45),
                    (0.22, marimba(hz("E5"), 0.1), 0.4), (0.3, marimba(hz("A5"), 0.1), 0.4))[: int(0.8 * SR)]
    shuffle = [(k * 0.07, filtered_noise(0.05, lambda u: 0.45, lambda u: (1 - u) ** 2), 0.6) for k in range(3)]
    s["card"] = mix(*shuffle, (0.24, bell(hz("A6"), 0.05), 0.4))
    s["surprise"] = mix((0, sweep(300, 1300, 0.55, shape=lambda u: u * u, voice=lambda p: math.sin(p + 0.8 * math.sin(p * 0.02)), decay=1.5), 0.4),
                        (0.5, bell(hz("E6"), 0.1), 0.45), (0.58, bell(hz("A6"), 0.2), 0.45))
    s["pinch"] = mix((0, sweep(900, 300, 0.12, decay=12), 0.5), (0.1, bell(hz("G6"), 0.05), 0.45))
    s["count"] = gen(0.2, lambda t, i: math.sin(TAU * 660 * t) * min(1, t / 0.004) * (1 if t < 0.15 else max(0, 1 - (t - 0.15) / 0.05)) * 0.6)
    s["go"] = gen(0.5, lambda t, i: (math.sin(TAU * 990 * t) + 0.4 * math.sin(TAU * 1980 * t)) * min(1, t / 0.004) * math.exp(-t * 3) * 0.5)
    tweet = lambda t, i: math.sin(TAU * (2100 + 120 * math.sin(TAU * 30 * t)) * t) * min(1, t / 0.01) * 0.5
    s["whistle"] = mix((0, fade_out(gen(0.16, tweet), 0.02), 0.8), (0.22, fade_out(gen(0.42, tweet), 0.08), 0.8))
    s["pop"] = sweep(380, 1300, 0.07, shape=lambda u: u ** 0.5, decay=40, attack=0.001)
    s["point"] = bell(hz("E6"), 0.05)[: int(0.5 * SR)]
    s["bump"] = mix((0, sweep(160, 60, 0.18, decay=18, attack=0.002), 0.8),
                    (0, filtered_noise(0.06, lambda u: 0.3, lambda u: 1 - u), 0.3))
    s["join"] = mix((0, marimba(hz("G4"), 0.1), 0.4), (0.07, marimba(hz("C5"), 0.1), 0.4), (0.14, marimba(hz("E5"), 0.2), 0.45))
    s["miss"] = mix((0, marimba(hz("E4"), 0.1), 0.45), (0.12, marimba(hz("C4"), 0.3), 0.45))
    # Short tunes
    s["round"] = jingle(150, [("C5", 0.5), ("E5", 0.5), ("G5", 0.5), ("C6", 1.5)], marimba, chord="C", chord_at=1.5, gain=0.55)
    s["lastround"] = jingle(120, [("A4", 0.5), ("C5", 0.5), ("E5", 0.5), ("A5", 1), ("G5", 0.5), ("F5", 0.5), ("E5", 0.5), ("G5", 2)],
                            lead, chord="G", chord_at=4.0, chord_len=2, gain=0.5)
    s["fanfare"] = jingle(140, [("G4", 0.33), ("G4", 0.33), ("G4", 0.34), ("C5", 1), ("E5", 0.5), ("G5", 1.5)], lead,
                          chord="C", chord_at=2.0, chord_len=1.5, gain=0.45)
    s["win"] = jingle(130, [("C5", 0.5), ("E5", 0.5), ("G5", 0.5), ("C6", 1), ("B5", 0.5), ("C6", 0.5), ("D6", 0.5), ("E6", 2)],
                      lead, chord="C", chord_at=4.0, chord_len=2.5, gain=0.45, tail=1.5)
    s["turn"] = mix((0, marimba(hz("E5"), 0.1), 0.4), (0.09, marimba(hz("A5"), 0.15), 0.4))
    # Echo Beat: one marimba note for each arrow.
    for d, n in [("up", "C6"), ("right", "E5"), ("down", "G4"), ("left", "A5")]:
        s["note-" + d] = marimba(hz(n), 0.25)[: int(0.6 * SR)]
    return s


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "data/sounds"
    os.makedirs(out_dir, exist_ok=True)
    for name, buf in sounds().items():
        write_wav(os.path.join(out_dir, name + ".wav"), finish(fade_out(buf, 0.01), 0.8))
        print("sound", name)
    for name, make in [("title", song_title), ("board", song_board), ("game", song_game), ("end", song_end)]:
        wav = os.path.join(out_dir, name + "-music.wav")
        write_wav(wav, finish(make(), 0.8))
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "4",
                        os.path.join(out_dir, "music-" + name + ".ogg")], check=True)
        os.remove(wav)
        print("music", name)


if __name__ == "__main__":
    main()
