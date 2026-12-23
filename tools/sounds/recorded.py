"""The recipes built from real recordings: weapons, hits, enemies, the boss, breaking things, movement.

The body of each sound is a blow cut out of a recording of the Sonniss GDC 2024 bundle; synthesis only adds
weight underneath or a note on top. The recordings are not in the repository (their licence forbids passing
them on as sounds): see library() for where they are looked for.
"""
import functools
import os
import subprocess

from kit import *  # noqa: F403: the shared vocabulary
from kit import bell, ghost, sound

AXE = "Two-Handed Axe Flesh Hit"
BONE = "Bone Breaks Celery 01"
SPLAT = "Gore Splatter 01"
FLESH = "Flesh Drops on Floor 03"
PUNCH = "Noise_Punch_006"
SNAP = "Snap09_InMotion"
IRON = "Iron - Thick - HIT - Hammer"
METAL = "Metal Impact-03"
SHIELD = "Metal Shield Block Hits"
SCRAP = "Metal Rattle Scrap Debris_06"
STONE = "stone_impact_015"
STONE_B = "stone_impact_041"
STONE_HAMMER = "stone_impact_hammer_015"
COLLAPSE = "rock_collapse_earthquake"
ROCK = "Medium Rock Dropping 011"
ARC = "electrical_arc_crackling_002_01"
SIZZLE = "electricity_texture_sizzling_crackling_006"
PULSE = "Shot Pulse YR 05"
ZAP = "Zap Short 14"
LASER = "Laser_Beam_004"
REVOLVER = "Smith & Wesson 60 - FIRING - Take 3"
FLARE = "flare_shot_explosion_003"
CANNON = "steampunk_weapon_cannon_shot_013"
BLAST = "Medium Realistic Explosion 15"
SMOKE = "chemical_weapon_black_smoke_001"
FIRE = "Fire Crackling In A Woodstove"
GLASS = "Glass Break Hit_04"
SHARDS = "debris_glass_falling_003"
ICE = "Ice Sizzle_05"
SLIME = "texture_organic_liquid_005"
SPLASH = "designed_water_texture_014"
PIG = "Pig Squeal and Snort-18"
CREATURE = "Creature 05 Long Growl 31"
ROAR = "GRWL ROAR ANGRY"
SNORT = "Mare, Snort_Uberduo_HORS_Stereo-001"
SCREECH = "Screeching Metal Rub-11"
BOX = "Big Cardboard Box Impact_ 02"
BRANCHES = "Dry Tree Branches Contact 024"
CRASH = "Designed Wood Crash And Debris 13"
TREE = "Tree Crack and Fall-13"
LEVER = "industrial_lever_switch_014"
LEVER_B = "industrial_lever_switch_039"
STEAM = "Steam Release Short 03"
PERCUSSION = "impact_percussion_009"
SURF = "Ocean Hydrophone In Sand Large Near"
ROCKS_SURF = "Ocean Medium to Large Rocks 02"
WAVE_HIT = "designed_water_impact_006"
WAVE_RUSH = "designed_water_transition_impact_017"
SLOSH = "WaterRockMovement04"
HAUNTED_METAL = "Haunted Metal Vol 3_14"
HORN = "Cinematic Horn_MWSFX_CF 05"
BELL = "Metallic Bell_ 22"
BOOM = "modern_cinematic_impact_boom_003"
HAUNTED = "Boom, Trailer, Sub_JF_Haunted Metal Vol 1_78"
RIP = "CottonRips74"
FAST = "Pure SciFi-Whoosh Fast 03"
FIZZY = "Watery-Whoosh FIzzy Fast 03"
GUST = "Airy-Whoosh Wind Gust 11"
RAIN_LEAVES = "RAINVege_Rain Mixed Forest"
RAIN_HEAVY = "RAIN_Weather, Rain, Heavy with Distant Thunders"
THUNDER = "RAIN_Distant Thunder and Rain Long Thunderstorm"
HOWL = "WIND_Wind, Soft Wind Howling"


# --- The natives' army ---------------------------------------------------------

@sound("enemies", 4)
def army_strike(rng, i):
    # A heavy iron-shod blow: a short rush and a dull ring.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.6, *even(
        (whoosh(FAST, 0.3, 0.1, j - 4, 120, 0.06), 0.6),
        (cut(IRON, take(i, 1.81, 3.6, 5.36, 7.04), 0.3, j - 4, 0.07), 0.8, 0.08),
        (thump(0.3, 180, 50, 0.03, 0.09), 0.6, 0.08)), size=0.35, wet=0.1)


@sound("enemies", 4)
def army_block(rng, i):
    # The shield takes it: a flat clang that says "not from here".
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(SHIELD, take(i, 0.01, 2.46, 4.82, 7.35), 0.4, j - 4, 0.09), 1.0),
        (thump(0.2, 260, 110, 0.02, 0.05), 0.35)), size=0.4, wet=0.15)


@sound("enemies", 3)
def army_lob(rng, i):
    # The mortar coughs, and the shell whistles up: move.
    j = rng.uniform(-1.0, 1.0)
    s = 1.5
    whistle = sine(glide(s, (0, 1900 + 120 * i), (s, 650)), s) * points(s, (0, 0), (0.25, 0.15), (1.2, 1.0), (s, 0))
    return mix(rng, 1.6, *even(
        (cut(CANNON, 0.0, 0.5, j - 2, 0.1), 0.9),
        (thump(0.35, 150, 45, 0.04, 0.12), 0.8),
        (whistle, 0.35, 0.15)), size=0.8, wet=0.15)


