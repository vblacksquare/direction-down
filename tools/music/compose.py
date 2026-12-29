"""The instruments of the base game's music and the loop they play into; tools/music/cold_flame.py is what to run.

The instruments are recordings from the sound library of Logic Pro, which must be installed with its content
(tools/music/sampler.py), and the synths are computed.

Every loop is rendered into a circular buffer: a note's tail, an echo or a reverb that runs past the
end comes back at the start, so the last sample leads into the first like any other pair of samples.
"""
import numpy as np
import soundfile

import effects as fx
from sampler import SR, Instrument

STEPS = 16


# --- The loop ----------------------------------------------------------------

class Loop:
    """A beat is rounded to 8 samples, so that every thirty-second falls on a whole one: 82 bpm is really 81.9906."""

    def __init__(self, bpm, bars):
        self.beat = round(SR * 60 / bpm / 8) * 8
        self.step = self.beat / 4
        self.bar = self.beat * 4
        self.bars = bars
        self.n = self.bar * bars
        self.sound = np.zeros((2, self.n))

    def track(self, channels=2):
        return np.zeros((channels, self.n))

    def at(self, bar, step=0.0):
        return round((bar * STEPS + step) * self.step)

    def seconds(self, steps):
        return steps * self.step / SR


def put(track, sound, at, gain=1.0, pan=0.0):
    """Adds a sound at sample `at`; what runs past the end goes on from the start."""
    sound = np.atleast_2d(sound)
    if track.shape[0] == 2:
        # Constant power for a mono sound, balance for a stereo one.
        angle = (pan + 1.0) * np.pi / 4.0
        sides = np.array([[np.cos(angle)], [np.sin(angle)]]) * np.sqrt(2.0)
        sound = sound * sides
    else:
        sound = sound.mean(axis=0, keepdims=True)
    n = track.shape[1]
    at %= n
    while sound.shape[1]:
        k = min(sound.shape[1], n - at)
        track[:, at:at + k] += sound[:, :k] * gain
        sound, at = sound[:, k:], 0


