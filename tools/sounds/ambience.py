"""The layers of the place's sound and its rare calls (src/client/soundscape.gd, mods/core/ambience.gd).

All of them are Ogg Vorbis, so that they stay small: loops in stereo, calls in mono. A call is made "already far":
dull, in a big open room, so the game plays it as loud as it is, only from its direction.
"""
import numpy as np

import recorded
from kit import *  # noqa: F403: the shared vocabulary
from kit import RECIPES, sound

FIELD = "Field Wheat Dry Sizzle"
ASPEN = "Wind - Aspen - Gusts - Close"
BROOK = "Babbling Brook, Snow Melt"
LAPPING = "Lake Small Sandy Beach Loop"
BUBBLES = "Evolving Underwater Bubbles"
HOWL = "WIND_Wind, Soft Wind Howling"
KITE = "Red Kite Call"
CREAK_A = "Haunted Metal Vol 2_67"
CREAK_B = "Haunted Metal Vol 3_14"
CREAK_C = "Haunted Metal Vol 2_08"
RUB = "Screeching Metal Rub-11"
COLLAPSE = "rock_collapse_earthquake_rumble_large_005"
TREEFALL = "Large Tree Heavy Fall"
STONE = "stone_impact_015"
STONE_B = "stone_impact_041"


def from_recordings(fn):
    """Marks a recipe that needs the recordings (make_sounds leaves it alone without them)."""
    fn.recordings = True
    return fn


def endless(key, at, length, low_cut, fade=3.0):
    """A stereo stretch of a recording whose end is laid over its start, so that it loops, levelled to one loudness."""
    x = recorded.stretch(key, at, length + fade + 0.5)
    x = np.stack([highpass(x[:, c], low_cut) for c in range(2)], axis=1)[samples(0.4):]
    n, f = samples(length), samples(fade)
    out = x[:n].copy()
    t = np.linspace(0.0, 1.0, f)[:, None]
    out[:f] = out[:f] * np.sqrt(t) + x[n:n + f] * np.sqrt(1.0 - t)
    return out / (np.std(out) + 1e-9) * 0.15


def stereo(make):
    """Two takes of the same recipe side by side: the place is wide."""
    return np.stack([make(), make()], axis=1)


def level(x):
    return x / (np.std(x) + 1e-9) * 0.15


def loop_lowpass(x, freq):
    """lowpass for a loop: the filter has run once round it already, so its end still runs on into its start."""
    return lowpass(np.concatenate([x, x]), freq)[len(x):]


# --- Loops -------------------------------------------------------------------

@from_recordings
@sound("ambience", loop=True, ogg=True)
def amb_field(rng, i):
    # Open ground: dry grass that whispers, a little low air under it.
    s = 20.0
    low = stereo(lambda: level(loop_noise(rng, s, bump(220, 1.0)) * loop_drift(rng, s, 0.3, 1.0, 5)))
    return endless(FIELD, 61.0, s, 300.0) + 0.45 * low


@from_recordings
@sound("ambience", loop=True, ogg=True)
def amb_growth(rng, i):
    # Tall growth: gusts through leaves, close.
    return endless(ASPEN, 66.0, 20.0, 180.0)


@from_recordings
@sound("ambience", loop=True, ogg=True)
def amb_water(rng, i):
    # By the water: a slow brook under the lapping of a shore.
    s = 20.0
    return 0.55 * endless(BROOK, 121.0, s, 150.0) + endless(LAPPING, 33.0, s, 120.0)


@sound("ambience", loop=True, ogg=True)
def amb_ruins(rng, i):
    # The ancients' towers: wind caught in them, hollow and on E, over a deep draught.
    s = 24.0

    def side():
        draught = level(loop_noise(rng, s, bump(140, 0.7)) * loop_drift(rng, s, 0.4, 1.0, 5))
        pipes = 0.0
        for f, gain in ((E4, 1.0), (B4, 0.6), (G4 * 0.5, 0.8), (D5, 0.35)):
            pipes = pipes + gain * level(loop_noise(rng, s, bump(f, 0.02))) * loop_drift(rng, s, 0.0, 1.0, 7) ** 3
        return 0.8 * draught + pipes
    return stereo(side)


