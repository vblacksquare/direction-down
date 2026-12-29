"""The band of the base game's music: Denis's grips and his move on one pulled string, and the instruments that play them.

Everything grows out of one voice memo of his: F and A with an E on top, C, E flat rubbing against the open E, B flat under E and
F, and the E string pulled up to the F: pulled, open, pulled, and a long one. The rubbing seconds are the point: nothing here
tidies them away.

A piece is set with `set_song` and then played by the functions below, which read it from this module.
"""
import random
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from scipy import signal

import compose as c
import effects as fx
from sampler import SR

# A bar without a grip.
P = None
rng, noise = random.Random(5), np.random.default_rng(5)

# The piece being played: a grip number (GRIP) or P for every bar, and what the guitars play over it.
loop, clock = None, None
SONG, LEAD, PICK, CHIMES = [], [], [], []
# Sixteenths on which the grips are struck; a bar in which one chord lands and is left to ring; chords in place of the grip.
STRIKES, LAND, OPEN = (0, 10), None, {}
# The bars with full drums.
FULL = []


def set_song(bpm, song, lead=(), pick=(), chimes=(), strikes=(0, 10), land=None, chord=None, full=None):
    """Starts a piece. The hands are seeded anew, so changing one piece leaves the others as they were."""
    global rng, noise, loop, clock, SONG, LEAD, PICK, CHIMES, STRIKES, LAND, OPEN, FULL
    rng, noise = random.Random(5), np.random.default_rng(5)
    loop = c.Loop(bpm, len(song))
    clock = np.arange(loop.n)
    SONG, LEAD, PICK, CHIMES, STRIKES, LAND = list(song), list(lead), list(pick), list(chimes), strikes, land
    OPEN = {land: chord} if chord else {}
    FULL = [b for b, r in enumerate(song) if r is not P] if full is None else full
    return loop


def sit(sound, target, *bars):
    """Brings a part to `target` dB: over the whole loop, or for one that plays only here and there from bar to bar."""
    x = sound[..., loop.at(bars[0]):loop.at(bars[1])] if bars else sound
    return sound * fx.db(target) / max(np.sqrt((x ** 2).mean()), 1e-9)


# --- His notes ---------------------------------------------------------------

# The grips of his twelve bars, low string first.
GRIP = {1: (53, 57, 64), 2: (53, 57, 64), 3: (48, 60, 67, 72), 4: (52, 63, 64), 5: (53, 57, 64), 6: (53, 57, 64), 7: (48, 60, 67, 72),
    8: (52, 57, 64), 9: (58, 64, 65), 10: (53, 64, 65), 11: (48, 60, 67, 72), 12: (52, 63, 64)}

# Sung, not picked: no pull, a soft start, a vibrato when it is long.
SING = 0.001
# His move on the one pulled string: (step, steps long, semitones up). Pulled, open, pulled, and the long one. The rhythm
# never changes; only the goal of the long note climbs: F, G, C, E, and the F above, where the piano takes the move over.
CRY = [(0, 2, 1.0), (2, 2, SING), (4, 2, 1.0), (6, 10, 1.0)]
ANSWER = CRY[:3] + [(6, 10, 3.0)]
SHORT = [(4, 2, 1.0), (6, 2, SING), (8, 2, 1.0), (10, 6, 1.0)]


def pulls(bar, pattern, note):
    return [(bar, step * 2, length * 2, note, far) for step, length, far in pattern]


# --- Guitars: a sampled Les Paul ----------------------------------------------

def les_paul():
    return c.instrument(c.ELECTRIC + "Sunburst Electric.exs")


