#!/usr/bin/env python3
"""Composes the base game's music: dark synthwave crossed with industrial, everything synthesized here.

    python3 tools/music/compose.py [out_dir]      # default: mods/core/sounds/music

Writes menu.ogg, run_atmo.ogg, run_rhythm.ogg, run_synth.ogg, run_perc.ogg and boss.ogg (stereo,
32 kHz). Python's standard library only, plus ffmpeg for the Vorbis encoding. The output is the same
on every run.

Every loop is rendered into a circular buffer: a note's tail, an echo or a reverb that runs past the
end comes back at the start, so the last sample leads into the first like any other pair of samples.
The four run layers have one tempo and one length, so any mix of them stays in step.

Check the result with tools/music/measure.py.
"""
import array
import math
import os
import random
import subprocess
import sys
import tempfile
import wave

SR = 32000
TABLE = 4096
TAU = 2.0 * math.pi

# name -> (bpm, bars, target RMS in dBFS, peak ceiling in dBFS). tools/music/measure.py and the
# definitions in mods/core/main.gd name the same tempos and lengths.
TRACKS = {
    "menu": (96, 12, -17.0, -3.0),
    "run_atmo": (120, 16, -23.0, -8.0),
    "run_rhythm": (120, 16, -20.5, -7.0),
    "run_synth": (120, 16, -21.0, -7.0),
    "run_perc": (120, 16, -21.0, -7.0),
    "boss": (150, 16, -15.5, -2.0),
}

# The run's harmony, two bars a chord (MIDI notes): E minor with a flat second before it turns round.
RUN_CHORDS = [[40, 47, 52, 55], [36, 43, 52, 55], [45, 52, 57, 60], [38, 45, 54, 57],
    [40, 47, 55, 59], [36, 43, 52, 59], [41, 48, 53, 57], [35, 42, 51, 54]]
MENU_CHORDS = [[40, 47, 55, 59], [36, 43, 52, 55], [45, 52, 60, 64], [35, 42, 51, 57]]
# The boss: E phrygian, a bar each, over and over.
BOSS_ROOTS = [28, 28, 29, 28, 31, 29, 28, 34]


def hz(note):
    return 440.0 * 2.0 ** ((note - 69) / 12.0)


def db(x):
    return 10.0 ** (x / 20.0)


# --- Oscillators -------------------------------------------------------------

_tables = {}


def table(shape, harmonics):
    """One cycle of a band-limited wave."""
    key = (shape, harmonics)
    if key not in _tables:
        out = [0.0] * TABLE
        for h in range(1, harmonics + 1):
            if shape == "square" and h % 2 == 0:
                continue
            a = 1.0 / h
            for i in range(TABLE):
                out[i] += a * math.sin(TAU * h * i / TABLE)
        peak = max(abs(v) for v in out)
        _tables[key] = [v / peak for v in out]
    return _tables[key]


def osc(freq, n, shape="saw", top=7000.0, phase=0.0):
    harmonics = 1 if shape == "sine" else max(1, min(48, int(top / freq)))
    t = table("saw" if shape == "sine" else shape, harmonics)
    inc = freq * TABLE / SR
    start = phase * TABLE
    return [t[int(start + i * inc) & (TABLE - 1)] for i in range(n)]


def envelope(sound, attack, release):
    """Linear fade in over `attack` seconds and out over the last `release`."""
    n = len(sound)
    a = min(int(attack * SR), n)
    r = min(int(release * SR), n)
    for i in range(a):
        sound[i] *= i / a
    for i in range(r):
        sound[n - 1 - i] *= i / r
    return sound


def decay(sound, tau, attack=0.002):
    k = math.exp(-1.0 / (tau * SR))
    g = 1.0
    a = int(attack * SR)
    for i in range(len(sound)):
        sound[i] *= g * (i / a if i < a else 1.0)
        g *= k
    return envelope(sound, 0.0, 0.004)


# --- Filters -----------------------------------------------------------------

