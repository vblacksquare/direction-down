#!/usr/bin/env python3
"""The sounds of the Threshold's station (mods/core/threshold_sounds.gd), all synthesized here: the deep pull the whole
station hums with, its old metal groaning far off, stone grinding on stone, and a great chain taking a strain. Writes
OGGs into mods/core/level/threshold/sounds/.

    uv run --python 3.14 --with numpy --with scipy --with soundfile tools/sounds/threshold_land.py
"""
import os
import zlib

import numpy as np
import soundfile

from synth import (BAR, PLATE, SR, band, blend, body, grains, loop_drift, loop_noise, loop_sine, lowpass, room, samples,
    saw, struck, thump, times)

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "mods", "core", "level", "threshold",
    "sounds")


def hum(rng):
    """Something with no end pulling at everything: two very low notes that beat against each other, and the breath of
    what is torn away."""
    seconds = 28
    low = loop_sine(31.0, seconds) + 0.8 * loop_sine(31.5, seconds, 0.25) + 0.45 * loop_sine(46.5, seconds, 0.6)
    over = loop_sine(62.0, seconds, 0.1) + 0.5 * loop_sine(93.3, seconds, 0.4)
    rush = loop_noise(rng, seconds, lambda f: np.exp(-0.5 * (np.log2(f / 110.0) / 1.1) ** 2) / np.sqrt(f))
    return blend((low * loop_drift(rng, seconds, 0.7, 1.0, 3), 0.9), (over * loop_drift(rng, seconds, 0.2, 0.8, 4), 0.25),
        (rush * loop_drift(rng, seconds, 0.3, 1.0), 0.45))


def groan(rng):
    """Old metal giving a little somewhere under the decks."""
    seconds = rng.uniform(2.4, 3.4)
    t = times(seconds)
    swell = np.sin(np.pi * np.minimum(1.0, t / seconds)) ** 1.3
    base = rng.uniform(52.0, 74.0)
    # It slides down as it gives, and catches.
    bend = base * (1.0 - 0.18 * (t / seconds) + 0.015 * np.sin(2.0 * np.pi * rng.uniform(5.0, 8.0) * t))
    rub = saw(bend, seconds) * (0.55 + 0.45 * np.sin(2.0 * np.pi * np.cumsum(9.0 + 14.0 * swell) / SR) ** 2)
    ring = sum(band(rub, base * k * 0.93, base * k * 1.07) for k in (3.0, 4.4, 6.9, 9.3))
    low = lowpass(rub, 180.0)
    out = (ring / np.max(np.abs(ring)) * 0.8 + low / np.max(np.abs(low)) * 0.6) * swell
    return room(rng, out, 4.2, 1.0, 60.0, 1700.0)


def grind(rng):
    """Blocks as large as houses shifting on each other, far off."""
    seconds = rng.uniform(1.8, 2.8)
    t = times(seconds)
    swell = np.sin(np.pi * np.minimum(1.0, t / seconds)) ** 1.6
    grit = grains(rng, seconds, 30.0 + 90.0 * swell, 60.0, 520.0, 0.022)
    out = grit / np.max(np.abs(grit)) * swell
    for _ in range(3):
        blow = thump(0.5, rng.uniform(70.0, 110.0), 32.0, 0.05, 0.16)
        k = samples(rng.uniform(0.1, seconds - 0.6))
        out[k:k + len(blow)] += blow * rng.uniform(0.35, 0.8)
    return room(rng, lowpass(out, 1500.0), 3.8, 0.9, 45.0, 1300.0)


def chain(rng):
    """One of the great chains taking a strain: a few links strike, a long way off."""
    out = np.zeros(samples(1.8))
    at = 0.0
    for _ in range(int(rng.integers(4, 7))):
        link = struck(rng, 0.9, body(rng.uniform(150.0, 240.0), PLATE), 0.2, 0.45, 0.02)
        low = struck(rng, 0.9, body(rng.uniform(62.0, 80.0), BAR), 0.3, 0.3, 0.02)
        x = link * 0.6 + low
        k = samples(at)
        out[k:k + len(x)] += x[:len(out) - k] * rng.uniform(0.35, 1.0)
        at += rng.uniform(0.07, 0.24)
    return room(rng, lowpass(out, 2200.0), 4.5, 1.1, 70.0, 2000.0)


def save(name, x, peak):
    x = x / np.max(np.abs(x)) * 10.0 ** (peak / 20.0)
    os.makedirs(OUT, exist_ok=True)
    with soundfile.SoundFile(os.path.join(OUT, name + ".ogg"), "w", SR, 1, format="OGG", subtype="VORBIS") as f:
        # libvorbis overflows its stack on a very long single write.
        for at in range(0, len(x), 4096):
            f.write(x[at:at + 4096])


# The sounds made here and what each is made by, for tools/ci/check_sounds.py.
MAKES = {"hum": hum, "groan": groan, "grind": grind, "chain": chain}


if __name__ == "__main__":
    for name, recipe, count, peak in (("hum_loop", hum, 0, -6.0), ("groan", groan, 3, -4.0),
            ("grind", grind, 3, -3.0), ("chain", chain, 3, -5.0)):
        for i in range(max(count, 1)):
            rng = np.random.default_rng(zlib.crc32(f"{name}{i}".encode()))
            save(name if count == 0 else "%s_%02d" % (name, i + 1), recipe(rng), peak)
            print(name, i + 1)