def rhythm_take(seed):
    """His grips, struck once: every string of its own, the low ones first."""
    hand, out = random.Random(seed), loop.track(1)
    for bar, r in enumerate(SONG):
        if r is P and bar != LAND:
            continue
        strikes = (0,) if bar == LAND else STRIKES
        for i, step in enumerate(strikes):
            length = ((strikes + (16,))[i + 1] - step) * loop.step / SR
            if bar == LAND:
                length = 1.6 * loop.bar / SR
            t = np.arange(int((length + 0.3) * SR)) / SR
            for string, note in enumerate(OPEN.get(bar) or GRIP[r]):
                pitch = np.zeros(len(t))
                if step == 0 and r in (3, 7, 11):
                    # Down into the C along the neck, up into the E flat.
                    pitch += 4.0 * np.clip(1 - t / 0.13, 0, 1)
                elif step == 0 and note == 63:
                    pitch -= 3.0 * np.clip(1 - t / 0.13, 0, 1)
                elif r == 5 and step == 10 and note == 64:
                    # Pulled up to the F, as he does there, but all the way.
                    pitch += 1.0 * np.clip(t / 0.10, 0, 1)
                velocity = int(np.clip(112 + hand.randint(-6, 6), 1, 127))
                sound = les_paul().note(note, velocity, length + 0.04, pitch=pitch, release=0.12, tune=hand.uniform(-0.03, 0.03))
                late = 0.007 * string + abs(hand.gauss(0, 0.003))
                c.put(out, sound, loop.at(bar, step) + int(late * SR), 1.0 if string == 0 else 0.85)
    # Holds the chord up while the strings die away.
    return fx.compress(fx.level(out, -18.0), -36.0, 5.0, 0.015, 0.30)[0]


def lead_take():
    guitar, out = les_paul(), loop.track(1)
    for bar, at, length, note, far in LEAD:
        seconds = length * loop.step / 2 / SR
        t = np.arange(int((seconds + 0.1) * SR)) / SR
        pitch = np.zeros(len(t))
        if far:
            long_ = length > 7
            # It is held up until the next note takes over and never sinks.
            up = 0.12 if long_ else 0.05
            pitch = far * np.sin(np.clip(t / up, 0, 1) * np.pi / 2) ** 2
            if long_:
                # The finger shakes the string evenly round the note, faster and wider towards the end.
                wide = (0.16 if far > 0.5 else 0.10) * np.clip((t - 0.32) / 0.35, 0, 1) * (1 + 0.5 * np.clip(t / seconds, 0, 1))
                pitch += wide * np.sin(2 * np.pi * (5.3 * t + 0.25 * t * t))
        # A pulled string is squeezed, not hit; only the fast picking has a pick.
        velocity = 92 if far else 112
        sound = guitar.note(note, velocity + rng.randint(-4, 4), seconds if far else 0.72 * seconds, pitch=pitch, release=0.02)
        if far:
            # The knock of the pick goes: the note swells in, and its loudness is evened out before the amplifier.
            size = np.sqrt(np.convolve((sound ** 2).mean(axis=0), np.ones(1323) / 1323, "same") + 1e-7)
            held = size[int(0.12 * SR):int(0.20 * SR)].mean()
            swell = 0.012
            sound = sound * np.minimum(held / size, 6.0) * np.clip(np.arange(sound.shape[1]) / (swell * SR), 0, 1) ** 1.5
        c.put(out, sound, loop.at(bar, at / 2), 1.0)
    # Evens the decay out before the amplifier: the pulled notes sing on.
    return fx.compress(fx.level(out, -18.0), -34.0, 5.0, 0.008, 0.20)[0]


def swelling():
    """The loudness of the moan after the amplifier, which would flatten any softness before it: every pulled note grows
    out of the last one, the first of a phrase out of silence and quieter than those after it."""
    shape = np.ones(loop.n)
    last = None
    for bar, at, length, note, far in LEAD:
        begin, end = loop.at(bar, at / 2), loop.at(bar, (at + length) / 2)
        if far:
            first = last is None or begin - last > 0.03 * SR
            t = np.arange(end - begin) / SR
            up, floor, top = (0.05, 0.3, 0.85) if first else (0.015, 0.8, 1.0)
            if length >= 12:
                # A long one grows on to its end.
                top = top * (1 + 0.22 * np.clip(t / t[-1], 0, 1))
            grow = np.clip(t / up, 0, 1)
            shape[begin:end] = (floor + (1 - floor) * np.sin(grow * np.pi / 2) ** 2) * top
        last = end
    return fx.lowpass(shape, 60.0, 1).clip(0, 1.3)


