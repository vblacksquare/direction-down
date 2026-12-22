#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.4.6", "scipy==1.17.1"]
# ///
"""Makes every sound effect of the base game: synthesized here from layers, no samples or downloads.

    uv run tools/sounds/make_sounds.py              # all of them into mods/core/sounds
    uv run tools/sounds/make_sounds.py hit step     # only these
    uv run tools/sounds/make_sounds.py -o /tmp/s    # somewhere else

A one-shot is built like a real one: a click (the first millisecond), a body (what was struck), a low thump
(its weight) and a tail (the place). Each variant has its own random seed, so a file is the same on every run
and changing one recipe leaves the others alone. Notes are in E minor, the key of tools/music/compose.py.
Check the result with tools/sounds/measure.py. Needs uv (or Python with numpy and scipy).
"""
import argparse
import multiprocessing
import os
import wave
import zlib

import numpy as np

from measure import loudness
from synth import *  # noqa: F403: the vocabulary of this file

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "mods", "core", "sounds")
# name -> (path, variants, recipe, loop)
RECIPES = {}

E2, B2, E3, G3, B3, D4, E4, FS4, G4, A4, B4, D5, E5, FS5, G5, B5, D6, E6, G6, B6, E7 = (
    440.0 * 2.0 ** ((n - 69) / 12.0)
    for n in (40, 47, 52, 55, 59, 62, 64, 66, 67, 69, 71, 74, 76, 78, 79, 83, 86, 88, 91, 95, 100))


def sound(folder, variants=1, loop=False):
    """Registers a recipe under its function's name. It gets a random generator and the variant's number."""
    def add(fn):
        name = fn.__name__
        RECIPES[name] = (os.path.join(folder, name), variants, fn, loop)
        return fn
    return add


def spread(rng, amount):
    """A factor of up to `amount` either way, to tell the variants apart."""
    return 1.0 + rng.uniform(-amount, amount)


def bell(rng, freq, seconds, tau, hard=1.0):
    """A clean chime: a struck partial set over an FM shimmer."""
    ring = struck(rng, seconds, body(freq, [1.0, 2.0, 3.0, 4.2, 5.4]), tau, 0.35, 0.0005)
    shine = fm(freq, 3.5, hard * decay(seconds, tau * 0.35), seconds) * decay(seconds, tau * 0.8, 0.002)
    return layers((ring, 0.7), (shine, 0.5))


def ghost(rng, notes, seconds, peak):
    """The hero's ghostly matter: slightly detuned voices breathing in and out."""
    out = 0.0
    for f in notes:
        for d in (-0.006, 0.0, 0.007):
            wobble = 1.0 + 0.004 * sine(rng.uniform(4.5, 6.5), seconds, rng.uniform())
            out = out + sine(f * (1.0 + d) * wobble, seconds, rng.uniform())
    return out * swell(seconds, peak, 1.5, 2.0)


# --- Weapons and abilities ---------------------------------------------------

@sound("weapons", 5)
def pistol_shot(rng, i):
    p = spread(rng, 0.07)
    zap = fm(drop(0.22, 3000 * p, 240 * p, 0.028), 1.51, 3.0 * decay(0.22, 0.05), 0.22) * decay(0.22, 0.045)
    blast = band(noise(rng, 0.2), 700, 6500) * decay(0.2, 0.028, 0.0005)
    x = layers((click(rng, 0.03, 3000), 0.6), (thump(0.26, 330 * p, 52, 0.022, 0.06, 3.0), 1.0),
        (drive(zap, 2.0), 0.55), (blast, 0.55), (struck(rng, 0.2, body(1150 * p, BAR), 0.02, 0.6), 0.18, 0.012))
    return finish(room(rng, x, 0.4, 0.3), 1.9)


@sound("weapons", 4)
def knife_swing(rng, i):
    p = spread(rng, 0.12)
    s, top = 0.26, rng.uniform(0.075, 0.095)
    air = moving(noise(rng, s), glide(s, (0, 600 * p), (top, 3000 * p), (s, 800 * p)), 2.0) * swell(s, top, 2.5, 2.5)
    edge = moving(noise(rng, s), glide(s, (0, 2200), (top, 7000 * p), (s, 3000)), 7.0) * swell(s, top, 4.0, 3.0)
    ring = struck(rng, 0.4, body(3150 * p, BAR[:4]), 0.07, 0.8) * points(0.4, (0, 0), (0.03, 1), (0.4, 1))
    return finish(room(rng, layers((air, 1.0), (edge, 0.3), (ring, 0.13, top * 0.6)), 0.25, 0.15), 1.3, 120.0, presence=0.0)


@sound("weapons", 4)
def spear_swing(rng, i):
    # Loudest at 0.235 s, when the blade lands.
    p, s, top = spread(rng, 0.1), 0.6, 0.235
    low = moving(noise(rng, s, -2.0), glide(s, (0, 130 * p), (top, 780 * p), (s, 170 * p)), 1.8) * swell(s, top, 2.2, 2.2)
    air = moving(noise(rng, s), glide(s, (0, 500 * p), (top, 3100 * p), (s, 700 * p)), 2.6) * swell(s, top, 3.0, 3.0)
    flutter = 1.0 - 0.35 * (0.5 + 0.5 * sine(glide(s, (0, 14), (top, 34), (s, 16)), s))
    hum = ghost(rng, [E3 * 0.5, B2], s, top)
    steel = struck(rng, 0.5, body(1900 * p, BAR[:4]), 0.1, 0.8) * points(0.5, (0, 0), (0.05, 1), (0.5, 1))
    x = layers((low * flutter, 1.0), (air * flutter, 0.6), (hum, 0.22), (steel, 0.08, 0.17))
    return finish(room(rng, x, 0.35, 0.18), 1.4, 60.0)


@sound("weapons", 4)
def spear_hit(rng, i):
    p = spread(rng, 0.08)
    crunch = grains(rng, 0.16, points(0.16, (0, 1500), (0.05, 700), (0.16, 0)), 500, 3800, 0.004)
    meat = lowpass(noise(rng, 0.22), 1100) * decay(0.22, 0.038, 0.001)
    steel = struck(rng, 0.6, body(430 * p, PLATE), 0.11, 0.55)
    x = layers((click(rng, 0.03, 2200, 0.003), 0.7), (thump(0.5, 175 * p, 41, 0.045, 0.13, 3.2), 1.1),
        (meat, 0.75), (crunch, 0.55, 0.004), (steel, 0.26), (thump(0.3, 90, 38, 0.05, 0.09), 0.4, 0.05))
    return finish(room(rng, x, 0.55, 0.3, 120.0, 3500.0), 2.2)


