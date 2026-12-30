# /// script
# requires-python = ">=3.11,<3.14"
# dependencies = ["numpy==2.4.6", "scipy==1.17.1", "soundfile==0.14.0"]
# ///
"""Makes the base game's music, "Cold Flame": everything on one guitar idea of Denis's (tools/music/band.py).

    uv run tools/music/cold_flame.py [mod_dir [piece ...]]      # default: mods/core, all pieces

Pieces: menu, ship, run_atmo, run_rhythm, run_guitar, run_perc and boss are loops, written to sounds/music/*.ogg; won and
lost are the endings of a run, written to sounds/hud/run_won_01.wav and run_lost_01.wav. The four run layers have one tempo
and one length, so any mix of them stays in step.

The instruments are recordings from the sound library of Logic Pro, which must be installed with its content
(tools/music/sampler.py). The sound is the same on every run; the Ogg files are not byte for byte: their stream number is
random. Exits with 1 if a note grinds that is not meant to (band.false_notes). Check the files with tools/music/measure.py.
"""
import multiprocessing
import os
import random
import sys

import numpy as np
import soundfile

import band
import boss
import compose as c
import effects as fx
from sampler import SR

P, SING = band.P, band.SING
sit = band.sit
# name -> (bpm, bars, target RMS in dBFS, peak ceiling in dBFS). The definitions in mods/core/main.gd name the same tempos and
# lengths; the tempo there is the exact one (compose.Loop rounds a beat).
TRACKS = {
    "menu": (72, 24, -18.0, -2.0),
    "ship": (66, 16, -19.5, -2.0),
    "run_atmo": (82, 40, -24.5, -10.0),
    "run_rhythm": (82, 40, -22.5, -11.0),
    "run_guitar": (82, 40, -21.5, -10.5),
    "run_perc": (82, 40, -24.0, -10.5),
    "boss": (82, 36, -15.5, -1.5),
}
# The endings: (bpm, bars, target RMS, peak ceiling).
ENDINGS = {"won": (82, 5, -18.0, -1.5), "lost": (66, 4, -18.0, -1.5)}
# The sounds made here and the piece each is, for tools/ci/check_sounds.py.
MAKES = {"run_won": "won", "run_lost": "lost"}
# What the cellos and the choir hold over every bass note.
PAD = {29: (53, 60), 36: (48, 55), 28: (52, 59), 34: (46, 53)}
# The piano's strokes of the piece being played: (bar, sixteenth, sixteenths long, notes, velocity).
STROKES = []
rng = random.Random()


# --- What the pieces share ---------------------------------------------------

def climb(first):
    """His move four times, the long note higher every time: F, G, C, E."""
    return band.pulls(first, band.CRY, 64) + band.pulls(first + 1, band.ANSWER, 64) \
        + [(first + 2, 0, 4, 64, 3.0), (first + 2, 4, 4, 64, SING), (first + 2, 8, 4, 64, 3.0), (first + 2, 12, 20, 71, 1.0)] \
        + [(first + 3, 0, 4, 71, 1.0), (first + 3, 4, 4, 71, SING), (first + 3, 8, 4, 71, 1.0), (first + 3, 12, 20, 75, 1.0)]


def key(bar, step, length, notes, loud):
    STROKES.append((bar, step, length, tuple(notes), loud))


def hammer(bar, root, steps, soft, hard):
    """Both hands in even eighths, louder and louder."""
    low, high = band.HANDS[root]
    for k, step in enumerate(steps):
        loud = soft + (hard - soft) * k / max(1, len(steps) - 1)
        key(bar, step, 2, high, loud)
        if k % 4 == 0:
            key(bar, step, 8, low, loud + 6)


def calm(first, lift, instead):
    """The quiet solo of eight bars with its left hand. `instead` replaces notes that would grind here."""
    for i, line in enumerate(band.CALM):
        for step, length, notes, loud in line:
            key(first + i, step, length, [instead.get(n, n) for n in notes], loud + lift)
        low, middle, high = band.LEFT[band.PIANO_ROOT[i]]
        for step, length, note, loud in ((0, 16, low, 48), (4, 12, middle, 42), (10, 6, high, 40)):
            key(first + i, step, length, (note,), loud + lift)