@sound("enemies", 3)
def army_shell_hit(rng, i):
    # A shell into the ground: a close blast and what it threw up falling back.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.0, *even(
        (cut(BLAST, 0.01, 0.8, j + 2, 0.15), 1.0),
        (cut(ROCK, 0.05, 0.6, j, 0.2), 0.35, 0.18)), size=0.8, wet=0.15)


@sound("enemies", 3)
def army_rally(rng, i):
    # The banner struck on the ground: two war drum blows and iron rings on it.
    j = rng.uniform(-0.5, 0.5)
    drum = lambda: thump(0.6, 130, 62, 0.05, 0.2)
    return mix(rng, 1.7, *even(
        (drum(), 1.0),
        (drum(), 0.8, 0.22),
        (cut(PERCUSSION, 0, 0.3, j - 5, 0.08), 0.5),
        (cut(SHIELD, take(i, 0.01, 2.46, 4.82), 0.5, j + 7, 0.14), 0.25, 0.22)), size=1.0, wet=0.25)


@sound("enemies", 3)
def army_dive(rng, i):
    # A shriek and the air torn open as it drops.
    j = rng.uniform(-1.0, 1.0)
    s = 0.9
    shriek = drive(saw(glide(s, (0, 900 + 90 * i), (0.35, 1500), (s, 520)), s), 2.0)
    return mix(rng, 1.7, *even(
        (lowpass(highpass(shriek, 500), 5000) * points(s, (0, 0), (0.05, 1), (0.6, 0.7), (s, 0)), 0.6),
        (whoosh(FAST, 0.8, 0.45, j + 2, 300, 0.2), 1.0)), size=0.6, wet=0.15)


@sound("enemies", 5)
def army_death(rng, i):
    # Its armour comes apart and hits the ground.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(SCRAP, take(i, 0.03, 0.25, 0.41), 0.45, j - 3, 0.13), 1.0),
        (cut(IRON, take(i, 5.36, 7.04, 1.81, 3.6, 8.71), 0.3, j - 7, 0.08), 0.45),
        (thump(0.35, 170, 45, 0.03, 0.1), 0.6, 0.04)), size=0.45, wet=0.12)


# --- The fauna of the coast ----------------------------------------------------

@sound("enemies", 4)
def hopper_attack(rng, i):
    # A wet double click of small nippers.
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.5, *even(
        (cut(SNAP, take(i, 0.36, 0.58, 1.42), 0.09, j + 6, 0.03), 0.9),
        (cut(BONE, take(i, 0.41, 0.8, 1.09), 0.09, j + 5, 0.03), 0.7, 0.05),
        (part(SLIME, take(i, 0.3, 1.1, 2.0, 2.7), 0.16, j + 7, 0.01, 0.05), 0.4)), size=0.3, wet=0.08)


@sound("enemies", 5)
def hopper_death(rng, i):
    # A shell cracked underfoot.
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.5, *even(
        (cut(SNAP, take(i, 1.42, 0.36, 0.58), 0.22, j + 3, 0.07), 1.0),
        (cut(SPLAT, 0.05, 0.3, j + 5, 0.08), 0.5, 0.02),
        (cut(SHARDS, take(i, 0.1, 0.5, 0.9), 0.3, j - 2, 0.09), 0.25, 0.03)), size=0.3, wet=0.1)


@sound("enemies", 3)
def grabber_warn(rng, i):
    # The sand boils: water sucked down and something heavy creaking open. Move.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (part(SPLASH, take(i, 0.1, 0.6, 1.1), 0.9, j - 9, 0.35, lp=4000), 1.0),
        (part(CREATURE, take(i, 0.3, 0.5, 0.7), 0.8, j - 9, 0.3, lp=2500), 0.6, 0.1),
        (cut(STONE_B, take(i, 0.11, 0.3, 0.48), 0.25, j - 10, 0.06), 0.35, 0.75)), size=0.5, wet=0.12)


@sound("enemies", 3)
def grabber_snap(rng, i):
    # The lid slams and the water comes out from between the teeth.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(STONE, 0.31, 0.3, j + 3, 0.08), 0.9),
        (cut(BONE, take(i, 0.41, 0.8, 4.04), 0.2, j - 9, 0.07, lp=5000), 0.8),
        (part(SPLASH, take(i, 0.2, 0.7, 1.2), 0.45, j - 3, 0.01, 0.14), 0.6, 0.02),
        (thump(0.25, 150, 48, 0.03, 0.09), 0.5)), size=0.45, wet=0.12)


@sound("enemies", 3)
def grabber_death(rng, i):
    # The shell splits and settles, the brine drains out of it.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(STONE, 0.31, 0.8, j - 4, 0.2), 0.8),
        (cut(SHARDS, take(i, 0.1, 0.5, 0.9), 0.8, j - 6, 0.25), 0.4, 0.05),
        (part(SLIME, take(i, 0.3, 1.1, 2.0), 1.1, j - 7, 0.03, 0.45), 0.8),
        (part(ROAR, take(i, 0.1, 0.6, 1.0), 0.8, j - 9, 0.05, 0.25, lp=2200), 0.45)), size=0.7, wet=0.15)


@sound("enemies", 4)
def spitter_spit(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.6, *even(
        (part(SNORT, 0.04, 0.3, j + 2, 0.01, 0.08, hp=250), 0.8),
        (whoosh(FIZZY, 0.45, 0.05, j - 3, 150, 0.11), 1.0),
        (cut(SPLAT, 0.05, 0.25, j - 2, 0.07), 0.45)), size=0.4, wet=0.1)


