"""The recipes built from real recordings: weapons, hits, enemies, the boss, breaking things, movement.

The body of each sound is a blow cut out of a recording; synthesis only adds weight underneath or a note on top.
recordings.py says which recordings and which places in them. They are in the public domain, but too big for the
repository: fetch.py downloads them, see library() for where to.
"""
import csv
import functools
import math
import os

import soundfile

from kit import *  # noqa: F403: the shared vocabulary
from kit import bell, ghost, sound
from recordings import *  # noqa: F403: the names of the recordings


# --- The natives' army ---------------------------------------------------------

@sound("enemies", 4)
def army_strike(rng, i):
    # A heavy iron-shod blow: a short rush and a dull ring.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.6, *even(
        (whoosh(FAST, 0.3, 0.1, j - 4, 120, 0.06), 0.6),
        (cut(IRON, take(i, 1, 3, 5, 7), 0.3, j - 4, 0.07), 0.8, 0.08),
        (thump(0.3, 180, 50, 0.03, 0.09), 0.6, 0.08)), size=0.35, wet=0.1)


@sound("enemies", 4)
def army_block(rng, i):
    # The shield takes it: a flat clang that says "not from here".
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(SHIELD, take(i, 1, 2, 3, 4), 0.4, j - 4, 0.09), 1.0),
        (thump(0.2, 260, 110, 0.02, 0.05), 0.35)), size=0.4, wet=0.15)


def falling_air(rng, seconds, start, end, q):
    """A shell's voice: air resonating round it, sagging as it comes down. Breathy, not a tone."""
    return moving(noise(rng, seconds, -3.0), glide(seconds, (0, start), (seconds, end)), q)


@sound("enemies", 3)
def army_lob(rng, i):
    # The mortar coughs far off, and the shell comes down on you with a soft falling whistle: move.
    j = rng.uniform(-1.0, 1.0)
    s = 1.5
    shell = falling_air(rng, s, 880 - 50 * i, 300 + 20 * i, 4.0) * points(s, (0, 0), (0.5, 0.25), (1.35, 1.0), (s, 0))
    rush = lowpass(noise(rng, s, -3.0), 700) * points(s, (0, 0), (0.6, 0.15), (1.38, 1.0), (s, 0))
    return mix(rng, 1.4, *even(
        (cut(CANNON, 0, 0.45, j - 4, 0.09, lp=2000), 0.9),
        (thump(0.35, 130, 45, 0.04, 0.11), 0.6),
        (shell, 0.45, 0.2),
        (rush, 0.35, 0.2),
        (thump(0.5, 130, 42, 0.04, 0.16), 0.3)), size=0.8, wet=0.15)


@sound("enemies", 3)
def army_shell_hit(rng, i):
    # A shell into the ground: a close blast and what it threw up falling back.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.0, *even(
        (cut(BLAST, 0, 0.8, j + 2, 0.15), 1.2),
        (cut(ROCK, 1, 0.6, j, 0.2), 0.56, 0.18),
        (thump(0.3, 170, 48, 0.03, 0.08), 0.3)), size=0.8, wet=0.15)


@sound("enemies", 3)
def army_rally(rng, i):
    # The banner struck on the ground: two war drum blows and iron rings on it.
    j = rng.uniform(-0.5, 0.5)
    drum = lambda: thump(0.6, 130, 62, 0.05, 0.2)
    return mix(rng, 1.7, *even(
        (drum(), 1.0),
        (drum(), 0.8, 0.22),
        (cut(PERCUSSION, 0, 0.3, j - 5, 0.08), 0.5),
        (cut(SHIELD, take(i, 1, 2, 3), 0.5, j + 7, 0.14), 0.25, 0.22)), size=1.0, wet=0.25)


@sound("enemies", 3)
def army_dive(rng, i):
    # It folds its vanes and drops: a heavy rush of air that grows to the blow, over the beat of its motor.
    j = rng.uniform(-1.0, 1.0)
    s = 1.3
    air = moving(noise(rng, s, -3.0), glide(s, (0, 240), (1.05, 720 + 60 * i), (s, 300)), 1.0) * swell(s, 1.05, 2.0, 1.5)
    motor = lowpass(drive(saw(58.0 + 4 * i, s) + saw(61.5 + 4 * i, s), 1.6), 320) * swell(s, 0.9, 1.2, 1.4)
    return mix(rng, 1.5, *even(
        (air, 1.6),
        (whoosh(GUST, 1.2, 0.95, j - 5, 90, 0.16), 0.8),
        (whoosh(FAST, 0.7, 0.4, j - 9, 80, 0.14), 0.23, 0.65),
        (motor, 0.35)), size=0.6, wet=0.15)


@sound("enemies", 5)
def army_death(rng, i):
    # Its armour comes apart and hits the ground.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(SCRAP, take(i, 1, 2, 3), 0.45, j - 3, 0.13), 1.0),
        (cut(IRON, take(i, 5, 7, 1, 3, 8), 0.3, j - 7, 0.08), 0.45),
        (thump(0.35, 170, 45, 0.03, 0.1), 0.6, 0.04)), size=0.45, wet=0.12)


# --- The fauna of the coast ----------------------------------------------------

@sound("enemies", 4)
def hopper_attack(rng, i):
    # A wet double click of small nippers.
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.5, *even(
        (cut(SNAP, take(i, 1, 2, 3), 0.09, j + 6, 0.03), 0.9),
        (cut(BONE, take(i, 1, 3, 5), 0.09, j + 5, 0.03), 0.7, 0.05),
        (part(SLIME, take(i, 0, 2, 3, 5), 0.16, j + 7, 0.01, 0.05), 0.4),
        (thump(0.1, 260, 120, 0.01, 0.025), 0.22)), size=0.3, wet=0.08)


@sound("enemies", 5)
def hopper_death(rng, i):
    # A shell cracked underfoot.
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.5, *even(
        (cut(SNAP, take(i, 3, 1, 2), 0.22, j + 3, 0.07), 1.0),
        (cut(SPLAT, 1, 0.3, j + 5, 0.08), 0.5, 0.02),
        (cut(SHARDS, take(i, 0, 2, 3), 0.3, j - 2, 0.09), 0.25, 0.03)), size=0.3, wet=0.1)


@sound("enemies", 3)
def grabber_warn(rng, i):
    # The sand boils: water sucked down and something heavy creaking open. Move.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (part(SPLASH, take(i, 0, 7, 11), 0.9, j - 9, 0.35, lp=4000), 0.45),
        (part(CREATURE, take(i, 2, 4, 6), 0.8, j - 9, 0.3, lp=2500), 0.75, 0.1),
        (cut(STONE_B, take(i, 1, 2, 3), 0.25, j - 10, 0.06), 0.35, 0.75)), size=0.5, wet=0.12)


@sound("enemies", 3)
def grabber_snap(rng, i):
    # The lid slams and the water comes out from between the teeth.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(STONE, 1, 0.3, j + 3, 0.08), 0.9),
        (cut(BONE, take(i, 1, 3, 7), 0.2, j - 9, 0.07, lp=5000), 0.8),
        (part(SPLASH, take(i, 1, 8, 12), 0.45, j - 3, 0.01, 0.14), 0.6, 0.02),
        (thump(0.25, 150, 48, 0.03, 0.09), 0.62),
        (thump(0.2, 220, 70, 0.02, 0.05), 0.6)), size=0.45, wet=0.12)


@sound("enemies", 3)
def grabber_death(rng, i):
    # The shell splits and settles, the brine drains out of it.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(STONE, 1, 0.8, j - 4, 0.2), 0.8),
        (cut(SHARDS, take(i, 0, 2, 3), 0.8, j - 6, 0.25), 0.4, 0.05),
        (part(SLIME, take(i, 0, 2, 3), 1.1, j - 7, 0.03, 0.45), 0.8),
        (part(ROAR, take(i, 1, 2, 3), 0.8, j - 9, 0.05, 0.25, lp=2200), 0.45),
        (thump(0.5, 130, 42, 0.04, 0.16), 0.55)), size=0.7, wet=0.15)


@sound("enemies", 4)
def spitter_spit(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.6, *even(
        (part(SNORT, 0, 0.3, j + 2, 0.01, 0.08, hp=250), 1.3),
        (whoosh(FIZZY, 0.45, 0.05, j - 3, 150, 0.11), 1.0),
        (cut(SPLAT, 1, 0.25, j - 2, 0.07), 0.45)), size=0.4, wet=0.1)


@sound("enemies", 4)
def spitter_splash(rng, i):
    # A bladder of brine bursts on stone and hisses.
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.6, *even(
        (cut(SPLAT, 1, 0.4, j - 3, 0.11), 1.0),
        (part(SPLASH, take(i, 0, 6, 9, 13), 0.4, j + 2, 0.01, 0.12), 0.7),
        (part(SMOKE, 0, 0.4, j + 3, 0.02, 0.12, hp=1500), 0.3, 0.05)), size=0.4, wet=0.1)


@sound("enemies", 3)
def spitter_death(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(FLESH, take(i, 0, 1, 3), 0.5, j - 4, 0.14), 1.2),
        (cut(SHARDS, take(i, 0, 2, 3), 0.5, j - 4, 0.16), 0.45, 0.06),
        (part(SLIME, take(i, 0, 2, 3), 0.6, j - 3, 0.02, 0.2), 0.6),
        (part(SNORT, 0, 0.5, j - 8, 0.01, 0.14), 0.4),
        (thump(0.35, 150, 55, 0.03, 0.1), 0.6)), size=0.5, wet=0.12)


# --- Cutting recordings ------------------------------------------------------

def library():
    """The folder fetch.py downloads the recordings to."""
    return os.path.expanduser(os.environ.get("DD_SOUND_LIBRARY", "~/Downloads/direction-down-cc0"))


@functools.lru_cache(None)
def listed():
    """Where each recording lies in the library, by its name in recordings.py."""
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "recordings.tsv"), encoding="utf-8") as f:
        return {row["name"]: row["path"] for row in csv.DictReader(f, delimiter="\t")}


def available():
    return all(os.path.exists(os.path.join(library(), path)) for path in listed().values())


