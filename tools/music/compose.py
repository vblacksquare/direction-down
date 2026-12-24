# /// script
# requires-python = ">=3.11,<3.14"
# dependencies = ["numpy==2.4.6", "scipy==1.17.1", "soundfile==0.14.0"]
# ///
"""Composes the base game's music: melancholic progressive rock with guitars, bass and drums over synths.

    uv run tools/music/compose.py [out_dir [track ...]]      # default: mods/core/sounds/music, all tracks

Writes menu.ogg, run_atmo.ogg, run_rhythm.ogg, run_guitar.ogg, run_perc.ogg, boss.ogg, boss_sea.ogg and
boss_guardian.ogg (stereo, 44.1 kHz). The notes are here; the instruments are recordings from the sound library of Logic Pro, which
must be installed with its content (tools/music/sampler.py), and the synths are computed. The sound is the
same on every run, the files are not byte for byte: the Ogg stream number is random.

Every loop is rendered into a circular buffer: a note's tail, an echo or a reverb that runs past the
end comes back at the start, so the last sample leads into the first like any other pair of samples.
The four run layers have one tempo and one length, so any mix of them stays in step.

Check the result with tools/music/measure.py.
"""
import os
import random
import sys

import numpy as np
import soundfile

import effects as fx
from sampler import SR, Instrument

# name -> (bpm, bars, target RMS in dBFS, peak ceiling in dBFS). tools/music/measure.py and the
# definitions in mods/core/main.gd name the same tempos and lengths.
TRACKS = {
    "menu": (84, 24, -18.0, -2.0),
    "run_atmo": (120, 64, -24.5, -10.0),
    "run_rhythm": (120, 64, -22.5, -11.0),
    "run_guitar": (120, 64, -21.5, -10.5),
    "run_perc": (120, 64, -24.0, -10.5),
    "boss": (150, 64, -15.5, -1.5),
    "boss_sea": (108, 64, -15.5, -1.5),
    "boss_guardian": (90, 64, -15.5, -1.5),
}
STEPS = 16


# --- The loop ----------------------------------------------------------------

class Loop:
    def __init__(self, bpm, bars):
        self.beat = SR * 60 // bpm
        assert self.beat * bpm == SR * 60, "a beat must be a whole number of samples"
        self.step = self.beat / 4
        self.bar = self.beat * 4
        self.bars = bars
        self.n = self.bar * bars
        self.sound = np.zeros((2, self.n))

    def track(self, channels=2):
        return np.zeros((channels, self.n))

    def at(self, bar, step=0.0):
        return round((bar * STEPS + step) * self.step)

    def seconds(self, steps):
        return steps * self.step / SR


def put(track, sound, at, gain=1.0, pan=0.0):
    """Adds a sound at sample `at`; what runs past the end goes on from the start."""
    sound = np.atleast_2d(sound)
    if track.shape[0] == 2:
        # Constant power for a mono sound, balance for a stereo one.
        angle = (pan + 1.0) * np.pi / 4.0
        sides = np.array([[np.cos(angle)], [np.sin(angle)]]) * np.sqrt(2.0)
        sound = sound * sides
    else:
        sound = sound.mean(axis=0, keepdims=True)
    n = track.shape[1]
    at %= n
    while sound.shape[1]:
        k = min(sound.shape[1], n - at)
        track[:, at:at + k] += sound[:, :k] * gain
        sound, at = sound[:, k:], 0


