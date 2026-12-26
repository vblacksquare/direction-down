#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.4.6", "scipy==1.17.1", "soundfile==0.14.0"]
# ///
"""Makes every sound effect of the base game.

Blows, shots, creatures and footsteps are cut from recordings: recorded.py. Everything with a note in it, the
loops and the menus are synthesized here from layers. Without the recordings (fetch.py downloads them) only these are made.

    uv run tools/sounds/make_sounds.py              # all of them into mods/core/sounds
    uv run tools/sounds/make_sounds.py hit step     # only these
    uv run tools/sounds/make_sounds.py -o /tmp/s    # somewhere else

A one-shot is built like a real one: a click (the first millisecond), a body (what was struck), a low thump
(its weight) and a tail (the place). Each variant has its own random seed, so a file is the same on every run
and changing one recipe leaves the others alone. Notes are in E minor, the key of tools/music/compose.py.
Check the result with tools/sounds/measure.py. Needs uv (or Python with numpy and scipy).
"""
import argparse
import json
import multiprocessing
import os
import wave
import zlib

import numpy as np
import soundfile

from measure import loudness
import ambience  # noqa: F401: registers its recipes
import city  # noqa: F401: registers its recipes
import cues  # noqa: F401: registers its recipes
import frozen  # noqa: F401: registers its recipes
import pawnbroker  # noqa: F401: registers its recipes
import recorded
from kit import *  # noqa: F403: the vocabulary of this file
from kit import RECIPES, bell, ghost, sound, spread

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "mods", "core", "sounds")
# How loud a sound's files are, as measure.py measures: the volumes in the game (volume_db) were set for this. A recipe
# may change what it is made of without moving the mix.
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "levels.json"), encoding="utf-8") as _levels:
    LEVELS = json.load(_levels)


# --- Weapons and abilities ---------------------------------------------------

@sound("weapons")
def ability_denied(rng, i):
    beep = lambda f: drive(saw(f, 0.075) + sine(f * 0.5, 0.075), 1.5) * points(0.075, (0, 0), (0.004, 1), (0.05, 0.8), (0.075, 0))
    x = layers((lowpass(beep(E3), 1800), 1.0), (lowpass(beep(E3 / 1.0595), 1400), 0.9, 0.085))
    return finish(x, 1.2, 80.0)


@sound("hud")
def ping(rng, i):
    # A mark for the group: two soft glass notes, rising, short enough to hear twice in a fight.
    return finish(layers((bell(rng, B5, 0.35, 0.09), 0.7), (bell(rng, E5 * 2, 0.4, 0.11), 0.5, 0.07),
        (thump(0.08, 520, 300, 0.01, 0.02), 0.25)), 1.1, 60.0)


@sound("hud")
def ping_enemy(rng, i):
    # The same voice, falling and darker: something to watch out for.
    return finish(layers((bell(rng, B5, 0.3, 0.07), 0.6), (bell(rng, E5, 0.45, 0.13), 0.75, 0.08),
        (thump(0.2, 160, 70, 0.02, 0.05), 0.5, 0.08)), 1.2, 60.0)


@sound("hud")
def ping_claim(rng, i):
    # "Mine": one small answering note.
    return finish(layers((bell(rng, E5 * 2, 0.25, 0.07), 0.55), (ghost(rng, [E4, B4], 0.25, 0.06), 0.1)), 1.0, 40.0)


@sound("hud")
def chat_line(rng, i):
    # A word from somebody: a soft knock, well under the pings.
    return finish(layers((bell(rng, B4, 0.18, 0.05), 0.4), (thump(0.08, 320, 180, 0.012, 0.02), 0.25)), 0.8, 30.0)


