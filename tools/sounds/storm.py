#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.4.6", "scipy==1.17.1", "soundfile==0.14.0"]
# ///
"""The sounds of the Windborne, the boss of Storm Roost, all synthesized: its wind and its ribbons.

    uv run --python 3.14 tools/sounds/storm.py      # into mods/core/sounds/storm

storm_gather_*: the wind drawn in before a blow. storm_gust_*: the gust let go. storm_snap_*: ribbons pulled tight.
"""
import os
import zlib

import numpy as np
import soundfile as sf

from synth import SR, band, decay, finish, glide, highpass, layers, lowpass, moving, noise, room, samples, swell, wander

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "mods", "core", "sounds", "storm")


def gather(rng, i):
    """Air pulled one way, rising to the blow: two bands of it sliding up, fluttering as cloth does."""
    long = 1.35
    air = noise(rng, long, -3.0)
    low = moving(air, glide(long, (0.0, 180.0), (long, 640.0)), q=2.2) * swell(long, 1.15, 2.0, 0.8)
    high = moving(noise(rng, long), glide(long, (0.0, 700.0), (long, 2300.0)), q=5.0) * swell(long, 1.2, 3.0, 0.8)
    flutter = 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(glide(long, (0.0, 7.0), (long, 17.0 + i))) / SR)
    return layers((low, 1.0, 0.0), (high * flutter, 0.45, 0.0))


def gust(rng, i):
    """The gust itself: a hard front of air that runs past and thins away, with its own uneven voice."""
    long = 1.3
    body = moving(noise(rng, long, -3.0), glide(long, (0.0, 320.0), (0.12, 900.0 + 90.0 * i), (long, 240.0)), q=1.3)
    body *= swell(long, 0.12, 0.8, 1.7) * wander(rng, long, 9.0, 0.6, 1.0)
    howl = moving(noise(rng, long), glide(long, (0.0, 900.0), (0.2, 1500.0), (long, 620.0)), q=14.0) * swell(long, 0.22, 1.5, 2.2)
    weight = lowpass(noise(rng, long, -6.0), 170.0) * swell(long, 0.1, 1.0, 2.5)
    return layers((body, 1.0, 0.0), (howl, 0.35, 0.0), (weight, 0.8, 0.0))


def snap(rng, i):
    """Long cloth pulled tight: a short rush of it and then the crack, three times over in quick succession."""
    parts = []
    for n, late in enumerate((0.0, 0.045 + 0.01 * i, 0.11)):
        crack = band(noise(rng, 0.07), 900.0, 6500.0) * decay(0.07, 0.009)
        cloth = band(noise(rng, 0.2), 250.0, 2200.0) * decay(0.2, 0.045, 0.004) * wander(rng, 0.2, 60.0, 0.2, 1.0)
        parts.append((crack, 1.0 - 0.22 * n, late))
        parts.append((cloth, 0.7 - 0.12 * n, late))
    rush = moving(noise(rng, 0.16), glide(0.16, (0.0, 500.0), (0.16, 2400.0)), q=2.0) * swell(0.16, 0.14, 2.0, 0.6)
    later = [(x, gain, at + 0.1) for x, gain, at in parts]
    return layers((rush, 0.5, 0.0), *later)


# Name -> recipe, how many variants, push, peak. tools/ci/check_sounds.py reads the names here.
MAKES = {
    "storm_gather": (gather, 2, 1.1, -3.0),
    "storm_gust": (gust, 2, 1.3, -1.0),
    "storm_snap": (snap, 2, 1.4, -1.0),
}


def write(name, recipe, count, push, peak):
    os.makedirs(OUT, exist_ok=True)
    for i in range(count):
        rng = np.random.default_rng(zlib.crc32(f"{name}{i}".encode()))
        x = finish(room(rng, recipe(rng, i), 0.5, 0.12), push, 35.0, bass=-3.0, presence=1.5, peak=peak)
        sf.write(os.path.join(OUT, f"{name}_{i + 1:02d}.wav"), x, SR, subtype="PCM_16")
        print(f"{name}_{i + 1:02d}  {len(x) / SR:.2f} s")


if __name__ == "__main__":
    for made, how in MAKES.items():
        write(made, *how)
