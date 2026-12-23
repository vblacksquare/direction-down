#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.4.6", "scipy==1.17.1", "soundfile==0.14.0"]
# ///
"""Measures sound files: a check for ears that are not there.

    uv run tools/sounds/measure.py [dir or files...]      # default: mods/core/sounds

Per file: length; peak; loudness (K-weighted, the loudest 0.2 s, near LUFS: what volume_db in
mods/core/main.gd is set from); the time to the peak; how the energy splits between low (< 200 Hz), middle
and high (> 2.5 kHz); for a loop, the jump at the seam against its usual step (above 3 it would click).
Exits with 1 if a file clips, is silent, has an offset or a bad seam.
"""
import glob
import os
import sys
import wave

import numpy as np
import soundfile
from scipy import signal

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "mods", "core", "sounds")


def read(path):
    if path.endswith(".ogg"):
        return soundfile.read(path, always_2d=True)
    with wave.open(path) as f:
        x = np.frombuffer(f.readframes(f.getnframes()), "<i2").astype(float) / 32768.0
        return x.reshape(-1, f.getnchannels()), f.getframerate()


def k_weighted(x, sr):
    """ITU-R BS.1770: ears hear little bass and favour the top."""
    g, q, f = 3.99984, 0.7071752, 1681.97445
    k, v = np.tan(np.pi * f / sr), 10 ** (g / 20)
    vb = v ** 0.4996667741545416
    a0 = 1 + k / q + k * k
    x = signal.lfilter([(v + vb * k / q + k * k) / a0, 2 * (k * k - v) / a0, (v - vb * k / q + k * k) / a0],
        [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0], x, axis=0)
    q, f = 0.5003270, 38.1354709
    k = np.tan(np.pi * f / sr)
    a0 = 1 + k / q + k * k
    return signal.lfilter([1, -2, 1], [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0], x, axis=0)


def loudness(x, sr):
    power = np.sum(k_weighted(np.pad(x, ((0, int(0.2 * sr)), (0, 0))), sr) ** 2, axis=1)
    window = int(0.2 * sr)
    total = np.cumsum(np.concatenate([[0.0], power]))
    return -0.691 + 10 * np.log10(np.max(total[window:] - total[:-window]) / window + 1e-12)


def main():
    paths = []
    for a in sys.argv[1:] or [ROOT]:
        if not os.path.isdir(a):
            paths.append(a)
            continue
        found = glob.glob(os.path.join(a, "**", "*.wav"), recursive=True) + glob.glob(os.path.join(a, "**", "*.ogg"), recursive=True)
        # The music has its own measure (tools/music/measure.py).
        paths += sorted(p for p in found if os.sep + "music" + os.sep not in p)
    bad = 0
    print("%-24s %6s %6s %6s %7s %4s %4s %4s  %s" % ("file", "sec", "peak", "loud", "attack", "low", "mid", "high", "notes"))
    for path in paths:
        x, sr = read(path)
        mono = x.mean(axis=1)
        peak = np.max(np.abs(x))
        spectrum = np.abs(np.fft.rfft(mono)) ** 2
        f = np.fft.rfftfreq(len(mono), 1 / sr)
        total = spectrum.sum() + 1e-12
        low, high = spectrum[f < 200].sum() / total, spectrum[f > 2500].sum() / total
        notes = []
        if peak >= 0.999:
            notes.append("CLIPS")
        if peak < 0.05:
            notes.append("SILENT")
        if abs(mono.mean()) > 0.01:
            notes.append("OFFSET")
        if os.path.splitext(path)[0].endswith("_loop"):
            seam = np.max(np.abs(x[0] - x[-1])) / (np.sqrt(np.mean(np.diff(x, axis=0) ** 2)) + 1e-9)
            notes.append(("seam %.1f" if seam < 3 else "BAD SEAM %.1f") % seam)
        bad += any(n.split()[0].isupper() for n in notes)
        print("%-24s %6.2f %6.1f %6.1f %5.0fms %3.0f%% %3.0f%% %3.0f%%  %s" % (os.path.basename(path)[:-4], len(x) / sr,
            20 * np.log10(peak + 1e-9), loudness(x, sr), np.argmax(np.abs(mono)) / sr * 1000,
            low * 100, (1 - low - high) * 100, high * 100, ", ".join(notes)))
    print("%d files, %d bad" % (len(paths), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
