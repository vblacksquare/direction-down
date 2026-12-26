"""Makes the sounds of the Storm Roost (mods/core/storm_clutches.gd) from nothing: a clutch of eggs broken, and the cry
of what laid them, near and far. Own work, CC0.

    uv run --python 3.14 --with numpy tools/sounds/storm_sounds.py
"""

import os
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "mods", "core", "sounds", "storm")


def time(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def band(signal, low, high):
    """What of the signal lies between two frequencies, with soft edges."""
    spectrum = np.fft.rfft(signal)
    f = np.fft.rfftfreq(len(signal), 1.0 / RATE)
    keep = 1.0 / (1.0 + (low / np.maximum(f, 1.0)) ** 4) / (1.0 + (f / high) ** 4)
    return np.fft.irfft(spectrum * keep, len(signal))


def swell(t, start, attack, length):
    """An envelope from `start`: up over `attack`, then dying away over `length`."""
    x = t - start
    return np.where(x < 0.0, 0.0, np.minimum(x / attack, 1.0) * np.exp(-np.maximum(x - attack, 0.0) / (length / 3.0)))


def echoes(signal, taps, tail):
    out = np.concatenate([signal, np.zeros(int(tail * RATE))])
    for delay, gain, high in taps:
        late = band(signal, 60.0, high) * gain
        at = int(delay * RATE)
        out[at:at + len(late)] += late[: len(out) - at]
    return out


def save(name, signal, peak):
    signal = signal / max(np.abs(signal).max(), 1e-9) * peak
    fade = int(0.02 * RATE)
    signal[-fade:] *= np.linspace(1.0, 0.0, fade)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((signal * 32767).astype("<i2").tobytes())
    print(name, round(len(signal) / RATE, 2), "s")


def egg_break(seed):
    """Shell giving way: a dull knock, a dozen dry cracks and something wet after them."""
    rng = np.random.RandomState(seed)
    t = time(1.1)
    out = np.sin(2 * np.pi * (140.0 - 60.0 * t) * t) * swell(t, 0.0, 0.004, 0.18) * 0.9
    for _ in range(14):
        at = abs(rng.normal(0.0, 0.11))
        crack = band(rng.randn(len(t)), rng.uniform(1200, 3000), rng.uniform(5000, 9000))
        out += crack * swell(t, at, 0.001, rng.uniform(0.015, 0.05)) * rng.uniform(0.2, 0.8)
    wet = band(rng.randn(len(t)), 250.0, 1400.0)
    out += wet * swell(t, 0.07, 0.05, 0.5) * (0.6 + 0.4 * np.sin(2 * np.pi * 23.0 * t)) * 0.7
    return out


def cry(seed, seconds=2.6):
    """A very large throat: a screech that climbs, breaks and falls, rough with breath."""
    rng = np.random.RandomState(seed)
    t = time(seconds)
    part = t / seconds
    pitch = np.interp(part, [0.0, 0.12, 0.3, 0.55, 1.0], [430.0, 760.0, 690.0, 560.0, 270.0])
    pitch = pitch * (1.0 + 0.035 * np.sin(2 * np.pi * 11.0 * t) + 0.02 * band(rng.randn(len(t)), 4.0, 30.0) * 8.0)
    phase = 2 * np.pi * np.cumsum(pitch) / RATE
    voice = sum(np.sin(phase * k + rng.uniform(0, 6.0)) / k ** 0.8 for k in range(1, 9))
    # The roughness of it: the voice is chopped unevenly, as a crow's is.
    rasp = 0.62 + 0.38 * np.sign(np.sin(phase * 0.5 + 2.0 * np.sin(2 * np.pi * 7.0 * t)))
    breath = band(rng.randn(len(t)), 900.0, 4200.0) * 2.4
    env = np.interp(part, [0.0, 0.05, 0.2, 0.6, 1.0], [0.0, 1.0, 0.9, 0.55, 0.0])
    low = np.sin(phase * 0.25) * 0.8
    return np.tanh((voice * rasp + breath + low) * env * 0.9)


def main():
    save("egg_break_01", egg_break(11), 0.85)
    save("egg_break_02", egg_break(12), 0.85)
    near = cry(31)
    save("cry_near", echoes(near, [(0.31, 0.35, 3000.0), (0.74, 0.2, 1800.0), (1.3, 0.1, 1100.0)], 1.8), 0.9)
    # From far off the wind has taken the top of it, and the rocks give it back more than once.
    far = band(cry(31), 180.0, 1500.0)
    save("cry_far", echoes(far, [(0.42, 0.6, 1100.0), (0.97, 0.45, 900.0), (1.8, 0.28, 700.0)], 2.4), 0.55)


# The sounds made here and what each is made by, for tools/ci/check_sounds.py.
MAKES = {"egg_break": egg_break, "cry_near": cry, "cry_far": cry}


if __name__ == "__main__":
    main()