@sound("weapons", 4)
def bolt_cast(rng, i):
    # Ghostly liquid lightning thrown from the hand: a breath, a crack and a chord that hangs in the air.
    p, s = spread(rng, 0.06), 0.55
    zap = fm(glide(s, (0, 420 * p), (0.03, 2500 * p), (0.2, 480 * p), (s, 320 * p)), 2.02, 4.0 * decay(s, 0.09), s)
    air = moving(noise(rng, s), glide(s, (0, 600), (0.04, 4200 * p), (s, 700)), 3.0) * swell(s, 0.03, 1.0, 3.0)
    sparks = highpass(grains(rng, 0.35, points(0.35, (0, 900), (0.12, 350), (0.35, 20)), 2500, 9000, 0.002), 1500)
    choir = ghost(rng, [E5, B5, E6 if i % 2 else FS5 * 2], s, 0.06)
    x = layers((click(rng, 0.02, 3500), 0.4), (thump(0.3, 240, 62, 0.03, 0.08), 0.75), (zap * decay(s, 0.085, 0.002), 0.55),
        (air, 0.6), (sparks, 0.35, 0.01), (choir, 0.28), (bubbles(rng, 0.3, 60, 500, 1800, 0.025), 0.2, 0.05))
    return finish(room(rng, x, 0.9, 0.42, 400.0, 7500.0), 1.6)


@sound("weapons", 3)
def dash(rng, i):
    # The push off the leg first, the take-off 0.12 s in.
    p, s = spread(rng, 0.08), 0.5
    air = moving(noise(rng, s, -1.5), glide(s, (0, 260), (0.13, 3000 * p), (s, 330)), 1.5) * swell(s, 0.13, 3.0, 2.6)
    jet = drive(moving(noise(rng, 0.32), glide(0.32, (0, 1800), (0.32, 240)), 1.0, "low"), 2.5) * decay(0.32, 0.09, 0.008)
    trail = ghost(rng, [B4, E5, B5], 0.42, 0.05) * glide(0.42, (0, 1.0), (0.42, 0.5))
    x = layers((air, 0.9), (jet, 0.7, 0.115), (thump(0.35, 150 * p, 44, 0.05, 0.1), 0.9, 0.115), (trail, 0.2, 0.12))
    return finish(room(rng, x, 0.45, 0.25), 1.6)


@sound("weapons")
def ability_denied(rng, i):
    beep = lambda f: drive(saw(f, 0.075) + sine(f * 0.5, 0.075), 1.5) * points(0.075, (0, 0), (0.004, 1), (0.05, 0.8), (0.075, 0))
    x = layers((lowpass(beep(E3), 1800), 1.0), (lowpass(beep(E3 / 1.0595), 1400), 0.9, 0.085))
    return finish(x, 1.2, 80.0)


@sound("weapons", loop=True)
def slide(rng, i):
    # The hero glides on a layer of ghostly liquid: a wet rush, bubbles, a low hum under it.
    s = 3.0
    rush = loop_noise(rng, s, bump(900, 1.1)) * loop_drift(rng, s, 0.6, 1.0, 9)
    hiss = loop_noise(rng, s, bump(4200, 0.7)) * loop_drift(rng, s, 0.3, 1.0, 12)
    wet = bubbles(rng, s, 55, 350, 1500, 0.02, loop=True)
    grit = grains(rng, s, 130, 900, 4000, 0.003, loop=True)
    hum = sum(loop_sine(f, s) for f in (E2, B2, B2 * 1.004, E3))
    return blend((rush, 1.0), (hiss, 0.35), (wet, 0.45), (grit, 0.3), (hum, 0.22))


# --- Hits --------------------------------------------------------------------

@sound("hits", 6)
def hit(rng, i):
    p = spread(rng, 0.13)
    shell = struck(rng, 0.12, body(620 * p, BAR[:4]), 0.013, 0.6, 0.05)
    crack = band(noise(rng, 0.1), 1300, 6000) * decay(0.1, 0.012, 0.0004)
    wet = bubbles(rng, 0.14, 160, 300, 1200, 0.012)
    x = layers((click(rng, 0.02, 2600), 0.6), (thump(0.2, 230 * p, 62, 0.02, 0.05, 2.6), 1.0), (crack, 0.6),
        (shell, 0.4), (wet, 0.22, 0.01), (grains(rng, 0.1, 500, 1200, 4500, 0.003), 0.3, 0.006))
    return finish(room(rng, x, 0.18, 0.15), 1.9, 45.0)


@sound("hits", 4)
def hit_crit(rng, i):
    p = spread(rng, 0.08)
    crack = band(noise(rng, 0.16), 900, 8000) * decay(0.16, 0.022, 0.0004)
    # The ring says "crit": the same bright E every time, only its colour changes.
    ring = bell(rng, E6, 0.6, 0.13, rng.uniform(1.2, 2.2))
    steel = struck(rng, 0.4, body(820 * p, PLATE), 0.06, 0.75)
    x = layers((click(rng, 0.03, 2400, 0.003), 0.8), (thump(0.4, 250 * p, 46, 0.03, 0.1, 3.2), 1.1), (crack, 0.75),
        (steel, 0.35), (ring, 0.38, 0.008), (grains(rng, 0.2, 700, 1000, 5000, 0.004), 0.4, 0.008))
    return finish(room(rng, x, 0.45, 0.28), 2.1, 40.0)


@sound("hits", 2)
def kill(rng, i):
    # Quiet, over the enemy's own death: two ghostly notes up.
    x = layers((thump(0.25, 190, 55, 0.03, 0.06), 0.6), (bell(rng, B5, 0.35, 0.06, 0.8), 0.5),
        (bell(rng, E6 if i == 0 else G6, 0.55, 0.12, 0.9), 0.75, 0.055), (ghost(rng, [E5, B5], 0.4, 0.08), 0.2))
    return finish(room(rng, x, 0.6, 0.35, 500.0, 8000.0), 1.2)


@sound("hits", 4)
def hurt(rng, i):
    p = spread(rng, 0.1)
    plate = struck(rng, 0.5, body(210 * p, PLATE), 0.075, 0.6, 0.03)
    grit = grains(rng, 0.2, points(0.2, (0, 900), (0.2, 0)), 700, 3500, 0.004)
    x = layers((click(rng, 0.03, 1800, 0.003), 0.6), (thump(0.4, 160 * p, 48, 0.035, 0.09, 3.0), 1.1), (plate, 0.6),
        (lowpass(noise(rng, 0.2), 1600) * decay(0.2, 0.03), 0.6), (grit, 0.35, 0.01))
    return finish(room(rng, x, 0.3, 0.2, 150.0, 3500.0), 2.0)


@sound("hits", loop=True)
def low_health(rng, i):
    # A heartbeat, 72 a minute; its attack has overtones, or a laptop would play silence.
    s = 60.0 / 72.0 * 2.0
    def beat(f, gain):
        knock = band(noise(rng, 0.2), 120, 500) * decay(0.2, 0.02, 0.004)
        return layers((drive(sine(drop(0.3, f * 1.7, f, 0.03), 0.3) * decay(0.3, 0.075, 0.006), 3.0), gain), (knock, gain * 0.35))
    x = np.zeros(samples(s))
    for k in range(2):
        for at, f, gain in ((0.0, 52, 1.0), (0.2, 62, 0.7)):
            b = beat(f, gain)
            start = samples(k * s / 2.0 + at + 0.02)
            x[start:start + len(b)] += b
    return shelf(shelf(x, 170.0, -9.0, False), 250.0, 6.0, True)