@functools.lru_cache(64)
def load(name, start=0.0, seconds=None):
    """A piece of a recording (all of it without `seconds`), mono, at our rate and at full scale."""
    with soundfile.SoundFile(os.path.join(library(), listed()[name])) as f:
        rate = f.samplerate
        f.seek(min(int(start * rate), len(f)))
        x = f.read(-1 if seconds is None else int(math.ceil(seconds * rate)), always_2d=True).mean(axis=1)
    if rate != SR:
        g = math.gcd(rate, SR)
        x = signal.resample_poly(x, SR // g, rate // g)
    return x / (np.max(np.abs(x)) + 1e-9) if len(x) else x


def level(x, window):
    k = samples(window)
    return np.sqrt(np.convolve(x ** 2, np.ones(k) / k, "same"))


def pitched(x, semi):
    """The same sound played faster or slower. What would fold over the top of the band is taken off first."""
    r = 2.0 ** (semi / 12.0)
    if r > 1.02:
        x = lowpass(x, 0.46 * SR / r)
    return np.interp(np.arange(0, len(x) - 1, r), np.arange(len(x)), x) if semi else x


def cut(takes, n, length, semi=0.0, tau=None, hp=None, lp=None):
    """One blow out of take `n`, from its transient. `tau` shortens the tail."""
    name, at, own = takes[n]
    semi += own
    x = load(name, max(at - 0.05, 0.0), (length + 0.3) * 2.0 ** (semi / 12.0) + 0.16)
    e = level(x, 0.002)
    look = samples(0.05 + min(at, 0.05) + 0.02)
    x = x[max(int(np.argmax(e[:look] > e[:look].max() * 0.6)) - 130, 0):]
    x = pitched(x, semi)[:samples(length)].copy()
    x /= np.max(np.abs(x)) + 1e-9
    if hp:
        x = highpass(x, hp)
    if lp:
        x = lowpass(x, lp)
    x[:20] *= np.linspace(0, 1, 20)
    if tau:
        x *= np.exp(-np.maximum(np.arange(len(x)) / SR - 0.02, 0) / tau)
    return x


def part(takes, n, length, semi=0.0, attack=0.02, tau=None, hp=None, lp=None):
    """A stretch of texture (fire, hiss, a voice): faded in and out instead of snapped to a blow."""
    name, at, own = takes[n]
    semi += own
    x = pitched(load(name, at, length * 2.0 ** (semi / 12.0) + 0.01), semi)[:samples(length)].copy()
    if hp:
        x = highpass(x, hp)
    if lp:
        x = lowpass(x, lp)
    t = np.arange(len(x)) / SR
    x *= np.minimum(t / attack, 1.0) * np.minimum((t[-1] - t) / (0.3 * t[-1]), 1.0)
    return x * np.exp(-np.maximum(t - attack, 0) / tau) if tau else x


def whoosh(takes, length, peak=0.21, semi=0.0, hp=None, fall=0.12):
    """A pass-by, moved so that it is loudest at `peak` s."""
    name, at, own = takes[0]
    semi += own
    r = 2.0 ** (semi / 12.0)
    first = max(at - 0.15 - (peak + 0.1) * r, 0.0)
    x = load(name, first, (peak + length + 0.3) * r + 0.6)
    if hp:
        x = highpass(x, hp / r)
    near = samples(max(at - first - 0.15, 0.0))
    top = near + int(np.argmax(level(x, 0.03)[near:near + samples(0.3)]))
    x, top = pitched(x, semi), int(top / r)
    a = top - samples(peak)
    x = np.concatenate([np.zeros(max(-a, 0)), x[max(a, 0):]])[:samples(length)].copy()
    x /= np.max(np.abs(x)) + 1e-9
    f = samples(min(0.03, peak))
    x[:f] *= np.linspace(0, 1, f) ** 2
    return x * np.exp(-np.maximum(np.arange(len(x)) / SR - peak - 0.05, 0) / fall)


def mix(rng, push, *parts, size=0.3, wet=0.1, bass=-1.0):
    """Layers the parts, puts them in a place and levels them. The recordings keep their own balance."""
    return finish(room(rng, layers(*parts), size, wet), push, 35.0, bass=bass, presence=1.0)


def even(*layers_):
    """The layers at the same peak, so that a gain means the same for every recording."""
    return [(x / max(np.max(np.abs(x)), 1e-6), *rest) for x, *rest in layers_]


def take(i, *times):
    return times[i % len(times)]


# --- Weapons -----------------------------------------------------------------

@sound("weapons", 5)
def pistol_shot(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(REVOLVER, take(i, 0, 1, 2, 3), 0.3, j, 0.07), 1.0),
        (cut(PULSE, 0, 0.32, j + 4, 0.07), 0.88),
        (cut(LEVER_B, 1, 0.1, j + 7, 0.03, hp=900), 0.66),
        (thump(0.3, 170, 48, 0.03, 0.08), 0.12)), size=0.4, wet=0.15)


@sound("weapons", 4)
def shotgun_shot(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.0, *even(
        (cut(CANNON, 0, 0.5, j + 2, 0.12), 0.8),
        (cut(REVOLVER, take(i, 0, 1, 2, 3), 0.45, j - 5, 0.12), 1.0),
        (thump(0.3, 170, 45, 0.03, 0.09), 0.7),
        (np.concatenate([np.zeros(samples(0.3)), cut(LEVER, 0, 0.2, j + 2, 0.05, hp=500)]), 0.35)),
        size=0.6, wet=0.18)


@sound("weapons", 4)
def bow_shot(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.4, *even(
        (cut(SNAP, 0, 0.2, j - 6, 0.05), 0.8),
        (whoosh(FAST, 0.3, 0.05, j + 6, 400, 0.06), 0.6),
        (struck(rng, 0.35, [98.0, 197.0, 295.0], 0.09), 0.6)))


@sound("weapons", 4)
def knife_swing(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.4, *even(
        (whoosh(FAST, 0.28, 0.085, j + 8, 300, 0.05), 1.0),
        (whoosh(FIZZY, 0.26, 0.09, j + 10, 1200, 0.05), 0.5),
        (cut(IRON, take(i, 1, 3, 5, 7), 0.25, j + 5, 0.06), 0.12, 0.05)))


@sound("weapons", 4, seed="spear_swingA")
def spear_swing(rng, i):
    j = rng.uniform(-1.2, 1.2)
    return mix(rng, 1.4, (whoosh(FAST, 0.55, 0.21, j), 1.0), (whoosh(FAST, 0.45, 0.2, j + 9, 900), 0.45))


@sound("weapons", 4)
def spear_hit(rng, i):
    # He may have hit the ground as well: stone and steel lead, the flesh stays underneath.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(AXE, take(i, 1, 2, 3, 4), 0.45, j - 4, 0.12), 1.6),
        (cut(STONE_HAMMER, 1, 0.3, j - 5, 0.08), 1.1),
        (cut(IRON, take(i, 3, 5, 8, 9), 0.6, j - 3, 0.14), 0.3),
        (thump(0.35, 170, 42, 0.03, 0.1, 3.0), 0.7)), size=0.5, wet=0.15)


@sound("weapons", 4, seed="bolt_castC")
def bolt_cast(rng, i):
    j = rng.uniform(-1, 1)
    choir = ghost(rng, [E5, B5], 0.6, 0.06)
    return mix(rng, 1.6, (cut(LASER, take(i, 0, 1, 2), 0.5, j + 2, 0.12), 0.8),
        (cut(ZAP, 0, 0.5, j + 5, 0.12), 0.7), (cut(GLASS, 0, 0.4, j + 5, 0.1), 0.2),
        (thump(0.25, 200, 58, 0.03, 0.06), 0.5), (choir, 0.14))


@sound("weapons", 3)
def dash(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.5, *even(
        (whoosh(FAST, 0.5, 0.13, j + 3, 120, 0.1), 1.0),
        (whoosh(GUST, 0.5, 0.15, j + 12, 200, 0.1), 0.5),
        (part(STEAM, take(i, 0, 4, 8), 0.35, j - 3, 0.05, 0.1), 0.25, 0.08),
        (cut(PERCUSSION, 0, 0.3, j + 7, 0.07), 0.4)))


# --- Hits and the player's body ----------------------------------------------

@sound("hits", 6, seed="hitA")
def hit(rng, i):
    j = rng.uniform(-1.2, 1.2)
    return mix(rng, 1.5, (cut(AXE, take(i, 0, 1, 2), 0.32, j, 0.08), 1.0),
        (cut(BONE, take(i, 0, 2, 6), 0.12, j - 3, 0.05), 0.5), (thump(0.16, 190, 62, 0.02, 0.04), 0.45))


@sound("hits", 4, seed="hit_critA")
def hit_crit(rng, i):
    j = rng.uniform(-1, 1)
    bell(rng, E6, 0.5, 0.11, 1.4)  # unused, but it moves the random numbers: the chosen take depends on them
    return mix(rng, 1.8, (cut(AXE, take(i, 3, 4, 1), 0.5, j - 2, 0.13), 1.0),
        (cut(BONE, take(i, 4, 6, 1), 0.2, j - 5, 0.08), 0.7),
        (cut(IRON, take(i, 1, 3, 5), 0.6, j, 0.12), 0.3), (thump(0.35, 220, 44, 0.03, 0.1, 3), 0.75))


@sound("hits", 3, seed="killA")
def kill(rng, i):
    j = rng.uniform(-1, 1)
    bell(rng, B5, 0.35, 0.06, 0.8)  # as in hit_crit
    bell(rng, E6, 0.5, 0.11, 0.8)
    return mix(rng, 1.5, (cut(SPLAT, take(i, 0, 2, 3), 0.4, j - 2, 0.12), 0.9),
        (cut(FLESH, take(i, 0, 1, 2), 0.35, j, 0.09), 0.8), (thump(0.3, 150, 45, 0.04, 0.08), 0.6))


@sound("hits", 4)
def hurt(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(PUNCH, take(i, 0, 1, 2), 0.35, j - 3, 0.09), 1.0),
        (cut(SHIELD, take(i, 1, 2, 3, 4), 0.35, j - 2, 0.07), 0.5),
        (cut(RIP, take(i, 0, 4, 6), 0.12, j - 4, 0.05), 0.25),
        (thump(0.25, 170, 55, 0.02, 0.06), 0.5)))


@sound("hits")
def player_died(rng, i):
    return mix(rng, 1.7, *even(
        (cut(HAUNTED, 0, 2.6, -3, 0.7), 0.65),
        (cut(FLESH, 1, 0.5, -5, 0.15), 0.7),
        (cut(SHIELD, 1, 0.6, -6, 0.15), 0.64, 0.09),
        (ghost(rng, [E4, B3, E3], 2.2, 0.25), 0.25, 0.1)), size=1.2, wet=0.25)


@sound("hits", 3)
def barrier_hit(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.4, *even(
        (cut(GLASS, take(i, 0, 1, 2), 0.25, j - 5, 0.05), 0.27),
        (cut(ZAP, 0, 0.25, j + 9, 0.06), 0.64),
        (cut(PUNCH, 1, 0.15, j + 2, 0.04), 0.5)))


@sound("hits")
def barrier_break(rng, i):
    return mix(rng, 1.7, *even(
        (cut(GLASS, 0, 0.9, -3, 0.25), 1.0),
        (cut(SHARDS, 1, 0.9, -2, 0.3), 0.35, 0.08),
        (cut(ARC, 0, 0.6, 2, 0.15), 0.6),
        (cut(PERCUSSION, 0, 0.5, 3, 0.12), 0.6)), size=0.5, wet=0.15)


# --- Status effects ----------------------------------------------------------

@sound("effects", 4)
def chain_arc(rng, i):
    j = rng.uniform(-2.0, 2.0)
    return mix(rng, 1.6, *even(
        (cut(ARC, 0, 0.45, j + 6, 0.12, hp=250), 1.0),
        (cut(SIZZLE, take(i, 0, 2, 4, 6), 0.4, j - 3, 0.12), 0.5)))


@sound("effects", 2)
def burn(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.4, *even(
        (whoosh(GUST, 0.5, 0.08, j + 10, 150, 0.12), 1.4),
        (part(FIRE, take(i, 1, 3), 0.5, j - 4, 0.03), 0.32),
        (part(SMOKE, 0, 0.45, j - 5, 0.03, 0.12), 0.48)))


@sound("effects", 2)
def poison(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.3, *even(
        (cut(SLIME, take(i, 1, 4), 0.5, j + 7, 0.16, hp=150), 1.0),
        (part(SMOKE, 1, 0.4, j - 2, 0.05, 0.12), 0.2)))


@sound("effects", 2)
def bleed(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.3, *even(
        (cut(SPLAT, take(i, 4, 2), 0.3, j - 3, 0.08, lp=6000), 1.0),
        (cut(RIP, take(i, 3, 5), 0.12, j - 6, 0.05, lp=5000), 0.4),
        (cut(FLESH, take(i, 1, 2), 0.2, j + 5, 0.05), 0.5)))


