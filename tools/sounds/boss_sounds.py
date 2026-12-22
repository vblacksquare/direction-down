#!/usr/bin/env python3
"""Synthesises the boss fight's sounds into mods/core/sounds/boss (our own, no third-party audio).

Run from the repository root: python3 tools/sounds/boss_sounds.py
"""
import math
import os
import random
import struct
import wave

RATE = 44100
OUT = os.path.join("mods", "core", "sounds", "boss")


def write(name, samples):
    peak = max(abs(s) for s in samples) or 1.0
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", int(s / peak * 0.8 * 32767)) for s in samples))


def envelope(t, length, attack=0.01, release=0.15):
    return min(1.0, t / attack) * min(1.0, max(0.0, length - t) / release)


def warning():
    """Two rising alarm notes: something is about to land."""
    out = []
    for note in (520.0, 780.0):
        phase = 0.0
        for n in range(int(0.16 * RATE)):
            t = n / RATE
            phase += (note + 120.0 * t / 0.16) / RATE
            square = 1.0 if phase % 1.0 < 0.5 else -1.0
            out.append((0.4 * square + 0.6 * math.sin(2 * math.pi * phase)) * envelope(t, 0.16, release=0.05))
        out += [0.0] * int(0.04 * RATE)
    return out


def roar(rng):
    out, low, phase = [], 0.0, 0.0
    for n in range(int(1.4 * RATE)):
        t = n / RATE
        phase += (70.0 - 25.0 * t + 6.0 * math.sin(2 * math.pi * 11.0 * t)) / RATE
        low += (rng.uniform(-1.0, 1.0) - low) * 0.05
        saw = 2.0 * (phase % 1.0) - 1.0
        out.append((0.6 * saw + 1.6 * low) * envelope(t, 1.4, attack=0.12, release=0.6))
    return out


def slam(rng):
    out, low, phase = [], 0.0, 0.0
    for n in range(int(0.7 * RATE)):
        t = n / RATE
        phase += (90.0 * math.exp(-4.0 * t) + 30.0) / RATE
        low += (rng.uniform(-1.0, 1.0) - low) * 0.12
        out.append((math.sin(2 * math.pi * phase) + 2.0 * low * math.exp(-9.0 * t)) * math.exp(-4.0 * t)
                   * envelope(t, 0.7, attack=0.002))
    return out


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    rng = random.Random(7)
    write("boss_warning_01", warning())
    write("boss_roar_01", roar(rng))
    write("boss_slam_01", slam(rng))