def piano(space, wet, echo=0.10):
    loop = band.loop
    grand, out = c.instrument("01 Acoustic Pianos/Steinway Grand Piano 2.exs"), loop.track()
    for bar, step, length, notes, loud in STROKES:
        for note in notes:
            v = int(np.clip(loud + rng.randint(-4, 4), 20, 124))
            c.put(out, grand.note(note, v, length * loop.step / SR + 0.25, release=0.7), loop.at(bar, step) + int(abs(rng.gauss(0, 0.005)) * SR),
                (v / 110) ** 1.2, (note - 66) / 60)
    return fx.reverb(fx.echo(fx.highpass(out, 50.0), 6 * loop.step, 0.38, echo, repeats=3), space, wet)


def pad(roots, wet=0.5):
    held = [(b, 1, PAD[root]) for b, root in enumerate(roots) if root]
    low = fx.reverb(c.cellos(band.loop, held, 72), fx.HALL, 0.4)
    high = fx.reverb(c.choir(band.loop, [(b, n, tuple(x + 12 for x in notes)) for b, n, notes in held]), fx.CHURCH, wet)
    return sit(low, -20.0) + sit(high, -25.0)


def bass(roots, drive, decay, two=True):
    """The 808: two long notes a bar or one, sliding into the next root."""
    notes = []
    for bar, root in enumerate(roots):
        if root is None:
            continue
        after = roots[(bar + 1) % len(roots)]
        slide = after if after not in (None, root) else None
        notes += [(bar, 0, 10, root, None), (bar, 10, 6, root, slide)] if two else [(bar, 0, 16, root, slide)]
    return band.bass_808(notes, drive, decay)


# --- The run: 40 bars, four layers -------------------------------------------

RUN = [5, 6, 7, 8, 9, 10, 11, 12] * 2 + [5, 6, 7, 8, 10, 9, 11, 12] + [5, 6, 7, 8, 9, 10, 11, 12] + [1, 2, 3, 4] * 2
# The wide middle, at half time.
WIDE = range(16, 24)
SLOW_PICKING = {29: (53, 60, 64, 57, 64, 67, 60, 64), 36: (48, 55, 62, 52, 62, 67, 64, 62), 28: (52, 59, 64, 59, 63, 71, 64, 59),
    34: (46, 53, 64, 58, 65, 70, 64, 65)}


def set_run():
    roots = [band.ROOT[r] for r in RUN]
    lead = climb(8) + band.pulls(13, band.SHORT, 64) + band.pulls(24, band.CRY, 76) + band.pulls(25, band.ANSWER, 76) \
        + [(28, 0, 32, 76, 1.0), (29, 12, 20, 76, 1.0), (30, 0, 12, 76, 3.0), (30, 12, 20, 76, SING)] + band.pulls(33, band.SHORT, 64) + band.pulls(37, band.SHORT, 76)
    # Eighths, every other bar with air at its end.
    pick = [(b, 0, tuple(x for k, note in enumerate(SLOW_PICKING[root]) for x in (note if b % 2 == 0 or k < 6 else None, None)))
        for b, root in enumerate(roots) if b not in WIDE]
    chimes = [(b, 6, 10, (71, 76) if roots[b] == 28 else (67, 76)) for b in (3, 7, 10, 18, 22, 26, 31, 34, 38)]
    band.set_song(82, RUN, lead, pick, chimes)
    return roots


def run_atmo():
    """Always there: slow picking, the quiet piano in the middle, harmonics, cellos and a choir."""
    roots = set_run()
    calm(16, 10, {81: 79, 70: 72})
    for b in (0, 4, 8, 12, 32, 36):
        key(b, 0, 16, band.HANDS[roots[b]][0], 70)
    return sit(band.picking(), -20.0) + sit(band.harmonics(), -29.0) + sit(piano(fx.CHURCH, 0.30, 0.16), -22.0) + sit(pad(roots), -23.0)


