"""The building blocks tools/sounds/make_sounds.py makes the game's sounds from: oscillators, noise, filters,
struck objects, liquids, crackle, voices and rooms. Everything is a mono float array at SR.
"""
import numpy as np
from scipy import signal

SR = 44100
TAU = 2.0 * np.pi


def samples(seconds):
    return int(round(seconds * SR))


def times(seconds):
    return np.arange(samples(seconds)) / SR


def db(x):
    return 10.0 ** (x / 20.0)


# --- Envelopes ---------------------------------------------------------------

def decay(seconds, tau, attack=0.001):
    """Up in `attack` seconds, then falls to 37% every `tau`."""
    t = times(seconds)
    return np.minimum(1.0, t / max(attack, 1.0 / SR)) * np.exp(-np.maximum(t - attack, 0.0) / tau)


def swell(seconds, peak, rise=2.0, fall=2.0):
    """Grows to 1 at `peak` seconds and dies by the end; higher powers make it sharper."""
    t = times(seconds)
    up = np.clip(t / peak, 0.0, 1.0) ** rise
    down = np.clip((seconds - t) / (seconds - peak), 0.0, 1.0) ** fall
    return np.where(t < peak, up, down)


def points(seconds, *at):
    """Straight lines through (time, value) pairs."""
    return np.interp(times(seconds), [p[0] for p in at], [p[1] for p in at])


def glide(seconds, *at):
    """Like points, but even in pitch: for frequencies."""
    return np.exp(np.interp(times(seconds), [p[0] for p in at], [np.log(p[1]) for p in at]))


def drop(seconds, start, end, tau):
    """A frequency that falls from `start` to `end`."""
    return end + (start - end) * np.exp(-times(seconds) / tau)


# --- Sources -----------------------------------------------------------------

def sine(freq, seconds, phase=0.0):
    f = np.broadcast_to(np.asarray(freq, float), samples(seconds))
    return np.sin(TAU * (np.cumsum(f) / SR + phase))


def saw(freq, seconds, phase=0.0):
    """Made at four times the rate, so high notes don't alias."""
    f = np.repeat(np.broadcast_to(np.asarray(freq, float), samples(seconds)), 4)
    p = (np.cumsum(f) / (SR * 4) + phase) % 1.0
    return signal.resample_poly(2.0 * p - 1.0, 1, 4)


def fm(freq, ratio, index, seconds):
    """A sine shaken by another: metal, electricity, bells. `index` may change over time."""
    f = np.broadcast_to(np.asarray(freq, float), samples(seconds))
    phase = np.cumsum(f) / SR
    return np.sin(TAU * phase + index * np.sin(TAU * phase * ratio))


def noise(rng, seconds, tilt=0.0):
    """White noise; tilt -3 is pink, -6 brown (dB per octave)."""
    n = samples(seconds)
    x = rng.standard_normal(n)
    if tilt != 0.0:
        spectrum = np.fft.rfft(x)
        f = np.maximum(np.fft.rfftfreq(n, 1.0 / SR), 20.0)
        x = np.fft.irfft(spectrum * (f / 1000.0) ** (tilt / 6.02), n)
    return x / (np.std(x) + 1e-12) * 0.35


def wander(rng, seconds, rate, low, high):
    """A value that drifts at random between `low` and `high`, about `rate` turns a second."""
    count = max(int(seconds * rate) + 3, 4)
    knots = rng.uniform(low, high, count)
    x = np.linspace(0.0, count - 1.0, samples(seconds))
    i = np.minimum(x.astype(int), count - 2)
    s = x - i
    s = s * s * (3.0 - 2.0 * s)
    return knots[i] * (1.0 - s) + knots[i + 1] * s


# --- Filters -----------------------------------------------------------------

def lowpass(x, freq, order=2):
    return signal.sosfilt(signal.butter(order, freq, "low", fs=SR, output="sos"), x)


def highpass(x, freq, order=2):
    return signal.sosfilt(signal.butter(order, freq, "high", fs=SR, output="sos"), x)


def band(x, low, high, order=2):
    return signal.sosfilt(signal.butter(order, [low, high], "band", fs=SR, output="sos"), x)


def moving(x, freq, q=1.0, mode="band"):
    """A resonant filter whose frequency moves: what makes a whoosh a whoosh."""
    f = np.broadcast_to(np.asarray(freq, float), len(x))
    g = np.tan(np.pi * np.clip(f, 20.0, SR * 0.45) / SR)
    k = 1.0 / q
    a1 = 1.0 / (1.0 + g * (g + k))
    out = np.empty(len(x))
    s1 = s2 = 0.0
    for i, (v, gi, a) in enumerate(zip(x.tolist(), g.tolist(), a1.tolist())):
        v1 = a * (s1 + gi * (v - s2))
        v2 = s2 + gi * v1
        s1 = 2.0 * v1 - s1
        s2 = 2.0 * v2 - s2
        out[i] = v1 * k if mode == "band" else (v2 if mode == "low" else v - k * v1 - v2)
    return out


