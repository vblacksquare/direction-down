"""The sounds of the Pawnbroker, the boss of the mod mods_src/pawnbroker (boss.gd there): paper, wax, coins, a shop's bell
and an axe. Registered by make_sounds.py. All of them cut recordings (see recorded.py).

What warns of her is told apart by what it is made of: steel drawn over stone is the leap, chalk on a slate a
graph, coins poured into a hand the coins, a rush of paper the audit.
"""
import numpy as np

from ambience import from_recordings
from kit import *  # noqa: F403: the vocabulary of this file
from kit import B3, B4, E3, E4, G3, bell, ghost, sound
from recorded import cut, even, held, mix, part, rising, take, whoosh
from recordings import (AXE, BELL, BOOM, BOX, CHAIN_HIT, COINS, COLLAPSE, FAST, FIELD, HEAVY, IRON, KEYS, LEDGER, PAPER, PUNCH,
    SCRAP, SCREECH, SPLAT, STONE, STONE_B)


FOLDER = "mods_src/pawnbroker/sounds"


def flutter(rng, seconds, rate, semi=0.0, lp=None):
    """Sheets of paper in the air: `rate` a second (may change) turn over, no two alike."""
    n = samples(seconds)
    rate = np.broadcast_to(np.asarray(rate, float), n)
    out = np.zeros(n + SR)
    at = 0.0
    while at < seconds:
        x = part(PAPER, int(rng.integers(len(PAPER))), rng.uniform(0.12, 0.34), semi + rng.uniform(-5.0, 3.0), 0.02)
        x = x / (np.max(np.abs(x)) + 1e-9) * rng.uniform(0.35, 1.0)
        k = samples(at)
        out[k:k + len(x)] += x[:len(out) - k]
        at += rng.uniform(0.4, 1.6) / max(rate[min(k, n - 1)], 0.5)
    out = out[:n]
    return lowpass(out, lp) if lp else out


def shop_bell(rng, semi=0.0):
    """The little bell over a shop's door, knocked as somebody comes in."""
    ring = lambda at, gain: (cut(BELL, 0, 0.9, 9 + semi + rng.uniform(-0.2, 0.2), 0.28, hp=500), gain, at)
    return layers(ring(0.0, 1.0), ring(0.11, 0.5), ring(0.19, 0.7), ring(0.34, 0.3))


@sound(FOLDER)
@from_recordings
def pawn_call(rng, i):
    # Somebody has called her: a shop's door bell, paper beginning to fall, and something heavy coming down through the
    # air that grows until she lands (the arrival's windup, 3.4 s).
    s = 4.2
    drone = lowpass(drive(saw(glide(s, (0, 41), (3.4, 55), (s, 49)), s) + saw(glide(s, (0, 61.8), (3.4, 82), (s, 73)), s), 1.4), 260)
    fall = moving(noise(rng, s, -3.0), glide(s, (0, 380), (3.4, 900), (s, 500)), 1.2)
    return mix(rng, 1.6, *even(
        (shop_bell(rng), 0.42),
        (shop_bell(rng, -0.4), 0.2, 1.3),
        (rising(flutter(rng, s, points(s, (0, 2), (3.0, 26), (s, 8)), lp=5200), 3.3, 1.2), 0.5),
        (rising(drone, 3.4, 1.7, 1.3), 0.75),
        (rising(fall, 3.4, 3.2, 1.2), 0.5)), size=1.8, wet=0.24)


@sound(FOLDER, 3)
@from_recordings
def pawn_warn_lunge(rng, i):
    # She draws the axe back: its edge over stone, a jerk of her keys.
    j = rng.uniform(-0.8, 0.8)
    return mix(rng, 1.6, *even(
        (rising(part(SCREECH, 1, 0.75, j - 9, 0.12, hp=140, lp=3200), 0.5, 1.0, 1.4), 1.0),
        (cut(SCRAP, 0, 0.6, j - 6, 0.16, lp=3000), 0.5, 0.05),
        (part(KEYS, take(i, 0, 1, 2), 0.4, j - 2, 0.01, 0.16), 0.4, take(i, 0.42, 0.38, 0.46)),
        (thump(0.4, 110, 45, 0.05, 0.12), 0.6)), size=0.7, wet=0.16)