def beat(half):
    """The electric drums; `half`: the restrained beat at half time. Returns the sound, the kicks and the snares."""
    loop = band.loop
    out, kicks, snares, hits = loop.track(), [], [], []
    kick, snare, closed, opened = band.kick_sound(), band.snare_sound(), band.hat_sound(0.018), band.hat_sound(0.07)
    for bar in range(loop.bars):
        slow = half or bar in WIDE
        for sub in (0, 20) if slow else (0, 10, 16, 26) if bar % 2 == 0 else (0, 10, 18, 26):
            c.put(out, kick, loop.at(bar, sub / 2), 0.95)
            kicks.append(loop.at(bar, sub / 2))
        for sub in (16,) if slow else (4, 12, 20, 28):
            c.put(out, snare, loop.at(bar, sub / 2), 0.55 if half else 0.75)
            snares.append(loop.at(bar, sub / 2))
            hits.append((bar, sub / 2, c.SNARE, 86 if half else 118))
        for sub in range(0, 32, 4 if half else 2):
            c.put(out, opened if sub % 8 == 6 else closed, loop.at(bar, sub / 2), 0.36 * (1.0 if sub % 8 == 4 else 0.65), 0.2)
        if not half:
            hits += [(bar, step, c.RIDE, 88) for step in range(0, 16, 2) if bar >= WIDE.stop]
            if bar % 8 == 0:
                hits.append((bar, 0, c.CRASH if bar % 16 == 0 else c.CRASH_2, 114))
            if bar % 8 == 7:
                hits += [(bar, 14, c.TOMS[1], 112), (bar, 15, c.TOMS[3], 118)]
    kit = fx.level(c.drums(loop, hits, rng, 0.12), -20.0)
    return np.tanh(fx.compress(fx.level(out, -17.0) + kit * fx.db(-2.0), -16.0, 3.0, 0.004, 0.08) * 1.5) / 1.3, kicks, snares


def run_rhythm():
    """The 808 and the beat at half time."""
    roots = set_run()
    drums, kicks, snares = beat(True)
    return sit(bass(roots, 2.0, 1.4), -18.0) * band.pump(kicks, snares, 0.6) + sit(drums, -20.0)


def run_guitar():
    """His grips and the moan."""
    set_run()
    chords, lead = band.guitars()
    return sit(chords, -18.0) + sit(lead, -21.0)


def run_perc():
    """Drum and bass with the dirty bass, and the piano at full weight where the moan is highest."""
    roots = set_run()
    for b in (24, 25):
        low, high = band.HANDS[roots[b]]
        key(b, 0, 6, low, 112)
        for step, note in zip((0, 2, 4, 6), (77, 76, 77, 77 if b == 24 else 79)):
            key(b, step, 2 if step < 6 else 10, (note, note - 12), 112)
        key(b, 6, 10, high, 108)
    for b in (26, 27, 30, 31):
        hammer(b, roots[b], range(0, 16, 2), 90 + 6 * (b % 2), 108 + 6 * (b % 2))
    for b in (28, 29):
        key(b, 0, 16, sum(band.HANDS[roots[b]], ()), 108)
    drums, _kicks, _snares = beat(False)
    return sit(drums, -18.0) + sit(band.reese(roots), -30.0) + sit(piano(fx.HALL, 0.2), -22.0)


# --- Quiet pieces ------------------------------------------------------------