@sound("hits")
def player_died(rng, i):
    s = 1.7
    down = lowpass(saw(glide(s, (0, E3), (0.25, 120), (s, 24)), s) + saw(glide(s, (0, E3 * 1.01), (0.3, 117), (s, 23)), s), 1500)
    down *= points(s, (0, 0), (0.02, 1), (0.7, 0.6), (s, 0)) * (1.0 - 0.4 * (0.5 + 0.5 * sine(glide(s, (0, 30), (s, 5)), s)))
    fall = layers((thump(0.5, 130, 38, 0.05, 0.13, 3.0), 1.0), (struck(rng, 0.5, body(180, PLATE), 0.08), 0.4),
        (lowpass(noise(rng, 0.3), 900) * decay(0.3, 0.05), 0.5))
    x = layers((fall, 1.0), (down, 0.55, 0.03), (fall, 0.55, 0.38), (ghost(rng, [E4, G4, B4], 1.4, 0.25), 0.3, 0.1),
        (grains(rng, 0.5, 120, 800, 3000), 0.15, 0.4))
    return finish(room(rng, x, 1.8, 0.45, 150.0, 4000.0), 1.6)


@sound("hits")
def player_revived(rng, i):
    s = 0.9
    rise = moving(noise(rng, s), glide(s, (0, 300), (0.75, 6500), (s, 5000)), 3.0) * swell(s, 0.72, 2.5, 1.5)
    notes = [(bell(rng, f, 1.0, 0.22, 0.8), 0.5 + 0.12 * k, 0.13 * k) for k, f in enumerate((E4, B4, E5, G5, B5))]
    x = layers((rise, 0.4), (ghost(rng, [E4, B4, E5], 1.5, 0.75), 0.5), (thump(0.5, 110, 55, 0.08, 0.15), 0.6, 0.66), *notes)
    return finish(room(rng, x, 1.4, 0.45, 300.0, 8000.0), 1.3)


@sound("hits")
def barrier_gain(rng, i):
    s = 0.6
    x = layers((moving(noise(rng, s), glide(s, (0, 500), (0.25, 5000), (s, 2500)), 4.0) * swell(s, 0.22, 1.5, 2.0), 0.4),
        (ghost(rng, [E4, B4, FS5], s, 0.2), 0.6), (bell(rng, B5, 0.7, 0.15), 0.3, 0.12), (thump(0.3, 90, 140, 0.1, 0.1), 0.4))
    return finish(room(rng, x, 0.7, 0.35, 300.0, 8000.0), 1.3)


@sound("hits", 3)
def barrier_hit(rng, i):
    p = spread(rng, 0.08)
    pulse = fm(drop(0.3, 900 * p, 330, 0.05), 1.41, 2.5 * decay(0.3, 0.05), 0.3) * decay(0.3, 0.06)
    x = layers((click(rng, 0.02, 4000), 0.5), (struck(rng, 0.35, body(1450 * p, GLASS), 0.05, 0.7, 0.03), 0.8),
        (pulse, 0.55), (thump(0.2, 210, 80, 0.03, 0.05), 0.7))
    return finish(room(rng, x, 0.4, 0.3, 500.0, 8000.0), 1.5)


@sound("hits")
def barrier_break(rng, i):
    shards = sum(np.pad(struck(rng, 0.35, body(rng.uniform(1500, 4800), GLASS), rng.uniform(0.015, 0.05), 0.7) * rng.uniform(0.2, 1),
        (at, samples(0.9) - at - samples(0.35))) for at in (rng.beta(1, 3.5, 34) * samples(0.5)).astype(int))
    down = fm(glide(0.6, (0, 1300), (0.6, 90)), 1.5, 3.0 * decay(0.6, 0.2), 0.6) * decay(0.6, 0.14)
    x = layers((click(rng, 0.03, 2500, 0.004), 0.8), (shards, 0.9), (thump(0.5, 190, 45, 0.05, 0.12), 0.95), (down, 0.35),
        (band(noise(rng, 0.2), 2500, 9000) * decay(0.2, 0.03), 0.4))
    return finish(room(rng, x, 0.8, 0.35, 400.0, 8000.0), 1.6)


# --- Status effects ----------------------------------------------------------

@sound("effects", 4)
def chain_arc(rng, i):
    s = rng.uniform(0.3, 0.38)
    # Lightning is a stuttering row of cracks, not a tone.
    gate = (wander(rng, s, 55.0, 0.0, 1.0) > 0.42) * points(s, (0, 1), (s * 0.6, 0.6), (s, 0))
    buzz = highpass(drive(saw(wander(rng, s, 40.0, 70, 190), s), 3.0), 900) * lowpass(gate, 900)
    cracks = grains(rng, s, points(s, (0, 1600), (s * 0.5, 600), (s, 40)), 1800, 10000, 0.0018)
    zap = fm(wander(rng, s, 35.0, 700, 3600), 2.7, 4.0, s) * lowpass(gate, 700) * decay(s, s * 0.35)
    x = layers((click(rng, 0.02, 3000), 0.8), (cracks, 0.9), (buzz, 0.45), (zap, 0.4), (thump(0.2, 260, 70, 0.02, 0.05), 0.6))
    return finish(room(rng, x, 0.35, 0.22, 500.0, 8000.0), 1.7, 60.0)


@sound("effects", 2)
def burn(rng, i):
    s = 0.6
    whoosh = moving(noise(rng, s, -2.5), glide(s, (0, 180), (0.09, 1500 * spread(rng, 0.15)), (s, 350)), 0.8, "low") * swell(s, 0.07, 1.0, 2.5)
    fire = whoosh * (1.0 + 0.6 * wander(rng, s, 26.0, -1.0, 1.0))
    x = layers((fire, 1.0), (thump(0.3, 120, 50, 0.05, 0.08), 0.5),
        (grains(rng, s, points(s, (0, 260), (s, 30)), 1200, 6000, 0.002), 0.5))
    return finish(room(rng, x, 0.25, 0.12), 1.7)


@sound("effects", 2)
def poison(rng, i):
    s = 0.6
    hiss = band(noise(rng, s), 2800, 8500) * swell(s, 0.06, 1.0, 2.0) * wander(rng, s, 30.0, 0.4, 1.0)
    x = layers((bubbles(rng, s, points(s, (0, 130), (s, 15)), 220, 1100, 0.03), 1.0), (hiss, 0.3),
        (lowpass(noise(rng, 0.12), 700) * decay(0.12, 0.025, 0.004), 0.5))
    return finish(room(rng, x, 0.25, 0.15), 1.4, 90.0)


@sound("effects", 2)
def bleed(rng, i):
    s = 0.2
    slash = moving(noise(rng, s), glide(s, (0, 6500), (s, 1300)), 1.6) * swell(s, 0.03, 1.0, 2.5)
    x = layers((slash, 0.7), (bubbles(rng, 0.25, 170, 260, 1000, 0.016), 0.8, 0.03),
        (lowpass(noise(rng, 0.12), 1000) * decay(0.12, 0.02, 0.003), 0.8, 0.02))
    return finish(room(rng, x, 0.15, 0.1), 1.6, 80.0)