@from_recordings
@sound("ambience", loop=True, ogg=True)
def amb_height(rng, i):
    # High up: the wind has nothing in its way, and it howls.
    s = 20.0

    def side():
        gust = loop_drift(rng, s, 0.25, 1.0, 7)
        body_ = level(loop_noise(rng, s, bump(420, 1.1)) * gust)
        whistle = level(loop_noise(rng, s, bump(1150, 0.12))) * gust ** 3
        return body_ + 0.35 * whistle
    return stereo(side) + 0.6 * endless(HOWL, 18.0, s, 150.0)


@sound("ambience", loop=True, ogg=True)
def amb_border(rng, i):
    # The end of the known ground: a low beating, and something like breath in the fog.
    s = 18.0

    def side():
        low = sum(g * loop_sine(f, s, rng.uniform()) for f, g in ((E2 / 2, 1.0), (E2 / 2 + 1 / s * 3, 0.8), (B2 / 2, 0.5)))
        rumble = level(loop_noise(rng, s, bump(90, 0.8)) * loop_drift(rng, s, 0.3, 1.0, 4))
        breath = level(loop_noise(rng, s, bump(1700, 0.35))) * loop_drift(rng, s, 0.0, 1.0, 6) ** 4
        return 0.9 * level(low) + 0.6 * rumble + 0.35 * breath
    return stereo(side)


@from_recordings
@sound("ambience", loop=True, ogg=True)
def amb_underwater(rng, i):
    # Under water: the weight of it, and bubbles going up.
    s = 18.0
    weight = stereo(lambda: level(loop_noise(rng, s, bump(110, 1.0)) * loop_drift(rng, s, 0.6, 1.0, 4)))
    bubbles_ = endless(BUBBLES, 27.0, s, 90.0)
    bubbles_ = np.stack([loop_lowpass(bubbles_[:, c], 1400) for c in range(2)], axis=1)
    return weight + 0.7 * bubbles_


@sound("ambience", loop=True, ogg=True)
def amb_insects(rng, i):
    # Small things in the growth: short dry trills here and there, with long gaps between them.
    s = 22.0
    n = samples(s)
    out = np.zeros((n, 2))
    for k in range(34):
        pitch = rng.choice([3100.0, 3900.0, 4700.0]) * spread(rng, 0.06)
        rate = rng.uniform(18.0, 34.0)
        long = rng.uniform(0.25, 1.1)
        t = times(long)
        pulses = np.clip(np.sin(TAU * rate * t), 0.0, 1.0) ** 6
        trill = sine(pitch, long) * pulses * swell(long, long * 0.4, 1.0, 1.5)
        pan = rng.uniform(0.15, 0.85)
        at = (samples(s * (k + rng.uniform(0.0, 0.9)) / 34.0) + np.arange(len(trill))) % n
        gain = rng.uniform(0.25, 1.0) ** 2
        np.add.at(out[:, 0], at, trill * gain * np.cos(pan * np.pi / 2))
        np.add.at(out[:, 1], at, trill * gain * np.sin(pan * np.pi / 2))
    return out


# --- Calls: rare, far, one at a time -----------------------------------------

def far(rng, x, tail, wet, dull, low_cut=90.0):
    """Puts a sound at a distance: dull, mostly its echo."""
    x = x / (np.max(np.abs(x)) + 1e-9)
    x = room(rng, lowpass(x, dull), tail, wet, low_cut, dull)
    n = samples(0.4)
    x[-n:] *= np.linspace(1.0, 0.0, n)
    return finish(x, 1.0, low_cut, bass=0.0, presence=0.0)


@sound("ambience", 3, ogg=True)
def call_beast(rng, i):
    # A great animal somewhere, calling to nobody: a long note that sags at its end.
    long = [3.4, 2.6, 4.0][i]
    top = [235.0, 310.0, 185.0][i]
    pitch = glide(long, (0, top * 0.72), (long * 0.3, top), (long * 0.6, top * 0.94), (long, top * 0.6))
    pitch = pitch * (1.0 + 0.012 * sine(5.2, long))
    throat = voice(rng, pitch, long, [(420, 110, 1.0), (950, 180, 0.6), (2100, 260, 0.25)], 0.25, 0.2)
    hum = sine(pitch * 0.5, long) + 0.4 * sine(pitch * 2.003, long)
    x = (throat / (np.max(np.abs(throat)) + 1e-9) + 0.35 * hum) * swell(long, long * 0.35, 1.5, 1.3)
    if i == 1:  # it calls twice
        x = layers((x, 1.0), (x[:samples(1.4)] * swell(1.4, 0.5), 0.55, long + 0.35))
    return far(rng, x, 3.5, 1.1, 1500.0)