def menu():
    """His introduction as he plays it, alone; the grips once a bar; the climb far away; the piano; and home."""
    song = [P] * 4 + [1, 2, 3, 4, 9, 10, 11, 12] + [P] * 8 + [1, 2, 3, 4]
    intro = [(0, 0, 16, 58, SING), (0, 16, 16, 62, SING), (1, 0, 16, 64, SING), (1, 16, 32, 64, 1.0), (2, 16, 16, 64, SING), (3, 0, 28, 62, SING)]
    of = [band.ROOT.get(r) for r in song]
    roots = [34, 34, 29, 34] + of[4:12] + band.PIANO_ROOT + of[20:]
    chimes = [(b, 8, 12, (71, 76) if roots[b] == 28 else (67, 76)) for b in (5, 7, 14, 18, 22)]
    loop = band.set_song(72, song, intro + climb(8) + band.pulls(21, band.SHORT, 64) + [(23, 0, 28, 64, SING)], chimes=chimes, strikes=(0,))
    calm(12, 6, {81: 79})
    for b in (4, 6, 8, 10, 20, 22):
        key(b, 0, 16, band.HANDS[roots[b]][0], 52)
    chords, lead = band.guitars(hard=False)
    away = np.interp(np.arange(loop.n), [0, loop.at(4), loop.at(4, 2), loop.at(8), loop.at(8, 1), loop.n], [1, 1, 0.8, 0.8, 0.6, 0.6])
    low = bass([None] * 4 + roots[4:], 1.2, 2.2, False)
    return sit(chords, -21.0) + sit(lead * away, -23.5) + sit(piano(fx.CHURCH, 0.34, 0.16), -19.5) + sit(band.harmonics(), -30.0) \
        + sit(pad(roots, 0.6), -26.0) + sit(low, -26.0)


def ship():
    """The piano alone with his move, slow and soft, and an answer to it; the second time an octave fuller."""
    roots = [29, 29, 36, 28, 34, 29, 36, 28] * 2
    chimes = [(b, 8, 14, (71, 76) if roots[b] == 28 else (67, 76)) for b in (2, 5, 7, 10, 13, 15)]
    band.set_song(66, [P] * 16, chimes=chimes)
    tops = ((77, 76, 77, 77), (77, 76, 77, 79), (79, 76, 79, 84), (83, 79, 83, 88))
    for b, root in enumerate(roots):
        for k, note in enumerate(band.ROLL[root]):
            key(b, 2 * k, 4 if k else 16, (note,), 54 if k == 0 else 40 + k % 4)
        if b % 8 < 4:
            for step, length, note in zip((0, 2, 4, 6), (2, 2, 2, 10), tops[b % 4]):
                key(b, step, length, (note, note - 12) if b >= 8 else (note,), 62 if step < 6 else 70)
    for b, line in ((4, ((0, 6, 77), (6, 10, 74))), (5, ((0, 10, 76), (10, 6, 72))), (6, ((0, 8, 79), (8, 8, 72))), (7, ((0, 16, 76),)),
            (12, ((0, 6, 82), (6, 10, 77))), (13, ((0, 10, 81), (10, 6, 76))), (14, ((0, 8, 84), (8, 8, 79))), (15, ((0, 16, 76),))):
        for step, length, note in line:
            key(b, step, length, (note,), 62)
    return sit(piano(fx.CHURCH, 0.36, 0.14), -18.0) + sit(band.harmonics(), -29.0) + sit(pad(roots, 0.6), -24.0) + sit(bass(roots, 1.1, 2.4, False), -28.0)


# --- The endings -------------------------------------------------------------

def ending(hard, low, hits, drums_db):
    """Not a loop: it starts out of silence and has a long way out."""
    chords, lead = band.guitars(hard)
    drums = c.drums(band.loop, hits, rng, 0.3)
    mix = sit(chords, -20.0) + sit(lead, -20.0) + sit(piano(fx.HALL, 0.28), -17.5) + sit(low, -20.0) + sit(drums, drums_db)
    seconds = np.arange(band.loop.n) / SR
    out = (seconds - (band.loop.n / SR - 4.5)) / 4.3
    return mix * np.clip(seconds / 0.004, 0, 1) * np.cos(np.clip(out, 0, 1) * np.pi / 2) ** 2


