"""Cold Flame, the boss fight: 82 bpm with the drums at 164, 36 bars. Accepted by Denis on December 29 as version 7.

    0-3    the weight before the drop       4-11   drum and bass, his grips; from 8 on his move climbs F, G, C, E
    12-19  the piano alone, his move an octave up, waves, then chords over one long low E
    20-27  everything again, the piano hammering    28-35  wide picking with harmonics, and the move once more
"""
import numpy as np

import band
import compose as c
import effects as fx
from sampler import SR

P = band.P
BPM = 82
SONG = [1, 2, 3, 4] + list(range(5, 13)) + [P] * 8 + list(range(5, 13)) + [1, 2, 3, 4] * 2
# (bar, thirty-second, length in them, note, pull): the lead sings and never runs.
LEAD = band.pulls(8, band.CRY, 64) + band.pulls(9, band.ANSWER, 64) \
    + [(10, 0, 4, 64, 3.0), (10, 4, 4, 64, band.SING), (10, 8, 4, 64, 3.0), (10, 12, 20, 71, 1.0)] \
    + [(11, 0, 4, 71, 1.0), (11, 4, 4, 71, band.SING), (11, 8, 4, 71, 1.0), (11, 12, 20, 75, 1.0)] + [(12, 0, 40, 76, 1.0)] \
    + band.pulls(21, band.SHORT, 64) + band.pulls(24, band.CRY, 76) + band.pulls(25, band.ANSWER, 76) \
    + [(29, 0, 16, 64, 1.0)] + band.pulls(32, band.CRY, 76) + [(33, 16, 15, 83, 1.0)] + band.pulls(35, band.ANSWER, 76)
# The picking of the last eight bars: wide steps over ringing strings in groups of 3 + 3 + 2 even sixteenths, with air at
# the end of a group. (bar, first sixteenth, notes)
_ = None
PICK = [(28, 0, (53, 60, 64, 57, 64, 67, 60, _, 53, 60, 64, 57, 64, 69, 60, _)), (29, 8, (60, 64, 69, 64, 69, 72, 76, _)),
    (30, 0, (48, 55, 62, 52, 62, 67, 64, _, 55, 62, 67, 64, 67, 74, 72, _)), (31, 0, (52, 59, 64, 59, 63, 71, 64, _, 59, 64, 71, 64, 71, 75, 76, _)),
    (33, 0, (57, 64, 72, 64, 72, 76, 79, _)), (34, 0, (48, 55, 64, 62, 67, 76, 74, _, 60, 67, 76, 74, 79, 84, 79, _))]
# Natural harmonics at the twelfth fret, two strings at a time, one pair to a chord, left to ring: (bar, sixteenth, sixteenths
# long, notes). Clean: through an overdrive they sound like something else.
CHIMES = [(28, 6, 18, (67, 76)), (30, 6, 10, (67, 76)), (31, 6, 10, (71, 76)), (33, 0, 14, (67, 76)), (34, 6, 10, (67, 76)), (35, 14, 8, (71, 76))]

# (bar, sixteenth, sixteenths long, notes) of every stroke of the piano, for the check of the notes.
KEYS = []


# --- Bass --------------------------------------------------------------------

def bass_notes():
    notes, solo = [], 0
    roots = []
    for bar, r in enumerate(SONG):
        if r is band.P:
            roots.append(band.PIANO_ROOT[solo % 8])
            solo += 1
        else:
            roots.append(band.ROOT.get(r))
    for bar, root in enumerate(roots):
        if root is None:
            continue
        nearby = roots[(bar + 1) % len(roots)]
        slide = nearby if nearby not in (None, root) else None
        if SONG[bar] is band.P:
            notes.append((bar, 0, 16, root, slide))
        else:
            # Two long notes a bar, on his strongest strokes; on a C the second one falls an octave.
            notes += [(bar, 0, 10, root, None), (bar, 10, 6, root - 12 if root == 36 else root, slide if root != 36 else None)]
    return notes, roots


# --- Drums, at double time: 32 steps to a bar, everything on even ones --------

