"""The sounds of the third planet, the last city of the natives: its great bell, the glass chimes people hung in
their streets, and the bell and the breaking lamp of its watchtowers. Registered by make_sounds.py."""
import numpy as np

from ambience import level, stereo
from kit import *  # noqa: F403: the vocabulary of this file
from kit import B3, B4, B5, E3, E4, E5, G4, ghost, sound, spread


def toll(rng, seconds, freq, tau):
    """A cast bell: the hum a fifth below, the strike note and its sour partials."""
    ring = struck(rng, seconds, body(freq, [0.5, 1.0, 1.183, 1.506, 2.0, 2.514, 3.011]), tau, 0.5, 0.002)
    return layers((ring, 1.0), (ghost(rng, [freq * 0.5], seconds, 0.6), 0.08), (thump(0.3, 140, 80, 0.02, 0.08), 0.4))


@sound("ambience", variants=2, ogg=True)
def call_city_bell(rng, i):
    # The one bell tower, far off: two or three slow strokes, the upper voices lost on the way.
    strokes = layers(*[(toll(rng, 6.0, E3 * (1.0 if k < 2 else 0.891), 1.9), 0.9 - 0.12 * k, 2.4 * k)
                       for k in range(2 + i)])
    return finish(room(rng, lowpass(strokes, 1100), 3.2, 0.75, 120.0, 2500.0, early=False), 1.0, 90.0)


@sound("ambience", loop=True, ogg=True)
def amb_city(rng, i):
    # A still street at night: a thin draught between walls, and now and then glass chimes stirring.
    s = 24.0

    def side():
        draught = level(loop_noise(rng, s, bump(230, 0.6)) * loop_drift(rng, s, 0.35, 1.0, 5))
        chimes = np.zeros(int(s * SR))
        for _ in range(11):
            at = int(rng.uniform(0.0, s - 3.0) * SR)
            f = [B5, E5 * 2, G4 * 4, B4 * 2][int(rng.integers(4))] * spread(rng, 0.004)
            note = struck(rng, 2.8, body(f, [1.0, 2.76, 5.4]), 0.7, 0.3, 0.001)
            chimes[at:at + len(note)] += note * rng.uniform(0.15, 0.6) / np.max(np.abs(note))
        return draught + 0.22 * room(rng, chimes, 1.6, 0.4)[:len(chimes)]
    return stereo(side)


@sound("world")
def watch_bell(rng, i):
    # Somebody on the tower has seen you: a hand bell, struck hard and fast.
    hits = layers(*[(toll(rng, 1.1, B4 * spread(rng, 0.003), 0.3), 1.0 - 0.1 * k, 0.17 * k) for k in range(4)])
    return finish(room(rng, hits, 1.2, 0.3), 1.2, 200.0)


@sound("world", variants=2)
def watch_break(rng, i):
    # The great lamp goes out: glass, then the fittings falling.
    glass = layers(*[(struck(rng, 0.6, body(rng.uniform(1600, 5200), [1.0, 1.7, 2.9]), 0.08, 0.5, 0.0004),
                      rng.uniform(0.3, 1.0), rng.uniform(0.0, 0.32)) for _ in range(14)])
    fall = layers((thump(0.4, 130, 50, 0.03, 0.09), 1.0), (toll(rng, 0.9, E4, 0.2), 0.35, 0.18))
    return finish(layers((highpass(glass, 900), 0.7), (fall, 0.8, 0.05)), 1.2, 120.0)


@sound("world")
def watch_sweep(rng, i):
    # The light has found you: a low swelling tone under the hum of the lamp.
    s = 1.6
    hum = ghost(rng, [E3, B3], s, 0.7)
    return finish(layers((level(hum), 0.7), (level(noise(rng, s) * swell(s, 0.7, 2.0, 2.0)), 0.04)), 1.0, 200.0)