@sound("effects")
def slow(rng, i):
    s = 0.7
    f = glide(s, (0, 260), (s, 58)) * (1.0 + 0.12 * sine(glide(s, (0, 14), (s, 4)), s))
    x = layers((lowpass(saw(f, s), 700) * decay(s, 0.25, 0.01), 0.8), (sine(f * 0.5, s) * decay(s, 0.25, 0.01), 0.7),
        (moving(noise(rng, s), glide(s, (0, 2600), (s, 250)), 3.0) * decay(s, 0.2, 0.01), 0.35))
    return finish(room(rng, x, 0.4, 0.25), 1.5)


@sound("effects", 2)
def freeze(rng, i):
    s = 0.7
    ice = grains(rng, s, points(s, (0, 900), (0.12, 350), (s, 10)), 2200, 8500, 0.005)
    rings = layers(*[(struck(rng, 0.4, body(rng.uniform(1900, 4200), GLASS), 0.05, 0.8), rng.uniform(0.2, 0.7), rng.uniform(0, 0.3)) for _ in range(9)])
    frost = band(noise(rng, s), 5000, 12000) * swell(s, 0.1, 1.0, 2.5)
    x = layers((click(rng, 0.02, 3000), 0.5), (ice, 0.8), (rings, 0.7), (frost, 0.3), (thump(0.25, 170, 65, 0.03, 0.06), 0.65))
    return finish(room(rng, x, 0.7, 0.35, 700.0, 10000.0), 1.4)


@sound("effects")
def stun(rng, i):
    s = 0.8
    ring = (sine(E6, s) + sine(E6 * 1.012, s) + 0.5 * sine(B6, s)) * decay(s, 0.22, 0.003)
    x = layers((chain_arc(rng, 0), 0.7), (ring, 0.45, 0.02), (thump(0.3, 200, 60, 0.03, 0.08), 0.8))
    return finish(room(rng, x, 0.5, 0.25), 1.5)


@sound("effects", 2)
def armor_break(rng, i):
    p = spread(rng, 0.1)
    bits = layers(*[(struck(rng, 0.25, body(rng.uniform(700, 2200), BAR[:4]), 0.03, 0.6), rng.uniform(0.2, 0.6), rng.uniform(0.05, 0.3)) for _ in range(7)])
    x = layers((click(rng, 0.03, 2000, 0.004), 0.8), (struck(rng, 0.6, body(290 * p, PLATE), 0.1, 0.7, 0.04), 0.9),
        (grains(rng, 0.12, 1400, 900, 5000, 0.004), 0.7), (bits, 0.4), (thump(0.3, 150, 50, 0.04, 0.08), 0.8))
    return finish(room(rng, x, 0.4, 0.22), 1.9)


# --- Movement ----------------------------------------------------------------

@sound("movement", 8)
def step(rng, i):
    p = spread(rng, 0.14)
    heel = thump(0.12, 125 * p, 58, 0.015, 0.026, 1.8)
    gravel = grains(rng, 0.15, points(0.15, (0, 700), (0.03, 250), (0.07, 480), (0.15, 0)), 900, 5200, 0.0025)
    scuff = band(noise(rng, 0.14), 500, 2600 * p) * points(0.14, (0, 0), (0.006, 1), (0.04, 0.25), (0.065, 0.6), (0.14, 0))
    x = layers((heel, 1.0), (gravel, 0.55, 0.002), (scuff, 0.42), (heel * 0.6, 0.35, rng.uniform(0.05, 0.065)))
    return finish(room(rng, x, 0.1, 0.08), 1.4, 50.0)


@sound("movement", 3)
def jump(rng, i):
    p = spread(rng, 0.1)
    cloth = moving(noise(rng, 0.22), glide(0.22, (0, 500), (0.06, 1900 * p), (0.22, 700)), 1.4) * swell(0.22, 0.05, 1.0, 2.0)
    x = layers((cloth, 0.7), (thump(0.15, 95 * p, 150, 0.05, 0.04), 0.7), (grains(rng, 0.09, 900, 900, 4500, 0.0025), 0.5))
    return finish(x, 1.4, 60.0)


@sound("movement", 2)
def jump_double(rng, i):
    s = 0.36
    jet = drive(moving(noise(rng, s), glide(s, (0, 900), (0.05, 4200), (s, 350)), 1.0, "low"), 2.2) * decay(s, 0.085, 0.006)
    x = layers((jet, 0.9), (thump(0.3, 85, 210, 0.09, 0.09), 0.8), (ghost(rng, [E5, B5], s, 0.05), 0.22), (click(rng, 0.02, 2000), 0.3))
    return finish(room(rng, x, 0.35, 0.22), 1.6)


@sound("movement", 4)
def land(rng, i):
    p = spread(rng, 0.1)
    gravel = grains(rng, 0.35, points(0.35, (0, 1300), (0.06, 500), (0.35, 10)), 700, 4500, 0.0035)
    x = layers((thump(0.35, 135 * p, 44, 0.03, 0.075, 2.6), 1.1), (lowpass(noise(rng, 0.2), 1300) * decay(0.2, 0.03), 0.7),
        (gravel, 0.5, 0.003), (struck(rng, 0.2, body(240 * p, PLATE[:6]), 0.025), 0.22), (thump(0.15, 110, 55, 0.02, 0.035), 0.4, 0.055))
    return finish(room(rng, x, 0.25, 0.14, 150.0, 3000.0), 1.8)


# --- Enemies -----------------------------------------------------------------

@sound("enemies", 4)
def spider_attack(rng, i):
    # Two fangs close, a hiss behind them.
    p = spread(rng, 0.12)
    def fang(f):
        return layers((click(rng, 0.02, 2500), 0.6), (struck(rng, 0.1, body(f, BAR[:4]), 0.011, 0.7, 0.04), 1.0),
            (grains(rng, 0.04, 1800, 1500, 6000, 0.002), 0.6))
    s = 0.24
    hiss = moving(noise(rng, s), glide(s, (0, 3200 * p), (0.07, 5800 * p), (s, 2600)), 2.5) * swell(s, 0.06, 1.2, 2.0) * wander(rng, s, 45, 0.4, 1)
    x = layers((hiss, 0.45), (fang(980 * p), 0.8, 0.045), (fang(720 * p), 1.0, 0.085), (thump(0.12, 210, 80, 0.02, 0.03), 0.6, 0.085))
    return finish(room(rng, x, 0.2, 0.15), 1.7, 90.0)


@sound("enemies", 5)
def spider_death(rng, i):
    # The shell cracks, the inside follows, a last screech.
    p, s = spread(rng, 0.13), 0.34
    shell = grains(rng, 0.2, points(0.2, (0, 2200), (0.05, 900), (0.2, 0)), 700, 4200, 0.005)
    screech = band(fm(glide(s, (0, 1500 * p), (0.05, 2300 * p), (s, 520 * p)), 0.51, 3.5, s), 700, 6000)
    screech *= swell(s, 0.05, 0.8, 1.8) * wander(rng, s, 60.0, 0.3, 1.0)
    squish = bubbles(rng, 0.4, points(0.4, (0, 260), (0.4, 15)), 200, 1000, 0.022)
    x = layers((click(rng, 0.02, 2200, 0.003), 0.6), (shell, 0.95), (struck(rng, 0.12, body(520 * p, BAR[:4]), 0.018, 0.5, 0.05), 0.5),
        (thump(0.25, 190 * p, 55, 0.025, 0.055, 2.6), 1.0), (squish, 0.6, 0.02), (screech, 0.3, 0.015),
        (lowpass(noise(rng, 0.16), 1100) * decay(0.16, 0.03, 0.003), 0.6, 0.015))
    return finish(room(rng, x, 0.25, 0.16), 1.9, 45.0)


