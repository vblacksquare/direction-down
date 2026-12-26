"""The voices of the Barren Fields (mods/core/fields_fauna.gd and fields_sower.gd), synthesised, no recordings:

    uv run --python 3.14 --with numpy --with scipy python tools/sounds/fields.py

Writes mods/core/sounds/enemies/fields_*.wav. The first two warn of something: the locust's dry chirr before its leap,
the cockerel's cracked crow that hurries those round it if it is let finish. The rest are the Last Sower's: dry wood,
straw and torn earth, and one low hollow voice.
"""
import os
import sys
import wave
import zlib

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import (SR, band, decay, drive, finish, glide, grains, highpass, layers, lowpass, moving,  # noqa: E402
    noise, points, room, sine, swell, thump, voice, wander)

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "mods", "core", "sounds", "enemies")


def chirr(rng, i):
    """Dry wing cases rubbed faster and louder, then a snap as it goes (the leap leaves 0.65 s after the cast)."""
    s = 0.72
    rate = glide(s, (0, 32 + 3 * i), (s, 74 + 4 * i))
    teeth = np.maximum(sine(rate, s), 0.0) ** 6
    rasp = band(noise(rng, s), 2400, 6200) * teeth * points(s, (0, 0.1), (0.6, 1.0), (s, 0.6))
    under = band(noise(rng, s), 700, 1500) * teeth * points(s, (0, 0.0), (0.6, 0.6), (s, 0.3))
    snap = band(noise(rng, 0.06), 900, 5000) * decay(0.06, 0.012)
    return room(rng, layers((rasp, 1.0), (under, 0.45), (snap, 0.7, 0.66)), 0.35, 0.12)


def crow(rng, i):
    """A breath drawn, two cracked barks, then one long falling call, rough and low: a cockerel's shape, nobody's
    farmyard. The crow takes hold 1.45 s after it begins, in the middle of the long note."""
    low = 1.0 - 0.06 * i
    formants = [(720, 260, 1.0), (1350, 320, 0.75), (2650, 600, 0.35)]
    breath = band(noise(rng, 0.5, -3.0), 350, 1700) * swell(0.5, 0.4, 2.0, 1.5)

    def cry(seconds, shape, growl):
        pitch = glide(seconds, *[(at * seconds, hz * low) for at, hz in shape])
        return voice(rng, pitch, seconds, formants, growl, 0.12) * swell(seconds, seconds * 0.18, 0.7, 0.8)

    first = cry(0.14, [(0, 250), (0.5, 345), (1, 300)], 0.55)
    second = cry(0.15, [(0, 290), (0.5, 410), (1, 340)], 0.55)
    long = cry(0.86, [(0, 330), (0.18, 520), (0.55, 470), (1, 215)], 0.5)
    x = layers((breath, 0.25), (first, 0.7, 0.72), (second, 0.8, 0.93), (long, 1.0, 1.14))
    x = drive(highpass(x, 160.0) / np.max(np.abs(x)), 2.2)
    return room(rng, lowpass(x, 5200.0), 0.9, 0.22)


def creak(rng, seconds, low, high):
    """Dry wood under weight: a train of small knocks that quickens and slows, through a narrow ring."""
    rate = wander(rng, seconds, 5.0, 14.0, 60.0)
    teeth = np.maximum(sine(rate, seconds), 0.0) ** 14
    return band(teeth + 0.3 * noise(rng, seconds) * teeth, low, high)


def rustle(rng, seconds, rate):
    """Straw against straw."""
    return grains(rng, seconds, rate, 1800.0, 7000.0, 0.006)


def groan(rng, seconds, shape, growl):
    """Its voice: very low and hollow, breath through dry stalks."""
    formants = [(310, 120, 1.0), (720, 220, 0.5), (1900, 500, 0.16)]
    pitch = glide(seconds, *[(at * seconds, hz) for at, hz in shape])
    return voice(rng, pitch, seconds, formants, growl, 0.45) * swell(seconds, seconds * 0.35, 1.2, 1.3)


def sower_call(rng, i):
    """It comes up out of the furrows: the ground creaks a long while, and a low breath rises out of it."""
    s = 3.6
    ground = creak(rng, s, 90, 900) * points(s, (0, 0.2), (2.6, 1.0), (s, 0.1))
    straw = rustle(rng, s, 70.0) * points(s, (0, 0.0), (1.4, 0.5), (3.2, 1.0), (s, 0.2))
    low = groan(rng, 2.2, [(0, 52), (0.6, 74), (1, 61)], 0.35)
    return room(rng, layers((ground, 0.8), (straw, 0.4), (low, 1.0, 1.3)), 1.4, 0.3)


def sower_roar(rng, i):
    """No shout: a long hollow groan that cracks as it stands up straight."""
    s = 2.4
    deep = groan(rng, s, [(0, 58), (0.3, 96), (0.7, 88), (1, 46)], 0.6)
    over = groan(rng, s, [(0, 87), (0.3, 141), (0.7, 133), (1, 70)], 0.4)
    cracks = creak(rng, s, 250, 2600) * swell(s, 0.8, 1.0, 1.0)
    straw = rustle(rng, s, 140.0) * swell(s, 1.1, 1.0, 1.0)
    return room(rng, drive(layers((deep, 1.0), (over, 0.45), (cracks, 0.5), (straw, 0.3)), 1.4), 1.6, 0.32)


