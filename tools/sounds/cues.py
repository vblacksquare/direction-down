"""The sounds of what is seen but was silent: the voices of the ancients' structures, the ship leaving the planet,
the watchtowers of the last city, its windows going dark, a charge laid, blood coming back, the cards and the lobby,
an ability ready again. Registered by make_sounds.py.

Those marked from_recordings cut recordings (see recorded.py); the rest are synthesized.
"""
import numpy as np

from ambience import from_recordings, level
from kit import *  # noqa: F403: the vocabulary of this file
from kit import B3, B4, B5, E3, E4, E5, G4, bell, ghost, sound, spread
from recorded import cut, even, mix, part
from recordings import (BARREL, GEAR, GEARS, HEAVY, KNOCK, LEVER_B, QUAKE, SIZZLE, SLIME, SPINNING, STEAM, STOVE,
    SWITCH)

# The throat's shape in four vowels: (frequency, width, gain) of its formants.
VOWELS = [
    [(700, 130, 1.0), (1150, 150, 0.6), (2500, 250, 0.2)],
    [(450, 90, 1.0), (1900, 200, 0.45), (2550, 250, 0.2)],
    [(500, 100, 1.0), (900, 120, 0.7), (2400, 250, 0.15)],
    [(330, 80, 1.0), (2200, 200, 0.35), (2900, 250, 0.2)]]


def wrapped(rng, seconds, events, tail, wet, low=250.0, high=5000.0):
    """A loop made of (sound, gain, start) events in a room: what rings on past the end comes round to the start."""
    n = samples(seconds)
    dry = np.zeros(n)
    for x, gain, at in events:
        x = x / (np.max(np.abs(x)) + 1e-9) * gain
        np.add.at(dry, (samples(at) + np.arange(len(x))) % n, x)
    ringing = room(rng, dry, tail, wet, low, high)
    out = ringing[:n].copy()
    rest = ringing[n:]
    np.add.at(out, np.arange(len(rest)) % n, rest)
    return out


def looped(x, low_cut=60.0):
    """The last touch on a loop: no rumble under `low_cut` (filtered round the loop, so the seam stays), peak -3."""
    x = highpass(np.concatenate([x, x]), low_cut)[len(x):]
    x = x - np.mean(x)
    return x / np.max(np.abs(x)) * db(-3.0)