def stones(rng, seconds, count, low=140.0, high=700.0, late=2.0):
    """Rocks knocking on rocks."""
    parts = []
    for _ in range(count):
        f = np.exp(rng.uniform(np.log(low), np.log(high)))
        at = seconds * rng.beta(1.0, late)
        hit_ = layers((struck(rng, 0.14, body(f, [1.0, 1.47, 2.09, 2.56, 3.7]), 0.014 * (300.0 / f) ** 0.5, 0.5, 0.06), 1.0),
            (band(noise(rng, 0.05), 600, 4000) * decay(0.05, 0.006), 0.6))
        parts.append((hit_, rng.uniform(0.25, 1.0), at))
    return layers(*parts)


STONE_THROAT = [(260, 160, 1.0), (620, 260, 0.6), (1500, 700, 0.25)]


@sound("enemies", 3)
def golem_throw(rng, i):
    # A heave of effort from a throat of stone, then the boulder leaves.
    p, s = spread(rng, 0.08), 0.6
    grunt = voice(rng, glide(s, (0, 62 * p), (0.16, 92 * p), (s, 48 * p)), s, STONE_THROAT, 0.6, 0.35) * swell(s, 0.16, 1.2, 1.8)
    heave = moving(noise(rng, 0.5, -2.0), glide(0.5, (0, 150), (0.2, 750), (0.5, 180)), 1.3) * swell(0.5, 0.2, 2.0, 2.0)
    x = layers((drive(grunt, 2.0), 1.0), (heave, 0.6, 0.06), (stones(rng, 0.35, 9), 0.4), (thump(0.4, 80, 40, 0.06, 0.12), 0.6, 0.1))
    return finish(room(rng, x, 0.6, 0.3, 120.0, 3000.0), 1.7)


@sound("enemies", 4)
def boulder_impact(rng, i):
    p = spread(rng, 0.1)
    dust = moving(noise(rng, 0.7, -1.5), glide(0.7, (0, 3500), (0.7, 280)), 0.7, "low") * decay(0.7, 0.14, 0.003)
    x = layers((click(rng, 0.03, 1500, 0.004), 0.7), (thump(0.7, 150 * p, 36, 0.05, 0.17, 3.4), 1.2), (dust, 0.75),
        (stones(rng, 0.65, 26, 160, 1100, 2.6), 0.75), (grains(rng, 0.6, points(0.6, (0, 1300), (0.15, 400), (0.6, 10)), 500, 3500, 0.005), 0.5))
    return finish(room(rng, x, 0.8, 0.3, 100.0, 3000.0), 2.1)


@sound("enemies", 3)
def golem_death(rng, i):
    # He groans and comes apart, stone by stone.
    p, s = spread(rng, 0.08), 1.0
    groan = voice(rng, glide(s, (0, 88 * p), (0.2, 74 * p), (s, 34)), s, STONE_THROAT, 0.7, 0.4) * swell(s, 0.12, 0.8, 1.4)
    rubble = layers((stones(rng, 1.1, 48, 110, 800, 1.5), 1.0), (grains(rng, 1.2, points(1.2, (0, 500), (0.3, 1000), (1.2, 10)), 350, 3000, 0.006), 0.6))
    x = layers((drive(groan, 2.0), 0.75), (rubble, 0.8, 0.12), (thump(0.7, 120, 36, 0.06, 0.18, 3.0), 0.9, 0.02),
        (thump(0.7, 95, 33, 0.07, 0.2, 3.0), 1.0, 0.42), (lowpass(noise(rng, 1.0, -2.0), 1200) * swell(1.0, 0.3, 1.0, 2.0), 0.4, 0.2))
    return finish(room(rng, x, 0.9, 0.28, 100.0, 3000.0), 1.8)


@sound("enemies", 4)
def wisp_shot(rng, i):
    # A living fire spits a part of itself.
    p, s = spread(rng, 0.1), 0.5
    roar = moving(noise(rng, s, -1.5), glide(s, (0, 380), (0.05, 2700 * p), (s, 420)), 1.1) * swell(s, 0.045, 0.8, 2.6)
    roar *= 1.0 + 0.5 * wander(rng, s, 32.0, -1.0, 1.0)
    cry = fm(glide(s, (0, 520 * p), (0.06, 1080 * p), (s, 330 * p)), 1.005, 1.6, s) * swell(s, 0.05, 0.8, 2.6)
    x = layers((roar, 1.0), (cry, 0.32), (thump(0.3, 210 * p, 62, 0.03, 0.07), 0.8),
        (grains(rng, 0.4, points(0.4, (0, 420), (0.4, 20)), 1500, 7000, 0.002), 0.35, 0.02))
    return finish(room(rng, x, 0.45, 0.25), 1.6, 50.0)


@sound("enemies", 4)
def fireball_impact(rng, i):
    p, s = spread(rng, 0.1), 0.45
    burst = moving(noise(rng, s), glide(s, (0, 6000), (0.06, 1800 * p), (s, 260)), 0.8, "low") * decay(s, 0.075, 0.002)
    x = layers((click(rng, 0.02, 2200, 0.003), 0.5), (burst, 1.0), (thump(0.35, 175 * p, 50, 0.035, 0.09, 2.6), 1.0),
        (grains(rng, s, points(s, (0, 700), (0.1, 260), (s, 15)), 1000, 6500, 0.0025), 0.5, 0.01))
    return finish(room(rng, x, 0.35, 0.2), 1.9, 40.0)


@sound("enemies", 3)
def wisp_death(rng, i):
    # The fire is sucked in, bursts and goes out with a wail.
    p, s = spread(rng, 0.08), 0.9
    suck = moving(noise(rng, 0.14), glide(0.14, (0, 700), (0.14, 5000)), 2.0) * points(0.14, (0, 0), (0.13, 1), (0.14, 0)) ** 2
    blast = moving(noise(rng, s, -1.0), glide(s, (0, 7000), (0.1, 1600), (s, 180)), 0.7, "low") * decay(s, 0.15, 0.002)
    wail = (fm(glide(s, (0, 1250 * p), (0.12, 980 * p), (s, 210)), 1.007, 1.4, s) + 0.6 * sine(glide(s, (0, 1880 * p), (s, 330)), s))
    wail *= swell(s, 0.05, 0.7, 2.0) * (1.0 - 0.3 * (0.5 + 0.5 * sine(13.0, s)))
    x = layers((suck, 0.35), (blast, 1.0, 0.13), (thump(0.6, 160 * p, 38, 0.05, 0.15, 3.0), 1.1, 0.13), (wail, 0.3, 0.12),
        (grains(rng, 0.8, points(0.8, (0, 800), (0.2, 220), (0.8, 15)), 900, 6500, 0.003), 0.5, 0.14))
    return finish(room(rng, x, 0.7, 0.28), 1.9)