@sound("weapons")
def spear_charged(rng, i):
    # The throw is ready: the liquid on the shaft snaps taut. A glass fifth over a soft knock, voices rising out of it.
    zap = moving(noise(rng, 0.16), glide(0.16, (0, 900), (0.16, 5200)), 3.0) * decay(0.16, 0.05, 0.004)
    return finish(layers((thump(0.2, 210, 80, 0.03, 0.05), 0.5), (zap, 0.5), (bell(rng, E5, 0.7, 0.16), 0.6),
        (bell(rng, B5, 0.6, 0.12), 0.45, 0.045), (ghost(rng, [E4, B4, E5], 0.8, 0.12), 0.12)), 1.2, 90.0)


@sound("weapons", 3)
def rocket_launch(rng, i):
    # A small motor catching: a dull kick and a hiss that runs away upwards.
    s = 0.55
    hiss = lowpass(highpass(noise(rng, s), 500), 3800) * points(s, (0, 0), (0.015, 1), (0.12, 0.5), (s, 0))
    x = layers((thump(0.16, 210, 80, 0.02, 0.04), 0.9), (hiss, 0.7, 0.01), (ghost(rng, [E4, B4], s, 0.08), 0.12, 0.03))
    return finish(room(rng, x, 0.35, 0.2), 1.3, 70.0)


@sound("weapons", 3)
def rocket_blast(rng, i):
    # Not a cannon: a short dry clap with stones coming down after it.
    s = 0.7
    clap = lowpass(noise(rng, s), 1500) * points(s, (0, 0), (0.004, 1), (0.07, 0.35), (0.3, 0.06), (s, 0))
    x = layers((thump(0.6, 130 * spread(rng, 0.08), 38, 0.04, 0.13), 1.0), (drive(clap, 1.8), 0.8),
        (grains(rng, 0.6, 60, 500, 2600, 0.008), 0.3, 0.08))
    return finish(room(rng, x, 0.6, 0.28, 150.0, 3500.0), 1.4, 45.0)


@sound("weapons")
def lyre(rng, i):
    # A gut string over a hollow body, plucked near the bridge, with a voice behind it that comes too late.
    x = layers((bell(rng, E4, 1.4, 0.28, 0.5), 0.6), (bell(rng, E4 * 1.004, 1.4, 0.34, 0.4), 0.5, 0.004), (click(rng, 0.012, 1800), 0.35),
        (ghost(rng, [E4, B4], 1.3, 0.3), 0.28, 0.06))
    return finish(room(rng, x, 1.2, 0.35, 250.0, 5000.0), 1.1, 120.0)


@sound("weapons")
def ghost_grasp(rng, i):
    # A giant hand out of the sky: air torn on the way down, a blow at 0.55 s (GhostGrasp.FALL), then the fist
    # tightens, a wet creak under voices.
    fall = moving(noise(rng, 0.6), glide(0.6, (0, 2600), (0.55, 260), (0.6, 200)), 1.6) * swell(0.6, 0.54, 2.6, 1.5)
    crack = band(noise(rng, 0.3), 300, 2600) * decay(0.3, 0.05, 0.002)
    grip = moving(noise(rng, 0.8), glide(0.8, (0, 240), (0.35, 900), (0.8, 420)), 3.5) * swell(0.8, 0.3, 1.5, 2.0)
    return finish(layers((fall, 0.9), (thump(1.1, 130, 38, 0.06, 0.3), 1.2, 0.55), (crack, 0.55, 0.55),
        (grip, 0.6, 0.62), (bubbles(rng, 0.7, 45, 250, 900, 0.03), 0.3, 0.65),
        (ghost(rng, [E3, B3, E4], 1.9, 0.3), 0.22, 0.2)), 1.5, 40.0)


@sound("ruda", variants=3)
def ruda_fire(rng, i):
    # She takes hold of the fire under the ground; it bursts out all round her at 0.28 s (Ruda.FIRE_AT).
    k = spread(rng, 0.05)
    hum = moving(noise(rng, 0.28), glide(0.28, (0, 180), (0.28, 1100)), 3.5) * swell(0.28, 0.25, 1.8, 1.0)
    roar = moving(noise(rng, 1.0), glide(1.0, (0, 2400 * k), (1.0, 240)), 0.8) * decay(1.0, 0.24, 0.008)
    spit = grains(rng, 0.9, 90, 1200, 6000, 0.003) * decay(0.9, 0.3, 0.02)
    return finish(layers((hum, 0.6), (thump(0.7, 130 * k, 40, 0.05, 0.2), 1.1, 0.28), (roar, 1.0, 0.28), (spit, 0.3, 0.32)), 1.6, 36.0)


