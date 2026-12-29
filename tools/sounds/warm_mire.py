#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.4.6", "scipy==1.17.1"]
# ///
"""The sounds of the Warm Mire, made by code alone (no recordings): the thin voice of a wandering light, the sigh of one
going out, bubbles coming up through the peat and the slow breath of the bog.

    uv run tools/sounds/warm_mire.py            # into mods/core/level/warm_mire/sounds

Each file is the same on every run.
"""
import os
import wave

import numpy as np
from scipy import signal

SR = 44100
TAU = 2.0 * np.pi
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "mods", "core", "level", "warm_mire", "sounds")


def times(seconds):
    return np.arange(int(round(seconds * SR))) / SR


def band(x, low, high):
    sos = signal.butter(2, [low, high], "bandpass", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def lowpass(x, cut):
    return signal.sosfilt(signal.butter(3, cut, "lowpass", fs=SR, output="sos"), x)


def room(x, rng, seconds=1.1, wet=0.35):
    """A dull open place: the sound over a burst of fading noise."""
    t = times(seconds)
    tail = rng.standard_normal(len(t)) * np.exp(-t / (seconds * 0.22))
    tail = lowpass(tail, 2400.0)
    tail /= np.sqrt(np.sum(tail ** 2))
    echo = signal.fftconvolve(x, tail)
    out = np.concatenate([x, np.zeros(len(echo) - len(x))])
    return out + wet * echo


def write(name, x, peak):
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((np.clip(x, -1.0, 1.0) * 32767).astype("<i2").tobytes())
    print("[sounds] %s %.2f s" % (name, len(x) / SR))


def wisp_loop():
    """Two soft notes a hair apart that beat against each other, and a breath of air. Every part makes a whole number
    of turns in the loop, so it closes on itself."""
    seconds = 6.0
    t = times(seconds)
    rng = np.random.default_rng(1)

    def turns(hz):
        return round(hz * seconds) / seconds

    voice = np.zeros_like(t)
    for hz, level, beat in ((659.3, 1.0, 0.5), (662.0, 0.8, 0.333), (987.8, 0.3, 0.667), (494.0, 0.35, 0.167)):
        sway = 1.0 + 0.0025 * np.sin(TAU * turns(3.3) * t + level * 5.0)
        swell = 0.6 + 0.4 * np.sin(TAU * turns(beat) * t + level * 3.0)
        voice += level * swell * np.sin(TAU * np.cumsum(turns(hz) * sway) / SR)
    fade = int(0.25 * SR)
    wind = band(rng.standard_normal(len(t) * 2 + fade), 900.0, 3800.0)[len(t):]
    air = wind[:len(t)]
    ramp = np.linspace(0.0, 1.0, fade)
    head = wind[len(t):]  # what comes after the end leads into the beginning
    air[:fade] = air[:fade] * ramp + head * (1.0 - ramp)
    air *= 0.55 + 0.45 * np.sin(TAU * turns(0.5) * t)
    write("wisp_loop", voice + 0.9 * air, 0.45)


def wisp_gone():
    """A falling sigh: the note slides down and breaks into air."""
    seconds = 1.6
    t = times(seconds)
    rng = np.random.default_rng(2)
    env = np.minimum(t / 0.04, 1.0) * np.exp(-t / 0.5)
    freq = 140.0 + 560.0 * np.exp(-t / 0.45)
    phase = TAU * np.cumsum(freq) / SR
    voice = np.sin(phase) + 0.4 * np.sin(phase * 1.503) + 0.25 * np.sin(phase * 0.5)
    air = band(rng.standard_normal(len(t)), 300.0, 2600.0) * np.exp(-t / 0.35)
    write("wisp_gone", room(env * voice + 1.3 * air * np.minimum(t / 0.1, 1.0), rng, 1.3, 0.5), 0.7)


def bubbles():
    """A few fat bubbles breaking: each a short rising note with a wet click."""
    for n in range(3):
        rng = np.random.default_rng(10 + n)
        x = np.zeros(int(1.5 * SR))
        at = 0.02
        for _ in range(int(rng.integers(3, 7))):
            length = rng.uniform(0.05, 0.14)
            t = times(length)
            base = rng.uniform(130.0, 420.0)
            freq = base * (1.0 + 1.3 * (t / length) ** 2)
            pop = np.sin(TAU * np.cumsum(freq) / SR) * np.sin(np.pi * np.minimum(t / length, 1.0)) ** 0.7
            click = band(rng.standard_normal(len(t)), 700.0, 5000.0) * np.exp(-np.abs(t - length * 0.92) / 0.004)
            i = int(at * SR)
            x[i:i + len(t)] += (pop + 0.35 * click) * rng.uniform(0.4, 1.0)
            at += rng.uniform(0.07, 0.26)
        write("bubbles_%02d" % (n + 1), room(x, rng, 0.7, 0.2), 0.55)


def breath():
    """Something very large lets its breath out under the peat."""
    for n in range(3):
        seconds = 7.0 - 0.5 * n
        t = times(seconds)
        rng = np.random.default_rng(20 + n)
        rise = 2.6 - 0.3 * n
        env = np.where(t < rise, (t / rise) ** 2, np.clip((seconds - t) / (seconds - rise), 0.0, 1.0) ** 1.6)
        base = 46.0 - 3.5 * n
        freq = base * (1.0 + 0.09 * np.sin(np.pi * t / seconds)) + 0.6 * np.sin(TAU * 0.9 * t)
        phase = TAU * np.cumsum(freq) / SR
        groan = np.sin(phase) + 0.55 * np.sin(2.0 * phase + 1.0) + 0.3 * np.sin(3.01 * phase) + 0.12 * np.sin(5.02 * phase)
        air = lowpass(rng.standard_normal(len(t)), 520.0) * (0.7 + 0.3 * np.sin(TAU * 0.37 * t))
        write("breath_%02d" % (n + 1), room(env * (groan + 2.2 * air), rng, 2.2, 0.55), 0.6)


# The sounds made here and what each is made by, for tools/ci/check_sounds.py.
MAKES = {"wisp": wisp_loop, "wisp_gone": wisp_gone, "bubbles": bubbles, "breath": breath}


if __name__ == "__main__":
    wisp_loop()
    wisp_gone()
    bubbles()
    breath()