# --- The boss ----------------------------------------------------------------

GUARDIAN_THROAT = [(150, 110, 1.0), (430, 200, 0.8), (980, 420, 0.5), (2400, 900, 0.2)]


@sound("boss")
def boss_warning(rng, i):
    # Two rising alarm notes: something is about to land. It must cut through everything.
    s = 0.17
    def note(f):
        x = drive(saw(glide(s, (0, f), (s, f * 1.12)), s) + saw(glide(s, (0, f * 1.5), (s, f * 1.68)), s), 2.0)
        return layers((lowpass(x, 4500) * points(s, (0, 0), (0.006, 1), (0.12, 0.9), (s, 0)), 1.0), (thump(0.15, 180, 90, 0.03, 0.05), 0.5))
    x = layers((note(E5), 0.85), (note(B5), 1.0, 0.2))
    return finish(room(rng, x, 0.5, 0.25), 1.4, 90.0)


@sound("boss", 3)
def boss_roar(rng, i):
    p, s = spread(rng, 0.07), 2.0
    pitch = glide(s, (0, 52 * p), (0.3, 86 * p), (1.0, 70 * p), (s, 34))
    env = points(s, (0, 0), (0.12, 0.8), (0.35, 1), (1.1, 0.8), (s, 0))
    throat = drive(voice(rng, pitch, s, GUARDIAN_THROAT, 0.75, 0.5), 2.5) * env
    high = band(fm(pitch * 6.0, 0.505, 4.0, s), 500, 3500) * env ** 2 * wander(rng, s, 40.0, 0.3, 1.0)
    x = layers((throat, 1.0), (high, 0.28), (sine(pitch * 0.5, s) * env, 0.6), (stones(rng, 1.6, 30, 110, 600, 1.2), 0.3, 0.1),
        (lowpass(noise(rng, s, -2.0), 500) * env, 0.4))
    return finish(room(rng, x, 2.0, 0.4, 90.0, 3500.0), 1.9)


@sound("boss", 3)
def boss_slam(rng, i):
    p = spread(rng, 0.07)
    blast = moving(noise(rng, 1.1, -2.0), glide(1.1, (0, 5000), (0.12, 1000), (1.1, 110)), 0.7, "low") * decay(1.1, 0.24, 0.002)
    x = layers((click(rng, 0.04, 1200, 0.006), 0.8), (thump(1.2, 130 * p, 29, 0.07, 0.32, 4.0), 1.3), (blast, 0.8),
        (stones(rng, 1.0, 44, 100, 900, 2.0), 0.65), (thump(0.6, 70, 35, 0.06, 0.18, 3.0), 0.5, 0.11),
        (grains(rng, 1.0, points(1.0, (0, 1500), (0.2, 500), (1.0, 5)), 400, 3000, 0.006), 0.4))
    return finish(room(rng, x, 1.5, 0.35, 80.0, 2800.0), 2.2, 26.0, bass=-5.0)


@sound("boss")
def boss_death(rng, i):
    s = 2.6
    pitch = glide(s, (0, 95), (0.4, 80), (s, 22))
    env = points(s, (0, 0), (0.08, 1), (1.2, 0.8), (s, 0))
    groan = drive(voice(rng, pitch, s, GUARDIAN_THROAT, 0.85, 0.5), 2.5) * env
    falls = [(thump(0.9, 120 - 12 * k, 30, 0.07, 0.25, 3.5), 0.7 + 0.1 * k, at) for k, at in enumerate((0.05, 0.75, 1.35, 1.8, 2.5))]
    rubble = layers((stones(rng, 3.2, 120, 90, 800, 1.2), 1.0), (grains(rng, 3.2, points(3.2, (0, 500), (1.8, 900), (3.2, 5)), 300, 2800, 0.007), 0.6))
    x = layers((groan, 0.85), (rubble, 0.7, 0.2), (lowpass(noise(rng, 2.0, -2.5), 700) * decay(2.0, 0.6, 0.01), 0.8, 2.5),
        (ghost(rng, [E3, B3, E4], 2.6, 0.9), 0.3, 1.6), *falls)
    return finish(room(rng, x, 2.5, 0.4, 80.0, 3000.0), 1.8, 26.0, bass=-5.0)


# --- World and items ---------------------------------------------------------

@sound("world", 3)
def chest_open(rng, i):
    # A latch, a breath of pressure, the lid, and a glimmer of what is inside.
    p = spread(rng, 0.07)
    latch = lambda f: layers((click(rng, 0.02, 2500), 0.6), (struck(rng, 0.25, body(f, PLATE), 0.035, 0.6), 1.0), (thump(0.12, 170, 70, 0.02, 0.03), 0.7))
    steam = highpass(moving(noise(rng, 0.5), glide(0.5, (0, 7500), (0.5, 2400)), 1.0), 1500) * decay(0.5, 0.12, 0.012)
    lid = band(saw(wander(rng, 0.4, 12, 60, 95) * p, 0.4), 180, 1500) * swell(0.4, 0.15, 1.0, 1.5)
    x = layers((latch(560 * p), 0.8), (latch(410 * p), 1.0, 0.09), (steam, 0.5, 0.11), (lid, 0.3, 0.16), (latch(230 * p), 0.8, 0.5),
        (ghost(rng, [E5, B5, E6], 0.8, 0.25), 0.22, 0.3), (bell(rng, (B5, E6, G6)[i], 0.8, 0.2, 0.8), 0.22, 0.42))
    return finish(room(rng, x, 0.7, 0.28), 1.5, 45.0)


@sound("world", 3)
def barrel_break(rng, i):
    p = spread(rng, 0.09)
    bits = layers(*[(struck(rng, 0.25, body(rng.uniform(500, 1700), BAR[:4]), 0.03, 0.6), rng.uniform(0.2, 0.7), 0.4 * rng.beta(1, 1.6)) for _ in range(10)])
    x = layers((click(rng, 0.03, 1800, 0.004), 0.7), (struck(rng, 0.6, body(155 * p, PLATE), 0.1, 0.6, 0.04), 0.9),
        (thump(0.4, 140, 48, 0.04, 0.1, 2.6), 0.9), (bits, 0.5, 0.03), (bubbles(rng, 0.4, 90, 250, 900, 0.03), 0.3, 0.05),
        (band(noise(rng, 0.2), 500, 5000) * decay(0.2, 0.03), 0.6))
    return finish(room(rng, x, 0.4, 0.2), 1.8)


@sound("world", 3)
def crate_break(rng, i):
    p = spread(rng, 0.09)
    planks = layers(*[(struck(rng, 0.12, body(rng.uniform(210, 620) * p, [1.0, 1.8, 2.9, 4.3]), 0.016, 0.5, 0.05), rng.uniform(0.3, 1.0), 0.32 * rng.beta(1, 2.5)) for _ in range(13)])
    splinters = grains(rng, 0.3, points(0.3, (0, 2300), (0.08, 700), (0.3, 5)), 900, 5000, 0.003)
    x = layers((click(rng, 0.03, 2000, 0.003), 0.7), (planks, 1.0), (splinters, 0.65), (thump(0.3, 165, 58, 0.03, 0.06), 0.9))
    return finish(room(rng, x, 0.3, 0.18), 1.8, 45.0)


