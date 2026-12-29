#!/usr/bin/env python3
"""The sounds of the Hollow (mods/core/planet_hollow.gd), all synthesized here: the low breath of something very large,
water dropping, stones falling somewhere and the creak of the vault. Writes OGGs into mods/core/level/hollow/sounds/.

    uv run --python 3.14 --with numpy --with scipy --with soundfile tools/sounds/hollow.py
"""
import os
import zlib

import numpy as np
import soundfile

from synth import (BAR, SR, band, blend, body, decay, grains, loop_drift, loop_noise, loop_sine, lowpass, room, samples,
    struck, thump, times)

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "mods", "core", "level", "hollow", "sounds")
# The root's light beats this often at its calmest (hollow_look.gd PACE): the hum swells with it.
PACE = 0.11


def deep(rng):
    seconds = round(4 / PACE)
    air = loop_noise(rng, seconds, lambda f: np.exp(-0.5 * (np.log2(f / 140.0) / 1.3) ** 2) / np.sqrt(f))
    hum = loop_sine(43.0, seconds) + 0.6 * loop_sine(64.5, seconds, 0.3) + 0.25 * loop_sine(86.3, seconds, 0.7)
    beat = 0.5 + 0.5 * np.sin(2.0 * np.pi * (round(PACE * seconds) / seconds * times(seconds) - 0.25))
    return blend((hum * (0.45 + 0.55 * beat ** 2), 0.8), (air * loop_drift(rng, seconds, 0.35, 1.0), 0.6))


def drip(rng):
    """One drop into standing water, and the hall round it."""
    seconds = 0.14
    t = times(seconds)
    base = rng.uniform(900.0, 1500.0)
    pitch = base * (1.0 + 1.4 * np.minimum(1.0, t / 0.05))
    drop = np.sin(2.0 * np.pi * np.cumsum(pitch) / SR) * decay(seconds, 0.022)
    out = np.concatenate([drop, np.zeros(samples(0.2))])
    later = samples(rng.uniform(0.09, 0.17))
    out[later:later + len(drop)] += drop * rng.uniform(0.15, 0.35)
    return room(rng, out, 1.9, 0.55, 300.0, 5200.0)


def rubble(rng):
    """Stones coming loose somewhere far off."""
    seconds = rng.uniform(1.4, 2.2)
    t = times(seconds)
    rate = 6.0 + 160.0 * np.exp(-((t - 0.45) / 0.4) ** 2)
    gravel = grains(rng, seconds, rate, 180.0, 1800.0, 0.009)
    out = gravel / np.max(np.abs(gravel))
    for _ in range(5):
        blow = thump(0.35, rng.uniform(110.0, 170.0), 45.0, 0.03, 0.09)
        k = samples(rng.uniform(0.15, seconds - 0.4))
        out[k:k + len(blow)] += blow * rng.uniform(0.25, 0.7)
    return room(rng, lowpass(out, 2400.0), 2.8, 0.7, 70.0, 2200.0)


def creak(rng):
    """The vault taking its own weight: a slow grinding of stone on root."""
    seconds = rng.uniform(1.8, 2.6)
    t = times(seconds)
    swell = np.sin(np.pi * np.minimum(1.0, t / seconds)) ** 1.5
    ticks = grains(rng, seconds, 14.0 + 30.0 * swell, 90.0, 420.0, 0.03)
    groan = np.zeros(len(t))
    at = 0.1
    while at < seconds - 0.5:
        x = struck(rng, 0.45, body(rng.uniform(58.0, 95.0), BAR), 0.12, 0.35, 0.03)
        k = samples(at)
        groan[k:k + len(x)] += x * rng.uniform(0.4, 1.0)
        at += rng.uniform(0.12, 0.3)
    out = (ticks / np.max(np.abs(ticks)) * 0.5 + groan / np.max(np.abs(groan))) * swell
    return room(rng, band(out, 40.0, 1400.0), 3.2, 0.8, 50.0, 1500.0)


def save(name, x, peak):
    x = x / np.max(np.abs(x)) * 10.0 ** (peak / 20.0)
    os.makedirs(OUT, exist_ok=True)
    with soundfile.SoundFile(os.path.join(OUT, name + ".ogg"), "w", SR, 1, format="OGG", subtype="VORBIS") as f:
        # libvorbis overflows its stack on a very long single write.
        for at in range(0, len(x), 4096):
            f.write(x[at:at + 4096])


# The sounds made here and what each is made by, for tools/ci/check_sounds.py.
MAKES = {"deep": deep, "drip": drip, "rubble": rubble, "creak": creak}


if __name__ == "__main__":
    for name, recipe, count, peak in (("deep_loop", deep, 0, -6.0), ("drip", drip, 3, -6.0),
            ("rubble", rubble, 3, -3.0), ("creak", creak, 3, -4.0)):
        for i in range(max(count, 1)):
            rng = np.random.default_rng(zlib.crc32(f"{name}{i}".encode()))
            save(name if count == 0 else "%s_%02d" % (name, i + 1), recipe(rng), peak)
    print("written to", os.path.normpath(OUT))