def drum_part():
    """The drums, and the moments of the kicks and snares for the pumping."""
    electric, hits, kicks, snares = band.loop.track(), [], [], []
    closed, opened, kick, snare = band.hat_sound(0.018), band.hat_sound(0.07), band.kick_sound(), band.snare_sound()

    def hit(kind, bar, sub, velocity=1.0):
        at = band.loop.at(bar, sub / 2)
        if kind == "kick":
            c.put(electric, kick, at, 0.95 * velocity)
            kicks.append(at)
        elif kind == "snare":
            c.put(electric, snare, at, 0.75 * velocity)
            hits.append((bar, sub / 2, c.SNARE, int(118 * velocity)))
            snares.append(at)
        else:
            c.put(electric, opened if kind == "open" else closed, at, 0.42 * velocity, 0.25 if sub % 4 else -0.2)

    for bar, r in enumerate(SONG):
        if bar in band.FULL:
            for sub in (0, 10, 16, 26) if bar % 2 == 0 else (0, 10, 18, 26):
                hit("kick", bar, sub)
            for sub in (4, 12, 20, 28):
                hit("snare", bar, sub)
            for sub in range(0, 32, 2):
                hit("open" if sub % 8 == 6 else "hat", bar, sub, 1.0 if sub % 4 == 2 else 0.6)
            if bar >= 20:
                hits += [(bar, sub / 2, c.RIDE, 92) for sub in range(0, 32, 4)]
        elif r is not band.P:
            # Half time: the weight before the break.
            for sub in (0, 20):
                hit("kick", bar, sub)
            hit("snare", bar, 16)
            for sub in range(0, 32, 4):
                hit("hat", bar, sub, 0.7)
    # The way into the solo: two toms, the landing, then two bars of half time, softer and softer.
    hits += [(11, 14, c.TOMS[1], 112), (11, 15, c.TOMS[3], 120), (12, 0, c.CRASH, 104)]
    for bar, loud in ((12, 0.85), (13, 0.55)):
        hit("kick", bar, 0, loud)
        hit("snare", bar, 16, loud * 0.8)
        hit("kick", bar, 26, loud * 0.7)
    # A short fill, four even strokes, straight into the second part.
    hit("kick", 19, 24)
    hit("snare", 19, 24, 0.85)
    hit("snare", 19, 26, 0.95)
    hits += [(19, 14, c.TOMS[1], 116), (19, 15, c.TOMS[3], 124)]
    hits += [(b, 0, drum, 118) for b, drum in ((0, c.CRASH), (4, c.CRASH), (20, c.CRASH), (28, c.CRASH))]
    kit = fx.level(c.drums(band.loop, hits, band.rng, room=0.12), -20.0)
    mix = fx.level(electric, -17.0) + kit * fx.db(-2.0)
    return np.tanh(fx.compress(mix, -16.0, 3.0, 0.004, 0.08) * 1.5) / 1.3, kicks, snares


def solo_hats():
    """A closed hi-hat all through the piano solo: eighths that keep breaking into whole stretches of sixteenths."""
    c.DRUMS["closed"], c.DRUM_MIX["closed"] = ("HH:o1", 42, 0), ("cymbals", -6.0)
    electric, hits, closed = band.loop.track(), [], band.hat_sound(0.016)
    # For each bar: from which of its 32 steps on it plays sixteenths.
    for bar, dense in zip(range(12, 20), (32, 24, 32, 16, 24, 16, 8, 0)):
        for sub in range(24 if bar == 19 else 32):
            if sub % 2 and sub < dense:
                continue
            # It comes in from nothing over the first bar and a half.
            loud = (1.0 if sub % 4 == 0 else 0.84 if sub % 2 == 0 else 0.66) * min(1.0, 0.6 + ((bar - 12) * 32 + sub) / 110)
            hits.append((bar, sub / 2, "closed", int(118 * loud)))
            c.put(electric, closed, band.loop.at(bar, sub / 2), loud, 0.15)
    return fx.level(c.drums(band.loop, hits, band.rng, room=0.05), -20.0) + fx.level(electric, -24.0)


def closing(sound, dark):
    """The way into the piano: the chord struck on its first beat slowly goes dark and is gone in bar 13."""
    a, b = band.loop.at(12, 2), band.loop.at(13, 10)
    way = np.zeros(band.loop.n)
    way[a:b] = np.linspace(0, 1, b - a)
    shut = np.clip(way * 1.8, 0, 1)
    left = np.where(way > 0, np.cos(way * np.pi / 2), 1.0)
    return (sound * (1 - shut) + fx.lowpass(sound, dark) * shut) * left


# --- Piano -------------------------------------------------------------------