@sound("world")
def chest_denied(rng, i):
    s = 0.13
    buzz = lambda f: lowpass(drive(saw(f, s) + saw(f * 1.012, s), 2.0), 1500) * points(s, (0, 0), (0.005, 1), (0.1, 0.8), (s, 0))
    x = layers((buzz(B2), 0.9), (buzz(E2 * 1.0595), 1.0, 0.15), (struck(rng, 0.15, body(320, PLATE), 0.02), 0.3))
    return finish(x, 1.3, 70.0)


@sound("world", 2)
def item_drop(rng, i):
    x = layers((thump(0.15, 180, 75, 0.02, 0.035), 0.7), (struck(rng, 0.25, body(690 * spread(rng, 0.06), BAR[:4]), 0.03, 0.6), 0.5),
        (bell(rng, (B5, E6)[i], 0.6, 0.12, 0.7), 0.45, 0.03))
    return finish(room(rng, x, 0.4, 0.25), 1.3, 70.0)


@sound("world", 4)
def gold(rng, i):
    # Credits, not coins: two glassy ticks; the variants climb the scale.
    f = (B5, D6, E6, G6)[i]
    x = layers((bell(rng, f, 0.3, 0.035, 1.2), 0.8), (bell(rng, f * 1.5, 0.35, 0.055, 1.0), 1.0, 0.045), (click(rng, 0.01, 5000), 0.2))
    return finish(room(rng, x, 0.25, 0.2, 800.0, 9000.0), 1.1, 300.0, presence=0.0)


def reward(rng, notes, gap, tau, low, shine):
    """A rising run of chimes: the rarer the item, the longer the run and the more there is under it."""
    end = gap * (len(notes) - 1)
    parts = [(bell(rng, f, tau * 5.0, tau, 0.9), 0.55 + 0.45 * k / len(notes), gap * k) for k, f in enumerate(notes)]
    parts.append((click(rng, 0.02, 3000), 0.25))
    parts.append((thump(0.3, 150, 65, 0.03, 0.08), 0.4 + low))
    if low > 0.0:
        parts.append((ghost(rng, [notes[-1] / 4.0, notes[-1] / 2.0, notes[-1] / 1.5], end + tau * 6.0, end + 0.05), low))
        parts.append((thump(0.6, 100, 41, 0.05, 0.18), low * 1.3, end))
    if shine > 0.0:
        s = end + tau * 4.0
        parts.append((highpass(grains(rng, s, points(s, (0, 20), (end, 160), (s, 5)), 4000, 10000, 0.008), 3000), shine))
    return finish(room(rng, layers(*parts), 0.5 + tau * 3.0, 0.35, 400.0, 9000.0), 1.2, 45.0, bass=-5.0, presence=1.0)


@sound("world")
def pickup_white(rng, i):
    return reward(rng, [B5, E6], 0.06, 0.09, 0.0, 0.0)


@sound("world")
def pickup_green(rng, i):
    return reward(rng, [E5, B5, E6], 0.07, 0.13, 0.25, 0.1)


@sound("world")
def pickup_red(rng, i):
    return reward(rng, [E5, G5, B5, D6, E6, B6], 0.075, 0.2, 0.45, 0.2)


@sound("world")
def pickup_yellow(rng, i):
    # The one major chord in the game.
    return reward(rng, [E4, B4, E5, FS5 * 1.12246, B5, E6, FS5 * 2.24492, B6], 0.08, 0.3, 0.6, 0.28)


# --- HUD ---------------------------------------------------------------------

@sound("hud")
def toast(rng, i):
    x = layers((bell(rng, E5, 0.35, 0.05, 0.5), 0.8), (bell(rng, B5, 0.4, 0.07, 0.4), 0.7, 0.06))
    return finish(room(rng, x, 0.3, 0.2, 500.0, 7000.0), 1.1, 150.0)


@sound("hud")
def ally_died(rng, i):
    parts = []
    for k, f in enumerate((B4, G4, E4)):
        s = 0.5
        n = lowpass(saw(f, s) + saw(f * 1.006, s) + saw(f * 0.5, s), 2200) * decay(s, 0.13, 0.006)
        parts.append((n, 0.8 + 0.1 * k, 0.15 * k))
    x = layers((thump(0.5, 110, 45, 0.05, 0.12), 0.7), (ghost(rng, [E4, G4, B4], 1.2, 0.4), 0.3), *parts)
    return finish(room(rng, x, 1.2, 0.35), 1.3, 45.0)


@sound("hud")
def countdown_tick(rng, i):
    x = layers((click(rng, 0.01, 3000), 0.4), (bell(rng, E5, 0.2, 0.035, 0.8), 1.0), (thump(0.1, 220, 110, 0.015, 0.025), 0.6))
    return finish(room(rng, x, 0.2, 0.15), 1.2, 80.0)


@sound("hud")
def pause(rng, i):
    s = 0.7
    f = glide(s, (0, E4), (0.18, E3), (s, E3))
    x = layers((lowpass(saw(f, s) + saw(f * 1.005, s), 1100) * decay(s, 0.16, 0.008), 0.8), (sine(f * 0.5, s) * decay(s, 0.2, 0.008), 0.7),
        (moving(noise(rng, 0.4), glide(0.4, (0, 4000), (0.4, 300)), 2.0) * decay(0.4, 0.09, 0.005), 0.35))
    return finish(room(rng, x, 0.6, 0.25), 1.2, 45.0)


def chord(rng, notes, seconds, cutoff, attack, tau):
    """A slab of synth: three detuned saws a note, the filter closing."""
    x = sum(saw(f * d, seconds, rng.uniform()) for f in notes for d in (0.994, 1.0, 1.007))
    return moving(drive(x / len(notes) / 1.5, 1.4), cutoff, 0.8, "low") * decay(seconds, tau, attack)


@sound("hud")
def run_won(rng, i):
    parts = [(thump(1.0, 120, 41, 0.06, 0.25, 3.0), 0.8), (thump(1.4, 120, 41, 0.06, 0.4, 3.0), 1.0, 0.75)]
    for at, notes, s, tau in ((0.0, (E3, B3, G4), 0.5, 0.25), (0.38, (D4 / 2.0, A4 / 2.0, FS4), 0.5, 0.25),
            (0.75, (E2, E3, B3, E4, G4 * 1.05946, B4), 3.0, 1.0)):
        parts.append((chord(rng, notes, s, glide(s, (0, 4500), (s, 700)), 0.006, tau), 0.75, at))
    parts += [(bell(rng, f, 1.6, 0.35, 0.8), 0.35, 0.75 + 0.11 * k) for k, f in enumerate((E5, B5, E6, B6))]
    parts.append((highpass(noise(rng, 1.6), 3500) * decay(1.6, 0.35, 0.003), 0.22, 0.75))
    return finish(room(rng, layers(*parts), 2.2, 0.35, 150.0, 7000.0), 1.4, bass=-4.0, presence=3.0)


