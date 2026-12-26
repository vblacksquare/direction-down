"""The sounds of the Frozen Reach (mods/core/planet_frozen_reach.gd): the still cold wind, the ice working far off, and
the great chest freezing over. All of them synthesized. Registered by make_sounds.py."""
import numpy as np

from ambience import level, stereo
from kit import *  # noqa: F403: the vocabulary of this file
from kit import B4, B5, E5, sound, spread


@sound("ambience", loop=True, ogg=True)
def amb_frozen(rng, i):
    # Very still cold air: a low slow breath of wind, and high up a thin whistle that comes and goes.
    s = 24.0

    def side():
        low = level(loop_noise(rng, s, bump(170, 0.8)) * loop_drift(rng, s, 0.25, 1.0, 4))
        high = level(loop_noise(rng, s, bump(2300, 0.05))) * loop_drift(rng, s, 0.0, 1.0, 6) ** 4
        air = level(loop_noise(rng, s, bump(6500, 0.8)) * loop_drift(rng, s, 0.2, 1.0, 9))
        return low + 0.16 * high + 0.14 * air
    return stereo(side)


@sound("ambience", variants=3, ogg=True)
def call_frozen_ice(rng, i):
    # Far off a great sheet of ice settles: a falling note that runs along it, then the crack.
    s = 2.6
    run = sine(glide(s, (0.0, 900 * spread(rng, 0.2)), (0.25, 210), (s, 55)), s) * decay(s, 0.6, 0.004)
    boom = thump(1.4, 90, 34, 0.09, 0.45)
    crack = grains(rng, 0.5, 260, 900, 4200) * decay(0.5, 0.11, 0.002)
    parts = layers((run, 0.55), (boom, 1.0, 0.18 + 0.1 * i), (crack, 0.5, 0.05 * i))
    return finish(room(rng, lowpass(parts, 1800), 3.4, 0.8, 60.0, 2400.0, early=False), 1.0, 40.0)


@sound("world", ogg=True)
def frost_chest_freeze(rng, i):
    # The ice takes the chest: crackling that quickens, then the block closes with a deep blow and a cold ring.
    s = 1.8
    crackle = grains(rng, s, points(s, (0.0, 30), (1.4, 520), (s, 0)), 1400, 7000)
    close = layers((thump(0.9, 120, 40, 0.05, 0.3), 1.0), (struck(rng, 1.8, body(B4, GLASS), 0.5, 0.6, 0.004), 0.35))
    return finish(room(rng, layers((crackle, 0.6), (close, 1.0, 1.45)), 2.0, 0.4), 1.2, 50.0)


@sound("world", loop=True, ogg=True)
def frost_chest_voice(rng, i):
    # Heard by one who stands near: frost growing, and the thin glass note of what is closing.
    s = 8.0
    crackle = grains(rng, s, 14, 2200, 7500, 0.003, loop=True)
    note = loop_sine(E5, s) * loop_drift(rng, s, 0.0, 1.0, 5) ** 3 + loop_sine(B5, s) * loop_drift(rng, s, 0.0, 1.0, 7) ** 4
    return blend((crackle, 0.45), (note, 0.12))