@sound("effects", 2)
def freeze(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.4, *even(
        (cut(ICE, take(i, 0, 1), 0.6, j - 5, 0.18, lp=7000), 0.9),
        (cut(GLASS, take(i, 1, 2), 0.4, j + 6, 0.1), 0.4),
        (cut(SNAP, 1, 0.2, j - 5, 0.06), 0.8)))


@sound("effects")
def stun(rng, i):
    ring = (sine(E6, 0.7) + sine(E6 * 1.012, 0.7) + 0.5 * sine(B6, 0.7)) * decay(0.7, 0.2, 0.003)
    return mix(rng, 1.5, *even((cut(ARC, 0, 0.4, 4, 0.1), 0.8), (cut(PUNCH, 1, 0.25, -2, 0.07), 1.0), (ring, 0.3, 0.02)))


@sound("effects", 2)
def armor_break(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.5, *even(
        (cut(METAL, 0, 0.4, j - 2, 0.09), 1.0),
        (cut(SCRAP, take(i, 1, 2), 0.35, j + 2, 0.1), 0.5, 0.03)))


# --- Movement ----------------------------------------------------------------

@sound("movement", 8)
def step(rng, i):
    j = rng.uniform(-2.0, 2.0)
    return mix(rng, 1.2, *even(
        (cut(BOX, take(i, 1, 2), 0.14, j + 5, 0.035), 1.8),
        (cut(BRANCHES, take(i, 0, 1, 2, 3), 0.14, j - 7, 0.045), 0.35, rng.uniform(0.0, 0.012)),
        (cut(ROCK, 0, 0.12, j - 4, 0.03), 0.45, rng.uniform(0.0, 0.015))), wet=0.05)


@sound("movement", 3)
def jump(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.2, *even(
        (whoosh(GUST, 0.3, 0.07, j + 12, 250, 0.06), 0.7),
        (cut(BOX, 1, 0.15, j + 4, 0.04), 0.8),
        (cut(BRANCHES, take(i, 1, 2, 3), 0.12, j - 6, 0.04), 0.3)), wet=0.05)


@sound("movement", 4)
def land(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.4, *even(
        (cut(BOX, 1, 0.3, j, 0.08), 1.0),
        (cut(ROCK, 0, 0.25, j - 5, 0.06), 0.6),
        (cut(BRANCHES, take(i, 0, 1, 2, 3), 0.2, j - 8, 0.06), 0.3),
        (cut(SHIELD, take(i, 1, 2, 3, 4), 0.15, j + 2, 0.03), 0.2)))


@sound("movement", 4)
def water_splash(rng, i):
    # Feet first into a pool: the slap of the surface, water thrown up and raining back, bubbles as it closes again.
    j = rng.uniform(-1.0, 1.0)
    s = 0.9
    closing = lowpass(bubbles(rng, s, points(s, (0, 0), (0.12, 70), (s, 8)), 260, 900, 0.03), 2600)
    rain = part(TAP, take(i, 0, 1, 2, 3), 0.8, j - 5, 0.06, 0.16, hp=900) * (0.6 + 0.4 * points(0.8, (0, 1), (0.8, 0))[:samples(0.8)])
    return mix(rng, 1.5, *even(
        (cut(WAVE_HIT, 0, 0.5, j + 5, 0.08, hp=70), 0.55),
        (part(WAVE_RUSH, take(i, 4, 3, 1, 2), 0.6, j + 2, 0.006, 0.13, hp=180), 0.65),
        (part(SPLASH, take(i, 4, 10, 12, 5), 0.7, j + 4, 0.03, 0.2, hp=180), 0.27, 0.05),
        (rain, 0.4, 0.05),
        (closing, 0.35, 0.14),
        (thump(0.2, 220, 70, 0.02, 0.05), 0.3)), size=0.4, wet=0.1)


# --- Enemies -----------------------------------------------------------------

@sound("enemies", 4)
def spider_attack(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.5, *even(
        (cut(BONE, take(i, 1, 3, 5, 7), 0.14, j - 5, 0.05, lp=6000), 0.9),
        (cut(SNAP, take(i, 1, 2), 0.14, j - 6, 0.05, lp=6000), 0.8, 0.06),
        (part(CREATURE, take(i, 1, 2, 3), 0.35, j - 2, 0.02, 0.1, lp=5000), 0.6),
        (cut(PUNCH, take(i, 0, 1, 2), 0.15, j + 3, 0.04), 0.5)))


@sound("enemies", 5, seed="spider_deathB")
def spider_death(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.6, (cut(SNAP, take(i, 1, 2, 3), 0.25, j - 6, 0.08), 1.0),
        (cut(FLESH, take(i, 0, 1, 3), 0.35, j + 2, 0.1), 0.9, 0.015),
        (cut(PIG, 0, 0.35, j + 7, 0.09), 0.32, 0.01), (cut(BONE, 2, 0.2, j - 2, 0.08), 0.5, 0.03),
        (thump(0.2, 190, 65, 0.02, 0.05), 0.22))


@sound("enemies", 3)
def golem_throw(rng, i):
    # He strains, stone grinding on stone inside him, and the rock tears loose.
    j = rng.uniform(-1.0, 1.0)
    grind = part(QUAKE, take(i, 3, 8, 12), 0.7, j - 2, 0.12, hp=90, lp=2800)
    grind = grind * swell(len(grind) / SR, 0.45, 1.3, 1.5)[:len(grind)]
    strain = part(ROAR, take(i, 1, 2, 3), 0.55, j - 13, 0.1, lp=600)
    return mix(rng, 1.6, *even(
        (grind, 1.0),
        (strain, 0.55),
        (cut(STONE_B, take(i, 1, 2, 3), 0.35, j - 8, 0.09, lp=5000), 0.7, 0.36),
        (cut(ROCK, 0, 0.3, j - 6, 0.08), 0.35, 0.44),
        (whoosh(GUST, 0.5, 0.08, j - 2, 90, 0.1), 0.35, 0.34)), size=0.6, wet=0.14)


@sound("enemies", 4)
def boulder_impact(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.9, *even(
        (cut(STONE, 1, 0.8, j - 7, 0.2), 0.9),
        (cut(STONE_B, take(i, 1, 2, 3), 0.8, j - 4, 0.25), 0.6, 0.03),
        (cut(BLAST, 0, 0.8, j, 0.16), 0.9),
        (part(COLLAPSE, take(i, 5, 9, 10, 11), 0.9, j + 3, 0.05, 0.3), 0.4, 0.05),
        (thump(0.5, 130, 42, 0.04, 0.16), 0.6)), size=0.8, wet=0.15)


@sound("enemies", 3)
def golem_death(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(STONE, 1, 1.0, j - 9, 0.3), 1.0),
        (part(COLLAPSE, take(i, 1, 4, 7), 1.4, j + 2, 0.02, 0.6), 0.8),
        (part(ROAR, 1, 1.0, j - 8, 0.05, 0.35), 0.5),
        (cut(STONE_B, 1, 0.7, j - 3, 0.25), 0.5, 0.2),
        (cut(STONE_HAMMER, 1, 0.5, j - 6, 0.15), 0.5, 0.38),
        (cut(ROCK, 0, 0.4, j - 6, 0.1), 0.5, 0.6),
        (thump(0.6, 110, 40, 0.05, 0.2), 0.7), (thump(0.4, 120, 45, 0.04, 0.12), 0.5, 0.38)), size=0.8, wet=0.15)


@sound("enemies", 4)
def wisp_shot(rng, i):
    # Its fire crackles as it gathers, then leaves it with a dull gulp of flame.
    j = rng.uniform(-1.5, 1.5)
    gather = grains(rng, 0.22, points(0.22, (0, 30), (0.2, 260)), 500, 2600, 0.004) * points(0.22, (0, 0.2), (0.18, 1), (0.22, 0.3))
    catch = part(FIRE, take(i, 1, 3, 4, 5), 0.45, j - 5, 0.12, hp=80, lp=3000)
    return mix(rng, 1.5, *even(
        (gather, 0.5),
        (catch, 0.7),
        (cut(FLARE, 1, 0.4, j - 4, 0.09, lp=2800), 1.0, 0.18),
        (whoosh(GUST, 0.4, 0.06, j - 3, 100, 0.09), 0.45, 0.17),
        (thump(0.25, 160, 60, 0.03, 0.07), 0.5, 0.18)), size=0.5, wet=0.12)


@sound("enemies", 4)
def fireball_impact(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.7, *even(
        (cut(BLAST, 0, 0.7, j + 4, 0.13), 1.0),
        (part(FIRE, take(i, 0, 1, 2, 4), 0.7, j - 5, 0.02, 0.3), 0.18),
        (part(SMOKE, 0, 0.5, j - 6, 0.01, 0.15), 0.77),
        (thump(0.5, 130, 42, 0.04, 0.16), 0.3)), size=0.5, wet=0.12)


@sound("enemies", 3)
def wisp_death(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(BLAST, 0, 1.0, j, 0.22), 1.6),
        (cut(FLARE, 1, 0.7, j - 1, 0.2), 1.3),
        (part(SCREECH, take(i, 0, 2, 3), 0.9, j - 7, 0.04, 0.3), 0.66),
        (part(FIRE, take(i, 1, 2, 5), 1.1, j - 5, 0.05), 0.16),
        (thump(0.3, 170, 48, 0.03, 0.08), 0.6)), size=0.8, wet=0.18)


# --- The boss: its call and its warnings ---------------------------------------

def deep(rng, push, *parts, size=1.6, wet=0.24, air=-6.0, bass=0.0):
    """mix() for what is felt more than heard: the bass is left in and the top is taken off."""
    return finish(room(rng, layers(*parts), size, wet, 60.0, 1400.0), push, 30.0, bass=bass, presence=air)


def rising(x, peak, rise=1.6, fall=1.5):
    """A stretch that grows to `peak` s and dies by its end."""
    return x * swell(len(x) / SR, peak, rise, fall)[:len(x)]


@sound("boss", 2)
def boss_call(rng, i):
    # Somebody has called it: a knock as of a felled trunk, old wood groaning, and a drone coming down from orbit
    # that grows until the blow it lands with (the arrival's windup, 2.6 s).
    j = take(i, 0.0, -1.0)
    s = 4.0
    orbit = lowpass(drive(saw(glide(s, (0, 36), (2.6, 47), (s, 41)), s) + saw(glide(s, (0, 54.5), (2.6, 71), (s, 61)), s), 1.4), 260)
    groan = part(CREAK, take(i, 0, 1), 0.95, j - 23, 0.25, hp=45, lp=1200)
    trunk = part(TREE_FALL, take(i, 3, 4), 2.6, j - 6, 0.3, hp=35, lp=1100)
    return deep(rng, 1.5, *even(
        (rising(orbit, 2.6, 1.7, 1.3), 1.0),
        (rising(part(GROAN, 0, s, j, 0.5, lp=1100), 2.5, 1.2, 1.4), 0.41),
        (rising(part(GEO_DRONE, take(i, 0, 1), s, -3, 1.0), 2.7), 0.5),
        (cut(KNOCK, take(i, 1, 3), 1.2, j - 11, 0.35, lp=900), 0.75),
        (rising(groan, 1.2, 1.3, 1.2), 0.9, 0.35),
        (rising(trunk, 1.9, 1.2, 1.2), 0.45, 1.0)), size=1.2, wet=0.26)