# (sixteenth, sixteenths long, notes, velocity), a line a bar.
SOLO = [
    # It lands on the F with the guitar and goes on with his move: pulled, open, pulled, and the long one, higher every time.
    [(0, 10, (65, 69, 76, 77), 118), (10, 2, (77, 65), 94), (12, 2, (76, 64), 92), (14, 2, (77, 65), 100)],
    [(0, 10, (67, 72, 76, 79), 112), (10, 2, (79, 67), 92), (12, 2, (76, 64), 90), (14, 2, (79, 67), 98)],
    [(0, 10, (67, 72, 79, 84), 114), (10, 2, (84, 72), 94), (12, 2, (79, 67), 92), (14, 2, (84, 72), 100)],
    [(0, 10, (63, 64, 75, 76, 88), 112), (10, 2, (83, 71), 92), (12, 2, (79, 67), 86), (14, 2, (76, 64), 84)],
    [(0, 3, (76, 64), 88), (3, 3, (77, 65), 92), (6, 4, (82, 70), 98), (10, 3, (86, 74), 102), (13, 3, (88, 76), 106)],
    [(0, 4, (88, 89), 110), (4, 3, (86,), 98), (7, 3, (82,), 94), (10, 3, (77,), 90), (13, 3, (76,), 88)],
    # Full chords into the second part, hammered in even eighths: C, then E flat with E, higher every time.
    [(k * 2, 2, ((24, 36) if k % 4 == 0 else (36, 48)) + top, 108 + 2 * k) for k, top in enumerate(((60, 67, 72, 79),) * 3 + ((67, 72, 79, 84),) * 3 + ((72, 79, 84, 88),) * 2)],
    [(k * 2, 2, ((28, 40) if k % 4 == 0 else (40, 52)) + top, 114 + k) for k, top in enumerate(((63, 64, 71, 76),) * 3 + ((64, 71, 76, 83),) * 3 + ((71, 76, 83, 88),) * 2)],
]
WIDE = {29: ((29, 41), (53, 60), (64,)), 36: ((36, 48), (55, 60), (64,)), 28: ((28, 40), (52, 59), (63,)), 34: ((34, 46), (53, 58), (64,))}