def strike(track, sound, at, gain=1.0):
    """Adds a plucked note so that its attack, not the start of its recording, falls on `at`."""
    size = np.abs(sound).max(axis=0)
    put(track, sound, at - int(np.argmax(size > 0.25 * size[:SR // 4].max())), gain)


def stereo(mono, pan):
    out = np.zeros((2, mono.shape[-1]))
    put(out, mono, 0, 1.0, pan)
    return out


# --- Instruments -------------------------------------------------------------

ELECTRIC = "08 Guitars/02 Electric Guitars/"
KIT = "03 Drums & Percussion/04 Drum Kit Designer/Drum Kit Designer/Stereo/Heavy Kit.exs"
KICK, SNARE, HAT, OPEN_HAT, CRASH, CRASH_2, RIDE = "Bd1", "Sn1", "HH:o2", "HH:o6", "CrL", "CrR", "Rd"
TOMS = ("TomHi", "TomMidHi", "TomLo", "Floor")
# Drum -> (group of the kit, key in it, semitones). The kit has three toms: the floor tom is its lowest, tuned down.
DRUMS = {KICK: (KICK, 36, 0), SNARE: (SNARE, 38, 0), HAT: (HAT, 42, 0), OPEN_HAT: (OPEN_HAT, 46, 0),
    CRASH: (CRASH, 49, 0), CRASH_2: (CRASH_2, 57, 0), RIDE: (RIDE, 51, 0), TOMS[0]: (TOMS[0], 48, 0),
    TOMS[1]: (TOMS[1], 47, 0), TOMS[2]: (TOMS[2], 43, 0), TOMS[3]: (TOMS[2], 43, -4)}
# Drum -> (bus, its peak in dB at full velocity), and what each bus gets: (Hz, dB, Q). The recordings are flat
# and natural; a rock mix needs the click of the kick, the crack of the snare and less of the boxy middle.
DRUM_MIX = {KICK: ("kick", 0.0), SNARE: ("snare", 1.0), HAT: ("cymbals", -9.0), OPEN_HAT: ("cymbals", -8.0),
    CRASH: ("cymbals", -3.0), CRASH_2: ("cymbals", -3.0), RIDE: ("cymbals", -8.0), TOMS[0]: ("toms", -1.0),
    TOMS[1]: ("toms", -1.0), TOMS[2]: ("toms", -1.0), TOMS[3]: ("toms", -1.0)}
DRUM_TONE = {
    "kick": ((62.0, 2.0, 1.0), (190.0, -9.0, 0.7), (3800.0, 15.0, 0.6)),
    "snare": ((210.0, -5.0, 0.8), (480.0, -3.0, 1.0), (2200.0, 7.0, 0.6), (7000.0, 8.0, 0.6)),
    "toms": ((95.0, 1.0, 1.0), (330.0, -5.0, 0.8), (3500.0, 11.0, 0.6)),
    "cymbals": ((450.0, -4.0, 0.7),),
}
# The palm-muted chords of the power chord instruments lie two octaves above the open ones.
MUTED = 24

_loaded = {}


def instrument(path, groups=None):
    key = (path, tuple(groups or ()))
    if key not in _loaded:
        _loaded[key] = Instrument(path, groups)
    return _loaded[key]


def drums(loop, hits, rng, room=0.16):
    """(bar, step, drum, velocity[, gain]) on the kit, in a drum room."""
    buses = {}
    last = {}
    for bar, step, drum, velocity, *gain in hits:
        take = last[drum] = last.get(drum, -1) + 1
        group, key, tune = DRUMS[drum]
        velocity = int(np.clip(velocity + rng.randint(-5, 5), 1, 127))
        sound = instrument(KIT, [":%s:" % group]).note(key, velocity, 3.0, take=take, tune=tune)
        # The recordings are all about as loud, however hard the hit was: the velocity sets the volume here.
        bus, volume = DRUM_MIX[drum]
        loud = fx.db(volume) * (velocity / 127.0) ** 1.8 * (gain[0] if gain else 1.0) / np.abs(sound).max()
        put(buses.setdefault(bus, loop.track()), sound, loop.at(bar, step), loud)
    dry, wet = loop.track(), loop.track()
    for bus, sound in buses.items():
        for centre, boost, q in DRUM_TONE[bus]:
            sound = fx.peak(sound, centre, boost, q)
        sound = fx.highpass(sound, {"kick": 42.0, "cymbals": 300.0}.get(bus, 70.0))
        dry += sound
        wet += sound * (0.25 if bus == "kick" else 1.0)
    mix = dry + fx.convolve(fx.highpass(wet, 200.0), fx.impulse(fx.DRUM_ROOM)) * room
    # Parallel compression: the punch of the dry kit, the weight of a crushed one.
    return mix + fx.compress(mix, -24.0, 6.0, 0.004, 0.12) * 0.6


def saw(freq, n, phase, top=9000.0):
    """A band-limited saw wave."""
    t = np.arange(n) * freq / SR + phase
    out = np.zeros(n)
    for h in range(1, max(1, min(60, int(top / freq))) + 1):
        out += np.sin(2.0 * np.pi * h * t) / h
    return out * 0.6


def synth_note(note, seconds, rng, attack, release, voices=(-0.08, 0.0, 0.08)):
    n = int((seconds + release) * SR)
    freq = 440.0 * 2.0 ** ((note - 69) / 12.0)
    out = np.stack([sum(saw(freq * 2.0 ** (v * side / 12.0), n, rng.random()) for v in voices)
        for side in (1.0, -1.03)]) / len(voices)
    t = np.arange(n) / SR
    return out * np.clip(t / attack, 0.0, 1.0) * np.clip((seconds + release - t) / release, 0.0, 1.0) ** 1.5


def sampled_pad(loop, path, groups, chords, velocity=80, attack=0.35, tune=0.0):
    """Long notes of a sampled ensemble."""
    ensemble = instrument(path, groups)
    out = loop.track()
    for bar, bars, notes in chords:
        for note in notes:
            sound = ensemble.note(note, velocity, loop.seconds(bars * STEPS), release=0.9, tune=tune)
            sound = sound * np.clip(np.arange(sound.shape[1]) / (attack * SR), 0.0, 1.0)
            put(out, sound, loop.at(bar))
    return fx.level(out, -20.0)


def cellos(loop, chords, velocity=80):
    return sampled_pad(loop, "Studio Strings/Single Instruments/Studio Cellos.exs", ["Cello Sustain"], chords, velocity)


def choir(loop, chords):
    path = "09 Orchestral/08 Choir/Church Choir.exs"
    left = sampled_pad(loop, path, ["Choir L"], chords, attack=0.8, tune=0.07)
    right = sampled_pad(loop, path, ["Choir R"], chords, attack=0.8, tune=0.12)
    return np.stack((left[0], right[1]))


# --- Mastering ---------------------------------------------------------------

def master(sound, rms_db, peak_db):
    """Takes out what is too low to hear, evens the loudness out a little, sets it, and rounds the peaks off
    under the ceiling."""
    sound = fx.highpass(sound, 30.0)
    sound = fx.compress(sound * fx.db(-18.0) / np.sqrt((sound ** 2).mean()), -16.0, 2.0, 0.03, 0.2)
    ceiling = fx.db(peak_db)
    # Rounding the peaks off takes some loudness away: a few rounds find the gain that makes up for it.
    gain = 1.0
    for _ in range(12):
        out = ceiling * np.tanh(sound * gain / ceiling)
        gain *= fx.db(rms_db) / np.sqrt((out ** 2).mean())
    return ceiling * np.tanh(sound * gain / ceiling)


def save(sound, path):
    with soundfile.SoundFile(path, "w", SR, 2, format="OGG", subtype="VORBIS", compression_level=0.5) as out:
        # In blocks: libsndfile's Vorbis encoder overflows the stack on a whole track at once.
        for start in range(0, sound.shape[1], SR):
            out.write(sound[:, start:start + SR].T)