@from_recordings
@sound("ambience", 3, ogg=True)
def call_bird(rng, i):
    # One short cry from very high up: a bird of prey, far more than an octave down and dulled until it is nobody's,
    # with the rush of air round it.
    at = [0.2, 5.45, 12.85][i]
    x = recorded.part(KITE, at, 1.3, semi=-18.0 - i, attack=0.12, tau=0.45, hp=250.0, lp=1100.0)
    x = x / (np.max(np.abs(x)) + 1e-9)
    air = band(noise(rng, 1.3), 350, 900) * swell(1.3, 0.35, 1.0, 1.5)
    return far(rng, layers((x, 0.55), (air, 0.55)), 2.6, 1.1, 1200.0, 200.0)


@sound("ambience", 3, ogg=True)
def call_water(rng, i):
    # Something comes up in the water and goes down again.
    plop = sine(drop(0.35, 420 - 70 * i, 90, 0.05), 0.35) * decay(0.35, 0.07, 0.004)
    gurgle = bubbles(rng, 1.3, 16 + 6 * i, 180, 800, 0.05) * swell(1.3, 0.35, 1.0, 1.5)
    slap = band(noise(rng, 0.5), 250, 1800) * decay(0.5, 0.11, 0.01)
    x = layers((plop, 0.8), (slap, 0.35, 0.02), (gurgle, 0.9, 0.18), (plop, 0.35, 1.15 + 0.15 * i))
    return far(rng, x, 1.4, 0.55, 2600.0, 120.0)


@from_recordings
@sound("ambience", 3, ogg=True)
def call_stone(rng, i):
    # Stone under its own weight: a slow grinding groan and one crack.
    groan = recorded.part(RUB, 0.1, 2.3, semi=-17.0 - 2 * i, attack=0.3, hp=60.0)
    groan = groan / (np.max(np.abs(groan)) + 1e-9) * swell(len(groan) / SR, 1.0, 1.0, 1.5)[:len(groan)]
    crack = recorded.cut([STONE, STONE_B, STONE][i], 0.05, 0.6, semi=-9.0 - 2 * i, tau=0.18)
    x = layers((groan, 0.8), (crack / (np.max(np.abs(crack)) + 1e-9), 0.7, [1.4, 0.2, 1.9][i]))
    return far(rng, x, 2.8, 0.8, 1400.0, 55.0)


@from_recordings
@sound("ambience", 3, ogg=True)
def call_collapse(rng, i):
    # Far off, something that stood for ages gives way.
    if i == 2:
        x = recorded.part(TREEFALL, 4.0, 4.6, semi=-10.0, hp=30.0)
    else:
        x = recorded.part(COLLAPSE, 0.15, 4.6, semi=[-4.0, -8.0][i], hp=30.0)
    return far(rng, x, 3.5, 0.9, 520.0, 35.0)


@from_recordings
@sound("ambience", 3, ogg=True)
def call_metal(rng, i):
    # The ancients' metal still carries a load, and complains about it.
    key, at, long = [(CREAK_A, 4.6, 4.4), (CREAK_B, 4.65, 4.2), (CREAK_C, 2.15, 3.2)][i]
    x = recorded.part(key, at, long, semi=-4.0, attack=0.15, hp=70.0)
    return far(rng, x, 3.0, 0.8, 2100.0, 80.0)


@sound("ambience", 3, ogg=True)
def call_howl(rng, i):
    # The wind finds a tower and sings in it, up and then down.
    long = [4.5, 5.5, 3.8][i]
    low, high = [(E4, B4), (B3, G4), (G4, D5)][i]
    path = glide(long, (0, low), (long * 0.45, high), (long * 0.7, high * 0.97), (long, low * 0.9))
    air = moving(noise(rng, long), path, 22.0)
    tone_ = sine(path * (1.0 + 0.006 * sine(4.0, long)), long)
    x = (air / (np.max(np.abs(air)) + 1e-9) + 0.12 * tone_) * swell(long, long * 0.45, 1.6, 1.4)
    return far(rng, x, 2.5, 0.7, 3000.0, 150.0)