def won():
    """His move bursts into a bright C major."""
    band.set_song(82, [6, P, P, P, P], band.pulls(0, band.ANSWER, 64) + [(1, 0, 64, 75, 1.0)], land=1, chord=(48, 55, 60, 64))
    hammer(0, 29, range(6, 16, 2), 96, 118)
    key(1, 0, 32, (24, 36, 48, 60, 64, 67, 72, 76), 122)
    key(1, 10, 22, (79, 84), 92)
    low = band.bass_808([(0, 0, 16, 29, 36), (1, 0, 30, 36, None)], 2.4, 1.6)
    return ending(True, low, [(0, step, c.TOMS[3], 100 + step) for step in range(8, 16, 2)]
        + [(1, 0, c.CRASH, 122), (1, 0, c.CRASH_2, 112), (1, 0, c.KICK, 122)], -24.0)


def lost():
    """The same move, but the string sinks back to the open E, and his E flat stays under it."""
    band.set_song(66, [P] * 4, [(0, 0, 8, 64, 1.0), (0, 8, 8, 64, SING), (0, 16, 16, 64, 1.0), (1, 0, 48, 64, SING)], land=1, chord=(40, 52, 63, 64))
    key(0, 0, 16, (34, 46), 84)
    for step, note in ((0, 77), (4, 76), (8, 77)):
        key(0, step, 4 if step < 8 else 8, (note, note - 12), 72)
    key(1, 0, 32, (28, 40, 52, 63, 64, 76), 92)
    low = band.bass_808([(0, 0, 16, 34, 28), (1, 0, 26, 28, None)], 1.8, 1.8)
    return ending(False, low, [(1, 0, c.TOMS[3], 72)], -33.0)


# --- Writing them ------------------------------------------------------------

PIECES = {"menu": menu, "ship": ship, "run_atmo": run_atmo, "run_rhythm": run_rhythm, "run_guitar": run_guitar, "run_perc": run_perc,
    "won": won, "lost": lost}


def render(name):
    """(sound, false notes)"""
    if name == "boss":
        # It has its own mix, two decibels louder than the game wants it.
        return boss.play() * fx.db(-2.0), band.false_notes(boss.KEYS)
    STROKES.clear()
    # A seed per piece, so changing one leaves the others as they were.
    rng.seed("cold flame " + name.replace("_", ""))
    sound = PIECES[name]()
    _bpm, _bars, rms_db, peak_db = (TRACKS | ENDINGS)[name]
    # Bars without a grip: the pad's chord.
    under = [PAD.get(band.ROOT.get(r)) or () for r in band.SONG]
    return c.master(sound, rms_db, peak_db), band.false_notes([stroke[:4] for stroke in STROKES], under)


def make(job):
    name, folder = job
    sound, false = render(name)
    if name in ENDINGS:
        sound_id = next(key for key, piece in MAKES.items() if piece == name)
        path = os.path.join(folder, "sounds", "hud", sound_id + "_01.wav")
        soundfile.write(path, sound.T, SR, subtype="PCM_16")
    else:
        path = os.path.join(folder, "sounds", "music", name + ".ogg")
        c.save(sound, path)
    return "%s: %.2f s, %d KB" % (name, sound.shape[1] / SR, os.path.getsize(path) // 1024), ["%s: %s" % (name, line) for line in false]


def main():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    args = sys.argv[1:]
    folder = args[0] if args else os.path.join(root, "mods", "core")
    for sub in ("music", "hud"):
        os.makedirs(os.path.join(folder, "sounds", sub), exist_ok=True)
    failed = []
    with multiprocessing.get_context("spawn").Pool(5) as pool:
        # The longest first.
        names = args[1:] or ["boss", "run_atmo", "run_guitar", "run_perc", "menu", "run_rhythm", "ship", "won", "lost"]
        for line, false in pool.imap_unordered(make, [(name, folder) for name in names]):
            print(line, flush=True)
            failed += false
    for line in failed:
        print("FAILED %s" % line)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