@sound(FOLDER, 3)
@from_recordings
def pawn_warn_graph(rng, i):
    # Chalk on a slate: one long stroke that rises and falls as the line does, and a tap where it is set down.
    s = 0.62
    j = take(i, 0.0, 1.5, -1.2)
    grit = moving(noise(rng, s, 0.0), glide(s, (0, 2300), (0.22, 3900), (0.45, 2500), (s, 3300)), 0.9)
    shake = 0.55 + 0.45 * np.maximum(sine(np.full(samples(s), 46.0 + 5.0 * j), s, 0.0), 0.0)
    return mix(rng, 1.3, *even(
        (cut(STONE, 1, 0.2, j + 5, 0.04, hp=500), 0.9),
        (rising(grit[:len(shake)] * shake[:len(grit)], 0.3, 0.8, 1.2), 0.75, 0.03),
        (rising(part(SCREECH, 1, s, j + 3, 0.05, hp=900, lp=5200), 0.3, 0.9, 1.3), 0.6, 0.03),
        (thump(0.3, 120, 55, 0.04, 0.08), 0.5)), size=0.6, wet=0.15)


@sound(FOLDER, 3)
@from_recordings
def pawn_graph(rng, i):
    # The line strikes: the ground splits along it past the listener, stones after it, abacus beads knocked together.
    j = rng.uniform(-1.0, 1.0)
    rush = moving(noise(rng, 0.7, -3.0), glide(0.7, (0, 2600), (0.12, 900), (0.7, 240)), 1.0)
    beads = [(cut(BOX, 1, 0.2, 9 + rng.uniform(-2.0, 2.0), 0.03, hp=700), 0.22 * 0.85 ** n, 0.10 + 0.045 * n + rng.uniform(0.0, 0.012))
             for n in range(6)]
    return mix(rng, 1.8, *even(
        (cut(STONE_B, take(i, 0, 1, 3), 0.9, j - 3, 0.25), 1.0),
        (rising(rush, 0.05, 0.4, 2.4), 0.8),
        (cut(AXE, take(i, 1, 3, 4), 0.5, j - 5, 0.14), 0.7),
        (part(COLLAPSE, take(i, 2, 5, 0), 1.1, j - 1, 0.03, 0.35), 0.4, 0.06),
        (thump(0.5, 120, 38, 0.05, 0.15), 0.9), *beads), size=0.9, wet=0.16)


@sound(FOLDER, 2)
@from_recordings
def pawn_warn_coins(rng, i):
    # A purse is shaken: coins one by one, then more and more of them, as she lifts the axe.
    j = take(i, 0.0, -1.0)
    pours = [(cut(COINS, int(rng.integers(len(COINS))), 0.4, j - 5 + rng.uniform(-1.5, 1.5), 0.09, hp=250, lp=6000),
              0.35 + 0.5 * at, at) for at in (0.0, 0.3, 0.52, 0.68, 0.8, 0.9)]
    return mix(rng, 1.6, *even(
        *pours,
        (part(KEYS, take(i, 0, 2), 0.9, j - 5, 0.1), 0.35, 0.1),
        (rising(part(LEDGER, 0, 0.8, -7, 0.05, lp=2400), 0.5), 0.4),
        (thump(0.4, 120, 50, 0.05, 0.12), 0.15)), size=0.7, wet=0.16)


@sound(FOLDER, 3)
@from_recordings
def pawn_coins(rng, i):
    # The axe raps on the ground, and what lay in it flies up ringing.
    j = rng.uniform(-0.8, 0.8)
    return mix(rng, 1.7, *even(
        (cut(AXE, take(i, 1, 3, 4), 0.4, j - 6, 0.11), 0.8),
        (cut(STONE_B, take(i, 0, 1, 3), 0.5, j - 4, 0.13), 0.7),
        (cut(COINS, take(i, 0, 1, 0), 0.6, j - 4, 0.16, hp=250, lp=6500), 0.9, 0.03),
        (whoosh(FAST, 0.4, 0.1, j - 5, 140, 0.1), 0.4, 0.02),
        (thump(0.35, 140, 48, 0.04, 0.1), 0.7)), size=0.7, wet=0.15)


@sound(FOLDER, 3)
@from_recordings
def pawn_coin(rng, i):
    # One of them hits: a heavy round of metal, and its short ring.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.6, *even(
        (cut(IRON, take(i, 0, 1, 2), 0.4, j - 2, 0.08, hp=160, lp=5000), 1.0),
        (cut(COINS, take(i, 1, 0, 1), 0.35, j - 3, 0.08, hp=400, lp=6500), 0.7, 0.01),
        (thump(0.25, 170, 60, 0.03, 0.07), 0.2)), size=0.4, wet=0.12)


