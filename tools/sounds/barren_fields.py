"""The sounds of the Barren Fields, made from noise alone (no recording): the dry rustle of somebody pushing through
the stalks, the rush of a whole field waking with a thud under it, the wind over the bare soil and a door left open
that knocks in it.

Run from the project root:

    uv run --python 3.14 tools/sounds/barren_fields.py
"""

# /// script
# dependencies = ["numpy"]
# ///

import os
import wave

import numpy as np

RATE = 44100
OUT = "mods/core/sounds/world"


def band(noise, low, high):
    """What of `noise` lies between `low` and `high` Hz, with soft edges."""
    spectrum = np.fft.rfft(noise)
    f = np.fft.rfftfreq(len(noise), 1.0 / RATE)
    keep = 1.0 / (1.0 + (low / np.maximum(f, 1.0)) ** 6) / (1.0 + (f / high) ** 6)
    return np.fft.irfft(spectrum * keep, len(noise))


def crackle(rng, seconds, per_second, low, high, shape):
    """Dry stalks against each other: short bursts of noise, as many and as loud as `shape(t)` says."""
    n = int(seconds * RATE)
    out = np.zeros(n)
    for _ in range(int(per_second * seconds)):
        at = rng.uniform(0.0, seconds)
        loud = shape(at / seconds)
        length = int(rng.uniform(0.004, 0.03) * RATE)
        start = int(at * RATE)
        length = min(length, n - start)
        if length < 8 or loud <= 0.0:
            continue
        env = np.exp(-np.linspace(0.0, 5.0, length))
        out[start:start + length] += rng.standard_normal(length) * env * loud * rng.uniform(0.3, 1.0)
    return band(out, low, high)


def thud(seconds, at, pitch, decay):
    t = np.arange(int(seconds * RATE)) / RATE - at
    fall = pitch * (1.0 + 0.8 * np.exp(-np.maximum(t, 0.0) * 18.0))
    tone = np.sin(2.0 * np.pi * np.cumsum(fall) / RATE)
    return np.where(t > 0.0, tone * np.exp(-np.maximum(t, 0.0) / decay), 0.0)


def wind(seconds, seed):
    """A loop without a seam: the filter works on the whole buffer as a circle, and the gusts are whole turns."""
    rng = np.random.RandomState(seed)
    n = int(seconds * RATE)
    t = np.arange(n) / n * 2.0 * np.pi
    low = band(rng.standard_normal(n), 60.0, 320.0)
    high = band(rng.standard_normal(n), 900.0, 2600.0)
    gust = 0.62 + 0.24 * np.sin(2.0 * t + 1.3) + 0.14 * np.sin(5.0 * t)
    grit = 0.5 + 0.5 * np.sin(3.0 * t + 4.0)
    return low / np.std(low) * gust + 0.22 * high / np.std(high) * gust * grit


def knock(seed):
    """A plank door against its frame, twice, the second one softer."""
    rng = np.random.RandomState(seed)
    seconds = 1.6
    out = np.zeros(int(seconds * RATE))
    for at, loud in ((0.05, 1.0), (0.62 + 0.1 * rng.rand(), 0.55)):
        out += loud * (thud(seconds, at, 118.0, 0.07) + 0.6 * thud(seconds, at, 263.0, 0.035))
        burst = crackle(rng, seconds, 40, 500.0, 3500.0, lambda t, a=at: 1.0 if abs(t * seconds - a - 0.02) < 0.03 else 0.0)
        out += loud * 0.5 * burst / max(np.max(np.abs(burst)), 1e-9)
    return out


def write_loop(name, data, peak):
    """At half the rate: nothing of the wind lies above what that holds. Every second sample keeps it a circle."""
    data = data[::2]
    data = data / np.max(np.abs(data)) * peak
    with wave.open(os.path.join("mods/core/sounds/ambience", name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE // 2)
        f.writeframes((data * 32767.0).astype("<i2").tobytes())
    print("%s: %.1f s, rms %.3f" % (name, len(data) / (RATE // 2), float(np.sqrt(np.mean(data ** 2)))))


def write(name, data, peak):
    data = data / np.max(np.abs(data)) * peak
    edge = int(0.005 * RATE)
    data[:edge] *= np.linspace(0.0, 1.0, edge)
    data[-edge * 8:] *= np.linspace(1.0, 0.0, edge * 8)
    with wave.open(os.path.join(OUT, name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((data * 32767.0).astype("<i2").tobytes())
    print("%s: %.2f s, rms %.3f" % (name, len(data) / RATE, float(np.sqrt(np.mean(data ** 2)))))


def main():
    for k, seed in enumerate((31, 57)):
        rng = np.random.RandomState(seed)
        rustle = crackle(rng, 0.8, 130, 1400.0, 7500.0, lambda t: np.sin(np.pi * t) ** 1.5)
        write("bf_rustle_%02d.wav" % (k + 1), rustle, 0.55)

    rng = np.random.RandomState(91)
    seconds = 2.6
    rush = crackle(rng, seconds, 520, 700.0, 6500.0, lambda t: min(t * 9.0, 1.0) * (1.0 - t) ** 1.3)
    rush /= np.max(np.abs(rush))
    swell = band(rng.standard_normal(int(seconds * RATE)), 90.0, 600.0)
    t = np.linspace(0.0, 1.0, len(swell))
    swell = swell / np.max(np.abs(swell)) * np.minimum(t * 3.0, 1.0) * (1.0 - t) ** 2
    ground = thud(seconds, 0.75, 46.0, 0.45) + 0.6 * thud(seconds, 1.02, 39.0, 0.5)
    write("bf_wake_01.wav", 0.7 * rush + 0.55 * swell + 0.75 * ground, 0.9)

    write_loop("amb_barren_loop.wav", wind(16.0, 7), 0.6)
    for k, seed in enumerate((5, 12, 23)):
        write("bf_door_%02d.wav" % (k + 1), knock(seed), 0.7)


# The sounds made here and what each is made by, for tools/ci/check_sounds.py.
MAKES = {"bf_rustle": crackle, "bf_wake": thud, "amb_barren": wind, "bf_door": knock}


if __name__ == "__main__":
    main()