@sound("ruda", variants=2)
def ruda_spread(rng, i):
    # Fire runs over blood: a wide soft whoosh that grows and is gone, wet crackle under it.
    k = spread(rng, 0.05)
    rush = moving(noise(rng, 0.9), glide(0.9, (0, 420), (0.35, 1900 * k), (0.9, 500)), 0.9) * swell(0.9, 0.28, 1.4, 1.6)
    wet = bubbles(rng, 0.8, 40, 260, 900, 0.03) * swell(0.8, 0.3, 1.0, 1.4)
    return finish(layers((rush, 1.0), (wet, 0.35, 0.05), (thump(0.5, 95, 38, 0.05, 0.16), 0.6, 0.08)), 1.4, 36.0)


@sound("ruda", loop=True)
def ruda_beam(rng, i):
    # Arterial blood under pressure: a hiss that swells with the two knocks of a heart, 90 beats a minute (ruda_beam.gdshader).
    beats = 3
    s = beats / 1.5
    u = np.mod(times(s) * 1.5, 1.0)
    drive_of = 0.35 + np.exp(-((u - 0.14) / 0.09) ** 2) + 0.5 * np.exp(-((u - 0.42) / 0.11) ** 2)
    jet = loop_noise(rng, s, bump(1900, 1.0)) * drive_of
    body_of = loop_noise(rng, s, bump(420, 0.8)) * drive_of
    wet = bubbles(rng, s, 60, 300, 1300, 0.018, loop=True) * (0.4 + 0.6 * drive_of)
    heart = loop_sine(E2, s) * np.maximum(drive_of - 0.35, 0.0)
    return blend((jet, 0.8), (body_of, 0.55), (wet, 0.4), (heart, 0.45))


@sound("ruda")
def ruda_sea(rng, i):
    # A long breath in; at 0.5 s (Ruda.BURST_AT) the blood bursts out of her and the ground gives way: a wet crack, a deep
    # heavy gulp, thick slow bubbles, a low ring.
    pull = moving(noise(rng, 0.5), glide(0.5, (0, 2200), (0.5, 240)), 1.6) * swell(0.5, 0.45, 2.2, 1.0)
    splash = moving(noise(rng, 0.6), glide(0.6, (0, 2800), (0.12, 1100), (0.6, 420)), 1.1) * decay(0.6, 0.13, 0.004)
    gulp = moving(noise(rng, 1.6), glide(1.6, (0, 900), (0.5, 240), (1.6, 120)), 1.4) * decay(1.6, 0.45, 0.03)
    slow = bubbles(rng, 2.2, 16, 90, 380, 0.09) * swell(2.2, 0.5, 1.0, 1.5)
    ring = struck(rng, 2.4, body(61.7, [1.0, 1.5, 2.76, 4.1]), 0.7, 0.35, 0.002)
    return finish(layers((pull, 0.6), (thump(1.6, 95, 27, 0.09, 0.5), 1.5, 0.5), (splash, 0.7, 0.5), (gulp, 1.0, 0.5), (slow, 0.6, 0.6),
        (ring, 0.3, 0.5)), 1.6, 28.0)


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