def lowpass(x, cutoff, q=0.8, sweep=None, sweep_tau=0.08):
    """Resonant low-pass (state variable, run twice per sample). With `sweep` the cutoff starts there
    and falls to `cutoff`."""
    low = band = 0.0
    out = [0.0] * len(x)
    damp = 1.0 / q
    f = 2.0 * math.sin(math.pi * min(cutoff, SR * 0.3) / (SR * 2))
    fall = math.exp(-1.0 / (sweep_tau * SR))
    extra = (min(sweep, SR * 0.3) - cutoff) if sweep else 0.0
    for i, v in enumerate(x):
        if sweep:
            f = 2.0 * math.sin(math.pi * (cutoff + extra) / (SR * 2))
            extra *= fall
        for _ in range(2):
            low += f * band
            band += f * (v - low - damp * band)
        out[i] = low
    return out


def highpass(x, cutoff):
    k = math.exp(-TAU * cutoff / SR)
    y = prev = 0.0
    out = [0.0] * len(x)
    for i, v in enumerate(x):
        y = k * (y + v - prev)
        prev = v
        out[i] = y
    return out


def drive(x, amount):
    norm = math.tanh(amount)
    return [math.tanh(v * amount) / norm for v in x]


def noise(n, rng):
    r = rng.random
    return [r() * 2.0 - 1.0 for _ in range(n)]


# --- The loop ----------------------------------------------------------------

class Loop:
    def __init__(self, bpm, bars):
        self.beat = round(SR * 60 / bpm)
        assert self.beat * bpm == SR * 60, "a beat must be a whole number of samples"
        self.bar = self.beat * 4
        self.step = self.beat // 4
        self.bars = bars
        self.n = self.bar * bars
        self.ch = [[0.0] * self.n, [0.0] * self.n]

    def put(self, sound, at, gain=1.0, pan=0.0):
        """Adds a sound at sample `at`; what runs past the end goes on from the start."""
        gains = (gain * math.cos((pan + 1) * math.pi / 4) * 1.414,
            gain * math.sin((pan + 1) * math.pi / 4) * 1.414)
        for buf, g in zip(self.ch, gains):
            i = at % self.n
            done = 0
            while done < len(sound):
                k = min(len(sound) - done, self.n - i)
                buf[i:i + k] = [b + s * g for b, s in zip(buf[i:i + k], sound[done:done + k])]
                done += k
                i = 0

    def mix(self, other, gain=1.0):
        for c in range(2):
            self.ch[c] = [a + b * gain for a, b in zip(self.ch[c], other.ch[c])]

    def filtered(self, fn):
        """Runs a filter over the loop as it sounds the second time round."""
        for c in range(2):
            self.ch[c] = fn(self.ch[c] * 2)[self.n:]

    def echo(self, seconds, feedback, wet):
        """Ping-pong echo."""
        d = int(seconds * SR)
        n = self.n
        send = [[0.0] * n, [0.0] * n]
        for _ in range(3):
            for i in range(n):
                j = (i - d) % n
                send[0][i] = self.ch[1][j] * wet + send[1][j] * feedback
                send[1][i] = self.ch[0][j] * wet + send[0][j] * feedback
        for c in range(2):
            self.ch[c] = [a + b for a, b in zip(self.ch[c], send[c])]

    def reverb(self, wet, feedback=0.78):
        n = self.n
        for c, delays in enumerate(((1117, 1356, 1617, 1873), (1188, 1422, 1699, 1949))):
            dry = self.ch[c]
            total = [0.0] * n
            for d in delays:
                line = [0.0] * d
                damp = 0.0
                # The first round only fills the line with the tail that comes back at the start.
                for t in range(2 * n):
                    k = t % d
                    out = line[k]
                    damp = out * 0.6 + damp * 0.4
                    line[k] = dry[t % n] + damp * feedback
                    if t >= n:
                        total[t - n] += out
            self.ch[c] = [a + b * wet / 4 for a, b in zip(dry, total)]

    def pump(self, depth, release=0.16):
        """Ducks everything on each beat, as a side-chain to the kick would."""
        shape = [1.0 - depth * math.exp(-i / (release * SR)) * min(1.0, (self.beat - i) / 200.0)
            * min(1.0, i / 60.0) for i in range(self.beat)]
        for c in range(2):
            self.ch[c] = [v * shape[i % self.beat] for i, v in enumerate(self.ch[c])]

    def master(self, rms_db, peak_db):
        """Takes out DC and sub-sonics, then sets the loudness, rounding the peaks off under the
        ceiling."""
        self.filtered(lambda x: highpass(x, 28.0))
        ceiling = db(peak_db)
        rms = math.sqrt(sum(v * v for c in self.ch for v in c) / (2 * self.n))
        gain = db(rms_db) / rms
        for c in range(2):
            self.ch[c] = [ceiling * math.tanh(v * gain / ceiling) for v in self.ch[c]]