def piano_part(roots):
    grand = c.instrument("01 Acoustic Pianos/Steinway Grand Piano 2.exs")
    out = band.loop.track()

    def play(bar, step, length, notes, velocity):
        KEYS.append((bar, step, length, tuple(notes)))
        for note in notes:
            v = int(np.clip(velocity + band.rng.randint(-4, 4), 20, 124))
            sound = grand.note(note, v, length * band.loop.step / SR + 0.25, release=0.7)
            c.put(out, sound, band.loop.at(bar, step) + int(abs(band.rng.gauss(0, 0.005)) * SR), (v / 110) ** 1.2, (note - 66) / 60)

    def hammer(bar, steps, soft, hard, root=None):
        """Both hands in even eighths, louder and louder: the grip on every one, the octaves on the first and every fourth."""
        low, high = band.HANDS[root or band.ROOT[SONG[bar]]]
        for k, step in enumerate(steps):
            v = soft + (hard - soft) * k / max(1, len(steps) - 1)
            play(bar, step, 2, high, v)
            if k % 4 == 0:
                play(bar, step, 8, low, min(v + 8, 124))

    def move(bar, notes, loud):
        """His move in octaves with the guitar, and the full chord under its long note."""
        low, high = band.HANDS[band.ROOT[SONG[bar]]]
        play(bar, 0, 6, low, loud)
        for step, note in zip((0, 2, 4, 6), notes):
            play(bar, step, 2 if step < 6 else 10, (note, note - 12), loud)
        play(bar, 6, 10, low + high, loud)

    for i, line in enumerate(SOLO):
        bar, root = 12 + i, band.PIANO_ROOT[i]
        for step, length, notes, velocity in line:
            play(bar, step, length, notes, velocity)
        if i < 4:
            # The left hand drives: octaves on the first and third beat, his grip in even eighths between them.
            low, middle, high = WIDE[root]
            for step in range(0, 16, 2):
                if step % 8 == 0:
                    play(bar, step, 8, low, 122 if step == 0 else 110)
                else:
                    play(bar, step, 2, middle + high, 84 + 3 * i + step // 2)
        elif i < 6:
            # Waves of even sixteenths over the octaves, swelling into the chords.
            for step in (0, 8):
                play(bar, step, 8, (band.ROLL[root][0], band.ROLL[root][0] - 12), 116)
            for k, note in enumerate(band.ROLL[root] * 2):
                play(bar, k, 2, (note,), 78 + 10 * (i - 4) + k)
    # High answers over the grinding bars and the climb of the second drop.
    for bar in range(20, 28):
        r = SONG[bar]
        notes = {5: ((0, 10, (88, 76)),), 6: ((10, 6, (89, 77)),), 7: ((0, 10, (91, 79)), (10, 6, (84, 72))), 8: ((0, 16, (88, 76)),),
            9: (), 10: (), 11: (), 12: ()}[r]
        for step, length, chord in notes:
            play(bar, step, length, chord, 112)
    for bar in (3, 31, 35):
        play(bar, 0, 16, (63, 64, 75, 76), 104)
    for bar in range(0, 4):
        play(bar, 0, 16, band.HANDS[band.ROOT[SONG[bar]]][0], 104)
    # Up to the solo: it enters under the guitar's C and hammers on through the E, all the way to the landing.
    hammer(10, range(6, 16, 2), 86, 102)
    hammer(11, range(0, 16, 2), 98, 124)
    play(11, 6, 10, (64, 76), 118)
    # The second drop: big chords on his two strokes, his move in octaves with the guitar, and eighths to the end of it.
    for bar in range(20, 24):
        low, high = band.HANDS[band.ROOT[SONG[bar]]]
        for step in (0, 10):
            play(bar, step, 10 - step // 2, low + ((57, 64, 69, 76) if SONG[bar] == 8 else high), 116)
    move(24, (77, 76, 77, 77), 116)
    move(25, (77, 76, 77, 79), 120)
    hammer(26, range(0, 16, 2), 96, 112)
    hammer(27, range(0, 16, 2), 108, 124)
    # Under the picking it leaves the middle free: octaves and one chord. Then everything it has.
    for bar in range(28, 32):
        play(bar, 0, 16, band.HANDS[band.ROOT[SONG[bar]]][0], 118)
        play(bar, 10, 6, band.HANDS[band.ROOT[SONG[bar]]][1], 104)
    move(32, (77, 76, 77, 77), 118)
    hammer(33, range(8, 16, 2), 104, 114)
    hammer(34, range(0, 16, 2), 108, 124)
    move(35, (77, 76, 77, 79), 122)
    return fx.peak(fx.highpass(out, 60.0), 3000.0, 2.5, 0.7)


# --- The mix -----------------------------------------------------------------

def play():
    """The whole fight, mastered: RMS -13.5 dB, peaks under -1.2."""
    band.set_song(BPM, SONG, LEAD, PICK, CHIMES, land=12, chord=(41, 53, 57, 64), full=[b for b, r in enumerate(SONG) if r is not P and b >= 4])
    KEYS.clear()
    notes, roots = bass_notes()
    parts = {}
    drums, kicks, snares = drum_part()
    ducked = band.pump(kicks, snares, 0.75)
    rhythm, lead = band.guitars()
    parts["guitar"] = closing(rhythm * fx.db(5.0) * (0.7 + 0.3 * ducked), 900.0)
    # Guitar and piano land on the same high C; the guitar lets go of it, the piano stays.
    a, b = band.loop.at(12, 4), band.loop.at(13, 8)
    over = np.ones(band.loop.n)
    over[a:b] = np.cos(np.linspace(0, np.pi / 2, b - a))
    over[b:band.loop.at(20)] = 0.0
    over[band.loop.at(20) - 2000:band.loop.at(20)] = np.linspace(0, 1, 2000)
    parts["lead"] = lead * fx.db(4.5) * (0.85 + 0.15 * ducked) * over
    parts["pick"] = band.picking(28, 35) * fx.db(4.0) * (0.8 + 0.2 * ducked)
    parts["harmonics"] = band.harmonics(28, 35) * fx.db(4.0)
    parts["drums"] = fx.level(drums, -15.5)
    # Under the solo the 808 steps back.
    alone = np.zeros(band.loop.n)
    alone[band.loop.at(12):band.loop.at(20)] = np.clip(np.arange(band.loop.at(20) - band.loop.at(12)) / (1.5 * band.loop.bar), 0, 1)
    alone = fx.lowpass(alone, 4.0, 1).clip(0, 1)
    parts["808"] = fx.level(band.bass_808([n for n in notes if n[0] != 19], 2.6, 1.1), -16.0) * ducked * (1 - 0.35 * alone)
    # One very low, fat note that does not die away, right up to the second part, where it slides into the F.
    fat = band.bass_808([(19, 0, 16, 28, 29)], 5.0, 30.0)
    parts["808"] += fx.level(fat, -10.5)
    parts["hats"] = fx.level(solo_hats(), -21.0)
    chords = np.zeros(band.loop.n)
    chords[band.loop.at(18):band.loop.at(20)] = 1.0
    chords = fx.lowpass(chords, 6.0, 1).clip(0, 1)
    parts["reese"] = fx.reverb(fx.level(band.reese(roots), -28.0), fx.DRUM_ROOM, 0.1) * ducked
    parts["reese"] = closing(parts["reese"], 200.0)
    piano = fx.compress(fx.level(piano_part(roots), -17.0), -20.0, 2.5)
    piano = fx.reverb(fx.echo(piano, 6 * band.loop.step, 0.35, 0.09, repeats=2), fx.HALL, 0.17) * (0.75 + 0.25 * ducked)
    # As loud as the guitars where they play together, and louder on its own.
    parts["piano"] = band.sit(piano, -11.0, 12, 18) * (1 + 0.12 * chords)
    target = -13.5
    mix = sum(parts.values())
    mix = fx.compress(mix * fx.db(target) / np.sqrt((mix ** 2).mean()), -13.0, 2.0, 0.015, 0.12)
    mix *= fx.db(target) / np.sqrt((mix ** 2).mean())
    top, knee = fx.db(-1.2), fx.db(-6.0)
    size = np.abs(mix)
    return np.where(size > knee, np.sign(mix) * (knee + (top - knee) * np.tanh((size - knee) / (top - knee))), mix)