@sound("weapons", loop=True)
def beam(rng, i):
    # Heat held on a string: a rough low fifth, a sizzle over it, never quite steady.
    s = 2.0
    core = sum(loop_sine(f, s) for f in (E2, E2 * 2.003, B2, B2 * 2.0, E3 * 1.995))
    core = np.tanh(core * 0.9) * loop_drift(rng, s, 0.8, 1.0, 11)
    sizzle = loop_noise(rng, s, bump(3600, 0.8)) * loop_drift(rng, s, 0.4, 1.0, 14)
    air = loop_noise(rng, s, bump(750, 0.9))
    spit = grains(rng, s, 60, 1500, 6000, 0.003, loop=True)
    return blend((core, 0.8), (sizzle, 0.4), (air, 0.4), (spit, 0.25))


# --- Hits --------------------------------------------------------------------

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


# --- Status effects ----------------------------------------------------------

@sound("effects")
def slow(rng, i):
    s = 0.7
    f = glide(s, (0, 260), (s, 58)) * (1.0 + 0.12 * sine(glide(s, (0, 14), (s, 4)), s))
    x = layers((lowpass(saw(f, s), 700) * decay(s, 0.25, 0.01), 0.8), (sine(f * 0.5, s) * decay(s, 0.25, 0.01), 0.7),
        (moving(noise(rng, s), glide(s, (0, 2600), (s, 250)), 3.0) * decay(s, 0.2, 0.01), 0.35))
    return finish(room(rng, x, 0.4, 0.25), 1.5)


# --- Movement ----------------------------------------------------------------

@sound("movement", 2)
def jump_double(rng, i):
    s = 0.36
    jet = drive(moving(noise(rng, s), glide(s, (0, 900), (0.05, 4200), (s, 350)), 1.0, "low"), 2.2) * decay(s, 0.085, 0.006)
    x = layers((jet, 0.9), (thump(0.3, 85, 210, 0.09, 0.09), 0.8), (ghost(rng, [E5, B5], s, 0.05), 0.22), (click(rng, 0.02, 2000), 0.3))
    return finish(room(rng, x, 0.35, 0.22), 1.6)


# --- Enemies coming into the world --------------------------------------------

@sound("enemies", 3)
def enemy_rise(rng, i):
    # Something pushes up out of the ground: a muffled split, stones shifting and settling, a cold breath out of the
    # crack. Quiet and dark: dozens come at once.
    s = 0.85
    split = band(noise(rng, 0.12), 180, 1100) * decay(0.12, 0.03, 0.004)
    soil = grains(rng, s, 120.0 * spread(rng, 0.2), 180, 1500, 0.01) * points(s, (0, 0.3), (0.1, 1), (0.45, 0.7), (s, 0))
    heave = moving(noise(rng, s, -3.0), glide(s, (0, 130), (0.4, 420 + 60 * i), (s, 180)), 1.6) * swell(s, 0.34, 1.6, 2.2)
    cold = ghost(rng, [E4, B4], s, 0.3)
    return finish(room(rng, layers((thump(0.35, 110, 46, 0.04, 0.09), 0.7), (split, 0.45), (soil, 0.5), (heave, 0.8),
        (cold, 0.02, 0.05)), 0.45, 0.2, 90.0, 3200.0), 1.2, 40.0, bass=-4.0, presence=0.0)


@sound("enemies", 3)
def enemy_condense(rng, i):
    # Something gathers out of the air: a hiss drawn in, rising, and one small glass note as it is whole.
    s = 0.72
    drawn = moving(noise(rng, s), glide(s, (0, 500), (s, 2600 + 250 * i)), 2.4) * points(s, (0, 0), (0.55, 1), (0.68, 0.25), (s, 0))
    voices = ghost(rng, [E4, B4, E5], s, 0.55)
    spark_ = grains(rng, 0.55, 70.0, 2500, 7000, 0.002) * points(0.55, (0, 0), (0.5, 1), (0.55, 0))
    note = bell(rng, (B5, E5 * 2, B5)[i], 0.45, 0.09, 0.4)
    return finish(room(rng, layers((drawn, 0.5), (voices, 0.05), (spark_, 0.18), (note, 0.2, 0.55),
        (thump(0.18, 190, 90, 0.02, 0.05), 0.25, 0.56)), 0.6, 0.3), 1.0, 90.0, presence=0.0)