def picking(*bars):
    """The modern picking: barely driven, every string left ringing under the next ones, with a dotted echo."""
    guitar, out = les_paul(), loop.track(1)
    for bar, first, line in PICK:
        for k, note in enumerate(line):
            if note is not None:
                sound = guitar.note(note, (114 if k % 8 in (0, 3, 6) else 88) + rng.randint(-4, 4), 2.6 * loop.step / SR, release=0.12)
                c.put(out, sound, loop.at(bar, first + k) + int(abs(rng.gauss(0, 0.003)) * SR), 1.0)
    dry = fx.compress(fx.level(out, -18.0), -26.0, 3.0, 0.004, 0.12)[0]
    wet = fx.amplifier(dry, 6.0, 16, tight=120.0, push=2.0, top=8500.0, scoop=-2.0, bite=3.5)
    wide = np.stack((wet, np.roll(wet, int(0.011 * SR))))
    return sit(fx.reverb(fx.echo(wide, 3 * loop.step, 0.42, 0.30, repeats=5), fx.HALL, 0.20), -18.0, *bars)


def harmonics(*bars):
    """Logic's harmonics hold odd overtones only and sound hollow, like a music box. So the string itself, plucked softly,
    without its bright top, over nothing but the pure first tone of the harmonic."""
    out = loop.track()
    string, bell = les_paul(), c.instrument(c.ELECTRIC + "Electric Guitar Harmonics.exs")
    for bar, step, length, pair in CHIMES:
        for k, note in enumerate(pair):
            seconds, base = length * loop.step / SR, 440 * 2 ** ((note - 69) / 12)
            for sound, top, loud in ((string.note(note, 60, seconds, release=0.8), base * 2.4, 0.45), (bell.note(note, 84, seconds, release=0.8), base * 1.3, 0.75)):
                sound = np.pad(sound, ((0, 0), (0, 4000)))
                sound = fx.lowpass(fx.highpass(sound, base * 0.6), top, 3 if top > base * 2 else 4)
                sound = sound * np.clip(np.arange(sound.shape[1]) / (0.006 * SR), 0, 1)
                c.put(out, sound / np.abs(sound).max(), loop.at(bar, step) + int(0.018 * k * SR), loud if k else 0.8 * loud, 0.25 if k else -0.25)
    return sit(fx.reverb(out, fx.HALL, 0.30), -23.0, *bars)


def guitars(hard=True):
    """The rhythm, left and right, and the lead, through the amplifiers: hard, or hardly driven and with a lot of space."""
    left, right, lead = rhythm_take(1), rhythm_take(2), lead_take()
    if hard:
        with ThreadPoolExecutor(3) as pool:
            jobs = [pool.submit(fx.amplifier, left, 19.0, 16, tight=100.0, push=4.0, top=6500.0, scoop=-1.0),
                pool.submit(fx.amplifier, right, 19.0, 10, tight=100.0, push=4.0, top=6500.0, scoop=-1.0),
                pool.submit(fx.amplifier, lead, 22.0, 19, tight=130.0, push=4.0, top=5000.0, scoop=2.5, bite=0.0)]
            left, right, lead = (job.result() for job in jobs)
        lead = lead * swelling()
        rhythm = fx.reverb(np.stack((left + 0.12 * right, right + 0.12 * left)), fx.DRUM_ROOM, 0.10)
        lead = fx.reverb(fx.echo(c.stereo(lead, 0.0), 6 * loop.step, 0.32, 0.22, repeats=4), fx.HALL, 0.16)
    else:
        # Hardly any overdrive: the strings stay clear, and the space does the rest.
        left = fx.amplifier(left, 3.0, 16, tight=90.0, push=2.0, top=7500.0, scoop=0.0, bite=3.0)
        right = fx.amplifier(right, 3.0, 13, tight=90.0, push=2.0, top=7500.0, scoop=0.0, bite=3.0)
        lead = fx.amplifier(lead, 11.0, 16, tight=150.0, push=4.0, top=6500.0, scoop=0.0, bite=2.0) * swelling()
        rhythm = fx.reverb(fx.echo(np.stack((left, right)), 3 * loop.step, 0.42, 0.26, repeats=5), fx.HALL, 0.24)
        lead = fx.reverb(fx.echo(c.stereo(lead, 0.0), 3 * loop.step, 0.45, 0.30, repeats=5), fx.CHURCH, 0.28)
    return fx.level(rhythm, -18.0), fx.level(lead, -18.0)