@sound(FOLDER)
@from_recordings
def pawn_warn_audit(rng, i):
    # The debts are called in: a ledger opened, and every note she holds getting up at once (2 s until the seal).
    s = 2.1
    dread = ghost(rng, [E3 * 0.5, B3 * 0.5, G3 * 0.501], s, 1.7)
    return mix(rng, 1.7, *even(
        (cut(LEDGER, 0, 0.7, -5, 0.25), 0.8),
        (rising(flutter(rng, s, points(s, (0, 8), (1.6, 60), (s, 20))), 1.8, 1.6, 1.0), 1.0, 0.1),
        (rising(part(PAPER, 1, 0.5, -9, 0.05, lp=2600), 0.35), 0.6, 0.5),
        (rising(dread, 1.8, 1.8, 0.8), 0.45),
        (shop_bell(rng, -5), 0.16, 0.55)), size=1.4, wet=0.22)


@sound(FOLDER, 3)
@from_recordings
def pawn_land(rng, i):
    # Axe first, then all of her.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.0, *even(
        (cut(AXE, 0, 0.6, j - 7, 0.2), 0.9),
        (cut(HEAVY, 0, 1.2, j - 8, 0.35, lp=2600), 0.7, 0.02),
        (cut(BOOM, 0, 1.8, j - 4, 0.5), 0.8, 0.02),
        (cut(STONE_B, take(i, 0, 1, 2), 1.1, j - 6, 0.35), 0.75, 0.04),
        (part(COLLAPSE, take(i, 0, 3, 6), 1.8, j - 3, 0.05, 0.5), 0.35, 0.12),
        (cut(IRON, take(i, 0, 1, 2), 0.7, j - 8, 0.2, lp=3400), 0.4, 0.01),
        (thump(0.7, 105, 32, 0.06, 0.2), 0.9)), size=1.2, wet=0.18)


@sound(FOLDER, 2)
@from_recordings
def pawn_stamp(rng, i):
    # A seal the size of a cartwheel pressed into wax: a dull blow, the wax giving, the table under it.
    j = take(i, 0.0, -1.2)
    return mix(rng, 1.9, *even(
        (cut(PUNCH, 0, 0.5, j - 6, 0.14), 1.0),
        (cut(BOX, 0, 0.6, j - 7, 0.16), 0.7, 0.01),
        (cut(SPLAT, 1, 0.5, j - 9, 0.12, lp=2200), 0.45, 0.02),
        (cut(LEDGER, 1, 0.6, j - 8, 0.2), 0.5, 0.02),
        (thump(0.5, 130, 42, 0.05, 0.16), 0.95)), size=0.9, wet=0.18)


@sound(FOLDER, 3)
@from_recordings
def pawn_tap(rng, i):
    # One second gone: the axe set down on stone.
    j = rng.uniform(-0.6, 0.6)
    return mix(rng, 1.5, *even(
        (cut(STONE, 0, 0.35, j - 4, 0.07), 0.7),
        (cut(IRON, take(i, 2, 3, 6), 0.6, j - 6, 0.12, hp=150, lp=3600), 0.55),
        (thump(0.3, 150, 60, 0.03, 0.07), 0.7)), size=1.1, wet=0.2)


@sound(FOLDER, 3)
@from_recordings
def pawn_notes(rng, i):
    s = take(i, 0.9, 1.1, 0.8)
    return mix(rng, 1.4, *even(
        (rising(flutter(rng, s, 26.0, take(i, 0, -2, 1)), 0.25, 0.8, 1.6), 1.0),), size=0.5, wet=0.12)


@sound(FOLDER)
@from_recordings
def pawn_paid(rng, i):
    # Paid: the wax breaks, coins on the counter, and a fifth that opens.
    return mix(rng, 1.4, *even(
        (cut(BOX, 1, 0.3, 5, 0.05), 0.45),
        (cut(COINS, 1, 0.6, 0, 0.3), 0.8, 0.03),
        (bell(rng, E4, 1.1, 0.35, 0.5), 0.4, 0.05),
        (bell(rng, B4, 1.2, 0.4, 0.5), 0.36, 0.15)), size=0.8, wet=0.18)


