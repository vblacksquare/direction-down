"""Writes the two loops of mods_src/example_saltflat/music: a low drone with wind, and the salt chimes with a slow
drum that come in when much is going on. Both are 32 beats at 72 bpm and wrap round without a seam.

    python3 tools/example_music.py
"""

import math
import os
import random
import struct
import wave

RATE = 22050
BPM = 72
BEATS = 32
LENGTH = round(RATE * 60.0 / BPM * BEATS)
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "mods_src", "example_saltflat", "music")


def whole(freq):
    """The nearest frequency that fits the loop a whole number of times."""
    return round(freq * LENGTH / RATE) * RATE / LENGTH


def drone(mix):
    rng = random.Random(5)
    for freq, gain, swell in ((73.4, 0.3, 2), (110.0, 0.17, 3), (174.6, 0.07, 5), (146.8, 0.05, 1)):
        f, g = whole(freq), whole(freq * 1.004)
        for n in range(LENGTH):
            t = n / RATE
            envelope = 0.65 + 0.35 * math.sin(2 * math.pi * swell * n / LENGTH)
            mix[n] += gain * envelope * (math.sin(2 * math.pi * f * t) + 0.6 * math.sin(2 * math.pi * g * t))
    # Wind: noise through two soft filters, rising and falling; the start is crossed with the end.
    noise, low, lower = [], 0.0, 0.0
    fade = RATE
    for n in range(LENGTH + fade):
        low += 0.06 * (rng.uniform(-1, 1) - low)
        lower += 0.06 * (low - lower)
        noise.append(lower * (0.5 + 0.4 * math.sin(2 * math.pi * 3 * n / LENGTH)))
    for n in range(fade):
        k = n / fade
        noise[n] = noise[n] * k + noise[LENGTH + n] * (1.0 - k)
    for n in range(LENGTH):
        mix[n] += noise[n] * 0.9


def strike(mix, at, freq, gain, decay, partials):
    """A struck tone; its tail runs round into the start of the loop."""
    start = round(at * RATE * 60.0 / BPM)
    for n in range(round(RATE * decay * 4)):
        t = n / RATE
        value = sum(g * math.sin(2 * math.pi * freq * m * t) * math.exp(-t / (decay / m)) for m, g in partials)
        mix[(start + n) % LENGTH] += gain * value * min(1.0, t * 400.0)


def pulse(mix):
    rng = random.Random(11)
    chime = ((1.0, 1.0), (2.76, 0.35), (5.4, 0.12))
    notes = [587.3, 698.5, 880.0, 523.3, 440.0]
    for beat in range(0, BEATS, 2):
        # A slow heartbeat under everything.
        strike(mix, beat, 55.0, 0.42, 0.28, ((1.0, 1.0), (1.5, 0.4)))
        if beat % 8 == 6:
            strike(mix, beat + 1.0, 55.0, 0.3, 0.2, ((1.0, 1.0),))
    for beat in (1.0, 4.5, 9.0, 11.5, 14.0, 17.0, 20.5, 25.0, 27.5, 28.5, 30.0):
        strike(mix, beat, rng.choice(notes), 0.11, 1.1, chime)


def write(name, build):
    mix = [0.0] * LENGTH
    build(mix)
    top = max(abs(v) for v in mix)
    scale = 0.7 / top * 32767
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", int(v * scale)) for v in mix))
    print("wrote", name, round(LENGTH / RATE, 2), "s")


os.makedirs(OUT, exist_ok=True)
write("salt_drone", drone)
write("salt_pulse", pulse)