@sound("enemies", 4)
def spitter_splash(rng, i):
    # A bladder of brine bursts on stone and hisses.
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.6, *even(
        (cut(SPLAT, 0.05, 0.4, j - 3, 0.11), 1.0),
        (part(SPLASH, take(i, 0.1, 0.5, 0.9, 1.3), 0.4, j + 2, 0.01, 0.12), 0.7),
        (part(SMOKE, 0.0, 0.4, j + 3, 0.02, 0.12, hp=1500), 0.3, 0.05)), size=0.4, wet=0.1)


@sound("enemies", 3)
def spitter_death(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(FLESH, take(i, 0.07, 2.26, 7.13), 0.5, j - 4, 0.14), 1.0),
        (cut(SHARDS, take(i, 0.1, 0.5, 0.9), 0.5, j - 4, 0.16), 0.45, 0.06),
        (part(SLIME, take(i, 0.3, 1.1, 2.0), 0.6, j - 3, 0.02, 0.2), 0.7),
        (part(SNORT, 0.04, 0.5, j - 8, 0.01, 0.14), 0.4)), size=0.5, wet=0.12)


# --- Cutting recordings ------------------------------------------------------

def library():
    """The folder that holds the unpacked bundle, in any arrangement of subfolders."""
    return os.path.expanduser(os.environ.get("DD_SOUND_LIBRARY", "~/Downloads"))


@functools.lru_cache(None)
def _files():
    found = []
    for name in sorted(os.listdir(library())) if os.path.isdir(library()) else []:
        if "sonniss" in name.lower():
            for folder, _, files in os.walk(os.path.join(library(), name)):
                found += [os.path.join(folder, f) for f in files if f.lower().endswith(".wav")]
    return found


def available():
    return bool(_files())


@functools.lru_cache(None)
def load(key):
    """The first 40 s of the recording with `key` in its name, mono."""
    paths = [p for p in _files() if key in os.path.basename(p)]
    if not paths:
        raise SystemExit("no recording named *%s* under %s" % (key, library()))
    raw = subprocess.run(["ffmpeg", "-v", "error", "-t", "40", "-i", paths[0], "-ac", "1", "-ar", str(SR),
        "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").astype(float)


def level(x, window):
    k = samples(window)
    return np.sqrt(np.convolve(x ** 2, np.ones(k) / k, "same"))


def pitched(x, semi):
    r = 2.0 ** (semi / 12.0)
    return np.interp(np.arange(0, len(x) - 1, r), np.arange(len(x)), x) if semi else x


def cut(key, at, length, semi=0.0, tau=None, hp=None, lp=None):
    """One blow out of a recording, from its transient near `at` s. `tau` shortens the tail."""
    a = max(samples(at - 0.05), 0)
    x = load(key)[a:a + samples((length + 0.1) * 2.0 ** (semi / 12.0))]
    e = level(x, 0.002)
    look = samples(0.16)
    x = x[max(int(np.argmax(e[:look] > e[:look].max() * 0.6)) - 130, 0):]
    x = pitched(x, semi)[:samples(length)].copy()
    if hp:
        x = highpass(x, hp)
    if lp:
        x = lowpass(x, lp)
    x[:20] *= np.linspace(0, 1, 20)
    if tau:
        x *= np.exp(-np.maximum(np.arange(len(x)) / SR - 0.02, 0) / tau)
    return x


def part(key, at, length, semi=0.0, attack=0.02, tau=None, hp=None, lp=None):
    """A stretch of texture (fire, hiss, a voice): faded in and out instead of snapped to a blow."""
    a = samples(at)
    x = pitched(load(key)[a:a + samples(length * 2.0 ** (semi / 12.0)) + 2], semi)[:samples(length)].copy()
    if hp:
        x = highpass(x, hp)
    if lp:
        x = lowpass(x, lp)
    t = np.arange(len(x)) / SR
    x *= np.minimum(t / attack, 1.0) * np.minimum((t[-1] - t) / (0.3 * length), 1.0)
    return x * np.exp(-np.maximum(t - attack, 0) / tau) if tau else x


def whoosh(key, length, peak=0.21, semi=0.0, hp=None, fall=0.12):
    """A pass-by, moved so that it is loudest at `peak` s."""
    x = pitched(load(key), semi)
    if hp:
        x = highpass(x, hp)
    a = int(np.argmax(level(x, 0.03))) - samples(peak)
    x = np.concatenate([np.zeros(max(-a, 0)), x[max(a, 0):]])[:samples(length)].copy()
    f = samples(min(0.03, peak))
    x[:f] *= np.linspace(0, 1, f) ** 2
    return x * np.exp(-np.maximum(np.arange(len(x)) / SR - peak - 0.05, 0) / fall)


def mix(rng, push, *parts, size=0.3, wet=0.1):
    """Layers the parts, puts them in a place and levels them. The recordings keep their own balance."""
    return finish(room(rng, layers(*parts), size, wet), push, 35.0, bass=-1.0, presence=1.0)


def even(*layers_):
    """The layers at the same peak, so that a gain means the same for every recording."""
    return [(x / max(np.max(np.abs(x)), 1e-6), *rest) for x, *rest in layers_]


def take(i, *times):
    return times[i % len(times)]


# --- Weapons -----------------------------------------------------------------

@sound("weapons", 5)
def pistol_shot(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(REVOLVER, take(i, 0.32, 12.15, 23.09, 34.06), 0.3, j, 0.07), 1.0),
        (cut(PULSE, 0.04, 0.32, j + 4, 0.07), 0.7),
        (cut(LEVER_B, 0.08, 0.1, j + 7, 0.03, hp=900), 0.3)), size=0.4, wet=0.15)