@sound(FOLDER)
@from_recordings
def pawn_debt(rng, i):
    # Written down: the ledger shut, a chain, and a fifth that closes onto a sour note.
    knell = struck(rng, 2.0, body(E3 * 0.5, [1.0, 1.19, 2.0, 2.52, 3.0]), 0.8, 0.35, 0.004)
    return mix(rng, 1.8, *even(
        (cut(LEDGER, 0, 0.7, -8, 0.25), 0.9),
        (cut(CHAIN_HIT, 0, 0.6, -7, 0.2, lp=2600), 0.5, 0.12),
        (part(KEYS, 2, 0.6, -8, 0.02, 0.25), 0.4, 0.14),
        (lowpass(knell, 1500), 0.75, 0.04),
        (thump(0.6, 95, 38, 0.06, 0.18), 0.8)), size=1.2, wet=0.22)


@sound(FOLDER, 3)
@from_recordings
def pawn_drag(rng, i):
    # The edge of the axe behind her over the ground.
    s = 1.25
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.3, *even(
        (rising(part(SCREECH, 1, s, j - 14, 0.25, hp=110, lp=1700), take(i, 0.5, 0.7, 0.4), 0.8, 1.2), 1.0),
        (cut(STONE, 0, 0.4, j - 8, 0.08, lp=1800), 0.35, take(i, 0.3, 0.62, 0.48))), size=0.5, wet=0.1)


@sound(FOLDER, 3)
@from_recordings
def pawn_step(rng, i):
    # A boot under a heavy coat, and the keys at her belt.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(PUNCH, take(i, 0, 1, 2), 0.4, j - 9, 0.1, lp=1800), 0.9),
        (cut(STONE_B, take(i, 1, 2, 3), 0.6, j - 9, 0.12, lp=2200), 0.45, 0.01),
        (part(KEYS, take(i, 0, 1, 2), 0.35, j - 1, 0.01, 0.1, hp=600), 0.13, 0.06),
        (thump(0.4, 90, 36, 0.05, 0.13), 0.9)), size=0.6, wet=0.13)


@sound(FOLDER)
@from_recordings
def pawn_roar(rng, i):
    # She laughs behind her flowers with her mouth shut, and then it is no longer funny: the axe on the ground at 1.58 s.
    s = 1.1
    pitch = glide(s, (0, 205), (0.4, 190), (s, 150))
    hum = voice(rng, pitch, s, [(260, 120, 1.0), (520, 160, 0.4), (1050, 220, 0.12)], growl=0.15, breath=0.25)
    ha = np.maximum(sine(27.0 / (2.0 * np.pi), s, 0.0), 0.0) ** 1.4 * swell(s, 0.35, 1.0, 1.0)
    return held(mix(rng, 1.8, *even(
        (lowpass(hum * ha, 1500), 0.4, 0.22),
        (cut(AXE, 0, 0.6, -8, 0.2), 0.8, 1.58),
        (cut(BOOM, 0, 1.8, -5, 0.5), 0.9, 1.58),
        (cut(IRON, 0, 0.9, -9, 0.3, lp=3000), 0.45, 1.58),
        (cut(STONE_B, 0, 1.0, -7, 0.35), 0.7, 1.61),
        (thump(0.7, 100, 32, 0.06, 0.2), 0.9, 1.58),
        (rising(flutter(rng, 1.6, 40.0), 0.3, 0.8, 1.3), 0.4, 1.62)), size=1.3, wet=0.2), 3.6, 0.4)


@sound(FOLDER)
@from_recordings
def pawn_death(rng, i):
    # The axe falls (1.55 s), she kneels (2.1 s), the notes go up with the wind, and the shop's door shuts behind
    # somebody. Nothing here is triumphant.
    s = 5.6
    chord = ghost(rng, [E3, B3, E3 * 1.189], 4.0, 1.4)
    return mix(rng, 1.6, *even(
        (cut(PUNCH, 1, 0.5, -7, 0.14), 0.6),
        (part(KEYS, 2, 0.6, -4, 0.01, 0.3), 0.3, 0.1),
        (cut(IRON, 0, 1.4, -8, 0.4, lp=4000), 0.6, 1.55),
        (cut(HEAVY, 0, 1.0, -9, 0.3, lp=2200), 0.5, 1.56),
        (thump(0.7, 85, 34, 0.06, 0.22), 0.8, 2.1),
        (rising(flutter(rng, 3.2, points(3.2, (0, 6), (1.2, 34), (3.2, 4)), -2, lp=5200), 1.3), 0.5, 2.3),
        (rising(part(FIELD, 0, 3.2, -4, 0.8, lp=900), 1.5), 0.35, 2.3),
        (chord, 0.35, 1.7),
        (shop_bell(rng, -2), 0.2, 4.5)), size=2.2, wet=0.28)