def drive(x, amount):
    """Warm saturation: thicker and louder, oversampled so it doesn't fizz."""
    up = signal.resample_poly(x, 4, 1)
    return signal.resample_poly(np.tanh(up * amount), 1, 4)[:len(x)] / np.tanh(amount)


# --- Things ------------------------------------------------------------------

def struck(rng, seconds, freqs, tau, bright=0.5, detune=0.01):
    """A solid body that rings when hit. `bright`: how strong and long the high partials are."""
    t = times(seconds)
    out = np.zeros(len(t))
    lowest = min(freqs)
    for f in freqs:
        f = f * (1.0 + rng.uniform(-detune, detune))
        if f > SR * 0.45:
            continue
        rel = (lowest / f) ** (1.0 - bright)
        out += rel * rng.uniform(0.6, 1.0) * np.exp(-t / (tau * rel)) * np.sin(TAU * (f * t + rng.uniform()))
    return out / np.sqrt(len(freqs))


# Partials of real bodies, relative to the lowest.
BAR = [1.0, 2.76, 5.40, 8.93, 13.34]
PLATE = [1.0, 1.59, 2.14, 2.30, 2.65, 2.92, 3.60, 4.06, 5.13, 6.21]
GLASS = [1.0, 2.32, 4.25, 6.63, 9.38]
BELL = [0.5, 1.0, 1.19, 1.5, 2.0, 2.74, 3.76, 5.4]


def body(base, partials):
    return [base * p for p in partials]


def thump(seconds, start, end, tau, length, punch=2.0):
    """A low blow: a sine that falls fast. Driven, so it is heard on small speakers too."""
    return drive(sine(drop(seconds, start, end, tau), seconds) * decay(seconds, length, 0.0015), punch)


def click(rng, seconds, low=2000.0, length=0.002):
    """The first moment of a blow."""
    return highpass(noise(rng, seconds), low) * decay(seconds, length, 0.0002)


def grains(rng, seconds, rate, low, high, tau=0.004, loop=False):
    """Many tiny cracks at random moments: gravel, sparks, chitin, ice, fire. `rate` (a second) may change."""
    n = samples(seconds)
    rate = np.broadcast_to(np.asarray(rate, float), n)
    out = np.zeros(n)
    for at in np.nonzero(rng.uniform(size=n) < rate / SR)[0]:
        length = samples(tau * 6.0 * rng.uniform(0.5, 1.6))
        t = np.arange(length) / SR
        f = np.exp(rng.uniform(np.log(low), np.log(high)))
        g = np.sin(TAU * f * t) + 0.5 * rng.standard_normal(length)
        g *= np.exp(-t / (length / SR / 6.0)) * rng.uniform(0.15, 1.0) ** 2
        _add(out, g, at, loop)
    return out


def bubbles(rng, seconds, rate, low, high, tau=0.03, loop=False):
    """Liquid: every bubble rings and rises in pitch as it closes."""
    n = samples(seconds)
    rate = np.broadcast_to(np.asarray(rate, float), n)
    out = np.zeros(n)
    for at in np.nonzero(rng.uniform(size=n) < rate / SR)[0]:
        long = tau * rng.uniform(0.5, 1.8)
        t = np.arange(samples(long * 5.0)) / SR
        f = np.exp(rng.uniform(np.log(low), np.log(high))) * (1.0 + rng.uniform(0.5, 2.5) * t / (long * 5.0))
        g = np.sin(TAU * np.cumsum(f) / SR) * np.exp(-t / long) * np.minimum(1.0, t / 0.002)
        _add(out, g * rng.uniform(0.2, 1.0), at, loop)
    return out


def _add(out, g, at, loop):
    if loop:
        np.add.at(out, (at + np.arange(len(g))) % len(out), g)
    else:
        g = g[:len(out) - at]
        out[at:at + len(g)] += g


def voice(rng, pitch, seconds, formants, growl=0.4, breath=0.3):
    """A throat: a rough buzz through (frequency, width, gain) formants."""
    n = samples(seconds)
    pitch = np.broadcast_to(np.asarray(pitch, float), n) * wander(rng, seconds, 28.0, 0.94, 1.06)
    buzz = saw(pitch, seconds) + 0.6 * saw(pitch * 0.5, seconds, 0.3)
    buzz *= 1.0 - growl * (0.5 + 0.5 * sine(wander(rng, seconds, 6.0, 22.0, 38.0), seconds))
    x = buzz + breath * 3.0 * noise(rng, seconds)
    return sum(gain * band(x, f - w / 2.0, f + w / 2.0, 1) for f, w, gain in formants)