@sound("hud")
def run_lost(rng, i):
    parts = [(thump(1.6, 110, 31, 0.08, 0.45, 3.5), 1.0), (thump(1.8, 90, 27, 0.08, 0.5, 3.5), 0.9, 1.15)]
    parts.append((chord(rng, (E3, G3, B3, E4), 1.3, glide(1.3, (0, 2600), (1.3, 300)), 0.01, 0.6), 0.8))
    s = 2.6
    bend = glide(s, (0, 1.0), (0.6, 1.0), (s, 0.84))
    low = sum(saw(f * d * bend, s, rng.uniform()) for f in (E2, B2, E3 * 1.0595) for d in (0.994, 1.006))
    parts.append((moving(low, glide(s, (0, 1800), (s, 120)), 0.8, "low") * decay(s, 0.9, 0.01), 0.9, 1.15))
    parts.append((ghost(rng, [E4, B4, E5], 3.0, 1.2), 0.25, 0.3))
    return finish(room(rng, layers(*parts), 2.5, 0.4, 100.0, 4000.0), 1.4, 26.0, bass=-4.0, presence=3.0)


# --- Menus: short, soft, dry -------------------------------------------------

@sound("ui")
def ui_hover(rng, i):
    x = layers((sine(B6, 0.04) * decay(0.04, 0.007, 0.001), 0.7), (band(noise(rng, 0.03), 2500, 7000) * decay(0.03, 0.004), 0.3))
    return finish(x, 1.0, 300.0)


@sound("ui", 2)
def ui_click(rng, i):
    x = layers((click(rng, 0.01, 2500), 0.5), (thump(0.08, 420 + 60 * i, 170, 0.008, 0.016), 1.0), (bell(rng, E6, 0.12, 0.018, 0.6), 0.45, 0.004))
    return finish(room(rng, x, 0.08, 0.1), 1.3, 90.0)


@sound("ui")
def ui_back(rng, i):
    x = layers((click(rng, 0.01, 2200), 0.4), (thump(0.1, 330, 110, 0.012, 0.022), 1.0), (bell(rng, B5, 0.12, 0.018, 0.5), 0.35), (bell(rng, E5, 0.15, 0.025, 0.5), 0.45, 0.04))
    return finish(room(rng, x, 0.08, 0.1), 1.3, 80.0)


@sound("ui")
def ui_slider(rng, i):
    return finish(layers((click(rng, 0.01, 3500, 0.001), 0.5), (sine(E6, 0.03) * decay(0.03, 0.005, 0.0008), 0.8)), 1.0, 300.0)


@sound("ui")
def ui_error(rng, i):
    n = lambda f: lowpass(saw(f, 0.16) + saw(f * 1.01, 0.16), 1900) * points(0.16, (0, 0), (0.005, 1), (0.1, 0.7), (0.16, 0))
    x = layers((n(G4), 0.8), (n(E4 / 1.0595), 1.0, 0.13), (thump(0.2, 140, 70, 0.03, 0.05), 0.6, 0.13))
    return finish(room(rng, x, 0.2, 0.15), 1.3, 80.0)


# --- Ambience ----------------------------------------------------------------

@sound("ambience", loop=True)
def amb_planet(rng, i):
    # Stereo: wind that comes and goes on both sides, a drone on E under it, far-off groans of the planet.
    s = 24.0
    gust = loop_drift(rng, s, 0.25, 1.0, 7)
    sides = []
    drone = sum(g * loop_sine(f, s, rng.uniform()) * loop_drift(rng, s, 0.4, 1.0, 4)
        for f, g in ((E2 / 2.0, 0.8), (E2, 1.0), (E2 * 1.003, 0.8), (B2, 0.5), (E3, 0.25)))
    groans = np.zeros(samples(s))
    for k in range(4):
        long = rng.uniform(2.0, 3.2)
        g = band(fm(glide(long, (0, rng.uniform(150, 220)), (long * 0.4, rng.uniform(210, 300)), (long, rng.uniform(90, 140))), 0.5, 1.2, long), 90, 900)
        g = room(rng, g * swell(long, long * 0.35, 2.0, 2.0), 2.5, 1.2, 90.0, 900.0)
        at = samples(s * (k + rng.uniform(0.1, 0.7)) / 4.0)
        np.add.at(groans, (at + np.arange(len(g))) % len(groans), g / np.max(np.abs(g)))
    for _ in range(2):
        low = loop_noise(rng, s, bump(170, 1.1))
        whistle = loop_noise(rng, s, bump(620, 0.16)) * gust ** 2 * loop_drift(rng, s, 0.2, 1.0, 9)
        air = loop_noise(rng, s, bump(2300, 0.8)) * gust ** 1.5
        sides.append(0.9 * low * (0.5 + 0.5 * gust) + 0.4 * whistle + 0.28 * air + 0.07 * drone + 0.09 * groans * rng.uniform(0.6, 1.0))
    return np.stack(sides, axis=1)


@sound("ambience", loop=True)
def amb_pillar(rng, i):
    # A glowing crystal: a glassy chord that beats against itself.
    s = 6.0
    tone_ = sum(g * loop_sine(f, s, rng.uniform()) * loop_drift(rng, s, 0.3, 1.0, 4)
        for f, g in ((E3, 1.0), (E3 * 1.004, 0.8), (B3, 0.7), (E4, 0.5), (B4 * 1.003, 0.35), (E5, 0.25), (FS5, 0.18)))
    return blend((tone_, 1.0), (loop_noise(rng, s, bump(3000, 0.4)) * loop_drift(rng, s, 0.2, 1.0, 10), 0.18))


# -----------------------------------------------------------------------------

def write(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = np.round(np.clip(x, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1 if x.ndim == 1 else x.shape[1])
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(data.tobytes())


def make(name, out):
    path, variants, recipe, loop = RECIPES[name]
    made = [recipe(np.random.default_rng(zlib.crc32(f"{name}/{i}".encode())), i) for i in range(variants)]
    if loop:
        made = [x / np.max(np.abs(x)) * db(-3.0) for x in made]
    # One volume_db serves all variants, so none may stick out: the loud ones come down to the quietest.
    heard = [loudness(x.reshape(len(x), -1), SR) for x in made]
    for i, x in enumerate(made):
        write(os.path.join(out, path + ("_loop" if loop else "_%02d" % (i + 1)) + ".wav"), x * db(min(heard) - heard[i]))
    return variants


def main():
    args = argparse.ArgumentParser(description="Makes the base game's sound effects.")
    args.add_argument("names", nargs="*", help="only these sounds (default: all)")
    args.add_argument("-o", "--out", default=OUT)
    args = args.parse_args()
    unknown = [n for n in args.names if n not in RECIPES]
    if unknown:
        raise SystemExit("no such sound: " + ", ".join(unknown))
    names = args.names or list(RECIPES)
    with multiprocessing.Pool(min(4, len(names))) as pool:
        counts = pool.starmap(make, [(name, args.out) for name in names], chunksize=1)
    print("%d sounds, %d files" % (len(names), sum(counts)))


if __name__ == "__main__":
    main()