# --- Bass --------------------------------------------------------------------

# The lowest note of his grip in every bar of the recording.
ROOT = {1: 29, 2: 29, 3: 36, 4: 28, 5: 29, 6: 29, 7: 36, 8: 28, 9: 34, 10: 29, 11: 36, 12: 28, 13: 29}
PIANO_ROOT = [29, 29, 36, 28, 29, 34, 36, 28]


def bass_808(notes, drive, decay):
    """(bar, step, steps long, note, note it slides to at its end or None)"""
    out = loop.track(1)
    for bar, step, length, note, goal in notes:
        n = int(length * loop.step + 0.03 * SR)
        t = np.arange(n) / SR
        pitch = note + 14.0 * np.exp(-t / 0.018)
        if goal is not None:
            pitch += (goal - note) * np.clip((t - (length - 1.5) * loop.step / SR) / (1.2 * loop.step / SR), 0, 1)
        tone = np.sin(2 * np.pi * np.cumsum(440 * 2 ** ((pitch - 69) / 12)) / SR)
        size = np.exp(-t / decay) * np.clip(t / 0.003, 0, 1) * np.clip((n / SR - t) / 0.03, 0, 1)
        c.put(out, np.tanh(tone * size * drive) / np.tanh(drive), loop.at(bar, step))
    return fx.lowpass(out, 2600.0).repeat(2, axis=0)


def reese(roots):
    """A dirty mid bass an octave above the 808, under the full drums only."""
    out = loop.track()
    for bar, root in enumerate(roots):
        if root is not None and bar in FULL:
            c.put(out, c.synth_note(root + 12, 15.6 * loop.step / SR, rng, 0.01, 0.06, (-0.14, 0.0, 0.14)), loop.at(bar))
    move = 0.5 - 0.5 * np.cos(2 * np.pi * clock / (loop.step * 8))
    out = fx.lowpass(out, 350.0) * (1 - move) + fx.lowpass(out, 1300.0) * move
    return fx.highpass(np.tanh(fx.level(out, -14.0) * 4.0), 110.0)


# --- Drums -------------------------------------------------------------------

def kick_sound(length=0.24):
    t = np.arange(int(length * SR)) / SR
    pitch = 47 + 170 * np.exp(-t / 0.016) + 60 * np.exp(-t / 0.06)
    out = np.sin(2 * np.pi * np.cumsum(pitch) / SR) * np.exp(-t / 0.11) * np.clip((length - t) / 0.03, 0, 1)
    out[:int(0.004 * SR)] += noise.normal(0, 0.35, int(0.004 * SR))
    return np.tanh(out * 2.2)


def snare_sound():
    t = np.arange(int(0.26 * SR)) / SR
    tone = np.sin(2 * np.pi * np.cumsum(195 + 90 * np.exp(-t / 0.012)) / SR) * np.exp(-t / 0.06)
    hiss = signal.sosfilt(signal.butter(2, 1700, "high", fs=SR, output="sos"), noise.normal(0, 1, len(t))) * np.exp(-t / 0.075)
    return np.tanh(tone * 1.3 + hiss * 0.55)


def hat_sound(decay):
    t = np.arange(int(decay * 6 * SR)) / SR
    return signal.sosfilt(signal.butter(4, 7500, "high", fs=SR, output="sos"), noise.normal(0, 1, len(t))) * np.exp(-t / decay) * 0.5