def fade_ends(x, rise=0.005, fall=0.03):
    x = x.copy()
    a, b = min(samples(rise), len(x) // 3), min(samples(fall), len(x) // 3)
    x[:a] *= np.linspace(0.0, 1.0, a)
    x[len(x) - b:] *= np.linspace(1.0, 0.0, b) ** 2
    return x


def murmur(rng, seconds, people=7):
    """People talking low in another room: voices with their vowels and their pauses, and not one word."""
    out = 0.0
    for _ in range(people):
        pitch = rng.choice([1.0, 1.7]) * rng.uniform(95.0, 130.0) * wander(rng, seconds, 2.5, 0.88, 1.15)
        speech = sum(voice(rng, pitch, seconds, VOWELS[k], 0.1, 0.25) * np.clip(wander(rng, seconds, 5.0, -0.5, 1.0), 0.0, 1.0)
            for k in rng.permutation(len(VOWELS))[:3])
        out = out + speech * np.clip(wander(rng, seconds, 9.0, -0.5, 1.0), 0.0, 1.0) * rng.uniform(0.5, 1.0)
    return out / (np.max(np.abs(out)) + 1e-9)


# --- The HUD -------------------------------------------------------------------------------------------------------

@sound("hud")
def ability_ready(rng, i):
    # A power come back: one small glass note over a soft knock. Well under anything that warns.
    x = layers((bell(rng, B5, 0.22, 0.045, 0.4), 0.7), (bell(rng, E5, 0.25, 0.06, 0.4), 0.45, 0.012),
        (thump(0.07, 260, 150, 0.01, 0.018), 0.4))
    return finish(room(rng, x, 0.2, 0.15), 1.0, 120.0)


# --- The voices of the ancients' structures ------------------------------------------------------------------------
# Each is made of something else, so that they are told apart by ear: drops, coins, a war drum, relays, gears, whispers.

@sound("world", loop=True, ogg=True)
def voice_blood(rng, i):
    # The stone giant: thick drops falling from his hands into the bowl, unevenly, and a slow breath of stone.
    s = 6.0

    def drop_in(f):
        x = sine(glide(0.16, (0, f), (0.16, f * 2.1)), 0.16) * decay(0.16, 0.035, 0.002)
        return layers((x, 1.0), (band(noise(rng, 0.05), 700, 2500) * decay(0.05, 0.008, 0.001), 0.25))
    events = [(drop_in(f), g, at) for f, g, at in ((390, 1.0, 0.25), (520, 0.45, 0.62), (330, 0.8, 1.9),
        (460, 0.9, 3.15), (610, 0.3, 3.4), (350, 0.7, 4.75))]
    drops = wrapped(rng, s, events, 1.1, 0.45, 250.0, 3500.0)
    breath = loop_noise(rng, s, bump(330, 0.7)) * (0.15 + 0.85 * (0.5 - 0.5 * loop_sine(1.0 / s * 2.0, s, 0.25)) ** 2)
    return looped(drops / np.max(np.abs(drops)) + 0.22 * breath / np.max(np.abs(breath)), 90.0)


@sound("world", loop=True, ogg=True)
def voice_chance(rng, i):
    # The altar of chance: lots shifting in a bronze bowl. A few small clinks, a pause, a few more.
    s = 6.0

    def clink(f):
        return struck(rng, 0.25, body(f, PLATE[:6]), 0.035, 0.4, 0.001)
    events = []
    for start, count in ((0.3, 3), (2.1, 2), (3.9, 4)):
        at = start
        for _ in range(count):
            events.append((clink(rng.uniform(900, 1500)), rng.uniform(0.35, 1.0), at))
            at += rng.uniform(0.07, 0.19)
    bowl = fade_ends(struck(rng, 2.6, body(330.0, BELL[1:6]), 0.8, 0.3, 0.002), 0.002, 0.8)
    events.append((bowl, 0.28, 0.28))
    events.append((bowl, 0.2, 3.88))
    return looped(wrapped(rng, s, events, 0.9, 0.3, 300.0, 4000.0), 120.0)


@sound("world", loop=True, ogg=True)
def voice_trial(rng, i):
    # The altar of trial: a war not begun. Two slow beats of a great drum, far inside the stone, and iron answering.
    s = 6.0
    drum = lambda: layers((thump(0.6, 170, 80, 0.04, 0.12, 4.0), 0.7),
        (band(noise(rng, 0.3), 280, 1100) * decay(0.3, 0.05, 0.003), 0.8),
        (struck(rng, 0.5, body(196.0, [1.0, 1.59, 2.14, 2.65]), 0.09, 0.4, 0.004), 0.5))
    iron = fade_ends(struck(rng, 2.0, body(392.0, PLATE[:7]), 0.55, 0.35, 0.004), 0.002, 0.6)
    events = [(drum(), 1.0, 0.2), (drum(), 0.6, 0.62), (drum(), 0.85, 3.2), (drum(), 0.5, 3.62),
        (iron, 0.34, 1.5), (iron, 0.24, 4.6)]
    return looped(wrapped(rng, s, events, 1.4, 0.35, 120.0, 3000.0), 55.0)


@from_recordings
@sound("world", loop=True, ogg=True)
def voice_terminal(rng, i):
    # The terminal: a mains hum of something still powered, and relays deciding.
    s = 6.0
    hum = sum(loop_sine(f, s, k * 0.31) * g for k, (f, g) in enumerate(((100, 0.6), (150, 0.35), (200, 0.5),
        (300, 0.25), (400, 0.12))))
    hum = hum * (0.8 + 0.2 * loop_sine(7.0, s))
    events = [(cut(GEAR, 0, 0.08), g, at) for g, at in ((0.9, 0.4), (0.5, 0.52), (0.8, 1.7), (0.6, 3.05),
        (0.4, 3.13), (0.7, 3.21), (0.9, 4.6))]
    events += [(cut(GEARS, 0, 0.25), 0.55, 2.3), (cut(GEARS, 0, 0.25, -3), 0.4, 5.2)]
    relays = wrapped(rng, s, events, 0.35, 0.2, 400.0, 5000.0)
    return looped(0.3 * hum / np.max(np.abs(hum)) + 0.85 * relays / np.max(np.abs(relays)), 80.0)


@from_recordings
@sound("world", loop=True, ogg=True)
def voice_exchanger(rng, i):
    # The exchanger: its wheel turning over, stone on stone, a ratchet falling in once a turn.
    s = 6.0
    turn = 0.5 - 0.5 * loop_sine(3.0 / s, s, 0.25)
    grind = level(loop_noise(rng, s, bump(420, 0.8))) * (0.15 + turn ** 2)
    grit = grains(rng, s, 70.0 * turn ** 2, 500, 2200, 0.008, loop=True)
    events = []
    for k in range(3):
        events.append((cut(SWITCH, 0, 0.3, -5), 0.9, 1.15 + 2.0 * k))
        events.append((part(SPINNING, 0, 0.7, -9, 0.1, lp=2500), 0.45, 0.45 + 2.0 * k))
    works = wrapped(rng, s, events, 0.6, 0.25, 200.0, 4000.0)
    return looped(0.3 * grind / np.max(np.abs(grind)) + 0.3 * grit / np.max(np.abs(grit))
        + works / np.max(np.abs(works)), 100.0)


@from_recordings
@sound("world", loop=True, ogg=True)
def voice_stone(rng, i):
    # The stone of the ancients: voices under their breath, backwards, so that no word is ever caught, and one note.
    s = 8.0
    crowd = [lowpass(highpass(murmur(rng, 2.6), 500), 2600) * swell(2.6, 1.5, 1.0, 1.0) for _ in range(3)]
    events = [(crowd[0], 1.0, 0.2), (crowd[1], 0.8, 2.7), (crowd[2], 0.9, 5.4)]
    voices = wrapped(rng, s, events, 1.8, 0.6, 350.0, 3000.0)
    note = (loop_sine(E4, s) + 0.7 * loop_sine(E4 * 1.004, s, 0.4) + 0.4 * loop_sine(B4, s, 0.2))
    note = note * (0.5 - 0.5 * loop_sine(1.0 / s, s, 0.25)) ** 1.5
    return looped(voices / np.max(np.abs(voices)) + 0.1 * note / np.max(np.abs(note)), 150.0)


# --- The ship takes them off ---------------------------------------------------------------------------------------

@from_recordings
@sound("evacuation", variants=2)
def ship_strike(rng, i):
    # One stroke of the ship's own machinery: a ram comes home, the hull rings dully, pressure let out.
    j = rng.uniform(-0.6, 0.6)
    return mix(rng, 1.8, *even(
        (thump(0.6, 130, 48, 0.05, 0.16, 2.5), 0.45),
        (cut(HEAVY, 0, 0.65, j - 4, 0.2), 1.0),
        (cut(BARREL, 0, 0.6, j - 4, 0.18), 0.85),
        (cut(LEVER_B, 0, 0.3, j - 5), 0.7),
        (part(STEAM, 3, 0.45, -4, 0.01, 0.12, hp=600), 0.35, 0.12)), size=0.9, wet=0.22, bass=-7.0)


@from_recordings
@sound("evacuation")
def ship_liftoff(rng, i):
    # The take-off: the clamps let go, the engines bite, and the weight of it climbs away until only air is left.
    s = 3.2
    roar = level(noise(rng, s, -4.0))
    roar = moving(roar, glide(s, (0, 300), (0.5, 1400), (s, 220)), 0.7, "low") * points(s, (0, 0), (0.06, 0.6),
        (0.5, 1.0), (1.4, 0.55), (s, 0.0))
    motor = lowpass(drive(saw(glide(s, (0, 46), (0.7, 70), (s, 88)), s) + saw(glide(s, (0, 49), (0.7, 74), (s, 92)), s),
        1.8), 420) * points(s, (0, 0), (0.25, 1.0), (1.2, 0.7), (s, 0.0))
    return mix(rng, 1.8, *even(
        (thump(1.0, 110, 34, 0.08, 0.3, 3.0), 0.9),
        (cut(HEAVY, 0, 0.6, -9, 0.2), 0.7),
        (roar, 0.85),
        (motor, 0.5),
        (part(QUAKE, 11, 2.8, -2, 0.1, lp=2000), 0.2),
        (part(STEAM, 0, 0.6, -6, 0.02, 0.2, hp=500), 0.55)), size=1.6, wet=0.2, bass=-5.0)


# --- The watchtowers of the last city ------------------------------------------------------------------------------

@from_recordings
@sound("world", loop=True, ogg=True)
def watch_hold(rng, i):
    # The lamp has you and holds you: its supply straining, a rough low buzz that beats, and the arc spitting.
    s = 3.0
    buzz = sum(loop_sine(f * k, s, f * 0.01 * k) / k for f in (82.0, 123.0) for k in range(1, 8))
    buzz = lowpass(np.concatenate([buzz, buzz]), 700.0)[len(buzz):]
    buzz = buzz * (0.55 + 0.45 * loop_sine(6.0, s))
    spits = [(band(part(SIZZLE, at, 0.45, 0, 0.02), 700, 3500), g, start) for at, g, start in
        ((1, 1.0, 0.1), (5, 0.6, 0.85), (7, 0.9, 1.6), (3, 0.7, 2.5))]
    spit = wrapped(rng, s, spits, 0.3, 0.2, 500.0, 4000.0)
    return looped(buzz / np.max(np.abs(buzz)) + 0.45 * spit / np.max(np.abs(spit)), 90.0)


@from_recordings
@sound("world")
def watch_lose(rng, i):
    # The light loses you: a shutter drops over the arc and the lamp breathes out.
    s = 0.7
    out = moving(noise(rng, s, -3.0), glide(s, (0, 950), (s, 280)), 1.2) * points(s, (0, 0), (0.08, 1.0), (s, 0.0))
    return mix(rng, 1.4, *even(
        (cut(LEVER_B, 0, 0.3, -4), 0.52),
        (thump(0.2, 190, 80, 0.02, 0.05), 0.5),
        (out, 0.55, 0.05),
        (thump(0.5, 130, 42, 0.04, 0.16), 0.3)), size=0.5, wet=0.18)


# --- A window of the last city goes dark ---------------------------------------------------------------------------

@from_recordings
@sound("ambience", variants=3, ogg=True)
def call_window(rng, i):
    # Somebody near puts out a light: a shutter drawn to; a latch let fall; a voice that stops short.
    if i == 0:
        x = layers((cut(KNOCK, 0, 0.5, -2, 0.14), 1.0), (cut(SWITCH, 0, 0.2, -6), 0.4, 0.34))
    elif i == 1:
        x = layers((cut(LEVER_B, 0, 0.25, 3, 0.08), 0.6), (cut(STOVE, 0, 0.5, -4, 0.09, lp=2200), 0.8, 0.18),
            (thump(0.15, 220, 90, 0.015, 0.04), 0.5, 0.2))
    else:
        talk = lowpass(highpass(murmur(rng, 0.9, 3), 250), 1800)
        talk[-samples(0.02):] *= np.linspace(1.0, 0.0, samples(0.02))
        talk[:-samples(0.02)] *= np.minimum(1.0, np.linspace(1.6, 0.9, len(talk) - samples(0.02)))
        x = layers((fade_ends(talk, 0.1, 0.02), 0.7), (cut(KNOCK, 0, 0.3, -5, 0.07), 0.55, 1.05))
    return finish(room(rng, lowpass(x, 2600), 1.1, 0.35, 150.0, 2500.0), 1.1, 110.0)


# --- A charge laid -------------------------------------------------------------------------------------------------

@from_recordings
@sound("weapons", variants=2)
def mine_lay(rng, i):
    # Set down and wound: a catch thrown, then three ticks, quicker each time. Its blast is another sound.
    j = rng.uniform(-0.6, 0.6)
    tick = lambda g, at: (cut(GEAR, 0, 0.07, j + 2), g, at)
    return mix(rng, 1.5, *even(
        (cut(GEARS, 0, 0.25, j - 4), 0.45),
        (thump(0.2, 190, 70, 0.02, 0.05), 0.35),
        tick(0.55, 0.27), tick(0.7, 0.45), tick(0.9, 0.58)), size=0.25, wet=0.08)


# --- Blood coming back ---------------------------------------------------------------------------------------------

@from_recordings
@sound("hits", variants=2)
def blood_debt(rng, i):
    # Blood Debt paid: something wet drawn back in, and one low breath with it.
    s = 0.55
    draw = part(SLIME, [0, 2][i], 0.42, -3, 0.01, lp=3500)[::-1].copy()
    pull = moving(noise(rng, s, -3.0), glide(s, (0, 260), (0.4, 850 + 90 * i), (s, 500)), 2.0) * swell(s, 0.4, 2.0, 1.5)
    x = layers((fade_ends(draw, 0.08, 0.04), 0.8), (pull, 0.5), (ghost(rng, [E3, B3], s, 0.35), 0.16),
        (thump(0.12, 150, 75, 0.015, 0.035), 0.45, 0.38))
    return finish(room(rng, x, 0.35, 0.18), 1.1, 90.0)


# --- Cards and the lobby -------------------------------------------------------------------------------------------

@sound("ui", variants=2)
def ui_card(rng, i):
    # A card turned over: its edge off the felt, and it lands.
    s = 0.2
    flick = band(noise(rng, s), 1200, 5500) * points(s, (0, 0), (0.012, 0.8), (0.04, 0.15), (0.085 + 0.015 * i, 0.55),
        (s, 0))
    x = layers((flick, 0.8), (thump(0.07, 280 - 30 * i, 140, 0.008, 0.018), 0.55, 0.09 + 0.015 * i))
    return finish(room(rng, x, 0.08, 0.08), 1.0, 150.0)


@sound("ui")
def lobby_join(rng, i):
    # Somebody takes a seat: a low knock and two soft notes going up.
    x = layers((thump(0.2, 200, 80, 0.02, 0.05), 0.8), (bell(rng, E4, 0.4, 0.1, 0.4), 0.55, 0.03),
        (bell(rng, B4, 0.5, 0.13, 0.4), 0.6, 0.14))
    return finish(room(rng, x, 0.3, 0.2), 1.1, 70.0)


@sound("ui")
def lobby_leave(rng, i):
    # A seat left: the same two notes going down, duller.
    x = layers((bell(rng, B4, 0.4, 0.09, 0.3), 0.55), (bell(rng, E4, 0.5, 0.12, 0.3), 0.6, 0.11),
        (thump(0.25, 150, 60, 0.02, 0.06), 0.8, 0.11))
    return finish(room(rng, lowpass(x, 1800), 0.3, 0.2), 1.1, 70.0)


@sound("ui")
def lobby_ready(rng, i):
    # Another player is ready: one small latch with a note in it.
    x = layers((click(rng, 0.01, 2000), 0.35), (thump(0.1, 260, 130, 0.008, 0.022), 0.8),
        (bell(rng, G4 * 2, 0.3, 0.07, 0.4), 0.45, 0.004))
    return finish(room(rng, x, 0.12, 0.12), 1.1, 110.0)