# --- Space and assembly ------------------------------------------------------

def room(rng, x, tail, wet, low=250.0, high=5000.0, early=True):
    """Puts the sound somewhere: a few first echoes and a tail that dies in `tail` seconds."""
    n = samples(tail)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / SR / (tail / 5.0)) * np.minimum(1.0, np.arange(n) / samples(0.012))
    ir /= np.sqrt(np.sum(ir ** 2))
    if early:
        for _ in range(6):
            ir[int(rng.uniform(0.006, 0.045) * SR) % n] += rng.choice([-1.0, 1.0]) * rng.uniform(0.15, 0.4)
    out = np.zeros(len(x) + n)
    out[:len(x)] = x
    out[:len(x) + n - 1] += wet * band(signal.fftconvolve(x, ir), low, high)
    return out


def layers(*parts):
    """Mixes (sound, gain) or (sound, gain, start in seconds). For one-shots: every layer fades out."""
    end = max(len(p[0]) + samples(p[2] if len(p) > 2 else 0.0) for p in parts)
    out = np.zeros(end)
    for p in parts:
        at = samples(p[2]) if len(p) > 2 else 0
        x = p[0].copy()
        # A layer that is still ringing when it ends would click.
        fade = min(samples(0.06), len(x) // 3)
        x[len(x) - fade:] *= np.linspace(1.0, 0.0, fade) ** 2
        peak = np.max(np.abs(x)) or 1.0
        out[at:at + len(x)] += x / peak * p[1]
    return out


def shelf(x, freq, gain_db, high):
    """Lifts or lowers everything above (high) or below `freq`."""
    a, w = 10.0 ** (gain_db / 40.0), TAU * freq / SR
    c, k = np.cos(w), np.sin(w) / np.sqrt(2.0) * 2.0 * np.sqrt(a)
    s = 1.0 if high else -1.0
    b = [a * ((a + 1) + s * (a - 1) * c + k), -s * 2 * a * ((a - 1) + s * (a + 1) * c), a * ((a + 1) + s * (a - 1) * c - k)]
    d = [(a + 1) - s * (a - 1) * c + k, s * 2 * ((a - 1) - s * (a + 1) * c), (a + 1) - s * (a - 1) * c - k]
    return signal.lfilter(np.array(b) / d[0], np.array(d) / d[0], x)


def finish(x, push=1.3, low_cut=30.0, bass=-7.0, presence=5.0, peak=-1.0):
    """The last touch on every one-shot: no rumble below hearing, the weight and the detail in balance (a
    thump alone is mud on small speakers), glue, no silent tail, level."""
    x = shelf(shelf(highpass(x, low_cut), 170.0, bass, False), 1300.0, presence, True)
    x = drive(x / np.max(np.abs(x)), push)
    loud = np.nonzero(np.abs(x) > np.max(np.abs(x)) * db(-54.0))[0]
    x = x[max(loud[0] - samples(0.0005), 0):loud[-1] + 1]
    fade = min(samples(0.02), len(x) // 4)
    x = x.copy()
    x[-fade:] *= np.linspace(1.0, 0.0, fade) ** 2
    x[:16] *= np.linspace(0.0, 1.0, 16)
    return x / np.max(np.abs(x)) * db(peak)


# --- Loops: everything here repeats without a seam ---------------------------

def loop_noise(rng, seconds, shape):
    """Noise whose spectrum is `shape(frequencies)`; its end runs on into its start."""
    n = samples(seconds)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    spectrum = shape(np.maximum(f, 1.0)) * np.exp(1j * rng.uniform(0.0, TAU, len(f)))
    x = np.fft.irfft(spectrum, n)
    return x / np.std(x) * 0.25


def bump(center, octaves):
    """A smooth hill in the spectrum."""
    return lambda f: np.exp(-0.5 * (np.log2(f / center) / octaves) ** 2) / np.sqrt(f)


def loop_sine(freq, seconds, phase=0.0):
    """The nearest frequency that fits the loop a whole number of times."""
    return np.sin(TAU * (round(freq * seconds) / seconds * times(seconds) + phase))


def loop_drift(rng, seconds, low, high, turns=5):
    """A slow random movement between about `low` and `high`."""
    t = times(seconds) / seconds
    x = sum(rng.uniform(0.4, 1.0) * np.sin(TAU * (k * t + rng.uniform())) / np.sqrt(k) for k in range(1, turns + 1))
    x = (x - x.min()) / (x.max() - x.min())
    return low + (high - low) * x


def blend(*parts):
    """Mixes (loop, gain) of one length: like layers, with the ends left alone."""
    return sum(x / np.max(np.abs(x)) * gain for x, gain in parts)