def wood_creak(i, semi, at, length, lp):
    """A bough under load, far lower than the door it was recorded from."""
    return part(CREAK, at, length, semi, 0.04, 0.2, hp=60, lp=lp)


@sound("boss", 3)
def boss_warning(rng, i):
    # A blow is coming: a dry knock of wood and a short creak as the arm is drawn back.
    j = rng.uniform(-0.7, 0.7)
    return mix(rng, 1.6, *even(
        (cut(KNOCK, take(i, 1, 2, 4), 0.4, j - 4, 0.09), 1.0),
        (cut(BRANCHES, take(i, 0, 1, 2), 0.2, j - 11, 0.06), 0.5, 0.02),
        (wood_creak(i, j - 17, take(i, 1, 3, 6), 0.5, 1800), 0.7, 0.14),
        (part(WOOD_MOVE, take(i, 2, 3, 4), 0.5, j - 9, 0.03, 0.2, lp=2500), 0.45, 0.1)), size=0.6, wet=0.14)


@sound("boss", 2)
def treant_warn_wave(rng, i):
    # Both fists are going up: two hollow knocks, then the ground rumbles. Jump.
    j = rng.uniform(-0.5, 0.5)
    knock = lambda at: cut(KNOCK, at, 0.6, j - 7, 0.14, lp=3000)
    return deep(rng, 1.7, *even(
        (knock(take(i, 1, 3)), 0.9),
        (knock(take(i, 2, 4)), 1.0, 0.34),
        (rising(part(QUAKE, take(i, 4, 9), 1.0, j - 3, 0.2, lp=450), 0.75, 2.0, 1.2), 0.7, 0.45),
        (rising(lowpass(saw(glide(0.9, (0, 52), (0.9, 66)), 0.9), 240), 0.65), 0.3, 0.5)), size=0.9, wet=0.18, air=0.0, bass=-6.0)


@sound("boss", 2)
def treant_warn_vines(rng, i):
    # Roots stir under you: a dry rustle and ticking, growing, with no knock to it.
    j = rng.uniform(-1.0, 1.0)
    s = 1.4
    soil = grains(rng, s, points(s, (0, 25), (1.1, 170), (s, 30)), 250, 1600, 0.009) * swell(s, 1.05, 1.2, 1.4)
    roots = part(TREE_FALL, take(i, 0, 1), s, j - 7, 0.15, hp=180, lp=2600)
    move = part(WOOD_MOVE, take(i, 0, 1), 1.0, j - 10, 0.1, hp=150, lp=2200)
    return mix(rng, 1.5, *even(
        (soil, 0.8),
        (rising(roots, 1.0, 1.2, 1.4), 0.9),
        (rising(move, 0.6), 0.6, 0.25)), size=0.7, wet=0.16)


@sound("boss", 2)
def treant_warn_spit(rng, i):
    # Something comes up its trunk: wood strains, a thick wet gurgle climbs. Out of its line, or on the move.
    j = rng.uniform(-0.8, 0.8)
    s = 1.35
    gurgle = part(BUBBLES, 0, s, j - 8, 0.2, hp=70, lp=1500) * (0.55 + 0.45 * np.maximum(sine(np.full(samples(s), 9.0 + i), s, 0.0), 0.0))
    return mix(rng, 1.7, *even(
        (rising(gurgle, 1.1, 1.8, 1.2), 1.0),
        (rising(part(SLIME, take(i, 0, 1), 0.9, j - 9, 0.1, lp=1800), 0.7), 0.7, 0.3),
        (rising(part(GROAN, take(i, 0, 1), s, j - 6, 0.2, lp=1600), 1.0, 1.4, 1.4), 0.6),
        (rising(part(WOOD_MOVE, take(i, 1, 0), 1.0, j - 9, 0.1, hp=120, lp=2000), 0.7), 0.4, 0.1)), size=0.8, wet=0.17)


@sound("boss", 3)
def treant_spit(rng, i):
    # Out it comes: a cough as wide as a barrel, and wet lumps after it.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.9, *even(
        (cut(SPLAT, take(i, 0, 1, 2), 0.7, j - 8, 0.16, lp=2600), 1.0),
        (part(ROAR, take(i, 0, 1, 0), 0.7, j - 9, 0.03, 0.2, lp=1800), 0.7),
        (whoosh(GUST, 0.6, 0.1, j - 5, 90, 0.16), 0.6),
        (cut(TREE, take(i, 0, 1, 2), 0.6, j - 6, 0.14, lp=2600), 0.4, 0.02),
        (thump(0.5, 130, 42, 0.05, 0.15), 0.8)), size=0.8, wet=0.16)


# --- The first boss: the Rotten Tree itself ------------------------------------

def held(x, seconds, fade=0.02):
    """Exactly `seconds` long, faded out over its last `fade` seconds: for what has to fit an animation."""
    out = np.zeros(samples(seconds))
    out[:min(len(x), len(out))] = x[:len(out)]
    n = samples(fade)
    out[-n:] *= np.linspace(1.0, 0.0, n) ** 2
    return out


def slips(rng, seconds, rate, freqs, ring=0.012, jitter=0.35):
    """Stick-slip: old wood giving way in jerks, `rate` a second (may change), each jerk ringing in the trunk."""
    n = samples(seconds)
    rate = np.broadcast_to(np.asarray(rate, float), n)
    jerks = np.zeros(n)
    at = 0.0
    while at < seconds:
        k = min(int(at * SR), n - 1)
        jerks[k] = rng.uniform(0.3, 1.0)
        at += max(1.0 + rng.uniform(-jitter, jitter), 0.2) / rate[k]
    grain = struck(rng, ring * 6.0, freqs, ring, 0.6, 0.04)
    return np.convolve(jerks, grain)[:n]


@sound("boss", 3)
def treant_step(rng, i):
    # A foot like a root ball comes down: the ground takes the weight, grit jumps, the trunk above it creaks.
    j = rng.uniform(-0.7, 0.7)
    grit = grains(rng, 0.45, points(0.45, (0, 500), (0.1, 140), (0.45, 10)), 450, 3200, 0.006) * decay(0.45, 0.13, 0.004)
    creak = slips(rng, 0.36, glide(0.36, (0, 34 + 4 * i), (0.36, 15)), [230.0, 470.0, 760.0, 1240.0]) * swell(0.36, 0.08, 1.0, 1.6)
    x = layers(*even(
        (thump(0.6, 105, 31, 0.05, 0.15, 3.0), 1.0),
        (cut(STONE, 1, 0.5, j - 8, 0.11, lp=3200), 0.38),
        (cut(BOX, 0, 0.45, j - 9, 0.1, lp=900), 0.45),
        (grit, 0.55, 0.02),
        (creak, 0.55, 0.13),
        (wood_creak(i, j - 19, take(i, 1, 3, 6), 0.34, 2200), 0.29, 0.16)))
    return finish(held(room(rng, x, 0.5, 0.14, 90.0, 3000.0), 0.7, 0.14), 1.7, 30.0, bass=-8.0, presence=4.0)


@sound("boss", 3)
def treant_creak(rng, i):
    # The arm draws back: the wood groans in slow jerks that come faster, over a low weight that rises with it.
    j = rng.uniform(-0.7, 0.7)
    s = 1.0
    slow = slips(rng, s, glide(s, (0, 9 + i), (0.6, 17), (s, 34 + 3 * i)), [190.0 + 14 * i, 410.0, 660.0, 1080.0], 0.016)
    fibres = slips(rng, s, glide(s, (0, 17), (s, 62)), [640.0, 1150.0 + 60 * i, 1900.0], 0.005, 0.6)
    low = lowpass(drive(saw(glide(s, (0, 33), (s, 49 + 2 * i)), s) + noise(rng, s, -6.0), 1.6), 210)
    groan = part(CREAK, take(i, 0, 1, 5), 1.4, j - 21, 0.1, hp=60, lp=2400)[:samples(s)]
    x = layers(*even(
        (slow * points(s, (0, 0.55), (0.6, 0.75), (s, 1.0)), 1.0),
        (fibres * points(s, (0, 0.0), (0.4, 0.2), (s, 1.0)), 0.34),
        (low * points(s, (0, 0.08), (0.5, 0.35), (s, 1.0)), 0.6),
        (groan * points(len(groan) / SR, (0, 0.4), (0.9, 1.0), (s, 1.0)), 0.65),
        (cut(BRANCHES, take(i, 0, 1, 2), 0.2, j - 12, 0.07), 0.3, 0.7)))
    return finish(held(room(rng, x, 0.5, 0.14, 90.0, 4000.0), s, 0.07), 1.5, 30.0, bass=-4.0, presence=2.0)


@sound("boss", 2)
def treant_rumble(rng, i):
    # Something is coming up under you: the ground hums, stones crack, roots tear, all of it growing for 3.6 s
    # to the moment it breaks out (the file ends at full strength).
    j = rng.uniform(-0.5, 0.5)
    s = 3.6
    grow = points(s, (0, 0.2), (1.0, 0.3), (2.2, 0.52), (3.0, 0.75), (s, 1.0))
    weight = drive(sine(wander(rng, s, 7.0, 31.0, 43.0), s) + lowpass(noise(rng, s, -6.0), 130) * 2.0, 1.8) * grow
    quake = part(QUAKE, take(i, 1, 5), 5.6, j - 4, 0.02, lp=1500)[:samples(s)] * grow
    soil = grains(rng, s, points(s, (0, 12), (2.0, 60), (s, 260)), 220, 1800, 0.01) * grow
    roots = slips(rng, s, wander(rng, s, 3.0, 11.0, 38.0), [260.0, 520.0, 870.0, 1400.0], 0.012, 0.5)
    roots *= points(s, (0, 0), (1.0, 0.1), (s, 1.0)) * wander(rng, s, 4.0, 0.15, 1.0)
    parts = [(weight, 0.8), (quake, 0.9), (soil, 0.5), (roots, 0.45)]
    for k, at in enumerate((0.55, 1.3, 1.95, 2.4, 2.8, 3.1, 3.32)):
        key, near = take(k + i, (STONE_B, 1), (STONE_HAMMER, 1), (ROCK, 1))
        parts.append((cut(key, near, 0.4, j - 5 - k % 3, 0.09), 0.3 + 0.07 * k, at + rng.uniform(-0.08, 0.08)))
    for k, at in enumerate((1.5, 2.35, 2.95, 3.3)):
        rip = cut(RIP, take(i, 1, 2), 0.45, j - 15 + k, 0.16, lp=4500)
        parts.append((rip, 0.25 + 0.1 * k, at + rng.uniform(-0.06, 0.06)))
    parts.append((part(TREE, take(i, 2, 7), 1.5, j - 7, 0.3, hp=150, lp=4000), 0.45, 2.1))
    x = held(room(rng, layers(*even(*parts)), 0.8, 0.14, 70.0, 3000.0), s, 0.001)
    return finish(x * points(s, (0, 0.55), (2.0, 0.75), (s, 1.0)), 1.6, 30.0, bass=-5.0, presence=2.0)