@sound("weapons", 4)
def shotgun_shot(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.0, *even(
        (cut(CANNON, 0.0, 0.5, j + 2, 0.12), 0.8),
        (cut(REVOLVER, take(i, 0.32, 12.15, 23.09, 34.06), 0.45, j - 5, 0.12), 1.0),
        (thump(0.3, 170, 45, 0.03, 0.09), 0.7),
        (np.concatenate([np.zeros(samples(0.3)), cut(LEVER, 0.0, 0.2, j + 2, 0.05, hp=500)]), 0.35)),
        size=0.6, wet=0.18)


@sound("weapons", 4)
def bow_shot(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.4, *even(
        (cut(SNAP, 0.0, 0.2, j - 6, 0.05), 0.8),
        (whoosh(FAST, 0.3, 0.05, j + 6, 400, 0.06), 0.6),
        (struck(rng, 0.35, [98.0, 197.0, 295.0], 0.09), 0.6)))


@sound("weapons", 4)
def knife_swing(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.4, *even(
        (whoosh(FAST, 0.28, 0.085, j + 8, 300, 0.05), 1.0),
        (whoosh(FIZZY, 0.26, 0.09, j + 10, 1200, 0.05), 0.5),
        (cut(IRON, take(i, 1.81, 3.6, 5.36, 7.04), 0.25, j + 5, 0.06), 0.12, 0.05)))


@sound("weapons", 4, seed="spear_swingA")
def spear_swing(rng, i):
    j = rng.uniform(-1.2, 1.2)
    return mix(rng, 1.4, (whoosh(FAST, 0.55, 0.21, j), 1.0), (whoosh(FAST, 0.45, 0.2, j + 9, 900), 0.45))


@sound("weapons", 4)
def spear_hit(rng, i):
    # He may have hit the ground as well: stone and steel lead, the flesh stays underneath.
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(AXE, take(i, 2.46, 4.86, 7.27, 9.68), 0.45, j - 4, 0.12), 1.0),
        (cut(STONE_HAMMER, 0.05, 0.3, j - 5, 0.08), 0.5),
        (cut(IRON, take(i, 3.6, 5.36, 8.71, 10.36), 0.6, j - 3, 0.14), 0.3),
        (thump(0.35, 170, 42, 0.03, 0.1, 3.0), 0.7)), size=0.5, wet=0.15)


@sound("weapons", 4, seed="bolt_castC")
def bolt_cast(rng, i):
    j = rng.uniform(-1, 1)
    choir = ghost(rng, [E5, B5], 0.6, 0.06)
    return mix(rng, 1.6, (cut(LASER, take(i, 0.59, 2.8, 3.91), 0.5, j + 2, 0.12), 0.8),
        (cut(ZAP, 0, 0.5, j + 5, 0.12), 0.7), (cut(GLASS, 0.09, 0.4, j + 5, 0.1), 0.2),
        (thump(0.25, 200, 58, 0.03, 0.06), 0.5), (choir, 0.14))


@sound("weapons", 3)
def dash(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.5, *even(
        (whoosh(FAST, 0.5, 0.13, j + 3, 120, 0.1), 1.0),
        (whoosh(GUST, 0.5, 0.15, j + 12, 200, 0.1), 0.5),
        (part(STEAM, take(i, 0.0, 2.4, 4.83), 0.35, j - 3, 0.05, 0.1), 0.25, 0.08),
        (cut(PERCUSSION, 0, 0.3, j + 7, 0.07), 0.4)))


# --- Hits and the player's body ----------------------------------------------

@sound("hits", 6, seed="hitA")
def hit(rng, i):
    j = rng.uniform(-1.2, 1.2)
    return mix(rng, 1.5, (cut(AXE, take(i, 0.03, 2.46, 4.86), 0.32, j, 0.08), 1.0),
        (cut(BONE, take(i, 0.27, 0.57, 3.84), 0.12, j - 3, 0.05), 0.5), (thump(0.16, 190, 62, 0.02, 0.04), 0.45))


@sound("hits", 4, seed="hit_critA")
def hit_crit(rng, i):
    j = rng.uniform(-1, 1)
    bell(rng, E6, 0.5, 0.11, 1.4)  # unused, but it moves the random numbers: the chosen take depends on them
    return mix(rng, 1.8, (cut(AXE, take(i, 7.27, 9.68, 2.46), 0.5, j - 2, 0.13), 1.0),
        (cut(BONE, take(i, 0.96, 3.84, 0.41), 0.2, j - 5, 0.08), 0.7),
        (cut(IRON, take(i, 1.81, 3.6, 5.36), 0.6, j, 0.12), 0.3), (thump(0.35, 220, 44, 0.03, 0.1, 3), 0.75))


@sound("hits", 3, seed="killA")
def kill(rng, i):
    j = rng.uniform(-1, 1)
    bell(rng, B5, 0.35, 0.06, 0.8)  # as in hit_crit
    bell(rng, E6, 0.5, 0.11, 0.8)
    return mix(rng, 1.5, (cut(SPLAT, take(i, 0.04, 2.45, 4.85), 0.4, j - 2, 0.12), 0.9),
        (cut(FLESH, take(i, 0.07, 2.26, 4.62), 0.35, j, 0.09), 0.8), (thump(0.3, 150, 45, 0.04, 0.08), 0.6))