# --- The boss ----------------------------------------------------------------

@sound("boss", 3)
def treant_swing(rng, i):
    # An arm as long as a tree sweeps past: old wood creaks as it lets go, then a wide low rush of air and rotten twigs.
    s = 1.1
    rush = moving(noise(rng, s), glide(s, (0, 160), (0.22, 900 + 120 * i), (0.6, 260), (s, 120)), 1.3) * swell(s, 0.24, 2.0, 2.4)
    creak = moving(drive(saw(glide(0.5, (0, 74 - 5 * i), (0.5, 52)), 0.5), 2.0), glide(0.5, (0, 420), (0.5, 240)), 3.0) * decay(0.5, 0.14, 0.03)
    return finish(room(rng, layers((rush, 1.0), (creak, 0.4), (thump(0.7, 90, 36, 0.08, 0.22), 0.8, 0.12),
        (grains(rng, 0.8, 60, 500, 2800, 0.008), 0.3, 0.15)), 0.8, 0.22), 1.6, 35.0)


@sound("boss", 2)
def treant_vines(rng, i):
    # The ground tears open and vines run out of it: soil, a wet stretch going up, wood straining.
    s = 1.6
    soil = grains(rng, 1.1, 110, 200, 1800, 0.012) * points(1.1, (0, 0.2), (0.12, 1), (1.1, 0))
    pull = moving(noise(rng, s), glide(s, (0, 180), (0.7, 760 + 90 * i), (s, 380)), 3.5) * swell(s, 0.55, 1.4, 1.8)
    strain = moving(drive(saw(glide(s, (0, 46), (s, 71 + 4 * i)), s), 2.2), glide(s, (0, 260), (s, 620)), 3.0) * swell(s, 0.9, 1.5, 1.6)
    return finish(room(rng, layers((soil, 0.8), (pull, 0.7), (strain, 0.4), (thump(0.9, 100, 34, 0.07, 0.28), 0.9),
        (bubbles(rng, 1.2, 30, 200, 800, 0.03), 0.25, 0.2)), 0.9, 0.25), 1.6, 35.0)


# --- The way off the planet ---------------------------------------------------

@sound("evacuation", 2)
def sight_part(rng, i):
    # A piece of the sight snaps in place: two dry catches, a heavy latch and a low note of light.
    s = 0.34
    catch = band(noise(rng, 0.03), 600, 2600) * decay(0.03, 0.005, 0.0005)
    slide_ = lowpass(noise(rng, 0.16), 900) * points(0.16, (0, 0), (0.05, 0.6), (0.13, 1), (0.16, 0))
    return finish(room(rng, layers((catch, 0.45), (slide_, 0.3), (catch, 0.6, 0.07), (click(rng, 0.02, 1500), 0.4, 0.14),
        (thump(s, 170, 70, 0.02, 0.07), 0.8, 0.14), (bell(rng, (E4, B4)[i], 0.6, 0.12, 0.3), 0.45, 0.14)), 0.5, 0.3), 1.3, 70.0,
        bass=-3.0, presence=0.0)


@sound("evacuation")
def orbital_charge(rng, i):
    # Three seconds until the shot (the rule evacuation_charge): a low weight gathering overhead, beating faster and faster.
    s = 3.0
    rise = lowpass(saw(glide(s, (0, E2), (s, E3)), s) + saw(glide(s, (0, B2 * 0.5), (s, B2)), s), 900) \
        * points(s, (0, 0), (0.4, 0.25), (2.9, 1), (s, 0))
    air = moving(noise(rng, s, -3.0), glide(s, (0, 150), (s, 1400)), 0.8) * points(s, (0, 0), (1.5, 0.3), (2.9, 1), (s, 0))
    beats = [(thump(0.12, 190, 70, 0.012, 0.03), 0.7, 2.9 * (1.0 - 0.82 ** k)) for k in range(18)]
    return finish(room(rng, layers((rise, 0.7), (air, 0.45), (ghost(rng, [E3, B3], s, 0.8), 0.12), *beats), 0.6, 0.25, 80.0, 2500.0),
        1.5, 35.0, bass=-2.0, presence=-2.0)