def sower_warn(rng, i):
    """A blow is coming: the straw of it stirs, louder, over one long creak."""
    s = 1.15
    straw = rustle(rng, s, 110.0 + 20 * i) * points(s, (0, 0.1), (s * 0.85, 1.0), (s, 0.3))
    wood = creak(rng, s, 180, 1400) * points(s, (0, 0.2), (s * 0.8, 1.0), (s, 0.0))
    return room(rng, layers((straw, 0.8), (wood, 1.0)), 0.6, 0.2)


def sower_sweep(rng, i):
    """The beam through the air, low: a heavy rush and the hiss of the straw it takes."""
    s = 0.7
    rush = moving(noise(rng, s), points(s, (0, 120), (0.22, 700 + 80 * i), (s, 160)), 1.6) \
        * swell(s, 0.22, 2.0, 1.6)
    straw = rustle(rng, s, 220.0) * swell(s, 0.28, 2.0, 1.2)
    weight = thump(0.3, 110, 55, 0.05, 0.3)
    return room(rng, layers((rush, 1.0), (straw, 0.35), (weight, 0.6, 0.18)), 0.5, 0.15)


def sower_tear(rng, i):
    """The share into the ground and dragged: a dull blow, then earth and root giving."""
    s = 0.9
    blow = thump(0.45, 120 - 8 * i, 38, 0.09, 0.5)
    earth = band(noise(rng, s, -3.0), 120, 1500) * points(s, (0, 1.0), (0.3, 0.55), (s, 0.0))
    roots = grains(rng, s, 90.0, 500.0, 3000.0, 0.008) * points(s, (0, 1.0), (s, 0.1))
    return room(rng, layers((blow, 1.0), (earth, 0.7), (roots, 0.5, 0.03)), 0.8, 0.2)


def sower_seed(rng, i):
    """A handful flung: a dry rattle and the air after it."""
    s = 0.45
    rattle = grains(rng, s, 260.0, 900.0, 4200.0, 0.004) * swell(s, 0.12, 1.6, 1.4)
    air = band(noise(rng, s), 600, 2400) * swell(s, 0.2, 2.0, 2.0)
    return room(rng, layers((rattle, 1.0), (air, 0.4)), 0.3, 0.1)


def sower_sprout(rng, i):
    """What it sowed comes up: a quick tear and the snap of stalks."""
    s = 0.6
    rip = band(noise(rng, s), 300, 3400) * points(s, (0, 0.2), (0.07, 1.0), (s, 0.0))
    snaps = grains(rng, s, 45.0 + 10 * i, 1000.0, 5200.0, 0.01) * points(s, (0, 1.0), (s, 0.0))
    return room(rng, layers((rip, 0.8), (snaps, 0.8), (thump(0.25, 140, 60, 0.04, 0.3), 0.5)), 0.4, 0.14)


def sower_death(rng, i):
    """It comes down like a rick: the voice goes out of it, then stalk after stalk breaks under the rest."""
    s = 4.4
    last = groan(rng, 2.4, [(0, 80), (0.4, 66), (1, 33)], 0.55)
    wood = creak(rng, s, 120, 2000) * points(s, (0, 0.3), (1.8, 0.7), (3.5, 1.0), (s, 0.0))
    breaks = grains(rng, s, 24.0, 300.0, 3200.0, 0.02) * points(s, (0, 0.0), (1.8, 0.5), (3.55, 1.0), (s, 0.1))
    fall = thump(0.8, 90, 30, 0.16, 0.5)
    straw = rustle(rng, 1.2, 160.0) * points(1.2, (0, 1.0), (1.2, 0.0))
    return room(rng, layers((last, 1.0), (wood, 0.5), (breaks, 0.7), (fall, 0.9, 3.55), (straw, 0.4, 3.6)), 1.5, 0.28)


# Name -> how many variants, and the recipe. tools/ci/check_sounds.py reads the names here.
MAKES = {
    "fields_chirr": (3, chirr),
    "fields_crow": (2, crow),
    "fields_sower_call": (1, sower_call),
    "fields_sower_roar": (2, sower_roar),
    "fields_sower_warn": (2, sower_warn),
    "fields_sower_sweep": (2, sower_sweep),
    "fields_sower_tear": (3, sower_tear),
    "fields_sower_seed": (2, sower_seed),
    "fields_sower_sprout": (3, sower_sprout),
    "fields_sower_death": (1, sower_death),
}


def write(path, x):
    data = np.round(np.clip(x, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(data.tobytes())


def main():
    for name, (variants, recipe) in MAKES.items():
        for i in range(variants):
            rng = np.random.default_rng(zlib.crc32(f"{name}{i}".encode()))
            x = finish(recipe(rng, i), push=1.2, bass=-4.0, presence=2.0, peak=-2.0)
            write(os.path.join(OUT, "%s_%02d.wav" % (name, i + 1)), x)
        print(name, variants, "x", round(len(x) / SR, 2), "s")


if __name__ == "__main__":
    main()