@sound("hits", 4)
def hurt(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(PUNCH, take(i, 0.09, 0.43, 0.75), 0.35, j - 3, 0.09), 1.0),
        (cut(SHIELD, take(i, 0.01, 2.46, 4.82, 7.35), 0.35, j - 2, 0.07), 0.5),
        (cut(RIP, take(i, 0.03, 0.31, 0.83), 0.12, j - 4, 0.05), 0.25)))


@sound("hits")
def player_died(rng, i):
    return mix(rng, 1.7, *even(
        (cut(HAUNTED, 0.27, 2.6, -3, 0.7), 1.0),
        (cut(FLESH, 2.26, 0.5, -5, 0.15), 0.7),
        (cut(SHIELD, 0.01, 0.6, -6, 0.15), 0.4, 0.09),
        (ghost(rng, [E4, B3, E3], 2.2, 0.25), 0.25, 0.1)), size=1.2, wet=0.25)


@sound("hits", 3)
def barrier_hit(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.4, *even(
        (cut(GLASS, take(i, 0.09, 0.22, 0.35), 0.25, j - 5, 0.05), 0.6),
        (cut(ZAP, 0, 0.25, j + 9, 0.06), 0.8),
        (cut(PUNCH, 0.43, 0.15, j + 2, 0.04), 0.5)))


@sound("hits")
def barrier_break(rng, i):
    return mix(rng, 1.7, *even(
        (cut(GLASS, 0.09, 0.9, -3, 0.25), 1.0),
        (cut(SHARDS, 0.33, 0.9, -2, 0.3), 0.35, 0.08),
        (cut(ARC, 0.06, 0.6, 2, 0.15), 0.6),
        (cut(PERCUSSION, 0, 0.5, 3, 0.12), 0.6)), size=0.5, wet=0.15)


# --- Status effects ----------------------------------------------------------

@sound("effects", 4)
def chain_arc(rng, i):
    j = rng.uniform(-2.0, 2.0)
    return mix(rng, 1.6, *even(
        (cut(ARC, 0.06, 0.45, j + 6, 0.12, hp=250), 1.0),
        (cut(SIZZLE, take(i, 0.03, 0.55, 0.95, 1.21), 0.4, j - 3, 0.12), 0.5)))


@sound("effects", 2)
def burn(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.4, *even(
        (whoosh(GUST, 0.5, 0.08, j + 10, 150, 0.12), 0.9),
        (part(FIRE, take(i, 2.0, 2.75), 0.5, j - 4, 0.03), 0.7),
        (part(SMOKE, 0.0, 0.45, j - 5, 0.03, 0.12), 0.3)))


@sound("effects", 2)
def poison(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.3, *even(
        (cut(SLIME, take(i, 0.78, 2.54), 0.5, j + 7, 0.16, hp=150), 1.0),
        (part(SMOKE, 0.3, 0.4, j - 2, 0.05, 0.12), 0.2)))


@sound("effects", 2)
def bleed(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.3, *even(
        (cut(SPLAT, take(i, 7.29, 2.45), 0.3, j - 3, 0.08, lp=6000), 1.0),
        (cut(RIP, take(i, 0.17, 0.46), 0.12, j - 6, 0.05, lp=5000), 0.4),
        (cut(FLESH, take(i, 2.26, 4.62), 0.2, j + 5, 0.05), 0.5)))


@sound("effects", 2)
def freeze(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.4, *even(
        (cut(ICE, take(i, 0.27, 2.01), 0.6, j - 5, 0.18, lp=7000), 0.9),
        (cut(GLASS, take(i, 0.22, 0.35), 0.4, j + 6, 0.1), 0.4),
        (cut(SNAP, 0.36, 0.2, j - 5, 0.06), 0.8)))


@sound("effects")
def stun(rng, i):
    ring = (sine(E6, 0.7) + sine(E6 * 1.012, 0.7) + 0.5 * sine(B6, 0.7)) * decay(0.7, 0.2, 0.003)
    return mix(rng, 1.5, *even((cut(ARC, 0.06, 0.4, 4, 0.1), 0.8), (cut(PUNCH, 0.43, 0.25, -2, 0.07), 1.0), (ring, 0.3, 0.02)))


@sound("effects", 2)
def armor_break(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.5, *even(
        (cut(METAL, 0.07, 0.4, j - 2, 0.09), 1.0),
        (cut(SCRAP, take(i, 0.03, 0.25), 0.35, j + 2, 0.1), 0.5, 0.03)))


# --- Movement ----------------------------------------------------------------

@sound("movement", 8)
def step(rng, i):
    j = rng.uniform(-2.0, 2.0)
    return mix(rng, 1.2, *even(
        (cut(BOX, take(i, 0.02, 0.31), 0.14, j + 5, 0.035), 0.8),
        (cut(BRANCHES, take(i, 0.06, 0.55, 0.72, 1.22), 0.14, j - 7, 0.045), 0.35, rng.uniform(0.0, 0.012)),
        (cut(ROCK, 0.03, 0.12, j - 4, 0.03), 0.45, rng.uniform(0.0, 0.015))), wet=0.05)


@sound("movement", 3)
def jump(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.2, *even(
        (whoosh(GUST, 0.3, 0.07, j + 12, 250, 0.06), 0.7),
        (cut(BOX, 0.02, 0.15, j + 4, 0.04), 0.8),
        (cut(BRANCHES, take(i, 0.55, 0.72, 1.22), 0.12, j - 6, 0.04), 0.3)), wet=0.05)


