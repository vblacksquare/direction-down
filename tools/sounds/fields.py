"""The voices of the Barren Fields (mods/core/fields_fauna.gd), synthesised, no recordings:

    uv run --python 3.14 --with numpy --with scipy python tools/sounds/fields.py

Writes mods/core/sounds/enemies/fields_*.wav. Both warn of something: the locust's dry chirr before its leap, the
cockerel's cracked crow that hurries those round it if it is let finish.
"""
import os
import sys
import wave
import zlib

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import (SR, band, decay, drive, finish, glide, highpass, layers, lowpass, noise, points, room,  # noqa: E402
    sine, swell, voice)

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


def write(path, x):
    data = np.round(np.clip(x, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(data.tobytes())


def main():
    for name, variants, recipe in (("fields_chirr", 3, chirr), ("fields_crow", 2, crow)):
        for i in range(variants):
            rng = np.random.default_rng(zlib.crc32(f"{name}{i}".encode()))
            x = finish(recipe(rng, i), push=1.2, bass=-4.0, presence=2.0, peak=-2.0)
            write(os.path.join(OUT, "%s_%02d.wav" % (name, i + 1)), x)
        print(name, variants, "x", round(len(x) / SR, 2), "s")


if __name__ == "__main__":
    main()