@sound("boss", 3)
def treant_erupt(rng, i):
    # The earth bursts open: a blow from below, trunks splitting, then clods and stones coming down again.
    j = rng.uniform(-1.0, 1.0)
    s = 1.6
    clods = grains(rng, 1.45, points(1.45, (0, 30), (0.25, 110), (0.8, 45), (1.45, 6)), 130, 800, 0.016)
    clods *= points(1.45, (0, 0.3), (0.25, 1.0), (1.45, 0.25))
    spray = grains(rng, 1.3, points(1.3, (0, 700), (0.3, 250), (1.3, 8)), 900, 5000, 0.003) * decay(1.3, 0.45, 0.003)
    parts = [
        (thump(0.9, 115, 29, 0.07, 0.27, 3.0), 1.0),
        (cut(CANNON, 1, 1.3, j - 6, 0.28, lp=4500), 0.75),
        (cut(STONE, 1, 1.1, j - 7, 0.26), 0.85),
        (cut(CRASH, 2, 1.3, j - 5, 0.36), 0.8, 0.015),
        (cut(TREE, take(i, 4, 8, 6), 0.8, j - 4, 0.22, hp=200), 0.45, 0.07),
        (part(COLLAPSE, take(i, 2, 5, 8), 1.5, j - 2, 0.03, 0.45), 0.4, 0.05),
        (clods, 0.5, 0.1),
        (spray, 0.25, 0.03)]
    for k in range(5):
        stone = cut(take(k, STONE_B, ROCK), take(k, 1, 1), 0.3, rng.uniform(-6.0, 1.0), 0.06)
        parts.append((stone, 0.4 - 0.05 * k, 0.4 + 0.19 * k + rng.uniform(-0.06, 0.06)))
    x = room(rng, layers(*even(*parts)), 1.0, 0.18, 70.0, 4000.0)
    return finish(held(x, s, 0.3), 1.9, 30.0, bass=-4.0, presence=2.0)


@sound("boss", 2)
def treant_ridge(rng, i):
    # A ridge of earth and roots runs off along the ground: it breaks out again and again, each burst further
    # away, so duller and weaker.
    j = rng.uniform(-0.7, 0.7)
    s = 1.5
    roll = part(QUAKE, take(i, 7, 10), 2.2, j - 2, 0.03)[:samples(s)]
    soil = grains(rng, s, points(s, (0, 420), (1.0, 220), (s, 40)), 250, 2600, 0.009)
    roots = slips(rng, s, glide(s, (0, 46), (s, 20)), [280.0, 560.0, 930.0, 1500.0], 0.01, 0.5) * wander(rng, s, 8.0, 0.2, 1.0)
    parts = [(roll, 0.8), (soil, 0.6), (roots, 0.45), (thump(0.6, 100, 33, 0.06, 0.17, 3.0), 0.8)]
    at = 0.03
    for k in range(9):
        fade = 1.0 - 0.08 * k
        parts.append((cut(STONE, 1, 0.35, j - 9 + rng.uniform(-2.0, 2.0), 0.08), 0.6 * fade, at))
        parts.append((cut(RIP, take(i + k, 1, 2), 0.25, j - 13 + rng.uniform(-2.0, 2.0), 0.08, lp=5000), 0.3 * fade, at + 0.02))
        if k % 3 == 1:
            parts.append((cut(SNAP, take(k, 1, 2, 3), 0.2, j - 11, 0.06), 0.4 * fade, at + 0.05))
        at += rng.uniform(0.1, 0.16)
    x = held(room(rng, layers(*even(*parts)), 0.7, 0.16, 90.0, 4000.0), s, 0.001)
    x = moving(x, glide(s, (0, 7000), (0.4, 3200), (s, 550)), 0.7, "low") * points(s, (0, 1.0), (0.5, 0.85), (1.1, 0.5), (s, 0.0))
    return finish(x, 1.7, 30.0, bass=-4.0, presence=2.0)


def trunk_roar(rng, i, wounded):
    """The Rotten Tree's voice: breath blown through a hollow trunk, the wood itself shuddering in jerks as the
    roar goes through it, a sub under it and splinters on top. Its resonances stay where they are (no squeal).
    Wounded: higher strung, the voice breaking up, the trunk cracking."""
    j = rng.uniform(-0.5, 0.5)
    s = 2.2
    up = 1.32 if wounded else 1.0
    up *= 1.0 + 0.05 * (i - 1)
    shudder = wander(rng, s, 34.0 if wounded else 24.0, 0.25 if wounded else 0.5, 1.0)
    breath = noise(rng, s, -3.0)
    hollow = sum(g * moving(breath, f * up * wander(rng, s, 5.0, 0.95, 1.05), q)
        for f, q, g in ((135.0, 6.0, 1.0), (305.0, 8.0, 0.9), (545.0, 9.0, 0.75), (1180.0, 4.0, 0.35))) * shudder
    rate = wander(rng, s, 9.0, 52.0, 84.0) if wounded else wander(rng, s, 5.0, 34.0, 50.0)
    wood = slips(rng, s, rate, [f * up for f in (98.0, 163.0, 330.0, 540.0, 870.0)], 0.022, 0.3)
    throat = voice(rng, 44.0 * up * wander(rng, s, 3.0, 0.94, 1.06), s,
        [(170 * up, 90, 1.0), (410 * up, 130, 0.8), (930 * up, 300, 0.3)], 0.7, 0.35) * shudder
    sub = drive(sine(wander(rng, s, 3.0, 36.0 * up, 42.0 * up), s), 2.0)
    rasp = grains(rng, s, points(s, (0, 500), (0.4, 260), (1.5, 190), (s, 20)) * (2.0 if wounded else 1.0),
        800, 4800, 0.004) * shudder
    beast = part(ROAR, 0, 3.0, j - (9 if wounded else 14), 0.08, lp=2600 if wounded else 1600)[:samples(s)]
    groan = part(CREAK, take(i, 0, 2, 4), 2.4, j - (17 if wounded else 23), 0.1, hp=60, lp=2600)[:samples(s)]
    split = part(TREE, take(i, 1, 5, 3), 2.2, j - (6 if wounded else 10), 0.05, hp=500)[:samples(s)]
    body_ = [(hollow, 1.0), (wood, 0.85), (throat, 0.7), (sub, 0.55), (beast, 0.4), (groan, 0.45),
        (rasp, 0.4 if wounded else 0.28), (split, 0.45)]
    swelling = points(s, (0, 0.0), (0.05, 0.45), (0.14 if wounded else 0.35, 1.0), (1.45, 0.85), (1.85, 0.4), (s, 0.0))
    voiced = sum(x / np.max(np.abs(x)) * g for x, g in even_length(body_, s))
    if wounded:
        # The voice catches: it drops out for a moment and tears back in.
        for at, long in ((0.52, 0.07), (1.02, 0.05), (1.33, 0.09)):
            at += rng.uniform(-0.06, 0.06)
            voiced *= points(s, (0, 1), (at - 0.015, 1), (at, 0.2), (at + long, 0.25), (at + long + 0.008, 1), (s, 1))
    parts = [(voiced * swelling, 1.0),
        (cut(CRASH, 2, 0.9, j - 7, 0.22), 0.35, 0.03)]
    if wounded:
        for k, at in enumerate((0.56, 1.06, 1.4)):
            crack = cut(take(k + i, TREE, CRASH), take(k + i, 4, 2), 0.4, j - 2 - 2 * k, 0.09, hp=250)
            parts.append((crack, 0.6, at + rng.uniform(-0.03, 0.03)))
    x = room(rng, layers(*even(*parts)), 1.5, 0.24, 80.0, 4000.0)
    return finish(held(x, s, 0.3), 2.3 if wounded else 2.0, 30.0, bass=-6.0, presence=4.0 if wounded else 3.0)


def even_length(parts, seconds):
    """Every (sound, gain) padded or cut to one length, to be summed."""
    return [(held(x, seconds, 0.05), g) for x, g in parts]


@sound("boss", 3)
def treant_roar(rng, i):
    return trunk_roar(rng, i, False)


@sound("boss", 2)
def treant_roar_wounded(rng, i):
    return trunk_roar(rng, i, True)


# --- The boss ----------------------------------------------------------------

@sound("boss", 3)
def boss_roar(rng, i):
    j = take(i, 0.0, -1.5, 1.2)
    return mix(rng, 2.0, *even(
        (part(ROAR, 0, 3.2, j - 5, 0.04), 1.0),
        (part(ROAR, 0, 3.2, j - 12, 0.08), 0.7),
        (part(SNORT, 0, 1.4, j - 12, 0.05), 0.4),
        (part(COLLAPSE, take(i, 1, 3, 6), 2.6, j - 3, 0.2), 0.3)), size=1.6, wet=0.22)


@sound("boss", 3)
def boss_slam(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.0, *even(
        (cut(CANNON, 1, 1.6, j - 3, 0.35), 2.2),
        (cut(STONE, 1, 1.0, j - 9, 0.25), 1.4),
        (part(COLLAPSE, take(i, 1, 5, 9), 1.6, j, 0.02, 0.5), 0.6),
        (cut(BOOM, 0, 1.6, j + 4, 0.4), 0.6),
        (thump(0.3, 170, 48, 0.03, 0.08), 0.6)), size=1.2, wet=0.18)


@sound("boss")
def boss_death(rng, i):
    return mix(rng, 2.0, *even(
        (part(ROAR, 0, 3.6, -9, 0.05), 1.0),
        (cut(HAUNTED, 0, 5.0, -4, 1.6), 0.8),
        (part(COLLAPSE, 0, 5.0, -1, 0.1), 0.8, 0.6),
        (cut(CANNON, 1, 2.0, -6, 0.5), 0.9, 1.3),
        (cut(STONE, 1, 1.0, -9, 0.3), 0.7, 1.9),
        (cut(STONE_B, 1, 1.0, -7, 0.3), 0.6, 2.7),
        (cut(CANNON, 1, 2.5, -8, 0.7), 1.0, 3.3)), size=2.0, wet=0.22)


# --- The second boss: the Keeper of the Drowned Harbour -----------------------

def foghorn(seconds, note, fall=0.0):
    """A harbour's horn heard from far: two saws a semitone apart, sagging by `fall` semitones towards the end."""
    pitch = glide(seconds, (0, note), (seconds * 0.55, note), (seconds, note * 2.0 ** (-fall / 12.0)))
    x = saw(pitch, seconds) + 0.7 * saw(pitch * 1.0595, seconds) + 0.5 * sine(pitch * 0.5, seconds)
    return lowpass(drive(x, 1.4), 520) * points(seconds, (0, 0), (0.18, 1), (seconds * 0.7, 0.85), (seconds, 0))


@sound("keeper", 2)
def keeper_roar(rng, i):
    j = take(i, 0.0, -1.5)
    return mix(rng, 2.0, *even(
        (foghorn(3.0, 61.0 * 2.0 ** (j / 12.0), 1.5), 0.36),
        (part(CREATURE, 0, 2.6, j - 14, 0.08), 0.8, 0.25),
        (part(HAUNTED_METAL, 3, 3.0, j - 5, 0.1), 0.55),
        (part(SURF, 0, 3.0, -4, 0.4), 0.35)), size=2.0, wet=0.24)


@sound("keeper", 3)
def keeper_swing(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.0, *even(
        (whoosh(FAST, 0.9, 0.3, j - 9, fall=0.18), 0.9),
        (cut(SHIELD, 0, 0.8, j - 9, 0.2), 0.5, 0.28),
        (cut(STONE, 1, 0.8, j - 7, 0.2), 0.8, 0.28),
        (cut(WAVE_HIT, 0, 1.1, j - 3, 0.3), 0.6, 0.28),
        (thump(0.5, 120, 40, 0.05, 0.14), 0.8, 0.28)), size=0.9, wet=0.15)