@sound("movement", 4)
def land(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.4, *even(
        (cut(BOX, 0.02, 0.3, j, 0.08), 1.0),
        (cut(ROCK, 0.03, 0.25, j - 5, 0.06), 0.6),
        (cut(BRANCHES, take(i, 0.06, 0.55, 0.72, 1.22), 0.2, j - 8, 0.06), 0.3),
        (cut(SHIELD, take(i, 0.01, 2.46, 4.82, 7.35), 0.15, j + 2, 0.03), 0.2)))


# --- Enemies -----------------------------------------------------------------

@sound("enemies", 4)
def spider_attack(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.5, *even(
        (cut(BONE, take(i, 0.41, 0.8, 1.09, 4.04), 0.14, j - 5, 0.05, lp=6000), 0.9),
        (cut(SNAP, take(i, 0.36, 0.58), 0.14, j - 6, 0.05, lp=6000), 0.8, 0.06),
        (part(CREATURE, take(i, 0.12, 0.3, 0.45), 0.35, j - 2, 0.02, 0.1, lp=5000), 0.6),
        (cut(PUNCH, take(i, 0.09, 0.43, 0.75), 0.15, j + 3, 0.04), 0.5)))


@sound("enemies", 5, seed="spider_deathB")
def spider_death(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.6, (cut(SNAP, take(i, 0.36, 0.58, 1.42), 0.25, j - 6, 0.08), 1.0),
        (cut(FLESH, take(i, 0.07, 2.26, 7.13), 0.35, j + 2, 0.1), 0.9, 0.015),
        (cut(PIG, 0.3, 0.35, j + 7, 0.09), 0.32, 0.01), (cut(BONE, 0.57, 0.2, j - 2, 0.08), 0.5, 0.03))


@sound("enemies", 3)
def golem_throw(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (part(SNORT, 0.04, 0.65, j - 7, 0.01, 0.16), 1.0),
        (part(ROAR, take(i, 0.1, 0.6, 1.0), 0.6, j - 6, 0.03, 0.15), 0.6),
        (cut(STONE_B, take(i, 0.11, 0.3, 0.48), 0.4, j - 7, 0.12), 0.5),
        (whoosh(GUST, 0.6, 0.12, j + 6, None, 0.12), 0.6)), size=0.6, wet=0.15)


@sound("enemies", 4)
def boulder_impact(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.9, *even(
        (cut(STONE, 0.31, 0.8, j - 7, 0.2), 0.9),
        (cut(STONE_B, take(i, 0.11, 0.3, 0.48), 0.8, j - 4, 0.25), 0.6, 0.03),
        (cut(BLAST, 0.01, 0.8, j, 0.16), 0.9),
        (part(COLLAPSE, take(i, 2.0, 3.2, 3.6, 4.1), 0.9, j + 3, 0.05, 0.3), 0.4, 0.05)), size=0.8, wet=0.15)


@sound("enemies", 3)
def golem_death(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.8, *even(
        (cut(STONE, 0.31, 1.0, j - 9, 0.3), 1.0),
        (part(COLLAPSE, take(i, 0.2, 1.95, 2.9), 1.4, j + 2, 0.02, 0.6), 0.8),
        (part(ROAR, 0.1, 1.0, j - 8, 0.05, 0.35), 0.5),
        (cut(STONE_B, 0.11, 0.7, j - 3, 0.25), 0.5, 0.2),
        (cut(STONE_HAMMER, 0.05, 0.5, j - 6, 0.15), 0.5, 0.38),
        (cut(ROCK, 0.03, 0.4, j - 6, 0.1), 0.5, 0.6)), size=0.8, wet=0.15)


@sound("enemies", 4)
def wisp_shot(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.6, *even(
        (cut(FLARE, 0.07, 0.5, j + 5, 0.11), 1.0),
        (part(SMOKE, 0.0, 0.5, j - 4, 0.01, 0.13), 0.45),
        (whoosh(FIZZY, 0.5, 0.06, j + 3, 200, 0.12), 0.5)), size=0.5, wet=0.12)


@sound("enemies", 4)
def fireball_impact(rng, i):
    j = rng.uniform(-1.5, 1.5)
    return mix(rng, 1.7, *even(
        (cut(BLAST, 0.01, 0.7, j + 4, 0.13), 1.0),
        (part(FIRE, take(i, 0.2, 2.0, 2.4, 3.2), 0.7, j - 5, 0.02, 0.3), 0.4),
        (part(SMOKE, 0.0, 0.5, j - 6, 0.01, 0.15), 0.35)), size=0.5, wet=0.12)


@sound("enemies", 3)
def wisp_death(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(BLAST, 0.01, 1.0, j, 0.22), 1.0),
        (cut(FLARE, 0.07, 0.7, j - 1, 0.2), 0.6),
        (part(SCREECH, take(i, 0.1, 0.49, 1.22), 0.9, j - 7, 0.04, 0.3), 0.3),
        (part(FIRE, take(i, 2.0, 2.4, 4.0), 1.1, j - 5, 0.05), 0.35)), size=0.8, wet=0.18)


# --- The boss ----------------------------------------------------------------

@sound("boss", 3)
def boss_roar(rng, i):
    j = take(i, 0.0, -1.5, 1.2)
    return mix(rng, 2.0, *even(
        (part(ROAR, 0.0, 3.2, j - 5, 0.04), 1.0),
        (part(ROAR, 0.0, 3.2, j - 12, 0.08), 0.7),
        (part(SNORT, 0.04, 1.4, j - 12, 0.05), 0.4),
        (part(COLLAPSE, take(i, 0.2, 1.9, 2.8), 2.6, j - 3, 0.2), 0.3)), size=1.6, wet=0.22)


