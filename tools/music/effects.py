"""Sound shaping for the music: filters, a guitar amplifier, reverb, echo. Everything works on a loop:
what runs past the end of the array comes back at its start, so a loop has no seam.

Arrays are (channels, samples) or (samples,), at SR.
"""
import numpy as np
import soundfile
from scipy import signal

from sampler import SR

IMPULSES = "/Library/Audio/Impulse Responses/Apple/"


def db(x):
    return 10.0 ** (x / 20.0)


def looped(sound, run):
    """Runs an effect with a memory over a loop as it sounds the second time round."""
    warm = min(sound.shape[-1], 4 * SR)
    return run(np.concatenate((sound[..., -warm:], sound), axis=-1))[..., warm:]


def highpass(sound, cutoff, order=2):
    sos = signal.butter(order, cutoff, "high", fs=SR, output="sos")
    return looped(sound, lambda x: signal.sosfilt(sos, x))


def lowpass(sound, cutoff, order=2):
    sos = signal.butter(order, cutoff, "low", fs=SR, output="sos")
    return looped(sound, lambda x: signal.sosfilt(sos, x))


def peak(sound, centre, gain, q=0.9):
    """A bell of `gain` dB at `centre` Hz."""
    a, w = 10.0 ** (gain / 40.0), 2.0 * np.pi * centre / SR
    alpha = np.sin(w) / (2.0 * q)
    top = np.array([1 + alpha * a, -2 * np.cos(w), 1 - alpha * a])
    bottom = np.array([1 + alpha / a, -2 * np.cos(w), 1 - alpha / a])
    return looped(sound, lambda x: signal.lfilter(top / bottom[0], bottom / bottom[0], x))


def convolve(sound, impulse):
    """Convolution round the loop."""
    n = sound.shape[-1]
    folded = np.zeros(impulse.shape[:-1] + (n,))
    for start in range(0, impulse.shape[-1], n):
        part = impulse[..., start:start + n]
        folded[..., :part.shape[-1]] += part
    return np.fft.irfft(np.fft.rfft(sound) * np.fft.rfft(folded), n)


def impulse(name):
    """A recorded impulse response, (channels, samples), with unit energy."""
    sound, rate = soundfile.read(IMPULSES + name, always_2d=True)
    assert rate == SR
    # A surround recording: its front pair.
    sound = sound.T[:2]
    return sound / np.sqrt((sound ** 2).sum(axis=1).mean())


def cabinet(number):
    return impulse("05 Warped/06 Speakers/Amp Cabinet Speaker %d.SDIR" % number)[0]


def reverb(sound, name, wet, low=180.0, high=6500.0):
    """The sound plus itself in a room. The room gets no lows, so the mix stays clear."""
    room = convolve(lowpass(highpass(sound, low), high), impulse(name))
    return sound + room * wet


HALL = "01 Large Spaces/02 Halls/2.9s_Vintage Hall.SDIR"
CHURCH = "01 Large Spaces/02 Halls/06.1s Ancient Chuch-CTS.SDIR"
DRUM_ROOM = "01 Large Spaces/01 Rooms/2.1s_Big Drums.SDIR"


def echo(sound, delay, feedback, wet, dark=3200.0, repeats=7):
    """Ping-pong echo, `delay` in samples; each repeat is darker than the last."""
    out = sound.copy()
    send = sound * wet
    for _ in range(repeats):
        send = lowpass(highpass(np.roll(send[::-1], round(delay), axis=-1), 200.0, 1), dark, 1)
        out = out + send
        send = send * feedback
    return out


def level(sound, target):
    """Sets the RMS of the parts that sound, in dBFS."""
    block = SR // 10
    mono = np.atleast_2d(sound)
    power = (mono[:, :mono.shape[1] // block * block].reshape(mono.shape[0], -1, block) ** 2).mean(axis=(0, 2))
    loud = power[power > power.max() * 1e-3]
    return sound * db(target) / np.sqrt(loud.mean())


def compress(sound, threshold, ratio, attack=0.01, release=0.15):
    """Feed-forward compressor on the loudest channel; `threshold` in dBFS."""
    step = 32
    pad = -sound.shape[-1] % step
    top = np.abs(np.atleast_2d(np.pad(sound, [(0, 0)] * (sound.ndim - 1) + [(0, pad)]))).max(axis=0)
    top = 20.0 * np.log10(top.reshape(-1, step).max(axis=1) + 1e-7)
    over = np.maximum(top - threshold, 0.0) * (1.0 - 1.0 / ratio)
    up, down = np.exp(-step / (attack * SR)), np.exp(-step / (release * SR))
    held, out = 0.0, np.empty_like(over)
    for _ in range(2):
        for i, v in enumerate(over):
            k = up if v > held else down
            held = v + (held - v) * k
            out[i] = held
    cut = np.interp(np.arange(sound.shape[-1]), np.arange(len(out)) * step + step / 2, out, period=len(out) * step)
    return sound * db(-cut)


def amplifier(sound, gain, speaker, tight=110.0, push=6.0, top=7500.0, scoop=-3.0, bite=2.5):
    """A high-gain guitar amplifier and its speaker cabinet, for a dry (direct) guitar in mono.

    An overdrive pedal in front cuts the lows and pushes the mids, which keeps palm mutes tight. Two
    clipping stages follow, oversampled so that they do not alias, then the recorded speaker."""
    sound = level(sound, -20.0)
    sound = peak(highpass(sound, tight), 850.0, push, 0.6)
    # A second of the loop's end goes in front, so the filters are already running at its start.
    warm = SR + -len(sound) % 8
    wide = signal.resample(np.concatenate((sound[-warm:], sound)), (len(sound) + warm) * 4)
    low = signal.butter(1, 9000.0, "low", fs=SR * 4, output="sos")
    block = signal.butter(1, 60.0, "high", fs=SR * 4, output="sos")
    # The bias makes the halves of the wave clip unevenly: even harmonics, as in a valve.
    wide = np.tanh(wide * db(gain) * 0.6 + 0.18)
    wide = signal.sosfilt(low, signal.sosfilt(block, wide))
    wide = np.tanh(wide * db(gain * 0.35) + 0.08)
    wide = signal.sosfilt(low, signal.sosfilt(block, wide))
    sound = signal.resample(wide, len(wide) // 4)[warm:]
    sound = convolve(sound, cabinet(speaker))
    sound = peak(peak(highpass(sound, 75.0), 420.0, scoop, 0.8), 2600.0, bite, 0.9)
    return level(lowpass(sound, top, 3), -20.0)