@sound("evacuation")
def orbital_strike(rng, i):
    # The shot: a crack, a blow that shakes the ground, a column of fire standing for a second and a half, and its echo.
    s = 3.4
    crack = highpass(noise(rng, 0.25), 900) * decay(0.25, 0.04, 0.001)
    column = drive(moving(noise(rng, s), glide(s, (0, 3200), (1.5, 1100), (s, 160)), 1.0, "low"), 2.6) * points(s, (0, 0), (0.02, 1), (1.5, 0.75), (2.7, 0.1), (s, 0))
    hum = drive(saw(E2 * 0.5, s) + saw(E2 * 0.503, s), 2.0) * points(s, (0, 0), (0.05, 0.8), (1.5, 0.6), (2.8, 0), (s, 0))
    return finish(room(rng, layers((crack, 1.0), (thump(1.6, 150, 30, 0.08, 0.5), 1.5), (column, 0.8), (lowpass(hum, 900), 0.45),
        (grains(rng, 2.6, 70, 300, 2400, 0.01), 0.35, 0.3)), 2.0, 0.3), 2.0, 28.0)


@sound("evacuation")
def evacuation_alarm(rng, i):
    # Two long horn calls down a fifth: the void is on its way.
    s = 1.25
    def horn(f):
        x = drive(saw(f, s) + saw(f * 1.006, s) + saw(f * 0.5, s), 2.2)
        return moving(x, glide(s, (0, 300), (0.3, 1500), (s, 420)), 1.0, "low") * points(s, (0, 0), (0.12, 1), (0.8, 0.85), (s, 0))
    return finish(room(rng, layers((horn(B3), 1.0), (horn(E3), 1.0, 1.0)), 1.6, 0.35), 1.6, 50.0)


@sound("evacuation", loop=True)
def void_fog(rng, i):
    # The fog from near: a hollow wind, a drone and sparks going out in it.
    s = 8.0
    wind = loop_noise(rng, s, bump(420, 0.8)) * loop_drift(rng, s, 0.4, 1.0, 5)
    hollow = loop_noise(rng, s, bump(1500, 0.3)) * loop_drift(rng, s, 0.1, 1.0, 7)
    drone = loop_sine(E2, s) + 0.6 * loop_sine(E2 * 1.0595, s) * loop_drift(rng, s, 0.0, 1.0, 4)
    sparks = grains(rng, s, 14, 2200, 7000, 0.004, loop=True)
    return blend((wind, 1.0), (hollow, 0.4), (drone, 0.35), (sparks, 0.3))



@sound("evacuation", loop=True)
def ship_hum(rng, i):
    # Aboard the ship: a deep engine far below the floor, the air in the vents, a slow beat between two low notes.
    s = 8.0
    engine = loop_sine(E2, s) + 0.5 * loop_sine(E2 * 1.006, s) + 0.35 * loop_sine(B2, s) * loop_drift(rng, s, 0.2, 1.0, 3)
    vents = loop_noise(rng, s, bump(260, 0.9)) * loop_drift(rng, s, 0.7, 1.0, 5)
    far = loop_noise(rng, s, bump(1100, 0.4)) * loop_drift(rng, s, 0.0, 0.6, 4)
    return blend((engine, 1.0), (vents, 0.6), (far, 0.12))