@sound("boss", 3)
def boss_slam(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.0, *even(
        (cut(CANNON, 0.06, 1.6, j - 3, 0.35), 1.0),
        (cut(STONE, 0.31, 1.0, j - 9, 0.25), 0.9),
        (part(COLLAPSE, take(i, 0.2, 2.0, 3.2), 1.6, j, 0.02, 0.5), 0.6),
        (cut(BOOM, 0.05, 1.6, j + 4, 0.4), 0.6)), size=1.2, wet=0.18)


@sound("boss")
def boss_death(rng, i):
    return mix(rng, 2.0, *even(
        (part(ROAR, 0.0, 3.6, -9, 0.05), 1.0),
        (cut(HAUNTED, 0.27, 5.0, -4, 1.6), 0.8),
        (part(COLLAPSE, 0.15, 5.0, -1, 0.1), 0.8, 0.6),
        (cut(CANNON, 0.06, 2.0, -6, 0.5), 0.9, 1.3),
        (cut(STONE, 0.31, 1.0, -9, 0.3), 0.7, 1.9),
        (cut(STONE_B, 0.11, 1.0, -7, 0.3), 0.6, 2.7),
        (cut(CANNON, 0.06, 2.5, -8, 0.7), 1.0, 3.3)), size=2.0, wet=0.22)


# --- The second boss: the Keeper of the Drowned Harbour -----------------------

def foghorn(seconds, note, fall=0.0):
    """A harbour's horn heard from far: two saws a semitone apart, sagging by `fall` semitones towards the end."""
    pitch = glide(seconds, (0, note), (seconds * 0.55, note), (seconds, note * 2.0 ** (-fall / 12.0)))
    x = saw(pitch, seconds) + 0.7 * saw(pitch * 1.0595, seconds) + 0.5 * sine(pitch * 0.5, seconds)
    return lowpass(drive(x, 1.4), 520) * points(seconds, (0, 0), (0.18, 1), (seconds * 0.7, 0.85), (seconds, 0))


@sound("keeper", 2)
def keeper_roar(rng, i):
    j = take(i, 0.0, -1.5)
    return mix(rng, 2.0, *even(
        (foghorn(3.0, 61.0 * 2.0 ** (j / 12.0), 1.5), 0.8),
        (part(CREATURE, 0.1, 2.6, j - 14, 0.08), 0.8, 0.25),
        (part(HAUNTED_METAL, 6.0, 3.0, j - 5, 0.1), 0.55),
        (part(SURF, 16.0, 3.0, -4, 0.4), 0.35)), size=2.0, wet=0.24)


@sound("keeper", 3)
def keeper_swing(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 2.0, *even(
        (whoosh(FAST, 0.9, 0.3, j - 9, fall=0.18), 0.9),
        (cut(SHIELD, 0.0, 0.8, j - 9, 0.2), 0.5, 0.28),
        (cut(STONE, 0.31, 0.8, j - 7, 0.2), 0.8, 0.28),
        (cut(WAVE_HIT, 0.0, 1.1, j - 3, 0.3), 0.6, 0.28),
        (thump(0.5, 120, 40, 0.05, 0.14), 0.8, 0.28)), size=0.9, wet=0.15)


@sound("keeper", 3)
def keeper_chain(rng, i):
    j = rng.uniform(-1.0, 1.0)
    clank = lambda at, semi: cut(IRON, at, 0.45, j + semi, 0.1, hp=200)
    return mix(rng, 1.7, *even(
        (cut(SCRAP, 0.0, 0.7, j - 4), 0.8),
        (clank(1.8, -3), 0.7, 0.04), (clank(3.55, 0), 0.5, 0.16), (clank(5.35, -5), 0.6, 0.27),
        (cut(SCRAP, 0.0, 0.7, j - 7), 0.6, 0.33),
        (clank(7.0, -7), 0.8, 0.52)), size=0.9, wet=0.16)


@sound("keeper", 3)
def keeper_spout(rng, i):
    j = rng.uniform(-1.2, 1.2)
    return mix(rng, 1.8, *even(
        (cut(WAVE_HIT, 0.0, 1.6, j + 2, 0.4), 1.0),
        (part(SPLASH, 0.25, 1.2, j - 2, 0.02, 0.4), 0.7),
        (whoosh(GUST, 1.0, 0.2, j + 3, 300, 0.25), 0.5),
        (part(SLOSH, 0.1, 1.2, j - 3, 0.02, 0.5), 0.45, 0.35)), size=0.8, wet=0.15)


@sound("keeper")
def keeper_surge(rng, i):
    return mix(rng, 2.0, *even(
        (part(WAVE_RUSH, 0.6, 3.0, -2, 0.1), 1.0),
        (cut(WAVE_HIT, 0.0, 2.8, -6, 0.8), 0.9, 0.05),
        (part(ROCKS_SURF, 2.4, 3.2, -3, 0.15), 0.6),
        (part(COLLAPSE, 0.2, 2.4, -2, 0.05, 0.7), 0.45),
        (cut(BOOM, 0.05, 2.0, -3, 0.6), 0.7)), size=2.0, wet=0.2)