@sound("keeper", 3)
def keeper_chain(rng, i):
    j = rng.uniform(-1.0, 1.0)
    clank = lambda at, semi: cut(IRON, at, 0.45, j + semi, 0.1, hp=130, lp=5000)
    return mix(rng, 1.7, *even(
        (cut(SCRAP, 0, 0.7, j - 4, lp=4000), 0.8),
        (clank(0, -3), 0.7, 0.04), (clank(2, 0), 0.5, 0.16), (clank(4, -5), 0.6, 0.27),
        (cut(SCRAP, 0, 0.7, j - 7, lp=4000), 0.6, 0.33),
        (clank(6, -7), 0.8, 0.52)), size=0.9, wet=0.16)


@sound("keeper", 3)
def keeper_spout(rng, i):
    j = rng.uniform(-1.2, 1.2)
    return mix(rng, 1.8, *even(
        (cut(WAVE_HIT, 0, 1.6, j + 2, 0.4), 1.0),
        (part(SPLASH, 3, 1.2, j - 2, 0.02, 0.4), 0.7),
        (whoosh(GUST, 1.0, 0.2, j + 3, 300, 0.25), 0.5),
        (part(SLOSH, 0, 1.2, j - 3, 0.02, 0.5), 0.45, 0.35)), size=0.8, wet=0.15)


@sound("keeper")
def keeper_surge(rng, i):
    return mix(rng, 2.0, *even(
        (part(WAVE_RUSH, 0, 3.0, -2, 0.1), 1.0),
        (cut(WAVE_HIT, 0, 2.8, -6, 0.8), 0.9, 0.05),
        (part(ROCKS_SURF, 0, 3.2, -3, 0.15), 0.6),
        (part(COLLAPSE, 1, 2.4, -2, 0.05, 0.7), 0.45),
        (cut(BOOM, 0, 2.0, -3, 0.6), 0.7)), size=2.0, wet=0.2)


@sound("keeper")
def keeper_lamp(rng, i):
    hum = lowpass(saw(E3, 1.8) + saw(E3 * 1.006, 1.8), 900) * swell(1.8, 1.3, 2.2, 1.6)
    return mix(rng, 1.8, *even(
        (cut(LEVER, 1, 0.8, -7, 0.2), 0.8),
        (part(ARC, 1, 1.6, -5, 0.05), 0.5, 0.08),
        (hum, 0.45),
        (cut(BELL, 0, 3.0, -9, 1.1), 0.9, 0.1),
        (bell(rng, E4, 2.4, 0.8, 0.6), 0.3, 0.12)), size=1.8, wet=0.24)


@sound("keeper")
def keeper_death(rng, i):
    return mix(rng, 2.0, *even(
        (foghorn(4.2, 61.0, 8.0), 0.8),
        (part(CREATURE, 0, 2.8, -16, 0.1), 1.1, 0.2),
        (part(HAUNTED_METAL, 2, 4.5, -7, 0.1), 0.7),
        (cut(CRASH, 0, 2.0, -7), 0.96, 1.2),
        (cut(WAVE_HIT, 0, 3.0, -8, 1.0), 0.9, 2.2),
        (part(SURF, 1, 4.0, -3, 0.6), 0.33, 2.4),
        (cut(BELL, 0, 4.0, -12, 1.8), 0.6, 3.6)), size=2.2, wet=0.26)


# --- The Keeper's call and warnings, and the tide -------------------------------

@sound("keeper")
def keeper_call(rng, i):
    # Called out of the harbour: a buoy bell struck far down, the sea drawing back and iron groaning, over a drone
    # that grows until it lands (the arrival's windup, 3.6 s).
    s = 4.5
    drone = lowpass(drive(saw(glide(s, (0, 44), (3.6, 49), (s, 46)), s) + saw(glide(s, (0, 46.8), (3.6, 52), (s, 49)), s), 1.3), 240)
    buoy = struck(rng, 2.4, body(174.0, [0.5, 1.0, 1.19, 1.5, 2.0, 2.74, 3.76]), 1.1, 0.35, 0.002)  # a bell's partials
    return deep(rng, 1.5, *even(
        (buoy, 0.8),
        (buoy, 0.55, 1.8),
        (rising(drone, 3.6, 1.5, 1.3), 0.7),
        (rising(part(ROCKS_SURF, 1, s, -9, 1.0, lp=600), 3.4), 0.8),
        (rising(part(HAUNTED_METAL, 0, 2.9, -10, 0.4, lp=800), 1.8), 0.55, 1.4)), size=1.2, wet=0.26)


@sound("keeper", 3)
def keeper_warn_blow(rng, i):
    # Claw or anchor: iron dragged taut and a dull clank.
    j = rng.uniform(-0.8, 0.8)
    return mix(rng, 1.6, *even(
        (cut(SCRAP, 0, 0.7, j - 10, 0.22, lp=2600), 0.8),
        (cut(CHAIN_HIT, 0, 0.5, j - 12, 0.14, lp=2400), 1.0, take(i, 0.16, 0.2, 0.24)),
        (cut(BARREL, take(i, 1, 2, 3), 0.6, j - 9, 0.14, lp=1500), 0.6, 0.02)), size=0.7, wet=0.16)


@sound("keeper", 2)
def keeper_warn_spout(rng, i):
    # The sea gathers under your feet: a gulp of water and bubbles welling up.
    j = rng.uniform(-1.0, 1.0)
    s = 1.1
    well = lowpass(bubbles(rng, s, points(s, (0, 12), (0.9, 70), (s, 10)), 120, 420, 0.045), 1100) * swell(s, 0.85, 1.0, 1.5)
    slosh = part(SLOSH, take(i, 0, 1), 1.0, j - 6, 0.05, lp=2600)
    return mix(rng, 1.5, *even(
        (well, 1.6),
        (slosh, 0.36),
        (thump(0.3, 120, 55, 0.05, 0.09), 0.72)), size=0.6, wet=0.15)


def horn(rng, seconds, semi, lp):
    """A ship's horn: two great reeds a little apart, driven until they rasp, in a throat that favours their fifth
    partial. It speaks slowly and sags when the air runs out."""
    note = 75.0 * 2.0 ** (semi / 12.0)
    pitch = note * glide(seconds, (0, 0.94), (0.18, 1.0), (0.8 * seconds, 1.0), (seconds, 0.965))
    pitch = pitch * wander(rng, seconds, 5.0, 0.996, 1.004)
    reeds = drive(saw(pitch, seconds) + 0.8 * saw(pitch * 1.006, seconds, 0.4), 2.2)
    x = 0.3 * sine(pitch, seconds) + 0.35 * reeds + 1.6 * band(reeds, 4.4 * note, 6.4 * note)
    return lowpass(x + 0.05 * noise(rng, seconds, -3.0), lp)


@sound("keeper", 2)
def keeper_warn_wave(rng, i):
    # The sea draws itself up: one short low blast of the harbour's horn and the shingle dragged back.
    j = take(i, 0.0, -1.0)
    s = 1.8
    return deep(rng, 1.7, *even(
        (rising(horn(rng, 1.3, j - 2, lp=900), 0.5, 0.6, 1.5), 1.0),
        (rising(part(ROCKS_SURF, take(i, 2, 3), s, -5, 0.2, hp=90, lp=1500), 1.35, 1.8, 1.2), 0.7, 0.25)),
        size=1.2, wet=0.2, air=-3.0)


@sound("keeper")
def keeper_warn_lamp(rng, i):
    # The lamps are being lit: a heavy switch, then a mains hum swelling and crackling.
    s = 1.5
    hum = rising(part(HUM, 0, s, -2, 0.05, lp=900), 1.2, 1.4, 1.6)
    return mix(rng, 1.6, *even(
        (cut(LEVER, 1, 0.5, -9, 0.12, lp=2500), 2.0),
        (hum, 0.9, 0.08),
        (rising(part(ARC, 2, 1.1, -10, 0.1, lp=1800), 0.85), 0.45, 0.3)), size=0.7, wet=0.16)


@sound("keeper", 2)
def keeper_warn_flare(rng, i):
    # It takes aim with its lamp: three quick strokes of a buoy's bell over a fuse that has caught.
    j = take(i, 0.0, -1.0)
    s = 1.5
    stroke = lambda at, gain: (cut(BELL, 0, 0.7, j - 1, 0.2, hp=200, lp=4200), gain, at)
    return mix(rng, 1.6, *even(
        (cut(LEVER, 1, 0.4, -7, 0.1, lp=2800), 1.0),
        stroke(0.12, 0.55), stroke(0.42, 0.65), stroke(0.72, 0.8),
        (rising(part(SIZZLE, take(i, 0, 6), s, -5, 0.2, hp=300, lp=4200), 1.35, 1.8, 1.2), 0.7),
        (rising(part(HUM, 0, s, 1, 0.1, lp=800), 1.3), 0.4)), size=0.9, wet=0.18)


@sound("keeper", 3)
def keeper_flare(rng, i):
    # A flare pistol the size of a barrel: a short cough of powder, and the flare hissing off.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(FLARE, 0, 0.6, j - 4, 0.12, lp=3600), 1.0),
        (cut(CANNON, 0, 0.4, j - 1, 0.07, lp=2200), 0.45),
        (rising(part(SIZZLE, take(i, 1, 5, 7), 0.6, j - 3, 0.02, hp=400, lp=5000), 0.08, 0.6, 2.0), 0.4, 0.03),
        (thump(0.3, 170, 55, 0.03, 0.08), 0.5)), size=0.6, wet=0.14)


@sound("world")
def tide_horn(rng, i):
    # The harbour's horn, very far off: two long low calls. The sea is coming back.
    call = lambda semi: rising(horn(rng, 1.7, semi, lp=650), 0.7, 0.7, 1.4)
    return deep(rng, 1.4, *even(
        (call(-3), 1.0),
        (call(-4), 0.85, 1.75),
        (rising(part(ROCKS_SURF, 4, 3.6, -6, 0.8, lp=500), 2.2), 0.25)), size=3.0, wet=0.4, air=-4.0)


# --- Hex: steel and hydraulics -------------------------------------------

def hydraulic(at, length, semi, attack=0.02, tau=None, lp=2200):
    """A ram moving: the hiss of its valve, with the sharp top off."""
    return part(STEAM, at, length, semi, attack, tau, hp=110, lp=lp)


def motor(seconds, low, high):
    """A heavy motor taking up the load: a low rough hum, nothing that whistles."""
    f = glide(seconds, (0, low), (seconds * 0.6, high), (seconds, low * 1.1))
    x = drive(saw(f, seconds) + 0.7 * saw(f * 1.013, seconds), 2.0)
    return lowpass(x, 420) * swell(seconds, seconds * 0.6, 0.8, 1.6)


@sound("hex", variants=4)
def hex_shot(rng, i):
    # A short heavy gun: the charge, the barrel's iron and the recoil taken up.
    j = rng.uniform(-0.8, 0.8)
    return mix(rng, 1.9, *even(
        (cut(CANNON, 0, 0.16, j + 1, 0.035, lp=6000), 0.65),
        (cut(IRON, take(i, 1, 3, 5, 7), 0.14, j - 4, 0.03, lp=5000), 0.27),
        (thump(0.18, 180, 58, 0.018, 0.045), 0.6),
        (hydraulic(take(i, 2, 6, 9, 11), 0.13, j - 4, 0.01, 0.04, 2400), 0.25, 0.03)), size=0.25, wet=0.08, bass=-5.0)


