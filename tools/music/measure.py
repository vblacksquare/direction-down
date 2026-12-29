# /// script
# requires-python = ">=3.11,<3.14"
# dependencies = ["numpy==2.4.6", "scipy==1.17.1", "soundfile==0.14.0"]
# ///
"""Checks the loops of the music by measurement: peak and RMS levels, the loop seam, lengths and spectrum.

    uv run tools/music/measure.py [music_dir]      # default: mods/core/sounds/music

Prints one line per file, plus the mixes of the run layers as the game adds them up. Exits with 1 if a
check fails.
"""
import os
import sys

import numpy as np
import soundfile

from cold_flame import TRACKS
from compose import SR, Loop

LAYERS = ["run_atmo", "run_rhythm", "run_guitar", "run_perc"]
BANDS = (("sub <80", 0, 80), ("bass 80-250", 80, 250), ("low mid 250-1k", 250, 1000),
    ("high mid 1k-4k", 1000, 4000), ("high >4k", 4000, SR / 2))
WINDOW = 4096

failed = []


def check(name, ok, detail):
    if not ok:
        failed.append("%s: %s" % (name, detail))


def to_db(x):
    return 20.0 * np.log10(max(x, 1e-9))


def levels(sound):
    return to_db(np.abs(sound).max()), to_db(np.sqrt((sound ** 2).mean()))


def seam(sound, bars):
    """The step from the last sample back to the first, against the steps inside the loop: a click would stand out above
    almost all of them, and above the same step at the other bar lines (a kick on the first beat is no click)."""
    usual = np.quantile(np.abs(np.diff(sound, axis=1)), 0.999, axis=1)
    lines = np.arange(1, bars) * (sound.shape[1] // bars)
    usual = np.maximum(usual, np.abs(sound[:, lines] - sound[:, lines - 1]).max(axis=1))
    return (np.abs(sound[:, 0] - sound[:, -1]) / np.maximum(usual, 1e-6)).max()


def spectrum(sound):
    """Share of the energy in each band, percent, and the spectral centroid in Hz."""
    mono = sound.mean(axis=0)
    frames = mono[:len(mono) // WINDOW * WINDOW].reshape(-1, WINDOW) * np.hanning(WINDOW)
    power = (np.abs(np.fft.rfft(frames, axis=1)) ** 2).sum(axis=0)
    freq = np.fft.rfftfreq(WINDOW, 1.0 / SR)
    return [100.0 * power[(freq >= low) & (freq < high)].sum() / power.sum() for _, low, high in BANDS], \
        (freq * power).sum() / power.sum()


def main():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "mods", "core", "sounds", "music")
    audio = {}
    print("%-11s %7s %7s %7s %6s %8s  %s" % ("file", "seconds", "peak dB", "RMS dB", "seam", "centre",
        " / ".join(b[0] for b in BANDS) + " (% of energy)"))
    for name, (bpm, bars, rms_target, _) in TRACKS.items():
        sound, rate = soundfile.read(os.path.join(folder, name + ".ogg"), always_2d=True)
        sound = audio[name] = sound.T
        peak, rms = levels(sound)
        step = seam(sound, bars)
        shares, centroid = spectrum(sound)
        print("%-11s %7.3f %7.2f %7.2f %6.2f %5.0f Hz  %s" % (name, sound.shape[1] / rate, peak, rms, step, centroid,
            " / ".join("%.1f" % s for s in shares)))
        samples = Loop(bpm, bars).n
        check(name, rate == SR and sound.shape[0] == 2, "%d Hz, %d channels" % (rate, sound.shape[0]))
        check(name, sound.shape[1] == samples, "%d samples, not %d (%d bars at %d bpm)" % (sound.shape[1],
            samples, bars, bpm))
        check(name, peak <= -1.0, "peak %.2f dBFS" % peak)
        check(name, abs(rms - rms_target) <= 1.5, "RMS %.2f dBFS, meant to be %.1f" % (rms, rms_target))
        check(name, step <= 1.0, "the loop seam steps %.2f times as far as the signal usually does" % step)
    # The mixes the game plays: the layers come in one after another, all at their own level.
    for count in range(1, len(LAYERS) + 1):
        mix = sum(audio[n] for n in LAYERS[:count])
        peak, rms = levels(mix)
        shares, centroid = spectrum(mix)
        print("%-11s %7.3f %7.2f %7.2f %6.2f %5.0f Hz  %s" % ("run x%d" % count, mix.shape[1] / SR, peak, rms, seam(mix, TRACKS[LAYERS[0]][1]),
            centroid, " / ".join("%.1f" % s for s in shares)))
        check("run, %d layers" % count, peak <= -1.0, "peak %.2f dBFS" % peak)
    for line in failed:
        print("FAILED %s" % line)
    print("music: %s" % ("ok" if not failed else "%d failed" % len(failed)))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