# --- Instruments -------------------------------------------------------------

def pad(loop, chord, at, length, gain, cutoff, rng, attack=1.0, release=1.6):
    n = int(length + release * SR)
    for j, note in enumerate(chord):
        for side, detune in ((-0.7, 0.996), (0.7, 1.004), (0.0, 1.0)):
            tone = osc(hz(note + 12) * detune, n, "saw", 5000.0, rng.random())
            tone = envelope(lowpass(tone, cutoff, 0.7), attack, release)
            loop.put(tone, at, gain / (1 + j * 0.25), side)


def bass_note(note, seconds, bright, accent=1.0):
    n = int(seconds * SR)
    body = [a * 0.6 + b * 0.35 for a, b in zip(osc(hz(note), n, "saw", 4000.0),
        osc(hz(note) * 1.007, n, "square", 4000.0))]
    body = lowpass(body, 180.0, 2.2, sweep=bright * accent, sweep_tau=0.05)
    sub = osc(hz(note), n, "sine")
    return envelope(drive([a + b * 0.45 for a, b in zip(body, sub)], 1.6), 0.003, 0.02)


def pluck(note, seconds=0.22, shape="square", bright=3200.0):
    n = int(seconds * SR)
    return decay(lowpass(osc(hz(note), n, shape, 6000.0), 500.0, 1.4, sweep=bright, sweep_tau=0.04), 0.09)


def lead(note, seconds, rng, bright=2600.0):
    n = int(seconds * SR)
    out = [0.0] * n
    for detune in (0.993, 1.0, 1.007):
        out = [a + b / 3 for a, b in zip(out, osc(hz(note) * detune, n, "saw", 6000.0, rng.random()))]
    return envelope(drive(lowpass(out, bright, 1.1), 2.2), 0.02, min(0.15, seconds * 0.4))


def kick(hard=1.0):
    n = int(0.36 * SR)
    phase = 0.0
    out = [0.0] * n
    for i in range(n):
        phase += TAU * (46.0 + 130.0 * math.exp(-i / (0.028 * SR))) / SR
        out[i] = math.sin(phase)
    return decay(drive(out, 1.0 + 1.6 * hard), 0.13, 0.001)


def snare(rng):
    n = int(0.28 * SR)
    hiss = lowpass(highpass(noise(n, rng), 900.0), 6500.0, 0.7)
    body = decay(osc(178.0, n, "sine"), 0.05)
    out = [a * 0.9 + b * 0.7 for a, b in zip(decay(hiss, 0.085), body)]
    return drive(out, 1.8)


def hat(rng, open_=False):
    n = int((0.18 if open_ else 0.06) * SR)
    return decay(highpass(highpass(noise(n, rng), 6500.0), 6500.0), 0.06 if open_ else 0.015)


def clank(base, rng, seconds=0.5, tau=0.11):
    """Struck metal: partials that are not harmonics, over a burst of noise."""
    n = int(seconds * SR)
    out = [0.0] * n
    for ratio, amp in ((1.0, 1.0), (1.47, 0.8), (2.09, 0.65), (2.56, 0.5), (3.91, 0.35), (5.33, 0.2)):
        tone = decay(osc(base * ratio, n, "sine", phase=rng.random()), tau / math.sqrt(ratio), 0.0005)
        out = [a + b * amp for a, b in zip(out, tone)]
    hit = decay(highpass(noise(n, rng), 2500.0), 0.008, 0.0005)
    return drive([a * 0.5 + b * 0.6 for a, b in zip(out, hit)], 2.0)


def swell(seconds, rng, cutoff):
    """A rising rush of noise that leads into the next section."""
    n = int(seconds * SR)
    out = lowpass(noise(n, rng), cutoff, 1.2)
    return [v * (i / n) ** 3 for i, v in enumerate(envelope(out, 0.0, 0.01))]