def pump(kicks, snares, depth):
    """Makes room for every kick, and half as much for a snare."""
    gain = np.ones(loop.n)
    for moments, amount in ((kicks, depth), (snares, depth * 0.5)):
        for at in moments:
            t = np.arange(int(0.22 * SR))
            where = (at + t) % loop.n
            gain[where] = np.minimum(gain[where], 1 - amount * np.exp(-t / SR / 0.06) * np.clip(1 - t / len(t), 0, 1))
    return gain


# --- What the piano's hands play over the bass notes ---------------------------

# A quiet solo of eight bars: half the notes, no rise at the end.
CALM = [
    [(0, 6, (70,), 58), (6, 10, (74,), 56)],
    [(0, 10, (76,), 62), (10, 6, (77,), 58)],
    [(0, 8, (79,), 62), (8, 8, (72,), 54)],
    [(0, 16, (75, 76), 56), (8, 8, (71,), 50)],
    [(0, 6, (76,), 60), (6, 10, (82,), 64)],
    [(0, 6, (81,), 60), (6, 4, (77,), 56), (10, 6, (76,), 54)],
    [(0, 8, (84,), 64), (8, 8, (79,), 56)],
    [(0, 16, (75, 76), 54)],
]
# The left hand of the fight: his grips rolled up and down in even eighths.
ROLL = {29: (41, 53, 60, 64, 65, 64, 60, 53), 36: (36, 48, 55, 60, 67, 60, 55, 48), 28: (40, 52, 59, 63, 64, 63, 59, 52),
    34: (34, 46, 53, 58, 64, 58, 53, 46)}
LEFT = {29: (41, 53, 64), 36: (36, 48, 55), 28: (40, 52, 63), 34: (46, 53, 65)}
# What the hands hammer over every bass note: octaves below, his grip above.
HANDS = {29: ((29, 41), (60, 65, 69, 76)), 36: ((24, 36), (60, 67, 72, 76)), 28: ((28, 40), (59, 63, 64, 71)), 34: ((34, 46), (58, 64, 65, 70))}


# --- The check of the notes ---------------------------------------------------

NAMES = "C C# D Eb E F F# G Ab A Bb B".split()
# The rubbing seconds that are his own.
HIS = {frozenset((4, 5)), frozenset((3, 4))}


def false_notes(strokes, under=()):
    """What grinds by mistake: a semitone against the grip below that is not one of his, a note between the keys, a note his
    recording does not have. `strokes`: the piano's (bar, sixteenth, sixteenths long, notes); `under`: chords for the bars
    without a grip."""
    found = set()

    def check(who, bar, step, length, note, below):
        p = round(note) % 12
        where = "%s, bar %d, sixteenth %g: " % (who, bar, step)
        if abs(note - round(note)) > 0.1 or p in (1, 6, 8):
            found.add(where + "%.2f is no note of his" % note)
        elif length >= 2:
            bad = {NAMES[u % 12] for u in below if (p - u) % 12 in (1, 11) and frozenset((p, u % 12)) not in HIS}
            if bad:
                found.add(where + "%s against %s" % (NAMES[p], ", ".join(sorted(bad))))

    def grip(bar):
        return list(OPEN.get(bar) or (GRIP[SONG[bar]] if SONG[bar] else ()))

    for bar, at, length, note, far in LEAD:
        check("lead", bar, at / 2, length / 2, note + (far if far > 0.01 else 0), grip(bar))
    for bar, first, line in PICK:
        for k, note in enumerate(line):
            if note:
                check("picking", bar, first + k, 1, note, ())
    for bar, step, length, pair in CHIMES:
        for note in pair:
            check("harmonic", bar, step, length, note, grip(bar) or (under[bar] if under else ()))
    for bar, step, length, notes in strokes:
        own = [n for b, s, le, other in strokes if SONG[bar] is P and b == bar and min(step + length, s + le) - max(step, s) >= 2 for n in other]
        for note in notes:
            check("piano", bar, step, length, note, grip(bar) + own)
    return sorted(found)
