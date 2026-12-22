"""Synthesizes the showcase film's score (the game has no music yet): score.py <out.wav>.
Dark synth in D minor, 90 bpm, its parts set to the film's moments (film.gd). Needs numpy."""
import sys
import wave

import numpy as np

SR = 48000
LENGTH = 90.0
BEAT = 60.0 / 90.0
N = int(SR * LENGTH)
T = np.arange(N) / SR
rng = np.random.default_rng(21)
mix = np.zeros((N, 2))

RUN, GATE, FIGHT, HORDE, WALL, RISE, TITLE = 6.4, 22.0, 24.4, 50.0, 58.0, 76.0, 82.5
CHORDS = [[38, 45, 50, 53], [34, 41, 50, 53], [41, 45, 48, 53], [36, 43, 48, 52]]  # Dm, Bb, F, C


def hz(note):
    return 440.0 * 2.0 ** ((note - 69) / 12.0)


def ramp(t, points):
    return np.interp(t, [p[0] for p in points], [p[1] for p in points])


def lowpass(x, cutoff):
    """Brick-soft low-pass in the frequency domain."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) / np.sqrt(1 + (f / cutoff) ** 6), len(x))


def saw(freq, t, harmonics=24):
    k = np.arange(1, harmonics + 1)
    k = k[k * freq < SR * 0.4]
    return sum(np.sin(2 * np.pi * freq * h * t) / h for h in k)


def put(sound, at, gain=1.0, pan=0.0):
    i = int(at * SR)
    if i >= N or i < 0:
        return
    s = sound[: N - i]
    mix[i : i + len(s), 0] += s * gain * np.sqrt((1 - pan) / 2) * 1.414
    mix[i : i + len(s), 1] += s * gain * np.sqrt((1 + pan) / 2) * 1.414


def kick():
    t = np.arange(int(0.45 * SR)) / SR
    return np.sin(2 * np.pi * (45 * t + 110 * 0.035 * (1 - np.exp(-t / 0.035)))) * np.exp(-t / 0.13)


def snare():
    t = np.arange(int(0.4 * SR)) / SR
    noise = rng.normal(size=len(t))
    return (noise - lowpass(noise, 1200)) * np.exp(-t / 0.09) * 0.4 + np.sin(2 * np.pi * 180 * t) * np.exp(-t / 0.06) * 0.6


def hat():
    t = np.arange(int(0.08 * SR)) / SR
    noise = rng.normal(size=len(t))
    return (noise - lowpass(noise, 7000)) * np.exp(-t / 0.02)


def boom():
    t = np.arange(int(4.0 * SR)) / SR
    low = np.sin(2 * np.pi * (31 * t + 60 * 0.12 * (1 - np.exp(-t / 0.12)))) * np.exp(-t / 1.1)
    return low + lowpass(rng.normal(size=len(t)), 500) * np.exp(-t / 0.5) * 0.9


def riser(length):
    t = np.arange(int(length * SR)) / SR
    u = t / length
    noise = rng.normal(size=len(t))
    body = lowpass(noise, 900) * (1 - u) + (noise - lowpass(noise, 1500)) * u * 0.35
    tone = np.sin(2 * np.pi * np.cumsum(110 * 2 ** (2 * u)) / SR) * 0.25
    return (body + tone) * u**2.5


def pads():
    bar = BEAT * 8
    for n in range(int(LENGTH / bar) + 1):
        start = n * bar
        length = bar + 1.6
        t = np.arange(int(length * SR)) / SR
        env = np.clip(t / 1.6, 0, 1) * np.clip((length - t) / 1.6, 0, 1)
        for j, note in enumerate(CHORDS[n % 4]):
            for side in (-1, 1):
                tone = saw(hz(note + 12) * (1 + side * 0.0022), t + j * 0.13, 10)
                loud = float(ramp(start + bar / 2, [(0, 0.8), (RUN, 0.75), (FIGHT, 0.5), (HORDE, 0.9), (RISE, 1.25), (LENGTH, 1.2)]))
                put(lowpass(tone, 700) * env, start, 0.05 * loud, side * 0.7)


def sequence():
    """The bass line in sixteenths and its brighter octave."""
    step = BEAT / 4
    t = np.arange(int(step * 1.5 * SR)) / SR
    notes = {}
    for n in range(int(RUN / step) + 1, int(RISE / step) + 1):
        at = n * step
        root = CHORDS[int(at / (BEAT * 8)) % 4][0]
        shape = [0, 0, 12, 0, 0, 7, 12, 0, 0, 0, 12, 0, 15, 12, 7, 0][n % 16]
        open_ = float(ramp(at, [(RUN, 180), (14, 420), (GATE - 0.2, 1500), (FIGHT, 1000), (HORDE, 1700), (RISE, 300)]))
        key = (root + shape, round(open_ / 60))
        if key not in notes:
            tone = lowpass(saw(hz(root + shape), t) + 0.6 * saw(hz(root + shape) * 1.005, t), open_)
            notes[key] = tone * np.clip(t / 0.003, 0, 1) * np.exp(-t / 0.11)
        put(notes[key], at, 0.17 * float(ramp(at, [(RUN, 0.3), (12, 0.9), (RISE - 2, 1.0), (RISE, 0.0)])), 0.15 * (-1) ** n)


def drums():
    k, s, h = kick(), snare(), hat()
    for n in range(int(LENGTH / (BEAT / 4))):
        at = n * BEAT / 4
        if 10.6 <= at < GATE - 1.3 or FIGHT <= at < RISE:
            fight = at >= FIGHT
            if n % 4 == 0 or (fight and n % 16 in (7, 10)):
                put(k, at, 0.55 if fight else 0.35)
            if fight and n % 8 == 4:
                put(s, at, 0.30)
            if n % 2 == 0 or fight:
                put(h, at, 0.055 if n % 4 == 2 else 0.028, 0.3)


def shimmer():
    """Slow high bells over the opening and the end."""
    t = np.arange(int(3.5 * SR)) / SR
    for at, note in [(0.4, 86), (2.0, 81), (3.4, 89), (4.8, 84), (RISE + 1.2, 86), (RISE + 2.8, 81), (RISE + 4.2, 89), (RISE + 5.6, 84), (83.6, 86), (85.2, 93), (86.8, 89)]:
        f = hz(note)
        bell = np.sin(2 * np.pi * f * t + 1.4 * np.exp(-t / 0.5) * np.sin(2 * np.pi * f * 2.01 * t)) * np.exp(-t / 1.1)
        put(bell, at, 0.035, 0.5 * (-1) ** note)
        put(bell, at + BEAT * 0.75, 0.018, -0.5 * (-1) ** note)


pads()
sequence()
drums()
shimmer()
for at, length, gain in [(RUN, 2.2, 0.25), (GATE, 3.6, 0.45), (HORDE, 2.4, 0.3), (WALL, 3.0, 0.35), (TITLE, 4.5, 0.4)]:
    put(riser(length), at - length, gain)
for at, gain in [(RUN, 0.45), (GATE, 0.7), (FIGHT, 0.6), (HORDE, 0.7), (WALL, 0.8), (TITLE, 0.95)]:
    put(boom(), at, gain)

# A long soft hall, the same for every part.
length = int(2.8 * SR)
for c in range(2):
    ir = lowpass(rng.normal(size=length), 3500) * np.exp(-np.arange(length) / SR / 0.75)
    ir /= np.sqrt(np.sum(ir**2))
    size = N + length
    wet = np.fft.irfft(np.fft.rfft(mix[:, c], size) * np.fft.rfft(ir, size), size)[:N]
    mix[:, c] += wet * 0.22
mix *= ramp(T, [(0, 0), (1.2, 1), (LENGTH - 2.2, 1), (LENGTH, 0)])[:, None]
mix = np.tanh(mix / np.percentile(np.abs(mix), 99.7) * 0.8)
with wave.open(sys.argv[1], "wb") as out:
    out.setnchannels(2)
    out.setsampwidth(2)
    out.setframerate(SR)
    out.writeframes((mix * 0.89 * 32767).astype("<i2").tobytes())