def drone(loop, note, gain, throbs):
    """A low tone under the whole loop, throbbing a whole number of times in it."""
    # A frequency with a whole number of cycles in the loop, so the drone itself has no seam.
    cycles = round(hz(note) * loop.n / SR)
    for c, extra in ((0, 0), (1, 1)):
        f = (cycles + extra) / loop.n
        g = (cycles * 2 + 1) / loop.n
        ch = loop.ch[c]
        for i in range(loop.n):
            lfo = 0.75 + 0.25 * math.sin(TAU * throbs * i / loop.n)
            ch[i] += gain * lfo * (math.sin(TAU * f * i) + 0.25 * math.sin(TAU * g * i))


def wind(loop, gain, rng, gusts):
    for c in range(2):
        dark = Loop.__new__(Loop)
        dark.n = loop.n
        dark.ch = [noise(loop.n, rng), [0.0] * loop.n]
        dark.ch[0] = lowpass(dark.ch[0] * 2, 700.0, 1.6)[loop.n:]
        offset = c * 1.7
        loop.ch[c] = [a + gain * b * (0.55 + 0.45 * math.sin(TAU * gusts * i / loop.n + offset))
            for i, (a, b) in enumerate(zip(loop.ch[c], dark.ch[0]))]


# --- Tracks ------------------------------------------------------------------

def run_atmo(loop, rng):
    for i, chord in enumerate(RUN_CHORDS):
        pad(loop, chord, i * 2 * loop.bar, 2 * loop.bar, 0.11, 1100.0, rng)
    # A far, high bell every other chord.
    for i, note in enumerate((76, 79, 74, 71)):
        bell = decay(osc(hz(note), 3 * SR, "sine"), 0.9, 0.004)
        loop.put(bell, i * 4 * loop.bar + loop.bar + 2 * loop.beat, 0.09, -0.5 if i % 2 else 0.5)
    drone(loop, 28, 0.16, 8)
    wind(loop, 0.1, rng, 3)
    loop.echo(loop.beat * 3 / 4 / SR, 0.35, 0.18)
    loop.reverb(0.5, 0.82)