@sound("hex", variants=2)
def hex_rail(rng, i):
    # The turret comes up for 0.2 s (WalkerRig.SWAP_TIME), then a dull discharge that shakes the frame.
    j = rng.uniform(-0.5, 0.5)
    return mix(rng, 1.8, *even(
        (hydraulic(take(i, 3, 7), 0.22, j - 3, 0.03), 0.48),
        (cut(CHAIN_HIT, 0, 0.15, j - 9, 0.04, lp=2500), 0.3, 0.13),
        (cut(CANNON, 1, 0.8, j - 5, 0.2, lp=4000), 2.2, 0.2),
        (cut(ARC, 0, 0.8, j - 7, 0.18, hp=150, lp=3500), 1.0, 0.2),
        (thump(0.6, 150, 36, 0.05, 0.17), 0.96, 0.2),
        (cut(IRON, take(i, 8, 9), 0.7, j - 8, 0.2, lp=4000), 0.55, 0.21),
        (thump(0.3, 170, 48, 0.03, 0.08), 0.3)), size=0.8, wet=0.15, bass=-6.0)


@sound("hex", variants=2)
def hex_mortar(rng, i):
    # Rams set the tube, then it thumps the shell out, hollow as a barrel.
    j = rng.uniform(-0.6, 0.6)
    return mix(rng, 1.6, *even(
        (hydraulic(take(i, 4, 8), 0.22, j - 6, 0.03), 0.3),
        (cut(BARREL, take(i, 4, 5), 0.8, j - 6, 0.2, lp=4000), 1.0, 0.2),
        (cut(CANNON, 0, 0.5, j - 7, 0.12, lp=2200), 0.7, 0.2),
        (thump(0.7, 130, 42, 0.05, 0.2), 0.65, 0.2),
        (part(SMOKE, 0, 0.5, j - 5, 0.01, 0.14, lp=2600), 0.4, 0.22)), size=0.6, wet=0.14, bass=-5.0)


@sound("hex", variants=2)
def hex_leap(rng, i):
    # Six rams let go at once and the weight of it leaves the ground.
    j = rng.uniform(-0.6, 0.6)
    return mix(rng, 1.5, *even(
        (cut(LEVER, 1, 0.3, j - 6, 0.08, lp=2500), 0.7),
        (hydraulic(take(i, 1, 10), 0.45, j - 4, 0.01, 0.13, 2600), 0.7),
        (thump(0.3, 150, 55, 0.03, 0.08), 0.8),
        (whoosh(GUST, 0.5, 0.14, j - 2, 80, 0.12), 0.7, 0.03)), size=0.5, wet=0.12)


@sound("hex")
def hex_overrun(rng, i):
    # Up on its hind legs on straining rams, the blow at 0.38 s (WalkerRig.SLAM_AT), then the barrels start to turn.
    spin = motor(1.1, 48.0, 92.0)
    rattle = cut(SCRAP, 0, 0.7, -5, 0.3, lp=2400)
    return mix(rng, 1.8, *even(
        (hydraulic(5, 0.4, -7, 0.1), 0.4),
        (motor(0.38, 42.0, 75.0), 0.45),
        (cut(BARREL, 1, 1.0, -9, 0.3, lp=3500), 0.8, 0.38),
        (cut(STONE, 1, 1.0, -7, 0.22), 0.36, 0.38),
        (cut(BOOM, 0, 1.2, -2, 0.35), 0.96, 0.38),
        (thump(1.1, 120, 34, 0.07, 0.3), 0.7, 0.38),
        (spin, 0.4, 0.5),
        (rattle, 0.14, 0.55),
        (rattle, 0.11, 0.9)), size=0.9, wet=0.16, bass=-5.0)


@sound("hex", variants=6)
def hex_step(rng, i):
    # Three steel toes a few milliseconds apart, dull on the ground.
    j = rng.uniform(-1.5, 1.5)
    toe = lambda n: cut(IRON, take(i + n, 1, 3, 5, 7, 8, 9), 0.09, j - 7 - n, 0.012, lp=2200)
    return mix(rng, 1.2, *even(
        (toe(0), 0.5),
        (toe(1), 0.35, 0.014 * spread(rng, 0.4)),
        (toe(2), 0.4, 0.028 * spread(rng, 0.3)),
        (thump(0.09, 190, 80, 0.012, 0.022), 0.8),
        (cut(ROCK, 0, 0.08, j - 5, 0.02, lp=1800), 0.3, 0.01)), size=0.2, wet=0.06, bass=-3.0)


# --- World -------------------------------------------------------------------

@sound("world", 3)
def chest_open(rng, i):
    j = rng.uniform(-0.8, 0.8)
    return mix(rng, 1.6, *even(
        (cut(LEVER, 1, 0.7, j - 2, 0.2), 2.2),
        (part(STEAM, take(i, 0, 4, 8), 0.7, j - 5, 0.03, 0.2), 0.3, 0.12),
        (cut(LEVER_B, 1, 0.7, j - 4, 0.2), 1.1, 0.3),
        (bell(rng, E5, 0.9, 0.25, 0.8), 0.16, 0.34), (bell(rng, B5, 0.9, 0.25, 0.8), 0.14, 0.42),
        (thump(0.35, 150, 60, 0.03, 0.09), 0.5)), size=0.5, wet=0.15)


@sound("world", 3)
def barrel_break(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(CRASH, 1, 0.8, j, 0.2), 0.65),
        (cut(TREE, take(i, 0, 9, 10), 0.4, j - 2, 0.1), 0.8),
        (cut(SPLASH, take(i, 2, 5), 0.5, j + 3, 0.15), 0.35, 0.04),
        (thump(0.3, 170, 48, 0.03, 0.08), 0.3)))


@sound("world", 3)
def crate_break(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.6, *even(
        (cut(CRASH, 1, 0.6, j + 4, 0.13), 0.9),
        (cut(SNAP, take(i, 1, 2, 3), 0.25, j - 4, 0.08), 0.8),
        (cut(SCRAP, take(i, 1, 2, 3), 0.4, j, 0.12), 0.45, 0.03),
        (thump(0.25, 170, 60, 0.02, 0.06), 0.28)))


# --- Weather -----------------------------------------------------------------

@functools.lru_cache(8)
def _round(name):
    """A whole recording whose end runs on into its start, so that a long stretch may go round it."""
    x = load(name)
    f = samples(1.0)
    k = np.sqrt(np.linspace(0.0, 1.0, f))
    return np.concatenate([x[:f] * k + x[-f:] * k[::-1], x[f:-f]])


def stretch(takes, n, length):
    """A long stereo piece, one row per sample. The recordings are mono: the right ear hears another part of the file."""
    name, at, own = takes[n]
    x = _round(name)
    need = int(samples(length) * 2.0 ** (own / 12.0)) + 2
    side = lambda a: pitched(np.take(x, np.arange(a, a + need), mode="wrap"), own)[:samples(length)]
    return np.stack([side(samples(at)), side(samples(at) + int(0.37 * len(x)))], axis=1)


def endless(takes, n, length, low_cut, fade=3.0):
    """A stereo stretch whose end is laid over its start, so it loops. Its bass (far thunder, handling) is taken out."""
    x = stretch(takes, n, length + fade + 0.5)
    x = np.stack([highpass(x[:, c], low_cut) for c in range(2)], axis=1)[samples(0.4):]
    n, f = samples(length), samples(fade)
    out = x[:n].copy()
    t = np.linspace(0.0, 1.0, f)[:, None]
    out[:f] = out[:f] * np.sqrt(t) + x[n:n + f] * np.sqrt(1.0 - t)
    return out / np.std(out) * 0.15


@sound("ambience", loop=True)
def amb_rain(rng, i):
    # Rain on leaves and stones, and a softer, wider rain behind it.
    s = 16.0
    return endless(RAIN_LEAVES, 0, s, 180.0) + 0.5 * endless(RAIN_HEAVY, 1, s, 250.0)


@sound("ambience", loop=True)
def amb_storm(rng, i):
    # A downpour, with gusts of wind that howl through it.
    s = 16.0
    gust = loop_drift(rng, s, 0.3, 1.0, 5)[:, None]
    return endless(RAIN_HEAVY, 0, s, 160.0) + 0.8 * endless(RAIN_LEAVES, 1, s, 300.0) \
        + 0.55 * gust * endless(HOWL, 1, s, 120.0)


@sound("world", 4)
def thunder(rng, i):
    # Real claps and blasts from far away, with weight put back under them.
    n, length = take(i, (0, 6.5), (2, 6.0), (3, 7.5), (1, 5.5))
    x = part(THUNDER, n, length, attack=0.05, hp=32.0, lp=1500.0)
    t = np.arange(len(x)) / SR
    x = x / np.max(np.abs(x)) * np.minimum((t[-1] - t) / (0.45 * length), 1.0)
    return finish(room(rng, x, 2.5, 0.25, 60.0, 1200.0), 1.5, 30.0, bass=0.0, presence=0.0)


# --- The third boss: the Guardian of the planet --------------------------------

def great_bell(rng, note, seconds, tau):
    """A bronze bell of the city's belfries: a bell's partials (hum, prime, the minor third that makes it mournful)
    struck twice as hard as a chime, with the clapper's knock."""
    ring = struck(rng, seconds, body(note, [0.5, 1.0, 1.19, 1.5, 2.0, 2.51, 2.66, 3.01, 4.17]), tau, 0.45, 0.0025)
    return layers((ring, 1.0), (click(rng, 0.05, 700.0, 0.004), 0.25), (thump(0.3, 190, 90, 0.02, 0.05), 0.35))


@sound("guardian", 2)
def guardian_roar(rng, i):
    j = take(i, 0.0, -1.5)
    return mix(rng, 2.2, *even(
        (part(ROAR, 0, 3.4, j - 11, 0.06), 0.45),
        (part(CREATURE, 0, 2.8, j - 17, 0.1), 0.49, 0.1),
        (part(SCREECH, 1, 2.2, j - 14, 0.3, lp=2400), 0.35, 0.2),
        (cut(BOOM, 0, 2.2, j - 5, 0.8), 0.5),
        (cut(BELL, 0, 3.0, j - 14, 1.2), 0.25, 0.3)), size=2.2, wet=0.22)


@sound("guardian")
def guardian_call(rng, i):
    # Called up from under the square (the arrival's windup, 5.2 s): three strokes of a buried bell, stone grinding,
    # chains dragged, a growl that rises until the paving gives.
    s = 6.0
    drone = lowpass(drive(saw(glide(s, (0, 41.2), (5.2, 49), (s, 41)), s) + saw(glide(s, (0, 43.6), (5.2, 52), (s, 43.5)), s),
        1.4), 230)
    return deep(rng, 1.5, *even(
        (great_bell(rng, 82.4, 3.6, 1.3), 0.7),
        (great_bell(rng, 82.4, 3.6, 1.3), 0.6, 1.6),
        (great_bell(rng, 98.0, 3.0, 1.1), 0.6, 3.2),
        (rising(drone, 5.2, 1.6, 1.2), 0.7),
        (rising(part(QUAKE, 2, s, -5, 1.2, lp=900), 4.9, 1.8, 1.4), 0.9),
        (rising(part(GROAN, 0, 3.4, -8, 0.6, lp=900), 2.4), 0.55, 1.4),
        (rising(part(CREATURE, 0, 2.4, -19, 0.6, lp=800), 1.8), 0.6, 2.9),
        (cut(SCRAP, 0, 0.8, -12, 0.3, lp=2200), 0.4, 2.2),
        (cut(CHAIN_HIT, 0, 0.6, -13, 0.3, lp=2400), 0.45, 4.1)), size=1.6, wet=0.26)


