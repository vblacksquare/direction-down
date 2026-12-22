#!/usr/bin/env python3
"""Checks the composed music by measurement: peak and RMS levels, the loop seam, lengths and spectrum.

    python3 tools/music/measure.py [music_dir]      # default: mods/core/sounds/music

Decodes each .ogg with ffmpeg and prints one line per file, plus the loudest mixes of the run layers
as the game adds them up. Exits with 1 if a check fails. Standard library only.
"""
import array
import cmath
import math
import os
import subprocess
import sys

from compose import SR, TRACKS

LAYERS = ["run_atmo", "run_rhythm", "run_synth", "run_perc"]
BANDS = (("sub <80", 0, 80), ("bass 80-250", 80, 250), ("low mid 250-1k", 250, 1000),
    ("high mid 1k-4k", 1000, 4000), ("high >4k", 4000, SR / 2))
WINDOW = 4096

failed = []


def check(name, ok, detail):
    if not ok:
        failed.append("%s: %s" % (name, detail))


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "s16le", "-ac", "2", "-ar", str(SR), "-"],
        check=True, capture_output=True).stdout
    data = array.array("h", raw)
    if sys.byteorder == "big":
        data.byteswap()
    return [[v / 32768.0 for v in data[c::2]] for c in range(2)]


def to_db(x):
    return 20.0 * math.log10(max(x, 1e-9))


def levels(channels):
    peak = max(max(abs(v) for v in c) for c in channels)
    rms = math.sqrt(sum(v * v for c in channels for v in c) / (len(channels) * len(channels[0])))
    return to_db(peak), to_db(rms)


def seam(channels):
    """The step from the last sample back to the first, against the steps inside the loop: a click
    would stand out above almost all of them."""
    worst = 0.0
    for c in channels:
        steps = sorted(abs(c[i + 1] - c[i]) for i in range(0, len(c) - 1))
        usual = steps[int(len(steps) * 0.999)]
        worst = max(worst, abs(c[0] - c[-1]) / max(usual, 1e-6))
    return worst


def seam_level_jump(channels):
    """Loudness (dB) of the last 50 ms against the first 50 ms: a tail cut off at the end would show."""
    n = SR // 20
    head = math.sqrt(sum(v * v for c in channels for v in c[:n]) / (2 * n))
    tail = math.sqrt(sum(v * v for c in channels for v in c[-n:]) / (2 * n))
    return to_db(head) - to_db(tail)


def fft(x):
    n = len(x)
    if n == 1:
        return x
    even, odd = fft(x[0::2]), fft(x[1::2])
    turned = [cmath.exp(-2j * math.pi * k / n) * odd[k] for k in range(n // 2)]
    return [even[k] + turned[k] for k in range(n // 2)] + [even[k] - turned[k] for k in range(n // 2)]


def spectrum(channels):
    """Share of the energy in each band, percent, and the spectral centroid in Hz."""
    mono = [(a + b) / 2 for a, b in zip(*channels)]
    hann = [0.5 - 0.5 * math.cos(2 * math.pi * i / WINDOW) for i in range(WINDOW)]
    power = [0.0] * (WINDOW // 2)
    # 48 windows spread over the loop are enough to tell the layers apart.
    for w in range(48):
        at = (len(mono) - WINDOW) * w // 47
        out = fft([complex(mono[at + i] * hann[i]) for i in range(WINDOW)])
        for k in range(WINDOW // 2):
            power[k] += abs(out[k]) ** 2
    total = sum(power)
    step = SR / WINDOW
    shares = [100.0 * sum(p for k, p in enumerate(power) if low <= k * step < high) / total
        for _, low, high in BANDS]
    centroid = sum(k * step * p for k, p in enumerate(power)) / total
    return shares, centroid


def main():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "mods", "core", "sounds", "music")
    audio = {}
    print("%-11s %7s %7s %7s %6s %7s %7s  %s" % ("file", "seconds", "peak dB", "RMS dB", "seam", "jump dB",
        "centre", " / ".join(b[0] for b in BANDS) + " (% of energy)"))
    for name, (bpm, bars, rms_target, _) in TRACKS.items():
        channels = audio[name] = decode(os.path.join(folder, name + ".ogg"))
        seconds = len(channels[0]) / SR
        peak, rms = levels(channels)
        step = seam(channels)
        jump = seam_level_jump(channels)
        shares, centroid = spectrum(channels)
        print("%-11s %7.3f %7.2f %7.2f %6.2f %7.1f %5.0f Hz  %s" % (name, seconds, peak, rms, step, jump, centroid,
            " / ".join("%.1f" % s for s in shares)))
        samples = bars * 4 * round(SR * 60 / bpm)
        check(name, len(channels[0]) == samples, "%d samples, not %d (%d bars at %d bpm)" % (len(channels[0]),
            samples, bars, bpm))
        check(name, peak <= -1.0, "peak %.2f dBFS" % peak)
        check(name, abs(rms - rms_target) <= 1.5, "RMS %.2f dBFS, meant to be %.1f" % (rms, rms_target))
        check(name, step <= 1.0, "the loop seam steps %.2f times as far as the signal usually does" % step)
    check("run layers", len({len(audio[n][0]) for n in LAYERS}) == 1, "different lengths")
    # The mixes the game plays: the layers come in one after another, all at their own level.
    for count in range(1, len(LAYERS) + 1):
        mix = [[sum(v) for v in zip(*(audio[n][c] for n in LAYERS[:count]))] for c in range(2)]
        peak, rms = levels(mix)
        print("run x%d      %7.3f %7.2f %7.2f %6.2f" % (count, len(mix[0]) / SR, peak, rms, seam(mix)))
        check("run, %d layers" % count, peak <= -1.0, "peak %.2f dBFS" % peak)
    for line in failed:
        print("FAILED %s" % line)
    print("music: %s" % ("ok" if not failed else "%d failed" % len(failed)))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