@sound("evacuation")
def hatch_open(rng, i):
    # The hatch lets go: a heavy latch, two leaves of stone and metal sliding apart, the air rushing out under them.
    s = 1.5
    slide_ = moving(noise(rng, s, -3.0), glide(s, (0, 160), (0.35, 620), (s, 240)), 1.4) * points(s, (0, 0), (0.08, 1), (0.42, 0.7), (0.6, 0), (s, 0))
    rush = moving(noise(rng, s), glide(s, (0, 300), (0.5, 1500), (s, 420)), 1.2) * swell(s, 0.55, 1.6, 2.0)
    latch = band(noise(rng, 0.04), 500, 2200) * decay(0.04, 0.007, 0.0005)
    return finish(room(rng, layers((latch, 0.6), (thump(0.5, 130, 48, 0.04, 0.12), 1.0, 0.02), (slide_, 0.8, 0.05), (rush, 0.7, 0.12),
        (thump(0.6, 95, 38, 0.05, 0.16), 0.9, 0.44)), 1.0, 0.3), 1.8, 35.0, presence=0.0)


# --- The planet's alarm ------------------------------------------------------

@sound("world")
def alarm_horn(rng, i):
    # A war horn somewhere huge: three long calls, each a step higher, answered by the valleys.
    s = 1.15
    def call(f):
        x = drive(saw(f, s) + saw(f * 1.008, s) + 0.7 * saw(f * 1.5, s) + saw(f * 0.5, s), 2.4)
        return moving(x, glide(s, (0, 250), (0.25, 1700), (s, 500)), 1.2, "low") * points(s, (0, 0), (0.09, 1), (0.85, 0.9), (s, 0))
    calls = layers((call(E2), 0.9), (call(E3 * 0.75), 1.0, 0.95), (call(B3 * 0.5), 1.0, 1.9))
    drum = layers((thump(0.8, 110, 40, 0.07, 0.25), 1.0), (thump(0.8, 110, 40, 0.07, 0.25), 0.8, 0.95),
        (thump(0.8, 110, 40, 0.07, 0.25), 0.9, 1.9))
    return finish(room(rng, layers((calls, 1.0), (drum, 0.5)), 2.6, 0.45), 1.7, 40.0)


# --- World and items ---------------------------------------------------------

@sound("world")
def chest_denied(rng, i):
    s = 0.13
    buzz = lambda f: lowpass(drive(saw(f, s) + saw(f * 1.012, s), 2.0), 1500) * points(s, (0, 0), (0.005, 1), (0.1, 0.8), (s, 0))
    x = layers((buzz(B2), 0.9), (buzz(E2 * 1.0595), 1.0, 0.15), (struck(rng, 0.15, body(320, PLATE), 0.02), 0.3))
    return finish(x, 1.3, 70.0)


@sound("world", 2)
def altar_use(rng, i):
    # An old stone taking its price: a deep knock, a cracked bell over it, voices dying away below.
    note = (E3, B2)[i]
    x = layers((thump(0.9, 110, 40, 0.05, 0.22), 0.9), (bell(rng, note * 2.0, 1.8, 0.5, 1.6), 0.55, 0.04),
        (bell(rng, note * 2.0 * 1.0595, 1.4, 0.3, 1.2), 0.2, 0.1), (ghost(rng, [E3, B3, E4], 1.8, 0.25), 0.2, 0.08),
        (grains(rng, 0.5, 90, 300, 1800, 0.006), 0.25))
    return finish(room(rng, x, 1.4, 0.35, 200.0, 4500.0), 1.2, 45.0)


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
def pickup_epic(rng, i):
    # Between the green one and the red one, and lower in its middle: a minor turn of its own.
    return reward(rng, [E5, G5, D6, E6, G6], 0.072, 0.165, 0.36, 0.15)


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
def ui_start(rng, i):
    """A character locked in, a player ready, a saved run taken up: a low blow and the hero's matter breathing in."""
    x = layers((click(rng, 0.012, 2000), 0.35), (thump(0.35, 180, 52, 0.02, 0.09), 1.0),
               (ghost(rng, [E3, B3, E4], 0.75, 0.16), 0.11), (bell(rng, B5, 0.5, 0.11, 0.5), 0.3, 0.02))
    return finish(room(rng, x, 0.35, 0.22), 1.2, 60.0)


