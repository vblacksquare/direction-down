"""The sounds of the planet of the great roots, all made here from nothing: the living wood groaning (also heard far
off in the forest) and a knot of the root breaking.

Run from the project root:

    uv run --python 3.14 --with numpy --with scipy python tools/sounds/roots.py

Writes mods/core/sounds/world/root_groan_01..03.wav and knot_break_01..02.wav.
"""

import os
import sys
import wave

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synth as s  # noqa: E402

OUT = "mods/core/sounds/world"


def creak(rng, seconds, rate, pitch):
    """Wood under strain: it sticks and slips, a train of small knocks whose rate wanders, each ringing the wood."""
    n = s.samples(seconds)
    speed = s.wander(rng, seconds, 2.4, rate * 0.45, rate * 1.6)
    phase = np.cumsum(speed) / s.SR
    ticks = np.zeros(n)
    at = np.nonzero(np.diff(np.floor(phase)) > 0)[0]
    ticks[at] = rng.uniform(0.35, 1.0, len(at))
    out = np.zeros(n)
    for mult, q, gain in ((1.0, 9.0, 1.0), (2.37, 12.0, 0.7), (4.1, 14.0, 0.45), (7.3, 10.0, 0.22)):
        out += s.band(ticks, pitch * mult * (1 - 1.0 / q), pitch * mult * (1 + 1.0 / q)) * gain
    return out / max(np.max(np.abs(out)), 1e-9)


def groan(seed):
    rng = np.random.default_rng(seed)
    length = rng.uniform(2.6, 3.4)
    body = creak(rng, length, rng.uniform(26.0, 40.0), rng.uniform(95.0, 140.0))
    body *= s.swell(length, length * rng.uniform(0.35, 0.55), 1.6, 1.8)
    deep = s.lowpass(s.noise(rng, length, -6.0), 90.0, 3)
    deep = deep / np.max(np.abs(deep)) * s.swell(length, length * 0.45, 1.4, 1.6)
    tone = s.sine(s.glide(length, (0.0, 58.0), (length * 0.5, 49.0), (length, 41.0)), length)
    tone *= s.swell(length, length * 0.5, 2.0, 2.0) * (0.7 + 0.3 * s.wander(rng, length, 5.0, 0.0, 1.0))
    x = s.layers((body, 0.8), (deep, 0.55), (tone, 0.3))
    return s.finish(s.room(rng, x, 1.6, 0.34, 60.0, 2600.0), push=1.2, low_cut=28.0, bass=-2.0, presence=2.0, peak=-3.0)


def break_(seed):
    """A knot split open: a crack, splinters, the thud of it falling in on itself."""
    rng = np.random.default_rng(seed)
    crack = s.click(rng, 0.3, 700.0, 0.012) * s.decay(0.3, 0.05)
    splinters = s.grains(rng, 1.1, s.points(1.1, (0.0, 240.0), (1.1, 12.0)), 500.0, 3800.0, 0.006)
    splinters *= s.decay(1.1, 0.32)
    thud = s.thump(0.9, 130.0, 42.0, 0.09, 0.28)
    strain = creak(rng, 1.4, 70.0, 150.0) * s.decay(1.4, 0.4, 0.02)
    x = s.layers((crack, 1.0), (splinters, 0.55, 0.02), (thud, 0.9, 0.03), (strain, 0.5, 0.1))
    return s.finish(s.room(rng, x, 1.2, 0.26, 80.0, 4200.0), push=1.35, low_cut=30.0, bass=-2.0, presence=4.0, peak=-2.0)


def write(name, x):
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(s.SR)
        w.writeframes((np.clip(x, -1.0, 1.0) * 32767).astype("<i2").tobytes())
    print(path, "%.2f s, peak %.2f" % (len(x) / s.SR, np.max(np.abs(x))))


# The sounds made here and what each is made by, for tools/ci/check_sounds.py.
MAKES = {"root_groan": groan, "knot_break": break_}


if __name__ == "__main__":
    for i in range(3):
        write("root_groan_%02d" % (i + 1), groan(7100 + i))
    for i in range(2):
        write("knot_break_%02d" % (i + 1), break_(7200 + i))
