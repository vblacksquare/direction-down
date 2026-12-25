"""What the recipes in make_sounds.py and recorded.py share: the registry, the notes and a few voices."""
import os

import numpy as np

from synth import *  # noqa: F403: the vocabulary of the recipes

# name -> (path, variants, recipe, loop, seed, extension)
RECIPES = {}

E2, B2, E3, G3, B3, D4, E4, FS4, G4, A4, B4, D5, E5, FS5, G5, B5, D6, E6, G6, B6, E7 = (
    440.0 * 2.0 ** ((n - 69) / 12.0)
    for n in (40, 47, 52, 55, 59, 62, 64, 66, 67, 69, 71, 74, 76, 78, 79, 83, 86, 88, 91, 95, 100))


def sound(folder, variants=1, loop=False, seed=None, ogg=False):
    """Registers a recipe under its function's name. It gets a random generator and the variant's number. `folder` lies in
    mods/core/sounds, or is the whole path of one of mods_src/.

    `seed` names the random numbers: give it to keep a chosen take when a recipe is renamed. `ogg`: written as
    Ogg Vorbis (long or many files) instead of WAV.
    """
    def add(fn):
        name = fn.__name__
        RECIPES[name] = (os.path.join(folder, name), variants, fn, loop, seed or name + "/", ".ogg" if ogg else ".wav")
        return fn
    return add


def spread(rng, amount):
    """A factor of up to `amount` either way, to tell the variants apart."""
    return 1.0 + rng.uniform(-amount, amount)


def bell(rng, freq, seconds, tau, hard=1.0):
    """A clean chime: a struck partial set over an FM shimmer."""
    ring = struck(rng, seconds, body(freq, [1.0, 2.0, 3.0, 4.2, 5.4]), tau, 0.35, 0.0005)
    shine = fm(freq, 3.5, hard * decay(seconds, tau * 0.35), seconds) * decay(seconds, tau * 0.8, 0.002)
    return layers((ring, 0.7), (shine, 0.5))


def ghost(rng, notes, seconds, peak):
    """The hero's ghostly matter: slightly detuned voices breathing in and out."""
    out = 0.0
    for f in notes:
        for d in (-0.006, 0.0, 0.007):
            wobble = 1.0 + 0.004 * sine(rng.uniform(4.5, 6.5), seconds, rng.uniform())
            out = out + sine(f * (1.0 + d) * wobble, seconds, rng.uniform())
    return out * swell(seconds, peak, 1.5, 2.0)