@sound("ui")
def ui_tick(rng, i):
    """A second of the lobby's countdown."""
    x = layers((click(rng, 0.008, 1800), 0.4), (thump(0.12, 300, 140, 0.008, 0.03), 1.0), (bell(rng, E5, 0.3, 0.06, 0.45), 0.4))
    return finish(room(rng, x, 0.18, 0.18), 1.2, 90.0)


@sound("ui")
def ui_open(rng, i):
    """A page coming in: a dry brush over paper."""
    x = band(noise(rng, 0.2), 900, 4200) * points(0.2, (0, 0), (0.05, 1), (0.09, 0.45), (0.2, 0))
    return finish(room(rng, x, 0.08, 0.08), 1.0, 200.0)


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
    if path.endswith(".ogg"):
        channels = 1 if x.ndim == 1 else x.shape[1]
        # Loops are kept closer to the original: what the codec gets wrong at the two ends is what clicks.
        with soundfile.SoundFile(path, "w", SR, channels, format="OGG", subtype="VORBIS",
                compression_level=0.3 if path.endswith("_loop.ogg") else 0.6) as out:
            # libvorbis overflows its stack on a very long single write.
            for at in range(0, len(x), 4096):
                out.write(np.clip(x[at:at + 4096], -1.0, 1.0))
        return
    data = np.round(np.clip(x, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1 if x.ndim == 1 else x.shape[1])
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(data.tobytes())


def make(name, out):
    path, variants, recipe, loop, seed, ext = RECIPES[name]
    made = [recipe(np.random.default_rng(zlib.crc32(f"{seed}{i}".encode())), i) for i in range(variants)]
    if loop:
        made = [x / np.max(np.abs(x)) * db(-3.0) for x in made]
    # One volume_db serves all variants, so none may stick out: the loud ones come down to the quietest.
    heard = [loudness(x.reshape(len(x), -1), SR) for x in made]
    for i, x in enumerate(made):
        x = at_level(x, LEVELS[name]) if name in LEVELS else x * db(min(heard) - heard[i])
        write(os.path.join(ROOT if path.startswith("mods_src/") and out == OUT else out, path + ("_loop" if loop else "_%02d" % (i + 1)) + ext), x)
    return variants


def at_level(x, level):
    """As loud as `level`; peaks that would stand out above -1 dB are rounded off."""
    gain, top, knee = 1.0, db(-1.0), db(-5.0)
    for _ in range(4):
        y = x * gain
        over = np.maximum(np.abs(y) - knee, 0.0)
        y = np.where(over > 0.0, np.sign(y) * (knee + (top - knee) * np.tanh(over / (top - knee))), y)
        gain *= db(level - loudness(y.reshape(len(y), -1), SR))
    return y


def recordings_of(name):
    """Whether the recipe cuts the recordings."""
    recipe = RECIPES[name][2]
    return recipe.__module__ == "recorded" or getattr(recipe, "recordings", False)


def main():
    args = argparse.ArgumentParser(description="Makes the base game's sound effects.")
    args.add_argument("names", nargs="*", help="only these sounds (default: all)")
    args.add_argument("-o", "--out", default=OUT)
    args = args.parse_args()
    unknown = [n for n in args.names if n not in RECIPES]
    if unknown:
        raise SystemExit("no such sound: " + ", ".join(unknown))
    names = args.names or list(RECIPES)
    if not recorded.available():
        needed = [n for n in names if recordings_of(n)]
        if args.names and needed:
            raise SystemExit("%s: made from recordings, which are not under %s (run fetch.py)"
                % (", ".join(needed), recorded.library()))
        names = [n for n in names if n not in needed]
        print("skipping %d sounds: no recordings under %s" % (len(needed), recorded.library()))
    with multiprocessing.Pool(min(4, len(names))) as pool:
        counts = pool.starmap(make, [(name, args.out) for name in names], chunksize=1)
    print("%d sounds, %d files" % (len(names), sum(counts)))


if __name__ == "__main__":
    main()