def run_rhythm(loop, rng):
    # Which sixteenths of a bar the bass plays, and how hard.
    pattern = {0: 1.0, 2: 0.6, 3: 0.8, 4: 0.5, 6: 0.9, 8: 1.0, 10: 0.6, 11: 0.8, 12: 0.5, 14: 0.9, 15: 0.6}
    arp = Loop(120, loop.bars)
    for bar in range(loop.bars):
        chord = RUN_CHORDS[bar // 2]
        root = chord[0] - 12 if chord[0] >= 40 else chord[0]
        for s, accent in pattern.items():
            note = root + (12 if s in (6, 14) and bar % 2 else 0)
            loop.put(bass_note(note, loop.step * 0.95 / SR, 1100.0, accent), bar * loop.bar + s * loop.step,
                0.42 * (0.7 + 0.3 * accent))
        tones = [chord[1] + 24, chord[2] + 12, chord[3] + 12, chord[1] + 24]
        order = (0, 1, 2, 3, 2, 1) if bar % 4 < 2 else (3, 1, 0, 2, 1, 2)
        for s in range(16):
            arp.put(pluck(tones[order[s % 6]]), bar * loop.bar + s * loop.step,
                0.12 if s % 4 else 0.17, -0.45 if s % 2 else 0.45)
        for beat in range(4):
            loop.put(kick(0.3), bar * loop.bar + beat * loop.beat, 0.34)
    arp.echo(loop.beat * 3 / 4 / SR, 0.45, 0.35)
    arp.reverb(0.18)
    loop.mix(arp)


def run_synth(loop, rng):
    stabs = Loop(120, loop.bars)
    for i, chord in enumerate(RUN_CHORDS):
        at = i * 2 * loop.bar
        for start, length in ((0, 6), (6, 6), (12, 4), (16, 10), (28, 4)):
            voices = [chord[0] + 12, chord[1] + 12, chord[2] + 12]
            for j, note in enumerate(voices):
                stabs.put(lead(note, length * loop.step * 0.9 / SR, rng, 1700.0), at + start * loop.step,
                    0.16, (j - 1) * 0.6)
    stabs.pump(0.55)
    # The motif: (bar, sixteenth, sixteenths long, note), answered a fourth of the loop later.
    motif = [(0, 0, 6, 71), (0, 6, 2, 74), (0, 8, 8, 76), (1, 0, 4, 74), (1, 4, 12, 71),
        (2, 0, 6, 72), (2, 6, 2, 71), (2, 8, 8, 67), (3, 0, 16, 69)]
    answer = [(0, 0, 6, 76), (0, 6, 2, 78), (0, 8, 8, 79), (1, 0, 4, 78), (1, 4, 12, 74),
        (2, 0, 6, 77), (2, 6, 2, 76), (2, 8, 8, 72), (3, 0, 16, 75)]
    song = Loop(120, loop.bars)
    for first, phrase in ((4, motif), (12, answer)):
        for bar, s, length, note in phrase:
            song.put(lead(note, length * loop.step / SR, rng), (first + bar) * loop.bar + s * loop.step, 0.24)
    song.echo(loop.beat * 3 / 4 / SR, 0.4, 0.3)
    loop.mix(stabs)
    loop.mix(song)
    loop.reverb(0.22)


def run_perc(loop, rng):
    k, s = kick(1.0), snare(rng)
    hats = [hat(rng), hat(rng), hat(rng, True)]
    metal = [clank(310.0, rng), clank(470.0, rng), clank(173.0, rng, 0.8, 0.2)]
    for bar in range(loop.bars):
        at = bar * loop.bar
        for step in (0, 4, 8, 12) + ((14,) if bar % 4 == 3 else ()):
            loop.put(k, at + step * loop.step, 0.5)
        for step in (4, 12):
            loop.put(s, at + step * loop.step, 0.36)
        for step in range(16):
            if step % 4 == 2:
                loop.put(hats[2], at + step * loop.step, 0.17, 0.3)
            else:
                loop.put(hats[step % 2], at + step * loop.step, 0.16 if step % 4 == 0 else 0.1, -0.25)
        for step in (3, 10) if bar % 2 == 0 else (7, 11, 14):
            loop.put(metal[(step + bar) % 2], at + step * loop.step, 0.17, 0.6 if step % 2 else -0.6)
        if bar % 4 == 0:
            loop.put(metal[2], at, 0.3)
        if bar % 8 == 7:
            for step in (10, 11, 13, 14, 15):
                loop.put(s, at + step * loop.step, 0.2 + 0.03 * (step - 10))
    loop.reverb(0.16, 0.7)


def menu(loop, rng):
    for i, chord in enumerate(MENU_CHORDS):
        pad(loop, chord, i * 3 * loop.bar, 3 * loop.bar, 0.12, 1000.0, rng, 1.2, 2.0)
    arp = Loop(96, loop.bars)
    for bar in range(loop.bars):
        chord = MENU_CHORDS[bar // 3]
        root = chord[0] - 12 if chord[0] >= 40 else chord[0]
        for step, length in ((0, 6), (8, 3), (11, 4)):
            loop.put(bass_note(root, length * loop.step / SR, 500.0), bar * loop.bar + step * loop.step, 0.26)
        if bar >= 2:
            tones = [chord[1] + 24, chord[3] + 12, chord[2] + 24, chord[3] + 12]
            for j, step in enumerate((0, 3, 6, 8, 11, 14)):
                arp.put(pluck(tones[j % 4], 0.35, "square", 2200.0), bar * loop.bar + step * loop.step,
                    0.13, -0.5 if j % 2 else 0.5)
        # A heartbeat and a hammer somewhere far off.
        loop.put(kick(0.2), bar * loop.bar, 0.3)
        loop.put(kick(0.2), bar * loop.bar + 3 * loop.step, 0.18)
        if bar % 3 == 2:
            arp.put(clank(212.0, rng, 1.0, 0.25), bar * loop.bar + 2 * loop.beat, 0.1, 0.4 if bar % 2 else -0.4)
    song = [(3, 0, 12, 71), (3, 12, 4, 72), (4, 0, 16, 67), (9, 0, 12, 69), (9, 12, 4, 71), (10, 0, 16, 66)]
    for bar, step, length, note in song:
        arp.put(lead(note, length * loop.step / SR, rng, 1500.0), bar * loop.bar + step * loop.step, 0.13)
    arp.echo(loop.beat * 3 / 4 / SR, 0.45, 0.4)
    loop.mix(arp)
    drone(loop, 28, 0.08, 6)
    wind(loop, 0.07, rng, 2)
    loop.reverb(0.45, 0.83)


def boss(loop, rng):
    k, s = kick(1.6), snare(rng)
    hats = [hat(rng), hat(rng, True)]
    metal = [clank(233.0, rng), clank(347.0, rng), clank(131.0, rng, 0.8, 0.22)]
    low = Loop(150, loop.bars)
    for bar in range(loop.bars):
        at = bar * loop.bar
        root = BOSS_ROOTS[bar % len(BOSS_ROOTS)]
        for step in range(16):
            if step in (7, 15):
                continue
            note = root + (12 if step in (3, 10, 14) else 0)
            low.put(bass_note(note, loop.step * 0.9 / SR, 1700.0), at + step * loop.step, 0.36)
        for step in (0, 6, 10):
            for j, up in enumerate((24, 31, 36)):
                low.put(lead(root + up, loop.step * 2.5 / SR, rng, 2200.0), at + step * loop.step,
                    0.1, (j - 1) * 0.7)
        for step in (0, 4, 8, 12) + ((10, 14) if bar % 2 else (7,)):
            loop.put(k, at + step * loop.step, 0.5)
        for step in (4, 12):
            loop.put(s, at + step * loop.step, 0.42)
        for step in range(0, 16, 1 if bar >= 8 else 2):
            loop.put(hats[1 if step % 4 == 2 else 0], at + step * loop.step, 0.12, 0.35 if step % 2 else -0.35)
        for step in (2, 9) if bar % 2 == 0 else (5, 13):
            loop.put(metal[step % 2], at + step * loop.step, 0.18, 0.6 if step > 7 else -0.6)
        if bar % 4 == 0:
            loop.put(metal[2], at, 0.34)
        if bar % 8 == 7:
            loop.put(swell(loop.bar / SR, rng, 3500.0), at, 0.3)
    low.pump(0.45, 0.11)
    loop.mix(low)
    # A siren that climbs a half step and falls back, over the second half.
    siren = Loop(150, loop.bars)
    for bar in range(8, 16):
        for half, note in enumerate((76, 77)):
            siren.put(lead(note, loop.beat * 2 / SR, rng, 3000.0), bar * loop.bar + half * 2 * loop.beat, 0.12)
    siren.echo(loop.beat / 2 / SR, 0.4, 0.3)
    loop.mix(siren)
    drone(loop, 28, 0.07, 16)
    loop.reverb(0.18, 0.72)


COMPOSERS = {"menu": menu, "run_atmo": run_atmo, "run_rhythm": run_rhythm, "run_synth": run_synth,
    "run_perc": run_perc, "boss": boss}


def render(name):
    bpm, bars, rms_db, peak_db = TRACKS[name]
    loop = Loop(bpm, bars)
    # A seed per track, so changing one leaves the others as they were.
    COMPOSERS[name](loop, random.Random("direction-down " + name))
    loop.master(rms_db, peak_db)
    return loop


def save(loop, path):
    samples = array.array("h", bytes(4 * loop.n))
    for c in range(2):
        samples[c::2] = array.array("h", [int(round(max(-1.0, min(1.0, v)) * 32767)) for v in loop.ch[c]])
    if sys.byteorder == "big":
        samples.byteswap()
    with tempfile.TemporaryDirectory() as tmp:
        source = os.path.join(tmp, "loop.wav")
        with wave.open(source, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(samples.tobytes())
        # ffmpeg's own Vorbis encoder; "bitexact" keeps the file the same from run to run.
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", source, "-c:a", "vorbis", "-strict", "-2",
            "-q:a", "6", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", path], check=True)


def main():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    args = sys.argv[1:]
    out = args[0] if args else os.path.join(root, "mods", "core", "sounds", "music")
    names = args[1:] or list(TRACKS)
    os.makedirs(out, exist_ok=True)
    for name in names:
        loop = render(name)
        path = os.path.join(out, name + ".ogg")
        save(loop, path)
        print("%s: %.2f s, %d KB" % (name, loop.n / SR, os.path.getsize(path) // 1024))


if __name__ == "__main__":
    main()