def strike(track, sound, at, gain=1.0):
    """Adds a plucked note so that its attack, not the start of its recording, falls on `at`."""
    size = np.abs(sound).max(axis=0)
    put(track, sound, at - int(np.argmax(size > 0.25 * size[:SR // 4].max())), gain)


def stereo(mono, pan):
    out = np.zeros((2, mono.shape[-1]))
    put(out, mono, 0, 1.0, pan)
    return out


# --- Instruments -------------------------------------------------------------

ELECTRIC = "08 Guitars/02 Electric Guitars/"
KIT = "03 Drums & Percussion/04 Drum Kit Designer/Drum Kit Designer/Stereo/Heavy Kit.exs"
KICK, SNARE, HAT, OPEN_HAT, CRASH, CRASH_2, RIDE = "Bd1", "Sn1", "HH:o2", "HH:o6", "CrL", "CrR", "Rd"
TOMS = ("TomHi", "TomMidHi", "TomLo", "Floor")
# Drum -> (group of the kit, key in it, semitones). The kit has three toms: the floor tom is its lowest, tuned down.
DRUMS = {KICK: (KICK, 36, 0), SNARE: (SNARE, 38, 0), HAT: (HAT, 42, 0), OPEN_HAT: (OPEN_HAT, 46, 0),
    CRASH: (CRASH, 49, 0), CRASH_2: (CRASH_2, 57, 0), RIDE: (RIDE, 51, 0), TOMS[0]: (TOMS[0], 48, 0),
    TOMS[1]: (TOMS[1], 47, 0), TOMS[2]: (TOMS[2], 43, 0), TOMS[3]: (TOMS[2], 43, -4)}
# Drum -> (bus, its peak in dB at full velocity), and what each bus gets: (Hz, dB, Q). The recordings are flat
# and natural; a rock mix needs the click of the kick, the crack of the snare and less of the boxy middle.
DRUM_MIX = {KICK: ("kick", 0.0), SNARE: ("snare", 1.0), HAT: ("cymbals", -9.0), OPEN_HAT: ("cymbals", -8.0),
    CRASH: ("cymbals", -3.0), CRASH_2: ("cymbals", -3.0), RIDE: ("cymbals", -8.0), TOMS[0]: ("toms", -1.0),
    TOMS[1]: ("toms", -1.0), TOMS[2]: ("toms", -1.0), TOMS[3]: ("toms", -1.0)}
DRUM_TONE = {
    "kick": ((62.0, 2.0, 1.0), (190.0, -9.0, 0.7), (3800.0, 15.0, 0.6)),
    "snare": ((210.0, -5.0, 0.8), (480.0, -3.0, 1.0), (2200.0, 7.0, 0.6), (7000.0, 8.0, 0.6)),
    "toms": ((95.0, 1.0, 1.0), (330.0, -5.0, 0.8), (3500.0, 11.0, 0.6)),
    "cymbals": ((450.0, -4.0, 0.7),),
}
# The palm-muted chords of the power chord instruments lie two octaves above the open ones.
MUTED = 24

_loaded = {}


def instrument(path, groups=None):
    key = (path, tuple(groups or ()))
    if key not in _loaded:
        _loaded[key] = Instrument(path, groups)
    return _loaded[key]


def les_paul_chords():
    return instrument(ELECTRIC + "Sunburst Power Chords.exs", ["Power Chords"])


def ibanez_chords():
    return instrument(ELECTRIC + "Eighties Power Chords.exs", ["Power Chords"])


def rhythm_guitar(loop, riff, chords, rng, late=0.004):
    """One take of a power chord part, dry. `riff` holds (bar, step, steps long, root, palm-muted, accent)."""
    # The muted Les Paul chords are recorded a quarter of a semitone sharp.
    flat = {True: -0.25} if chords is les_paul_chords() else {}
    dry = loop.track(1)
    for bar, step, length, root, muted, accent in riff:
        key = root + MUTED if muted else root
        velocity = int(np.clip(accent + rng.randint(-5, 5), 1, 127))
        seconds = loop.seconds(length) - (0.012 if muted else 0.02)
        sound = chords.note(key, velocity, seconds, release=0.02, tune=rng.uniform(-0.04, 0.04) + flat.get(muted, 0.0))
        strike(dry, sound, loop.at(bar, step) + int(rng.gauss(0.0, late) * SR), 1.5 if muted else 1.0)
    return dry[0]


def bends(seconds, vibrato, slide):
    """Semitones over the note: a slide up into it, then a vibrato that comes in late."""
    t = np.arange(int(seconds * SR)) / SR
    out = -slide * np.clip(1.0 - t / 0.09, 0.0, 1.0) ** 1.5 if slide else np.zeros(len(t))
    return out + vibrato * np.clip((t - 0.28) / 0.45, 0.0, 1.0) * np.sin(2.0 * np.pi * 5.3 * t)


def lead_guitar(loop, melody, rng, chords=None, velocity=104):
    """A single-note part, dry. `melody` holds (bar, step, steps long, note[, slide in semitones])."""
    guitar = chords or instrument(ELECTRIC + "Sunburst Electric.exs")
    dry = loop.track(1)
    for bar, step, length, note, *slide in melody:
        seconds = loop.seconds(length)
        pitch = bends(seconds + 0.1, 0.22 if seconds > 0.45 else 0.0, slide[0] if slide else 0.0)
        put(dry, guitar.note(note, velocity + rng.randint(-6, 6), seconds, pitch=pitch, release=0.04),
            loop.at(bar, step) + int(rng.gauss(0.0, 0.004) * SR))
    # Evens the decay out before the amplifier: the note sings on.
    return fx.compress(fx.level(dry, -18.0), -34.0, 5.0, 0.012, 0.25)[0]


def clean_guitar(loop, notes, rng, muted=False, warm=False):
    """Picked clean notes: (bar, step, steps long, note, velocity)."""
    name = "08 Guitars/%s.exs" % ("Warm Electric" if warm else "Vintage Strat")
    guitar = instrument(name, ["Mute_GB"] if muted else ["GB_Main"])
    dry = loop.track(1)
    for bar, step, length, note, velocity in notes:
        # Those samples are all equally loud.
        strike(dry, guitar.note(note, 100, loop.seconds(length), release=0.12), loop.at(bar, step)
            + int(rng.gauss(0.0, 0.004) * SR), (velocity / 127.0) ** 1.6)
    # A clean amplifier: hardly any drive, the lows out of the way of the bass.
    dry = np.tanh(fx.highpass(fx.level(dry, -20.0), 130.0) * 2.2) / 2.2
    return fx.peak(fx.convolve(dry, fx.cabinet(16)), 3200.0, 2.0)[0]


def bass_guitar(loop, notes, rng, grit=16.0):
    """(bar, step, steps long, note, velocity): the direct signal for the lows, an amplifier for the growl."""
    # This instrument sounds an octave under its keys, as bass parts are written.
    bass = instrument("02 Bass/02 Electric Bass/Stinger Bass.exs", ["MM DI L"])
    dry = loop.track(1)
    for bar, step, length, note, velocity in notes:
        strike(dry, bass.note(note + 12, velocity + rng.randint(-5, 5), loop.seconds(length) - 0.012, release=0.025),
            loop.at(bar, step) + int(rng.gauss(0.0, 0.002) * SR))
    dry = fx.compress(fx.level(dry, -18.0), -24.0, 4.0)[0]
    growl = fx.amplifier(dry, grit, 13, tight=150.0, push=3.0, top=4500.0, scoop=0.0, bite=3.0)
    return fx.level(fx.lowpass(fx.highpass(dry, 38.0), 500.0), -20.0) + fx.highpass(growl, 200.0) * fx.db(1.0)


def drums(loop, hits, rng, room=0.16):
    """(bar, step, drum, velocity[, gain]) on the kit, in a drum room."""
    buses = {}
    last = {}
    for bar, step, drum, velocity, *gain in hits:
        take = last[drum] = last.get(drum, -1) + 1
        group, key, tune = DRUMS[drum]
        velocity = int(np.clip(velocity + rng.randint(-5, 5), 1, 127))
        sound = instrument(KIT, [":%s:" % group]).note(key, velocity, 3.0, take=take, tune=tune)
        # The recordings are all about as loud, however hard the hit was: the velocity sets the volume here.
        bus, volume = DRUM_MIX[drum]
        loud = fx.db(volume) * (velocity / 127.0) ** 1.8 * (gain[0] if gain else 1.0) / np.abs(sound).max()
        put(buses.setdefault(bus, loop.track()), sound, loop.at(bar, step), loud)
    dry, wet = loop.track(), loop.track()
    for bus, sound in buses.items():
        for centre, boost, q in DRUM_TONE[bus]:
            sound = fx.peak(sound, centre, boost, q)
        sound = fx.highpass(sound, {"kick": 42.0, "cymbals": 300.0}.get(bus, 70.0))
        dry += sound
        wet += sound * (0.25 if bus == "kick" else 1.0)
    mix = dry + fx.convolve(fx.highpass(wet, 200.0), fx.impulse(fx.DRUM_ROOM)) * room
    # Parallel compression: the punch of the dry kit, the weight of a crushed one.
    return mix + fx.compress(mix, -24.0, 6.0, 0.004, 0.12) * 0.6


def saw(freq, n, phase, top=9000.0):
    """A band-limited saw wave."""
    t = np.arange(n) * freq / SR + phase
    out = np.zeros(n)
    for h in range(1, max(1, min(60, int(top / freq))) + 1):
        out += np.sin(2.0 * np.pi * h * t) / h
    return out * 0.6


def synth_note(note, seconds, rng, attack, release, voices=(-0.08, 0.0, 0.08)):
    n = int((seconds + release) * SR)
    freq = 440.0 * 2.0 ** ((note - 69) / 12.0)
    out = np.stack([sum(saw(freq * 2.0 ** (v * side / 12.0), n, rng.random()) for v in voices)
        for side in (1.0, -1.03)]) / len(voices)
    t = np.arange(n) / SR
    return out * np.clip(t / attack, 0.0, 1.0) * np.clip((seconds + release - t) / release, 0.0, 1.0) ** 1.5


def synth_pad(loop, chords, rng, cutoff=1100.0):
    """`chords` holds (bar, bars long, notes)."""
    out = loop.track()
    for bar, bars, notes in chords:
        for note in notes:
            put(out, synth_note(note, loop.seconds(bars * STEPS), rng, 0.9, 1.6), loop.at(bar))
    return fx.level(fx.lowpass(out, cutoff), -20.0)


def synth_arpeggio(loop, notes, rng, dark=700.0, bright=3400.0, swells=4):
    """Sixteenths on an analog-like synth whose filter opens and closes `swells` times in the loop."""
    out = loop.track()
    for bar, step, note, gain in notes:
        t = np.arange(int(0.26 * SR)) / SR
        tone = synth_note(note, 0.2, rng, 0.002, 0.06, (0.0, 0.07)) * np.exp(-t / 0.09)
        put(out, tone, loop.at(bar, step), gain, 0.35 if step % 2 else -0.35)
    sweep = 0.5 - 0.5 * np.cos(2.0 * np.pi * swells * np.arange(loop.n) / loop.n)
    return fx.level(fx.lowpass(out, dark) * (1.0 - sweep) + fx.lowpass(out, bright) * sweep, -20.0)


def sampled_pad(loop, path, groups, chords, velocity=80, attack=0.35, tune=0.0):
    """Long notes of a sampled ensemble."""
    ensemble = instrument(path, groups)
    out = loop.track()
    for bar, bars, notes in chords:
        for note in notes:
            sound = ensemble.note(note, velocity, loop.seconds(bars * STEPS), release=0.9, tune=tune)
            sound = sound * np.clip(np.arange(sound.shape[1]) / (attack * SR), 0.0, 1.0)
            put(out, sound, loop.at(bar))
    return fx.level(out, -20.0)


def cellos(loop, chords, velocity=80):
    return sampled_pad(loop, "Studio Strings/Single Instruments/Studio Cellos.exs", ["Cello Sustain"], chords, velocity)


def choir(loop, chords):
    path = "09 Orchestral/08 Choir/Church Choir.exs"
    left = sampled_pad(loop, path, ["Choir L"], chords, attack=0.8, tune=0.07)
    right = sampled_pad(loop, path, ["Choir R"], chords, attack=0.8, tune=0.12)
    return np.stack((left[0], right[1]))


# --- The run -----------------------------------------------------------------
#
# E minor, 64 bars in four parts of 16: a dark riff over a low E; the theme; a slow, wide middle; and the
# theme again, with two guitars and everything pushed on. A chord lasts two bars.

RIFF, THEME, WIDE, DRIVE = 0, 16, 32, 48
# Root of the power chord and of the bass, notes of the chord for everything else.
EM, C, G, D, AM, F, B = "Em", "C", "G", "D", "Am", "F", "B"
CHORDS = {
    EM: (40, 28, (52, 55, 59, 66)), C: (36, 36, (48, 55, 59, 64)), G: (43, 31, (50, 55, 59, 62)),
    D: (38, 38, (50, 57, 62, 66)), AM: (45, 33, (52, 57, 60, 64)), F: (41, 29, (53, 57, 60, 64)),
    B: (35, 35, (51, 54, 57, 63)),
}
RUN = [EM, EM, C, C, AM, AM, F, B] + [EM, C, G, D, AM, C, F, B] + [C, D, EM, EM, C, D, AM, B] \
    + [EM, C, G, D, AM, C, F, B]

# (bar, step, steps long, note[, slide])
MELODY = [
    (0, 0, 12, 71, 2), (0, 12, 4, 76), (1, 0, 4, 74), (1, 4, 12, 71),
    (2, 0, 8, 67), (2, 8, 8, 72, 1), (3, 0, 6, 71), (3, 6, 2, 67), (3, 8, 8, 64),
    (4, 0, 12, 74, 2), (4, 12, 4, 71), (5, 0, 4, 67), (5, 4, 4, 71), (5, 8, 8, 74),
    (6, 0, 8, 78, 2), (6, 8, 4, 76), (6, 12, 4, 74), (7, 0, 15, 69),
    (8, 0, 12, 72, 1), (8, 12, 4, 76), (9, 0, 8, 81, 2), (9, 8, 4, 79), (9, 12, 4, 76),
    (10, 0, 12, 79, 2), (10, 12, 4, 76), (11, 0, 4, 72), (11, 4, 4, 74), (11, 8, 8, 76),
    (12, 0, 8, 77, 1), (12, 8, 4, 76), (12, 12, 4, 72), (13, 0, 4, 69), (13, 4, 4, 72), (13, 8, 8, 77),
    (14, 0, 12, 75, 1), (14, 12, 4, 78), (15, 0, 15, 83, 2),
]
# The second guitar in the last part, a third or a fourth below, always in the chord.
HARMONY = [
    (0, 0, 12, 67), (0, 12, 4, 71), (1, 0, 4, 71), (1, 4, 12, 67),
    (2, 0, 8, 64), (2, 8, 8, 67), (3, 0, 6, 67), (3, 6, 2, 64), (3, 8, 8, 60),
    (4, 0, 12, 71), (4, 12, 4, 67), (5, 0, 4, 62), (5, 4, 4, 67), (5, 8, 8, 71),
    (6, 0, 8, 74), (6, 8, 4, 72), (6, 12, 4, 69), (7, 0, 15, 66),
    (8, 0, 12, 69), (8, 12, 4, 72), (9, 0, 8, 76), (9, 8, 4, 76), (9, 12, 4, 72),
    (10, 0, 12, 76), (10, 12, 4, 72), (11, 0, 4, 67), (11, 4, 4, 71), (11, 8, 8, 72),
    (12, 0, 8, 72), (12, 8, 4, 72), (12, 12, 4, 69), (13, 0, 4, 65), (13, 4, 4, 69), (13, 8, 8, 72),
    (14, 0, 12, 71), (14, 12, 4, 75), (15, 0, 15, 78),
]
WIDE_MELODY = [
    (0, 0, 24, 76, 2), (1, 8, 8, 79), (2, 0, 16, 78, 1), (3, 0, 16, 74),
    (4, 0, 8, 71), (4, 8, 8, 76), (5, 0, 16, 83, 2), (6, 0, 8, 81), (6, 8, 8, 79), (7, 0, 15, 76),
    (8, 0, 24, 79, 2), (9, 8, 8, 83), (10, 0, 16, 86, 2), (11, 0, 16, 81),
    (12, 0, 16, 84, 1), (13, 0, 8, 81), (13, 8, 8, 76), (14, 0, 16, 78, 2), (15, 0, 15, 75),
]


def moved(notes, bars):
    return [(n[0] + bars,) + tuple(n[1:]) for n in notes]


def run_riff():
    """The power chords of the whole run."""
    out = []
    for bar in range(64):
        root = CHORDS[RUN[bar // 2]][0]
        part, odd = bar // 16 * 16, bar % 2
        if part == RIFF and bar < 12:
            # A low E that pulls against the changing chords: threes over the four.
            if bar % 4 == 3:
                out += [(bar, 0, 3, 40, False, 120), (bar, 3, 3, 40, True, 118), (bar, 6, 2, 40, True, 110),
                    (bar, 8, 4, 45, False, 118), (bar, 12, 4, 41, False, 122)]
            elif odd:
                out += [(bar, 0, 3, 40, True, 122), (bar, 3, 3, 40, True, 112), (bar, 6, 2, 40, True, 118),
                    (bar, 8, 3, 45, False, 118), (bar, 11, 3, 43, False, 114), (bar, 14, 2, 40, True, 116)]
            else:
                out += [(bar, 0, 3, 40, False, 122), (bar, 3, 3, 40, True, 118), (bar, 6, 3, 40, True, 112),
                    (bar, 9, 3, 43, False, 116), (bar, 12, 2, 40, True, 118), (bar, 14, 2, 40, True, 112)]
        elif part == RIFF:
            out += [(bar, 0, 6, root, False, 124), (bar, 6, 6, root, False, 118), (bar, 12, 2, root, True, 118),
                (bar, 14, 2, root, True, 112)]
        elif part == THEME:
            if odd:
                out += [(bar, 0, 2, root, True, 120), (bar, 2, 2, root, True, 110), (bar, 4, 4, root, False, 118),
                    (bar, 8, 2, root, True, 120), (bar, 10, 2, root, True, 110), (bar, 12, 4, root, False, 116)]
            else:
                out += [(bar, 0, 6, root, False, 124), (bar, 6, 2, root, True, 116), (bar, 8, 4, root, False, 116),
                    (bar, 12, 2, root, True, 120), (bar, 14, 2, root, True, 112)]
        elif part == WIDE:
            # Chords left to ring.
            if odd:
                out += [(bar, 0, 8, root, False, 112), (bar, 8, 8, root, False, 104)]
            else:
                out += [(bar, 0, 16, root, False, 122)]
        else:
            out += [(bar, 0, 4, root, False, 125)]
            for beat in (1, 3):
                out += [(bar, beat * 4, 2, root, True, 122), (bar, beat * 4 + 2, 1, root, True, 108),
                    (bar, beat * 4 + 3, 1, root, True, 112)]
            out += [(bar, 8, 4, root + (7 if odd and root < 41 else 0), False, 120)]
    return out


def run_bass():
    out = []
    for bar in range(64):
        root = CHORDS[RUN[bar // 2]][1]
        part, odd = bar // 16 * 16, bar % 2
        if part == RIFF:
            # With the riff of the guitars, note for note; then the chords.
            root = root if bar >= 12 else 28
            if bar >= 12:
                end = ((8, 4, 0), (12, 2, 0), (14, 2, 12 if odd else 0))
            elif bar % 4 == 3:
                end = ((8, 4, 5), (12, 4, 1))
            elif odd:
                end = ((8, 3, 5), (11, 3, 3), (14, 2, 0))
            else:
                end = ((9, 3, 3), (12, 2, 0), (14, 2, 0))
            for step, length, up in ((0, 3, 0), (3, 3, 0), (6, end[0][0] - 6, 0)) + end:
                out.append((bar, step, length, root + up, 112 if step == 0 else 98))
        elif part == WIDE:
            out += [(bar, 0, 10, root, 108), (bar, 10, 6, root + (12 if odd else 0), 92)]
        else:
            for step in range(0, 16, 2):
                up = 12 if (step == 14 and odd) or (step == 6 and part == DRIVE) else 0
                out.append((bar, step, 2, root + up, 114 if step % 8 == 0 else 98))
    return out


def run_atmo(loop, rng):
    chords = [(i * 2, 2, CHORDS[name][2]) for i, name in enumerate(RUN)]
    # The low E goes on under the first part's chords.
    low = [(i * 2, 2, (40,) if i < 6 else (CHORDS[name][1] + (12 if CHORDS[name][1] < 36 else 0),))
        for i, name in enumerate(RUN)]
    picked = []
    for i, name in enumerate(RUN):
        a, b, c, d = CHORDS[name][2]
        order = (a, c, d, b + 12, c, d, a + 12, c) if i % 2 == 0 else (a, c, b + 12, d, c, b + 12, a + 12, d)
        # Eighths in threes against the bar in the riff, slower where the music opens up.
        for k in range(16):
            if WIDE <= i * 2 < DRIVE and k % 2:
                continue
            step = k * 2
            picked.append((i * 2 + step // 16, step % 16, 7, order[k % 8], 104 if k % 8 == 0 else 78 + rng.randint(0, 12)))
    guitar = stereo(clean_guitar(loop, picked, rng), -0.15)
    guitar = fx.echo(fx.level(guitar, -20.0), loop.step * 3, 0.5, 0.45)
    guitar = fx.reverb(guitar, fx.HALL, 0.5)
    strings = fx.reverb(cellos(loop, low + [(b, n, (notes[1],)) for b, n, notes in chords if b >= THEME], 70),
        fx.HALL, 0.5)
    voices = fx.reverb(choir(loop, [(b, n, notes[1:3]) for b, n, notes in chords if b >= WIDE and b < DRIVE
        or b % 16 >= 12]), fx.CHURCH, 0.6)
    pad = synth_pad(loop, chords, rng, 900.0)
    loop.sound += guitar + strings * fx.db(-5.0) + voices * fx.db(-7.0) + fx.reverb(pad, fx.CHURCH, 0.5) * fx.db(-8.0)


def run_rhythm(loop, rng):
    bass = bass_guitar(loop, run_bass(), rng)
    arp, chug, hits = [], [], []
    for bar in range(64):
        a, b, c, d = CHORDS[RUN[bar // 2]][2]
        part, odd = bar // 16 * 16, bar % 2
        ladder = (a, c, d, a + 12, c + 12, d, c, a + 12)
        for step in range(0, 16, 2 if part == WIDE else 1):
            arp.append((bar, step, ladder[(step + bar * 16) % 8 if part != RIFF else (step + bar * 16) % 6] + 12,
                1.0 if step % 4 == 0 else 0.7))
        # A muted clean guitar ticks along with the bass.
        if part in (THEME, DRIVE):
            chug += [(bar, step, 2, a if step % 8 < 4 else c, 96 if step % 4 == 0 else 74) for step in range(0, 16, 2)]
        kick = {RIFF: (0, 6, 9) if not odd else (0, 3, 8), THEME: (0, 6, 8) if not odd else (0, 8, 10),
            WIDE: (0,) if not odd else (0, 10), DRIVE: (0, 6, 8, 10)}[part]
        hits += [(bar, step, KICK, 104 if step == 0 else 92) for step in kick]
        hits += [(bar, step, SNARE, 78) for step in ((8,) if part == WIDE else (4, 12))]
        for step in range(0, 16, 4 if part == WIDE else 2):
            hits.append((bar, step, HAT, 84 if step % 4 == 0 else 58, 0.8))
    kit = fx.level(drums(loop, hits, rng, 0.2), -20.0)
    synth = fx.echo(synth_arpeggio(loop, arp, rng), loop.step * 3, 0.45, 0.35)
    clean = fx.echo(stereo(clean_guitar(loop, chug, rng, muted=True, warm=True), 0.4), loop.step * 3, 0.35, 0.3)
    loop.sound += stereo(fx.level(bass, -18.0), 0.0) + kit * fx.db(1.0) + synth * fx.db(-10.0) \
        + fx.level(clean, -20.0) * fx.db(-7.0)


def twin_rhythm(loop, riff, rng, gain=30.0):
    """The riff played twice, by two guitars through two amplifiers, one on each side."""
    left = fx.amplifier(rhythm_guitar(loop, riff, les_paul_chords(), rng), gain, 16)
    right = fx.amplifier(rhythm_guitar(loop, riff, ibanez_chords(), rng), gain, 10, tight=125.0)
    return stereo(left, -0.85) + stereo(right, 0.85)


def solo(loop, melody, rng, pan=0.0, gain=27.0, wet=0.3):
    """The lead guitar through its amplifier, with the echo and the hall it needs to soar."""
    sound = fx.amplifier(lead_guitar(loop, melody, rng), gain, 19, tight=160.0, push=5.0, top=6000.0, scoop=0.0, bite=1.5)
    sound = fx.echo(stereo(sound, pan), loop.step * 6, 0.4, wet, 2600.0)
    return fx.reverb(sound, fx.HALL, 0.35)


def run_guitar(loop, rng):
    chords = twin_rhythm(loop, run_riff(), rng)
    first = moved(MELODY, THEME) + moved(WIDE_MELODY, WIDE) + moved(MELODY, DRIVE)
    # Long single notes over the riff, before the theme.
    first += [(4, 0, 30, 71, 2), (6, 0, 14, 72, 1), (7, 0, 15, 71), (12, 0, 16, 76, 2), (13, 0, 15, 72), (14, 0, 16, 75, 1),
        (15, 0, 15, 78, 2)]
    lead = solo(loop, first, rng, -0.1) + solo(loop, moved(HARMONY, DRIVE), rng, 0.45) * fx.db(-3.0)
    loop.sound += chords + lead * fx.db(-0.5)


def run_perc(loop, rng):
    hits = []
    for bar in range(64):
        part, odd, last = bar // 16 * 16, bar % 2, bar % 8 == 7
        if bar % 8 == 0:
            hits += [(bar, 0, CRASH, 118), (bar, 0, CRASH_2, 104, 0.8)]
        elif bar % 4 == 0:
            hits += [(bar, 0, CRASH_2, 108)]
        for step in (8,) if part == WIDE else (4, 12):
            if not (last and step == 12):
                hits.append((bar, step, SNARE, 122))
        if part in (RIFF, THEME):
            hits += [(bar, step, SNARE, 34) for step in ((7, 10) if odd else (15,))]
            hits += [(bar, step, KICK, 118) for step in ((0, 3, 8, 14) if odd else (0, 6, 9))]
            hits += [(bar, step, OPEN_HAT if part == THEME else HAT, 104 if step % 4 == 0 else 76, 0.7)
                for step in range(0, 16, 2)]
        elif part == WIDE:
            # Half the speed: the ride and the toms.
            hits += [(bar, 0, KICK, 122), (bar, 10, KICK, 112)] + ([(bar, 6, KICK, 104)] if odd else [])
            hits += [(bar, step, RIDE, 104 if step % 8 == 0 else 80, 0.9) for step in range(0, 16, 4)]
            hits += [(bar, 12, TOMS[2], 96), (bar, 14, TOMS[3], 104)] if odd else []
        else:
            hits += [(bar, step, KICK, 120 if step % 4 == 0 else 106) for step in range(16)
                if step % 4 != 1 and step not in (4, 12)]
            hits += [(bar, step, RIDE, 112 if step % 4 == 0 else 84, 0.9) for step in range(0, 16, 2)]
        if last:
            # A fill down the toms into the next eight bars.
            fill = [SNARE, SNARE, TOMS[0], TOMS[0], TOMS[1], TOMS[1], TOMS[2], TOMS[3]]
            hits += [(bar, 8 + i, drum, 98 + i * 3) for i, drum in enumerate(fill)]
    loop.sound += fx.level(drums(loop, hits, rng, 0.24), -20.0)


# --- The menu ----------------------------------------------------------------

def menu(loop, rng):
    chords = [EM, C, AM, B, EM, G, C, B]
    held = [(i * 3, 3, CHORDS[name][2]) for i, name in enumerate(chords)]
    picked = []
    for bar in range(loop.bars):
        a, b, c, d = CHORDS[chords[bar // 3]][2]
        order = (a, c, d, b + 12, d, c, a + 12, c) if bar % 2 == 0 else (a, c, b + 12, d, a + 12, d, c, b)
        for k, note in enumerate(order):
            picked.append((bar, k * 2, 9, note, 104 if k == 0 else 76 + rng.randint(0, 14)))
    guitar = fx.level(stereo(clean_guitar(loop, picked, rng), -0.2), -20.0)
    guitar = fx.reverb(fx.echo(guitar, loop.step * 3, 0.45, 0.35), fx.HALL, 0.5)
    low = [(b, n, (CHORDS[name][1] + (12 if CHORDS[name][1] < 36 else 0), CHORDS[name][2][1]))
        for (b, n, _), name in zip(held, chords)]
    strings = fx.reverb(cellos(loop, low, 78), fx.HALL, 0.5)
    voices = fx.reverb(choir(loop, [(b, n, notes[1:3]) for b, n, notes in held if b >= 12]), fx.CHURCH, 0.6)
    pad = fx.reverb(synth_pad(loop, held, rng, 800.0), fx.CHURCH, 0.5)
    # The run's theme from far away.
    far = [(3, 0, 24, 71, 2), (4, 8, 8, 67), (5, 0, 15, 64), (9, 0, 12, 75, 1), (9, 12, 4, 71), (10, 0, 30, 66),
        (12, 0, 12, 71, 2), (12, 12, 4, 76), (13, 0, 4, 74), (13, 4, 26, 71), (15, 0, 12, 74, 2), (15, 12, 4, 71),
        (16, 0, 24, 67), (18, 0, 12, 76, 2), (18, 12, 4, 72), (19, 0, 8, 71), (19, 8, 22, 67),
        (21, 0, 16, 75, 1), (22, 0, 30, 78, 2)]
    lead = fx.reverb(solo(loop, far, rng, 0.15, 22.0, 0.45), fx.CHURCH, 0.7)
    swells = fx.amplifier(rhythm_guitar(loop, [(b, 0, n * STEPS, max(CHORDS[name][0], 35), False, 96)
        for (b, n, _), name in zip(held, chords) if b >= 12], ibanez_chords(), rng), 22.0, 17)
    thuds = fx.level(drums(loop, [(bar, step, drum, v) for bar in range(loop.bars) for step, drum, v in
        ((0, KICK, 100), (3, KICK, 74), (10, TOMS[3], 70 if bar % 3 == 2 else 1))], rng, 0.5), -20.0)
    bass = bass_guitar(loop, [(bar, 0, 15, CHORDS[chords[bar // 3]][1], 90) for bar in range(loop.bars)], rng, 8.0)
    loop.sound += guitar + strings * fx.db(-4.0) + voices * fx.db(-7.0) + pad * fx.db(-9.0) + lead * fx.db(-7.0) \
        + fx.reverb(stereo(swells, 0.0), fx.HALL, 0.6) * fx.db(-11.0) + thuds * fx.db(-7.0) \
        + stereo(fx.level(bass, -20.0), 0.0) * fx.db(-5.0)


# --- The boss ----------------------------------------------------------------
#
# E phrygian at 150 bpm: 8 bars of riff over toms, 16 of the full band, 16 with the lead, 8 at half the
# speed with the choir, and 16 with double bass drums and two lead guitars.

RISE, FULL, LEAD, CRUSH, END = 0, 8, 24, 40, 48
BOSS_CHORDS = [EM, F, G, F, EM, C, F, B]
BOSS_MELODY = [
    (0, 0, 12, 76, 2), (0, 12, 4, 77), (1, 0, 4, 76), (1, 4, 12, 71), (2, 0, 12, 77, 1), (2, 12, 4, 79), (3, 0, 4, 77),
    (3, 4, 12, 72), (4, 0, 8, 79, 2), (4, 8, 8, 83), (5, 0, 4, 81), (5, 4, 12, 79), (6, 0, 6, 81, 2), (6, 6, 6, 77),
    (6, 12, 4, 76), (7, 0, 15, 72), (8, 0, 12, 83, 2), (8, 12, 4, 84), (9, 0, 4, 83), (9, 4, 12, 79),
    (10, 0, 12, 84, 1), (10, 12, 4, 83), (11, 0, 8, 79), (11, 8, 8, 76), (12, 0, 6, 77), (12, 6, 6, 81), (12, 12, 4, 84),
    (13, 0, 15, 84), (14, 0, 16, 83, 2), (15, 0, 15, 87, 2),
]
BOSS_HARMONY = [
    (0, 0, 12, 71), (0, 12, 4, 72), (1, 0, 4, 71), (1, 4, 12, 67), (2, 0, 12, 72), (2, 12, 4, 76), (3, 0, 4, 72),
    (3, 4, 12, 69), (4, 0, 8, 74), (4, 8, 8, 79), (5, 0, 4, 77), (5, 4, 12, 74), (6, 0, 6, 77), (6, 6, 6, 72),
    (6, 12, 4, 72), (7, 0, 15, 69), (8, 0, 12, 79), (8, 12, 4, 79), (9, 0, 4, 79), (9, 4, 12, 76),
    (10, 0, 12, 79), (10, 12, 4, 79), (11, 0, 8, 76), (11, 8, 8, 72), (12, 0, 6, 72), (12, 6, 6, 77), (12, 12, 4, 81),
    (13, 0, 15, 81), (14, 0, 16, 78), (15, 0, 15, 83),
]


def boss_chord(bar):
    """The chord of a bar; the riff parts stay on E, and the slow one leans on F."""
    if bar >= END:
        return BOSS_CHORDS[(bar - END) // 2]
    if LEAD <= bar < CRUSH:
        return BOSS_CHORDS[(bar - LEAD) // 2]
    if CRUSH <= bar < END and (bar - CRUSH) // 2 % 2:
        return F
    return EM


def boss_riff():
    out = []
    for bar in range(64):
        odd = bar % 2
        if bar < LEAD:
            stabs = {4: 41, 10: 43, 14: 41} if not odd else ({4: 46, 8: 45, 10: 43, 12: 41} if bar % 4 == 3
                else {4: 46, 6: 45, 10: 43})
        elif CRUSH <= bar < END:
            out += [(bar, 0, 6, 40, False, 125), (bar, 6, 2, 40, True, 118), (bar, 8, 4, 41 if not odd else 46, False, 122),
                (bar, 12, 4, 43 if not odd else 41, False, 120)]
            continue
        else:
            root = CHORDS[boss_chord(bar)][0]
            out += [(bar, 0, 4, root, False, 125)]
            for step in range(4, 16):
                if step in (8, 9, 10, 11) or step % 4 == 1:
                    continue
                out.append((bar, step, 2 if step % 4 == 0 else 1, root, True, 122 if step % 4 == 0 else 110))
            out += [(bar, 8, 4, root, False, 120)]
            continue
        # Palm mutes on the low E between the stabs.
        for step in range(16):
            if step in stabs:
                out.append((bar, step, 4 if step == 12 else 2, stabs[step], False, 124))
            elif step - 1 not in stabs and step % 4 != 1 and not (12 in stabs and step > 12):
                out.append((bar, step, 1, 40, True, 122 if step % 4 == 0 else 112))
    return out


def boss(loop, rng):
    riff = boss_riff()
    guitars = twin_rhythm(loop, riff, rng, 33.0)
    # The bass doubles the riff an octave below.
    low = [(bar, step, length, root - 12 if root - 12 >= 28 else root, 118 if not muted else 106)
        for bar, step, length, root, muted, _ in riff]
    bass = stereo(fx.level(bass_guitar(loop, low, rng, 20.0), -18.0), 0.0)
    lead = solo(loop, moved(BOSS_MELODY, LEAD) + moved(BOSS_MELODY, END), rng, -0.15) \
        + solo(loop, moved(BOSS_HARMONY, END), rng, 0.45) * fx.db(-2.0)
    hits, arp = [], []
    for bar in range(64):
        odd, last = bar % 2, bar % 8 == 7
        if bar % 8 == 0 or (bar >= END and bar % 2 == 0):
            hits += [(bar, 0, CRASH, 122), (bar, 0, CRASH_2, 110, 0.8)]
        elif bar % 4 == 0:
            hits += [(bar, 0, CRASH_2, 112)]
        if bar < FULL:
            hits += [(bar, step, KICK, 120) for step in (0, 4, 8, 12)]
            hits += [(bar, step, TOMS[3] if step % 4 else TOMS[2], 104 if step % 4 == 2 else 84) for step in (2, 3, 6, 7, 10, 11, 14, 15)]
        elif CRUSH <= bar < END:
            hits += [(bar, 0, KICK, 126), (bar, 6, KICK, 118), (bar, 8, SNARE, 126)] + ([(bar, 14, KICK, 112)] if odd else [])
            hits += [(bar, step, CRASH_2 if step == 0 else RIDE, 110, 0.8) for step in (0, 4, 8, 12)]
        else:
            if bar >= END:
                hits += [(bar, step, KICK, 120 if step % 4 == 0 else 108) for step in range(16) if step not in (4, 12)]
            else:
                hits += [(bar, step, KICK, 120) for step in ((0, 2, 3, 6, 8, 10, 11, 14) if odd else (0, 2, 3, 6, 8, 11, 14))]
            hits += [(bar, step, SNARE, 124) for step in (4, 12) if not (last and step == 12)]
            hits += [(bar, step, RIDE if bar >= LEAD else OPEN_HAT, 112 if step % 4 == 0 else 86, 0.7) for step in range(0, 16, 2)]
        if last:
            fill = [SNARE, SNARE, TOMS[0], TOMS[0], TOMS[1], TOMS[2], TOMS[3], TOMS[3]]
            hits += [(bar, 8 + i, drum, 104 + i * 3) for i, drum in enumerate(fill)]
        a, _, c, d = CHORDS[boss_chord(bar)][2]
        ladder = (a, d, c, a + 12, d, c + 12, a + 12, d)
        arp += [(bar, step, ladder[step % 8] + 12, 1.0 if step % 4 == 0 else 0.7) for step in range(16)]
    kit = fx.level(drums(loop, hits, rng, 0.2), -20.0)
    synth = fx.echo(synth_arpeggio(loop, arp, rng, swells=8), loop.step * 3, 0.4, 0.3)
    held = [(bar, 2, CHORDS[boss_chord(bar)][2]) for bar in range(LEAD, 64, 2) if not CRUSH <= bar < END]
    held += [(CRUSH + i * 2, 2, notes) for i, notes in enumerate(((52, 59, 64), (53, 60, 65), (52, 59, 64), (53, 60, 65)))]
    voices = fx.reverb(choir(loop, [(b, n, notes[-2:]) for b, n, notes in held]), fx.CHURCH, 0.5)
    strings = fx.reverb(cellos(loop, [(b, n, notes[:2]) for b, n, notes in held], 100), fx.HALL, 0.4)
    loop.sound += guitars + bass * fx.db(0.5) + kit * fx.db(3.5) + lead * fx.db(0.5) + synth * fx.db(-12.0) \
        + voices * fx.db(-7.0) + strings * fx.db(-9.0)


# --- The boss of the dead sea ---------------------------------------------------
#
# The same chords and theme as the first boss, drowned: half the drive at 108 bpm, drums that come in like waves, the
# theme an octave down, choir and cellos under all of it.

def sea_riff():
    out = []
    for bar in range(64):
        root = CHORDS[boss_chord(bar)][0]
        if bar < FULL or CRUSH <= bar < END:
            if bar % 2 == 0:
                out.append((bar, 0, 30, root, False, 112))
        elif LEAD <= bar < CRUSH:
            out += [(bar, 0, 8, root, False, 120), (bar, 8, 6, root, False, 112), (bar, 14, 2, root, True, 110)]
        else:
            other = 41 if bar % 2 == 0 else 46
            out += [(bar, 0, 6, 40, False, 125), (bar, 6, 2, 40, True, 114), (bar, 8, 6, other, False, 122),
                (bar, 14, 2, 40, True, 112)]
    return out


def boss_sea(loop, rng):
    riff = sea_riff()
    guitars = twin_rhythm(loop, riff, rng, 30.0)
    low = [(bar, step, length, root - 12 if root - 12 >= 28 else root, 116 if not muted else 104)
        for bar, step, length, root, muted, _ in riff]
    bass = stereo(fx.level(bass_guitar(loop, low, rng, 22.0), -18.0), 0.0)
    theme = [(bar, step, length, note - 12, *slide) for bar, step, length, note, *slide in BOSS_MELODY]
    lead = solo(loop, moved(theme, LEAD) + moved(theme, END), rng, -0.15, wet=0.45) \
        + solo(loop, moved([(b, s, n, note - 12) for b, s, n, note in BOSS_HARMONY], END), rng, 0.45) * fx.db(-3.0)
    hits, arp = [], []
    for bar in range(64):
        odd, last = bar % 2, bar % 8 == 7
        if bar % 8 == 0:
            hits += [(bar, 0, CRASH, 118), (bar, 0, CRASH_2, 104, 0.8)]
        if bar < FULL or CRUSH <= bar < END:
            # A swell of toms, rising and breaking on the next bar.
            hits += [(bar, 0, KICK, 112), (bar, 0, TOMS[3], 112)]
            if odd:
                hits += [(bar, step, TOMS[3] if step < 12 else TOMS[2], 50 + step * 5) for step in range(8, 16)]
        else:
            hits += [(bar, step, KICK, 122) for step in ((0, 7) if not odd else (0, 3, 7, 10) if bar >= END else (0, 6))]
            hits += [(bar, 8, SNARE, 126)]
            hits += [(bar, step, RIDE if bar >= LEAD else OPEN_HAT, 100 if step == 0 else 82, 0.7) for step in range(0, 16, 4)]
        if last:
            fill = [TOMS[0], TOMS[0], TOMS[1], TOMS[1], TOMS[2], TOMS[2], TOMS[3], TOMS[3]]
            hits += [(bar, 8 + i, drum, 100 + i * 3) for i, drum in enumerate(fill)]
        a, _, c, d = CHORDS[boss_chord(bar)][2]
        ladder = (a, c, d, a + 12, d, c, a, d)
        arp += [(bar, step, ladder[step // 2] + 12, 1.0 if step % 8 == 0 else 0.6) for step in range(0, 16, 2)]
    kit = fx.level(drums(loop, hits, rng, 0.35), -20.0)
    synth = fx.echo(synth_arpeggio(loop, arp, rng, dark=450.0, bright=2000.0, swells=8), loop.step * 3, 0.5, 0.4)
    held = [(bar, 2, CHORDS[boss_chord(bar)][2]) for bar in range(0, 64, 2)]
    voices = fx.reverb(choir(loop, [(b, n, notes[-2:]) for b, n, notes in held]), fx.CHURCH, 0.6)
    strings = fx.reverb(cellos(loop, [(b, n, notes[:2]) for b, n, notes in held], 104), fx.HALL, 0.45)
    loop.sound += guitars * fx.db(-1.0) + bass * fx.db(1.0) + kit * fx.db(2.5) + lead * fx.db(-0.5) \
        + synth * fx.db(-12.0) + voices * fx.db(-5.0) + strings * fx.db(-6.0)


# --- The Guardian under the square ----------------------------------------------
#
# The natives' last city rings its own alarm: a slow march in E with great bells on the downbeats. On the chain, its
# steps and one bell; the alarm, bells on every bar over a half-time riff that leans on F and Bb; a theme of its own with
# the choir; and the furnace, double kick under the theme and its second voice.

G_ALARM, G_THEME, G_FURY = 16, 32, 48
GUARDIAN_CHORDS = [EM, EM, F, EM, C, AM, F, B]
# (bar, step, steps long, note[, slide])
GUARDIAN_MELODY = [
    (0, 0, 8, 64, 2), (0, 8, 4, 67), (0, 12, 4, 71), (1, 0, 16, 70, 1),
    (2, 0, 8, 69), (2, 8, 8, 72), (3, 0, 12, 71), (3, 12, 4, 67),
    (4, 0, 8, 72, 2), (4, 8, 4, 76), (4, 12, 4, 79), (5, 0, 16, 81, 1),
    (6, 0, 8, 77), (6, 8, 4, 76), (6, 12, 4, 72), (7, 0, 15, 75, 2),
    (8, 0, 8, 76, 2), (8, 8, 4, 79), (8, 12, 4, 83), (9, 0, 16, 82, 1),
    (10, 0, 8, 81), (10, 8, 8, 84), (11, 0, 12, 83), (11, 12, 4, 79),
    (12, 0, 8, 84, 2), (12, 8, 8, 81), (13, 0, 16, 76, 1),
    (14, 0, 8, 77, 1), (14, 8, 8, 81), (15, 0, 15, 83, 2),
]
GUARDIAN_HARMONY = [
    (0, 0, 8, 59), (0, 8, 4, 64), (0, 12, 4, 67), (1, 0, 16, 64),
    (2, 0, 8, 65), (2, 8, 8, 69), (3, 0, 12, 67), (3, 12, 4, 64),
    (4, 0, 8, 67), (4, 8, 4, 72), (4, 12, 4, 76), (5, 0, 16, 76),
    (6, 0, 8, 72), (6, 8, 4, 72), (6, 12, 4, 69), (7, 0, 15, 71),
    (8, 0, 8, 71), (8, 8, 4, 76), (8, 12, 4, 79), (9, 0, 16, 76),
    (10, 0, 8, 77), (10, 8, 8, 81), (11, 0, 12, 79), (11, 12, 4, 76),
    (12, 0, 8, 79), (12, 8, 8, 76), (13, 0, 16, 72),
    (14, 0, 8, 72), (14, 8, 8, 77), (15, 0, 15, 78),
]


def toll(loop, strikes, rng):
    """(bar, step, note, gain): the city's bells: hum, prime, a minor third and a fifth over it, each dying on its
    own, the higher partials first."""
    out = loop.track()
    partials = ((0.5, 1.0, 5.0), (1.0, 0.8, 3.6), (1.19, 0.55, 2.6), (1.5, 0.35, 1.8), (2.0, 0.6, 2.2),
        (2.51, 0.25, 1.1), (3.01, 0.2, 0.8), (4.17, 0.12, 0.45))
    for bar, step, note, gain in strikes:
        freq = 440.0 * 2.0 ** ((note - 69) / 12.0)
        t = np.arange(int(5.5 * SR)) / SR
        ring = np.zeros((2, len(t)))
        for ratio, level, tau in partials:
            for side in range(2):
                # two voices a little apart on each side: the slow beating of a real bell
                beat = rng.uniform(0.25, 1.1)
                phase = rng.random() * 2.0 * np.pi
                ring[side] += level * np.exp(-t / tau) * (np.sin(2.0 * np.pi * freq * ratio * t + phase)
                    + 0.6 * np.sin(2.0 * np.pi * (freq * ratio + beat) * t))
        knock = np.random.default_rng(rng.randrange(1 << 30)).standard_normal(int(0.03 * SR))
        ring[:, :len(knock)] += fx.lowpass(knock, 2500.0) * np.exp(-np.arange(len(knock)) / (0.006 * SR)) * 1.5
        ring *= np.minimum(1.0, t / 0.004)
        put(out, ring, loop.at(bar, step), gain)
    return fx.level(out, -20.0)


def guardian_chord(bar):
    return GUARDIAN_CHORDS[(bar % 16) // 2]


def guardian_riff():
    out = []
    for bar in range(64):
        root = CHORDS[guardian_chord(bar)][0]
        odd = bar % 2
        if bar < G_ALARM:
            # steps: one heavy chug a beat, the last bar of a pair answering
            out += [(bar, 0, 4, 40, True, 124), (bar, 4, 4, 40, True, 112)]
            out += [(bar, 8, 6, 41 if odd else 40, False, 122)]
        elif bar < G_THEME:
            out += [(bar, 0, 3, 40, False, 125), (bar, 3, 1, 40, True, 112), (bar, 4, 2, 40, True, 118),
                (bar, 6, 2, 41, False, 120), (bar, 8, 3, 40, False, 122), (bar, 11, 1, 40, True, 110),
                (bar, 12, 4, 46 if odd else 43, False, 122)]
        elif bar < G_FURY:
            out += [(bar, 0, 8, root, False, 122), (bar, 8, 6, root, False, 114), (bar, 14, 2, root, True, 108)]
        else:
            out += [(bar, 0, 4, root, False, 125)]
            for step in range(4, 16):
                if step % 4 == 3:
                    continue
                out.append((bar, step, 1, root, True, 122 if step % 4 == 0 else 108))
    return out


def boss_guardian(loop, rng):
    riff = guardian_riff()
    guitars = twin_rhythm(loop, riff, rng, 34.0)
    low = [(bar, step, length, root - 12 if root - 12 >= 28 else root, 118 if not muted else 106)
        for bar, step, length, root, muted, _ in riff]
    bass = stereo(fx.level(bass_guitar(loop, low, rng, 24.0), -18.0), 0.0)
    theme = moved(GUARDIAN_MELODY, G_THEME) + moved(GUARDIAN_MELODY, G_FURY)
    lead = solo(loop, theme, rng, -0.15, wet=0.4) + solo(loop, moved(GUARDIAN_HARMONY, G_FURY), rng, 0.45) * fx.db(-2.5)
    hits, arp, strikes = [], [], []
    for bar in range(64):
        odd, last = bar % 2, bar % 8 == 7
        if bar % 8 == 0:
            hits += [(bar, 0, CRASH, 122), (bar, 0, CRASH_2, 110, 0.8)]
        if bar < G_ALARM:
            strikes += [(bar, 0, 52, 1.0)] if not odd else []
            hits += [(bar, 0, KICK, 124), (bar, 0, TOMS[3], 118), (bar, 8, KICK, 118), (bar, 8, TOMS[3], 108)]
            if bar >= 8:
                hits += [(bar, step, TOMS[2], 66 + step * 2) for step in (4, 12, 14)]
        elif bar < G_THEME:
            strikes += [(bar, 0, 52 if not odd else 47, 0.95), (bar, 8, 55, 0.45)]
            hits += [(bar, step, KICK, 122) for step in (0, 3, 6, 10) if not (odd and step == 3)]
            hits += [(bar, 8, SNARE, 126)]
            hits += [(bar, step, OPEN_HAT, 106 if step % 8 == 0 else 84, 0.7) for step in range(0, 16, 4)]
        elif bar < G_FURY:
            strikes += [(bar, 0, CHORDS[guardian_chord(bar)][0] + 12, 0.7)] if not odd else []
            hits += [(bar, step, KICK, 122) for step in ((0, 6, 10) if not odd else (0, 3, 6, 10, 11))]
            hits += [(bar, step, SNARE, 124) for step in (4, 12) if not (last and step == 12)]
            hits += [(bar, step, RIDE, 108 if step % 4 == 0 else 84, 0.7) for step in range(0, 16, 2)]
        else:
            strikes += [(bar, 0, CHORDS[guardian_chord(bar)][0] + 12, 0.95)]
            hits += [(bar, step, KICK, 120 if step % 4 == 0 else 106) for step in range(16) if step not in (4, 12)]
            hits += [(bar, step, SNARE, 126) for step in (4, 12) if not (last and step == 12)]
            hits += [(bar, step, CRASH_2 if step == 0 and odd else RIDE, 106, 0.75) for step in range(0, 16, 2)]
        if last:
            fill = [SNARE, TOMS[0], TOMS[0], TOMS[1], TOMS[1], TOMS[2], TOMS[3], TOMS[3]]
            hits += [(bar, 8 + i, drum, 104 + i * 3) for i, drum in enumerate(fill)]
        a, _, c, d = CHORDS[guardian_chord(bar)][2]
        ladder = (a, d, c, a + 12, d, c + 12, a + 12, d)
        if bar >= G_ALARM:
            arp += [(bar, step, ladder[step % 8] + 12, 1.0 if step % 4 == 0 else 0.65)
                for step in range(0, 16, 1 if bar >= G_FURY else 2)]
    kit = fx.level(drums(loop, hits, rng, 0.3), -20.0)
    bells = fx.reverb(toll(loop, strikes, rng), fx.CHURCH, 0.35)
    synth = fx.echo(synth_arpeggio(loop, arp, rng, dark=500.0, bright=2600.0, swells=8), loop.step * 3, 0.45, 0.35)
    held = [(bar, 2, CHORDS[guardian_chord(bar)][2]) for bar in range(0, 64, 2)]
    voices = fx.reverb(choir(loop, [(b, n, notes[-2:]) for b, n, notes in held if b >= G_ALARM]), fx.CHURCH, 0.55)
    strings = fx.reverb(cellos(loop, [(b, n, notes[:2]) for b, n, notes in held], 108), fx.HALL, 0.4)
    loop.sound += guitars * fx.db(-0.5) + bass * fx.db(1.0) + kit * fx.db(3.0) + lead * fx.db(0.0) \
        + bells * fx.db(-4.0) + synth * fx.db(-13.0) + voices * fx.db(-6.0) + strings * fx.db(-6.5)


COMPOSERS = {"menu": menu, "run_atmo": run_atmo, "run_rhythm": run_rhythm, "run_guitar": run_guitar,
    "run_perc": run_perc, "boss": boss, "boss_sea": boss_sea, "boss_guardian": boss_guardian}


def master(sound, rms_db, peak_db):
    """Takes out what is too low to hear, evens the loudness out a little, sets it, and rounds the peaks off
    under the ceiling."""
    sound = fx.highpass(sound, 30.0)
    sound = fx.compress(sound * fx.db(-18.0) / np.sqrt((sound ** 2).mean()), -16.0, 2.0, 0.03, 0.2)
    ceiling = fx.db(peak_db)
    # Rounding the peaks off takes some loudness away: a few rounds find the gain that makes up for it.
    gain = 1.0
    for _ in range(12):
        out = ceiling * np.tanh(sound * gain / ceiling)
        gain *= fx.db(rms_db) / np.sqrt((out ** 2).mean())
    return ceiling * np.tanh(sound * gain / ceiling)


def render(name):
    bpm, bars, rms_db, peak_db = TRACKS[name]
    loop = Loop(bpm, bars)
    # A seed per track, so changing one leaves the others as they were.
    COMPOSERS[name](loop, random.Random("direction-down " + name))
    return master(loop.sound, rms_db, peak_db)


def save(sound, path):
    with soundfile.SoundFile(path, "w", SR, 2, format="OGG", subtype="VORBIS", compression_level=0.5) as out:
        # In blocks: libsndfile's Vorbis encoder overflows the stack on a whole track at once.
        for start in range(0, sound.shape[1], SR):
            out.write(sound[:, start:start + SR].T)


def main():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    args = sys.argv[1:]
    out = args[0] if args else os.path.join(root, "mods", "core", "sounds", "music")
    os.makedirs(out, exist_ok=True)
    for name in args[1:] or TRACKS:
        sound = render(name)
        path = os.path.join(out, name + ".ogg")
        save(sound, path)
        print("%s: %.2f s, %d KB" % (name, sound.shape[1] / SR, os.path.getsize(path) // 1024), flush=True)


if __name__ == "__main__":
    main()