@sound("guardian", 3)
def guardian_warn_blow(rng, i):
    # A fist drawn back: chain hauled taut and a low groan of the body under it.
    j = rng.uniform(-0.8, 0.8)
    return mix(rng, 1.6, *even(
        (cut(SCRAP, 0, 0.8, j - 12, 0.25, lp=2400), 0.8),
        (cut(CHAIN_HIT, 0, 0.5, j - 14, 0.14, lp=2200), 0.8, take(i, 0.14, 0.2, 0.26)),
        (rising(part(CREATURE, take(i, 0, 5, 7), 0.8, j - 15, 0.1, lp=1100), 0.5), 0.9),
        (thump(0.4, 100, 45, 0.06, 0.13), 0.5, 0.05)), size=0.8, wet=0.16)


@sound("guardian", 2)
def guardian_warn_crack(rng, i):
    # The ground about to open: stone splitting in short cracks that come faster, over a rumble.
    s = 1.4
    snaps = grains(rng, s, points(s, (0, 8), (1.2, 140), (s, 20)), 260, 2400, 0.006) * swell(s, 1.15, 1.6, 1.4)
    return mix(rng, 1.7, *even(
        (snaps, 0.9),
        (cut(STONE_B, take(i, 1, 1), 0.5, -6, 0.12), 1.5),
        (rising(part(QUAKE, take(i, 6, 11), s, -3, 0.2, lp=700), 1.1), 0.8),
        (cut(STONE, 1, 0.5, -9, 0.15), 0.27, 0.7)), size=0.8, wet=0.14)


@sound("guardian", 2)
def guardian_warn_fall(rng, i):
    # Stone thrown high: a heave, then the air round what comes down, sagging.
    j = take(i, 0.0, -1.0)
    s = 1.6
    shell = falling_air(rng, s, 620, 190, 3.0) * points(s, (0, 0), (0.5, 0.2), (1.45, 1.0), (s, 0))
    return mix(rng, 1.6, *even(
        (cut(STONE_HAMMER, 0, 0.5, j - 7, 0.15), 1.1),
        (thump(0.4, 140, 50, 0.04, 0.12), 0.6),
        (shell, 0.55),
        (part(ROCK, 1, 1.0, j - 5, 0.3, lp=1600), 0.16, 0.3)), size=0.9, wet=0.16)


@sound("guardian", 2)
def guardian_warn_hurl(rng, i):
    # A block is being torn out of the wall on its back: stone grinds on stone in jerks, mortar gives, and it comes free.
    j = take(i, 0.0, -1.2)
    s = 1.55
    grind = slips(rng, s, points(s, (0, 9), (1.1, 34), (s, 20)), (92, 141, 233, 388), 0.02)
    return mix(rng, 1.7, *even(
        (rising(grind[:samples(s)], 1.15, 1.2, 1.6), 0.6),
        (rising(part(COLLAPSE, take(i, 1, 4), s, j - 6, 0.2, lp=2200), 1.2, 1.5, 1.4), 0.8),
        (cut(STONE_HAMMER, 0, 0.6, j - 8, 0.16), 0.9),
        (cut(STONE, 1, 0.7, j - 7, 0.2), 1.0, 1.12),
        (thump(0.5, 120, 42, 0.05, 0.15), 0.7, 1.12)), size=1.0, wet=0.17)


@sound("guardian", 3)
def guardian_hurl(rng, i):
    # A block as big as a cart leaves its hand: the air it pushes, and the chain dragged after the arm.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (whoosh(FAST, 0.8, 0.16, j - 12, 60, 0.24), 1.0),
        (whoosh(GUST, 0.7, 0.14, j - 9, 60, 0.2), 0.7),
        (cut(CHAIN_HIT, 0, 0.6, j - 8, 0.16, lp=3000), 0.45, 0.08),
        (part(ROCK, 1, 0.6, j - 6, 0.02, 0.2, lp=2200), 0.3, 0.05),
        (thump(0.5, 110, 36, 0.06, 0.18), 0.8, 0.04)), size=1.0, wet=0.17)


@sound("guardian", 2)
def guardian_warn_coals(rng, i):
    # Three strokes of a bellows, each harder, and coals shifting on the grate: three rounds are coming.
    j = take(i, 0.0, -1.0)
    stroke = lambda at, gain: (rising(moving(noise(rng, 0.5, -3.0), glide(0.5, (0, 240), (0.3, 760), (0.5, 300)), 1.4), 0.3, 1.4, 1.4), gain, at)
    return mix(rng, 1.7, *even(
        stroke(0.0, 0.6), stroke(0.5, 0.8), stroke(1.0, 1.0),
        (part(ROCK, take(i, 0, 1), 1.4, j - 3, 0.2, hp=200, lp=2600), 0.4, 0.1),
        (cut(LEVER, 1, 0.4, j - 10, 0.12, lp=2200), 0.9),
        (rising(part(FIRE, 5, 1.6, -9, 0.3, lp=1500), 1.4), 0.4)), size=1.0, wet=0.17)


@sound("guardian", 3)
def guardian_coals(rng, i):
    # The furnace blows out a handful of coals: a dull gulp of flame and iron ringing.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(BLAST, 0, 0.6, j - 1, 0.13, lp=2600), 0.9),
        (cut(FLARE, 1, 0.5, j - 7, 0.12, lp=2600), 0.9),
        (whoosh(GUST, 0.6, 0.08, j - 6, 80, 0.16), 0.6),
        (cut(IRON, take(i, 0, 1, 2), 0.6, j - 11, 0.16, lp=2800), 0.35),
        (thump(0.45, 130, 42, 0.05, 0.14), 0.8)), size=0.9, wet=0.16)


@sound("guardian")
def guardian_warn_fire(rng, i):
    # The furnace draws breath: air sucked in, a grate ringing, the roar of it building.
    s = 1.9
    draw = moving(noise(rng, s, -3.0), glide(s, (0, 180), (1.6, 900), (s, 300)), 1.6) * swell(s, 1.6, 2.0, 1.2)
    return mix(rng, 1.7, *even(
        (draw, 1.0),
        (rising(part(FIRE, 5, s, -10, 0.3, lp=1400), 1.6), 0.36),
        (cut(LEVER, 1, 0.5, -11, 0.15, lp=2200), 1.1),
        (cut(IRON, 1, 0.9, -12, 0.3), 0.45, 0.1),
        (thump(0.5, 130, 42, 0.04, 0.16), 0.3)), size=1.0, wet=0.18)


@sound("guardian", 3)
def guardian_bell(rng, i):
    return mix(rng, 1.3, *even(
        (great_bell(rng, take(i, 164.8, 123.5, 196.0), 3.4, 1.25), 0.65),
        (cut(BELL, 0, 3.2, take(i, -9, -14, -6), 1.3), 0.44)), size=2.4, wet=0.3)


@sound("guardian", 3)
def guardian_slam(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.3, *even(
        (cut(BOOM, 0, 2.0, j - 4, 0.6), 0.8),
        (cut(STONE_HAMMER, 0, 1.0, j - 9, 0.3), 1.0),
        (cut(STONE, 1, 0.9, j - 8, 0.25), 0.8, 0.03),
        (part(COLLAPSE, 0, 1.8, j - 3, 0.02, 0.5), 0.6, 0.05),
        (thump(0.7, 110, 28, 0.07, 0.24), 1.0),
        (thump(0.3, 170, 48, 0.03, 0.08), 1.0)), size=1.3, wet=0.18)


@sound("guardian", 3)
def guardian_chain(rng, i):
    # Links as thick as a leg dragged over stone.
    j = rng.uniform(-1.0, 1.0)
    clank = lambda at, semi: cut(IRON, at, 0.5, j + semi, 0.14, hp=90, lp=3400)
    return mix(rng, 1.7, *even(
        (cut(SCRAP, 0, 0.8, j - 9, 0.3), 0.9),
        (clank(1, -9), 0.8, 0.02), (clank(3, -12), 0.6, 0.15), (clank(5, -7), 0.55, 0.29),
        (cut(CHAIN_HIT, 0, 0.7, j - 10, 0.2), 0.8, 0.22),
        (cut(SCRAP, 0, 0.8, j - 13, 0.3), 0.6, 0.34)), size=1.0, wet=0.16)


@sound("guardian")
def guardian_snap(rng, i):
    # The chains give.
    return mix(rng, 2.2, *even(
        (cut(SNAP, 0, 0.6, -12, 0.2), 0.9),
        (cut(IRON, 1, 1.6, -13, 0.6), 1.0),
        (cut(CHAIN_HIT, 0, 1.0, -9, 0.4), 0.8, 0.06),
        (cut(CRASH, 0, 1.4, -8, 0.5), 0.45, 0.08),
        (great_bell(rng, 123.5, 3.0, 1.2), 0.5, 0.1),
        (thump(0.8, 100, 26, 0.08, 0.3), 0.9)), size=2.0, wet=0.22)


@sound("guardian", 3)
def guardian_burst(rng, i):
    # The paving thrown up.
    j = rng.uniform(-1.2, 1.2)
    return mix(rng, 2.0, *even(
        (cut(BLAST, 0, 0.9, j - 6, 0.2, lp=2600), 0.8),
        (cut(ROCK, 1, 1.2, j - 3, 0.4), 0.7, 0.06),
        (cut(STONE_B, 1, 0.8, j - 6, 0.2), 0.8),
        (thump(0.5, 130, 34, 0.05, 0.17), 0.8)), size=0.9, wet=0.16)


@sound("guardian")
def guardian_fire(rng, i):
    # The furnace lets go: a blast of flame that holds and roars.
    s = 2.6
    roar = lowpass(noise(rng, s, -3.0), 1300) * points(s, (0, 0), (0.06, 1.0), (1.4, 0.6), (s, 0))
    return mix(rng, 2.0, *even(
        (cut(FLARE, 0, 1.6, -9, 0.6), 0.8),
        (roar, 0.7),
        (part(FIRE, 1, s, -7, 0.05), 0.36),
        (cut(BOOM, 0, 2.0, -7, 0.7), 0.56),
        (thump(0.3, 170, 48, 0.03, 0.08), 0.3)), size=1.4, wet=0.18)


@sound("guardian")
def guardian_death(rng, i):
    # The fire goes out, the body comes down in three weights (3.1, 3.9 and 5.1 s), the bells ring as the towers go.
    return mix(rng, 2.0, *even(
        (part(ROAR, 0, 3.6, -14, 0.08), 1.0),
        (part(CREATURE, 0, 3.0, -20, 0.2), 1.1, 0.5),
        (rising(part(STEAM, 0, 2.4, -12, 0.3, lp=1600), 0.8), 0.64, 0.4),
        (great_bell(rng, 123.5, 3.4, 1.4), 0.5, 1.4),
        (great_bell(rng, 98.0, 3.4, 1.4), 0.5, 2.6),
        (cut(STONE_HAMMER, 0, 1.4, -11, 0.5), 0.9, 3.15),
        (cut(BOOM, 0, 2.6, -6, 1.0), 1.0, 3.9),
        (part(COLLAPSE, 0, 3.0, -4, 0.05, 1.2), 0.59, 3.9),
        (cut(CRASH, 0, 2.0, -12, 0.7), 0.6, 4.95),
        (great_bell(rng, 82.4, 4.0, 1.8), 0.8, 5.1)), size=2.4, wet=0.24)