@sound("keeper")
def keeper_lamp(rng, i):
    hum = lowpass(saw(E3, 1.8) + saw(E3 * 1.006, 1.8), 900) * swell(1.8, 1.3, 2.2, 1.6)
    return mix(rng, 1.8, *even(
        (cut(LEVER, 0.25, 0.8, -7, 0.2), 0.8),
        (part(ARC, 0.1, 1.6, -5, 0.05), 0.5, 0.08),
        (hum, 0.45),
        (cut(BELL, 0.05, 3.0, -9, 1.1), 0.9, 0.1),
        (bell(rng, E4, 2.4, 0.8, 0.6), 0.3, 0.12)), size=1.8, wet=0.24)


@sound("keeper")
def keeper_death(rng, i):
    return mix(rng, 2.0, *even(
        (foghorn(4.2, 61.0, 8.0), 0.8),
        (part(CREATURE, 0.1, 2.8, -16, 0.1), 0.7, 0.2),
        (part(HAUNTED_METAL, 5.0, 4.5, -7, 0.1), 0.7),
        (cut(CRASH, 0.0, 2.0, -7), 0.6, 1.2),
        (cut(WAVE_HIT, 0.0, 3.0, -8, 1.0), 0.9, 2.2),
        (part(SURF, 16.5, 4.0, -3, 0.6), 0.5, 2.4),
        (cut(BELL, 0.05, 4.0, -12, 1.8), 0.6, 3.6)), size=2.2, wet=0.26)


# --- World -------------------------------------------------------------------

@sound("world", 3)
def chest_open(rng, i):
    j = rng.uniform(-0.8, 0.8)
    return mix(rng, 1.6, *even(
        (cut(LEVER, 0.25, 0.7, j - 2, 0.2), 1.0),
        (part(STEAM, take(i, 0.0, 2.4, 4.83), 0.7, j - 5, 0.03, 0.2), 0.3, 0.12),
        (cut(LEVER_B, 0.08, 0.7, j - 4, 0.2), 0.9, 0.3),
        (bell(rng, E5, 0.9, 0.25, 0.8), 0.16, 0.34), (bell(rng, B5, 0.9, 0.25, 0.8), 0.14, 0.42)), size=0.5, wet=0.15)


@sound("world", 3)
def barrel_break(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.7, *even(
        (cut(CRASH, 0.01, 0.8, j, 0.2), 1.0),
        (cut(TREE, take(i, 0.59, 2.34, 3.3), 0.4, j - 2, 0.1), 0.5),
        (cut(SPLASH, take(i, 0.21, 0.35), 0.5, j + 3, 0.15), 0.35, 0.04)))


@sound("world", 3)
def crate_break(rng, i):
    j = rng.uniform(-1.0, 1.0)
    return mix(rng, 1.6, *even(
        (cut(CRASH, 0.01, 0.6, j + 4, 0.13), 0.9),
        (cut(SNAP, take(i, 0.36, 0.58, 1.42), 0.25, j - 4, 0.08), 0.8),
        (cut(SCRAP, take(i, 0.03, 0.25, 0.41), 0.4, j, 0.12), 0.45, 0.03)))


# --- Weather -----------------------------------------------------------------

def stretch(key, at, length, channels=2):
    """A long piece from anywhere in a recording: one row per sample, its first `channels` channels."""
    path = [p for p in _files() if key in os.path.basename(p)][0]
    mix_ = "pan=stereo|c0=c0|c1=c1" if channels == 2 else "pan=mono|c0=0.5*c0+0.5*c1"
    raw = subprocess.run(["ffmpeg", "-v", "error", "-ss", str(at), "-t", str(length), "-i", path, "-af", mix_, "-ar", str(SR),
        "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").astype(float).reshape(-1, channels)


def endless(key, at, length, low_cut, fade=3.0):
    """A stereo stretch whose end is laid over its start, so it loops. Its bass (far thunder, handling) is taken out."""
    x = stretch(key, at, length + fade + 0.5)
    x = np.stack([highpass(x[:, c], low_cut) for c in range(2)], axis=1)[samples(0.4):]
    n, f = samples(length), samples(fade)
    out = x[:n].copy()
    t = np.linspace(0.0, 1.0, f)[:, None]
    out[:f] = out[:f] * np.sqrt(t) + x[n:n + f] * np.sqrt(1.0 - t)
    return out / np.std(out) * 0.15


@sound("ambience", loop=True)
def amb_rain(rng, i):
    # Rain on leaves and stones, and a softer, wider rain behind it.
    s = 16.0
    return endless(RAIN_LEAVES, 4.0, s, 180.0) + 0.5 * endless(RAIN_HEAVY, 408.0, s, 250.0)


@sound("ambience", loop=True)
def amb_storm(rng, i):
    # A downpour, with gusts of wind that howl through it.
    s = 16.0
    gust = loop_drift(rng, s, 0.3, 1.0, 5)[:, None]
    return endless(RAIN_HEAVY, 8.0, s, 160.0) + 0.35 * endless(RAIN_LEAVES, 24.0, s, 300.0) \
        + 0.55 * gust * endless(HOWL, 38.0, s, 120.0)


@sound("world", 4)
def thunder(rng, i):
    # Real claps, their rain taken off, with weight put back under them.
    at, length = take(i, (3.2, 6.5), (75.2, 6.0), (108.6, 7.5), (39.0, 5.5))
    x = lowpass(highpass(stretch(THUNDER, at, length, 1)[:, 0], 32.0), 1500.0)
    t = np.arange(len(x)) / SR
    x = x / np.max(np.abs(x)) * np.minimum(t / 0.05, 1.0) * np.minimum((t[-1] - t) / (0.45 * length), 1.0)
    return finish(room(rng, x, 2.5, 0.25, 60.0, 1200.0), 1.5, 30.0, bass=0.0, presence=0.0)
