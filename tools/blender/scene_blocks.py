"""Builds the scenes of both planets: one-block compositions that fill the middle distance - groups of standing
stones, a fallen column, the posts of a gate, a torn-up stretch of paving, an outcrop, a dead tree. The generator puts
them in the place of plain ground after everything else (tag "scene", level_generator.gd), so they change nothing
about where towers, ponds and rivers lie.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/scene_blocks.py

It writes mods/core/level/planet1/scenes and mods/core/level/ashen_coast/scenes (a blocks.json and the models).
level_blocks.py validates and exports, so the pieces keep the contract of docs/level-blocks.md. The stone is the
stone of the ancients' towers, the shapes theirs: cut corners, a wide foot, a broken top. Nothing glows and nothing
looks like something to use.
"""

import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import coast_blocks as coast  # noqa: E402
import dead_trees as dead  # noqa: E402
import level_blocks as lb  # noqa: E402
import tree_kit as tk  # noqa: E402

PLANET1_OUT = "mods/core/level/planet1/scenes"
COAST_OUT = "mods/core/level/ashen_coast/scenes"
# Scenes are seen from afar against dark ground and pale haze: their stone is lighter than the towers', or it reads
# as a black cut-out.
LIGHTER = 1.45


# ---------------------------------------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------------------------------------

def _ring(cx, cz, y, hx, hz, yaw, cut, slant=(0.0, 0.0)):
    """Eight corners of a rectangle with cut corners, turned by `yaw`; `slant` lets it fall towards a side."""
    c, s = math.cos(yaw), math.sin(yaw)
    pts = []
    for x, _, z in lb.cut_rect(-hx, hx, -hz, hz, min(cut, 0.8 * min(hx, hz)), y):
        drop = slant[0] * (x / hx + 1.0) * 0.5 + slant[1] * (z / hz + 1.0) * 0.5
        pts.append((cx + c * x - s * z, y - drop + min(slant[0], 0.0) + min(slant[1], 0.0), cz + s * x + c * z))
    return pts


def _box_round(p, rings):
    """A collision box round the corners of these rings."""
    pts = [q for ring in rings for q in ring]
    lo = [min(q[i] for q in pts) for i in range(3)]
    hi = [max(q[i] for q in pts) for i in range(3)]
    box = [round(v, 3) for v in ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2,
                                 hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2])]
    p.boxes.append(box)


def _storey(p, low, high, mat, rng, tint, top_shade=1.1, chips=0):
    faces = lb.prism([low, high], top_shade)
    if chips:
        faces = lb.chip(faces, rng, 0.22, chips)
    lb.add_solid(p.solid, faces, mat, rng, tint * LIGHTER)


def stele(p, cx, cz, wx, wz, height, lean=(0.0, 0.0), yaw=0.0, taper=0.72, seed=1, mat="native_stone", slant=None,
          band=True):
    """A standing stone: a low wide foot, a shaft that narrows and leans, a pale band under its broken top."""
    rng = np.random.RandomState(seed)
    if slant is None:
        slant = (rng.uniform(-0.18, 0.18) * wx * 2, rng.uniform(-0.1, 0.1) * wz * 2)
    foot = min(0.45, height * 0.14)
    cut = 0.16 * min(wx, wz)
    low = _ring(cx, cz, -0.05, wx * 0.66, wz * 0.72, yaw, cut)
    mid = _ring(cx, cz, foot, wx * 0.62, wz * 0.66, yaw, cut)
    _storey(p, low, mid, mat, rng, lb.TONE_MID, lb.TONE_EDGE)
    _box_round(p, [low, mid])

    def at(t, grow=1.0, fall=(0.0, 0.0)):
        y = foot + (height - foot) * t
        k = (1.0 - (1.0 - taper) * t) * grow
        return _ring(cx + lean[0] * t, cz + lean[1] * t, y, wx / 2 * k, wz / 2 * k, yaw, cut * k, fall)

    # A shaft in storeys, each with a box of its own, so that a leaning stone is not walled in by one big box.
    steps = [0.0, 0.34, 0.66, 1.0] if height > 2.4 else [0.0, 1.0]
    for a, b in zip(steps[:-1], steps[1:]):
        rings = [at(a), at(b, fall=slant if b == 1.0 else (0.0, 0.0))]
        chips = 1 if a == 0.34 else 0
        _storey(p, rings[0], rings[1], mat, rng, 0.9 if a > 0 else 0.8, lb.TONE_EDGE, chips)
        _box_round(p, rings)
    if band and height > 2.4:
        # A collar of pale stone that stands out from the shaft and catches the light.
        collar = [at(0.74, 1.14), at(0.82, 1.14)]
        _storey(p, collar[0], collar[1], mat, rng, lb.TONE_EDGE * 1.6, lb.TONE_EDGE)
        _box_round(p, collar)


def fallen(p, x, z, yaw, lengths, thick, seed=1, gap=0.35, mat="native_stone", sink=0.3):
    """A column that fell and broke: drums in a line, each turned a little out of it, half sunk in the earth."""
    rng = np.random.RandomState(seed)
    total = sum(lengths) + gap * (len(lengths) - 1)
    pos = -total / 2
    for i, length in enumerate(lengths):
        mid = pos + length / 2
        turn = yaw + rng.uniform(-0.12, 0.12)
        side = rng.uniform(-0.18, 0.18)
        cx, cz = x + math.cos(yaw) * mid - math.sin(yaw) * side, z + math.sin(yaw) * mid + math.cos(yaw) * side
        r = thick / 2 * (1.0 - 0.06 * i)
        y = r * (1.0 - sink * rng.uniform(0.7, 1.3))
        ends = []
        for u in (-length / 2, length / 2):
            ring = []
            for k in range(8):
                a = (k + 0.5) * math.pi / 4
                across, up = math.cos(a) * r, math.sin(a) * r
                along = u + across * rng.uniform(-0.12, 0.12)
                ring.append((cx + math.cos(turn) * along - math.sin(turn) * across, max(y + up, -0.05),
                             cz + math.sin(turn) * along + math.cos(turn) * across))
            ends.append(ring)
        _storey(p, ends[0], ends[1], mat, rng, 0.9 + 0.1 * (i % 2))
        _box_round(p, ends)
        pos += length + gap


def heaved(p, x, z, yaw, width, length, tilt, thick=0.42, seed=1, mat="native_stone", parts=3):
    """A paving slab thrust out of the ground: it rises from one end at `tilt` radians."""
    rng = np.random.RandomState(seed)
    dx, dz = math.cos(yaw), math.sin(yaw)
    run, rise = math.cos(tilt) * length, math.sin(tilt) * length
    for i in range(parts):
        rings = []
        for t in (i / parts, (i + 1) / parts):
            u = (t - 0.5) * run
            y = -0.15 + rise * t
            w = width / 2 * (1.0 - 0.18 * t * rng.uniform(0.6, 1.4))
            cx, cz = x + dx * u, z + dz * u
            rings.append([(cx - dz * w, max(y, -0.05), cz + dx * w), (cx + dz * w, max(y, -0.05), cz - dx * w),
                          (cx + dz * w, y + thick, cz - dx * w), (cx - dz * w, y + thick, cz + dx * w)])
        lb.add_solid(p.solid, lb.prism(rings, 1.0), mat, rng, 0.92 + 0.12 * (i % 2))
        _box_round(p, rings)


def stalks(p, x, z, count, radius, tall, seed, stem=(0.07, 0.065, 0.05), head=(0.3, 0.28, 0.22)):
    """Great dead stalks with flat seed heads (no collision), waist to twice a hero high."""
    def late(f, h):
        rng = np.random.RandomState(seed)
        m = p.decor
        for _ in range(count):
            a, r = rng.uniform(0, 2 * math.pi), radius * math.sqrt(rng.uniform())
            px, pz = x + r * math.cos(a), z + r * math.sin(a)
            if abs(px) > p.half[0] - 0.8 or abs(pz) > p.half[1] - 0.8:
                continue
            y = lb.tri_height(h, f.w, f.d, px, pz) - 0.03
            high = tall * rng.uniform(0.55, 1.0)
            yaw = rng.uniform(0, 2 * math.pi)
            lx, lz = math.cos(yaw) * high * 0.12, math.sin(yaw) * high * 0.12
            lb.blade(m, (px, y, pz), high, 0.06, yaw, 0.12, "reed", tuple(c * 0.6 for c in stem), stem)
            top = (px + lx, y + high * 0.96, pz + lz)
            # An umbel: short rays with a pale tip each.
            for k in range(6):
                b = k * math.pi / 3 + rng.uniform(-0.3, 0.3)
                reach = high * rng.uniform(0.08, 0.13)
                lb.blade(m, top, high * rng.uniform(0.06, 0.1), 0.05, b, reach / (high * 0.08), "reed", stem, head)

    p.late.append(late)


def dead_tree(p, x, z, height, seed, mat=tk.BARK):
    """A dead tree: a twisted trunk that grips the ground (solid as high as a hero) and crooked forked boughs above."""
    rng = np.random.RandomState(seed)
    r = height * 0.075
    lean = (rng.uniform(-0.09, 0.09) * height, rng.uniform(-0.09, 0.09) * height)

    def ring(t, k):
        y = -0.05 + height * t
        cx, cz = x + lean[0] * t * t, z + lean[1] * t * t
        return [(cx + r * k * math.cos(i * math.pi / 3 + t), y, cz + r * k * math.sin(i * math.pi / 3 + t)) for i in range(6)]

    for a, b, ka, kb in ((0.0, 0.07, 2.0, 1.15), (0.07, 0.26, 1.15, 0.92), (0.26, 0.45, 0.92, 0.75)):
        _box_round(p, [ring(a, ka), ring(b, kb)])

    big = height > 5.0
    wobble = r * 0.9
    pts = []
    for t, w in ((0.0, 0.0), (0.12, 0.3), (0.29, -0.4), (0.45, 0.35), (0.65, -1.0), (0.83, 0.75), (0.93, -0.2), (1.03, 0.15)):
        pts.append((x + lean[0] * t * t + wobble * w * math.cos(seed * 1.7), -0.05 + height * t,
                    z + lean[1] * t * t + wobble * w * math.sin(seed * 1.7)))
    radii = [r * k for k in (1.2, 1.02, 0.88, 0.76, 0.58, 0.44, 0.34, 0.2)]
    spine, rad = dead.trunk(p.aerial, pts, radii, seed, mat, sides=6 if big else 5, strands=3, turn=2.4, foot=2.1,
                            strand=0.56, depth=0.26)
    count = 7 if height > 9.0 else (6 if big else 4)
    for i in range(count):
        t = 0.41 + 0.4 * (i + rng.uniform(0.15, 0.85)) / count
        a = i * 2.4 + seed + rng.uniform(-0.4, 0.4)
        reach = height * rng.uniform(0.25, 0.37) * (1.3 - t)
        at, _d = tk.along(spine, t)
        tip = at + np.array((math.cos(a) * reach, reach * rng.uniform(0.3, 0.85), math.sin(a) * reach))
        tip[1] = min(tip[1], height * 0.9)  # the dead stem stands over its boughs
        dead.limb(p.aerial, at, tip, tk.radius_at(rad, t) * 0.78, seed + 11 + i, mat, sides=5 if big else 4,
                  points=4, twigs=1 + (i % 2 if big else 0), reach=0.45, up=0.5, kink=0.13, rise=0.05,
                  broken=i % 4 == 3, stubs=1 if i % 3 == 0 else 0)
    # A crown that died back: two thin leaders under the spike of the stem.
    top, _d = tk.along(spine, 0.84)
    for i in range(2):
        a = seed * 0.9 + i * 3.4
        dead.limb(p.aerial, top, top + np.array((math.cos(a), 0.8 - 0.4 * i, math.sin(a))) * height * 0.08,
                  r * (0.3 - 0.08 * i), seed + 31 + i, mat, sides=4, points=3, twigs=1, reach=0.5)


def mound(f, seed, cx=0.0, cz=0.0, r=3.6, height=0.28):
    """A low swell of earth the composition stands on."""
    return (f.blob(cx, cz, r, r * 0.8, seed % 180, height, warp=0.2, seed=seed) + 0.05 * f.noise(seed + 3, 4.0, 2)) * f.window(1.6)


# ---------------------------------------------------------------------------------------------------------
# Compositions (within 4 m of the middle, so that one can always walk round them)
# ---------------------------------------------------------------------------------------------------------

def stones_three(seed):
    def build(f, p):
        stele(p, -0.6, -1.2, 1.7, 0.8, 5.6, lean=(-0.35, 0.1), yaw=0.15, seed=seed)
        stele(p, 2.0, 0.4, 1.2, 0.7, 3.4, lean=(0.45, -0.1), yaw=-0.5, seed=seed + 1)
        stele(p, -2.6, 1.4, 1.0, 0.6, 1.8, lean=(-0.2, 0.25), yaw=0.7, seed=seed + 2)
        fallen(p, 0.6, 2.6, 0.25, [1.7, 1.0], 0.75, seed=seed + 3)
        stalks(p, -1.8, -2.4, 12, 1.4, 1.9, seed + 4)
        return mound(f, seed)
    return build


def stone_broad(seed):
    def build(f, p):
        stele(p, 0.2, -0.4, 2.7, 1.1, 4.6, lean=(0.2, 0.3), yaw=-0.2, taper=0.82, seed=seed, slant=(1.1, 0.2))
        stele(p, -2.5, 1.1, 0.8, 0.6, 1.5, lean=(-0.3, 0.0), yaw=0.5, seed=seed + 1)
        stele(p, -1.6, 2.4, 0.7, 0.5, 0.9, yaw=1.2, seed=seed + 2)
        heaved(p, 2.2, 2.0, -2.3, 1.6, 2.2, 0.35, seed=seed + 3)
        stalks(p, 2.4, -2.2, 14, 1.3, 1.7, seed + 4)
        return mound(f, seed, height=0.32)
    return build


def column_fallen(seed):
    def build(f, p):
        stele(p, -2.4, -1.6, 1.3, 1.3, 2.9, taper=0.88, yaw=0.3, seed=seed, slant=(0.9, -0.4), band=False)
        fallen(p, 0.6, 0.4, 0.62, [2.2, 1.6, 1.0], 1.15, seed=seed + 1)
        lb.rubble(p, 2.0, -1.8, 3, 1.2, 1.2, 0.5, 1.0, 0.6)
        stalks(p, -1.2, 2.4, 10, 1.2, 1.4, seed + 2)
        return mound(f, seed, height=0.18)
    return build


def gate_posts(seed):
    def build(f, p):
        stele(p, -2.3, 0.0, 1.3, 1.1, 5.4, lean=(0.1, 0.0), taper=0.8, seed=seed, slant=(0.25, 0.1))
        stele(p, 2.3, 0.0, 1.3, 1.1, 2.6, lean=(0.15, 0.1), taper=0.86, seed=seed + 1, slant=(-0.7, 0.3), band=False)
        # What is left of the arch: it reaches out of the tall post over the way through.
        pts = [(-2.0, 4.7, 0.0), (-1.3, 5.45, 0.0), (-0.35, 5.8, 0.0)]
        lb.sweep(p.aerial, pts, [0.5, 0.42, 0.26], 4, "native_stone")
        fallen(p, 1.2, 2.4, -0.35, [1.9, 1.1], 0.8, seed=seed + 2)
        stalks(p, -2.9, 1.9, 9, 0.9, 1.6, seed + 3)
        return mound(f, seed, r=4.0, height=0.14)
    return build


def wall_window(seed):
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, -0.3, 4.2, 1.1)
        lb.wall_run(p, "x", -0.3, -3.8, 3.8, 0.9, [(1.5, 3.6), (1.0, 4.3), (1.4, 0.9), (1.2, 3.1), (1.1, 1.8), (1.4, 0.0),
                                                   (0.9, 0.8)], glow_above=99.0)
        # The sill and the head of the window between the two high parts.
        lb.box_part(p.aerial, [-0.05, 2.9, -0.3, 1.9, 0.45, 0.82], "native_stone", 0.06, rng)
        lb.rubble(p, 0.0, 2.2, 4, 3.0, 1.0, 0.5, 1.1, 0.7, avoid=[(0.0, -0.3, 8.0, 1.0)])
        stalks(p, -2.2, -2.4, 11, 1.2, 1.5, seed + 1)
        return 0.06 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


def paving_torn(seed):
    def build(f, p):
        heaved(p, -1.0, -0.6, 0.4, 2.2, 3.4, 0.55, 0.85, seed=seed)
        heaved(p, 1.9, 0.7, 2.8, 1.8, 2.4, 0.36, 0.7, seed=seed + 1)
        heaved(p, -1.4, 2.3, -1.2, 1.5, 1.9, 0.2, 0.55, seed=seed + 2)
        heaved(p, 1.2, -2.6, 1.9, 1.3, 1.6, 0.14, 0.5, seed=seed + 3)
        stele(p, 0.5, -1.4, 0.8, 0.8, 2.3, lean=(0.5, 0.3), yaw=0.8, seed=seed + 5, band=False)
        stalks(p, 2.4, -1.4, 9, 1.0, 1.2, seed + 4)
        return mound(f, seed, height=0.36, r=4.0)
    return build


def outcrop_blade(seed):
    def build(f, p):
        stele(p, -0.5, -0.5, 2.6, 1.0, 4.2, lean=(1.1, 0.5), yaw=0.55, taper=0.42, seed=seed, mat="rock",
              slant=(0.8, 0.2), band=False)
        stele(p, 1.3, 1.0, 1.8, 0.9, 2.2, lean=(0.7, 0.2), yaw=0.8, taper=0.55, seed=seed + 1, mat="rock",
              slant=(0.5, 0.1), band=False)
        p.rock(-2.4, 1.6, 2.0, 1.7, 1.2)
        p.rock(-2.0, -2.4, 1.3, 1.2, 0.8)
        p.rock(2.4, -1.6, 0.9, 0.8, 0.5)
        stalks(p, 1.0, 2.8, 12, 1.1, 1.3, seed + 2)
        return mound(f, seed, height=0.34)
    return build


def outcrop_tree(seed):
    def build(f, p):
        dead_tree(p, 1.0, -0.6, 6.4, seed)
        p.rock(-1.7, 0.6, 2.8, 2.2, 1.7)
        p.rock(-0.2, 2.2, 1.5, 1.3, 0.8)
        p.rock(2.8, 1.6, 1.1, 1.0, 0.55)
        stalks(p, -2.0, -2.2, 14, 1.4, 1.2, seed + 1)
        return mound(f, seed, height=0.3)
    return build


def tree_pair(seed):
    def build(f, p):
        dead_tree(p, -1.2, 0.2, 7.2, seed)
        dead_tree(p, 2.1, 1.4, 4.0, seed + 1)
        fallen(p, 0.8, -2.4, 0.1, [2.6], 0.6, seed=seed + 2, mat="rock_brown")
        stalks(p, 0.6, 1.0, 16, 2.6, 1.5, seed + 3)
        return mound(f, seed, height=0.2)
    return build


def broken_stair(seed):
    def build(f, p):
        p.structure_pad(-0.4, 0.0, 3.6, 1.8)
        for i in range(5):
            p.solid_box(-2.8 + i * 0.95, 0.0, 0.95, 2.4 - 0.12 * i, -0.05, round(0.42 * (i + 1), 3), "native_stone", bevel=0.05)
        stele(p, 2.6, -0.5, 1.2, 1.2, 4.4, taper=0.84, seed=seed, slant=(0.6, -0.3))
        fallen(p, 0.4, 2.7, -0.15, [1.8, 0.9], 0.7, seed=seed + 1)
        lb.rubble(p, 1.6, -2.6, 3, 1.4, 0.8, 0.5, 1.0, 0.6)
        stalks(p, -2.4, -2.4, 9, 0.9, 1.3, seed + 2)
        return 0.06 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


# --- the coast ----------------------------------------------------------------------------------------------

def mooring_posts(seed):
    def build(f, p):
        stele(p, -2.6, -0.8, 0.9, 0.9, 3.8, lean=(-0.3, 0.1), taper=0.86, yaw=0.2, seed=seed)
        stele(p, 0.1, 0.2, 0.9, 0.9, 2.8, lean=(0.45, 0.0), taper=0.86, yaw=-0.1, seed=seed + 1)
        stele(p, 2.7, 1.0, 0.9, 0.9, 1.4, lean=(0.2, -0.35), taper=0.9, yaw=0.4, seed=seed + 2, band=False)
        for i, (a, b) in enumerate((((-2.8, 3.2, -0.75), (0.35, 2.3, 0.2)), ((0.35, 2.3, 0.2), (2.8, 1.0, 0.85)))):
            lb.cable(p.aerial, a, b, 0.7 - 0.2 * i, 0.07, 4, "native_metal")
        fallen(p, -0.6, 2.5, 0.2, [2.0], 0.7, seed=seed + 3)
        stalks(p, 1.6, -2.2, 10, 1.1, 0.9, seed + 4, (0.08, 0.08, 0.075), (0.28, 0.29, 0.28))
        return mound(f, seed, height=0.2)
    return build


def boat_bones(seed):
    def build(f, p):
        # The keel of a small boat, its frames standing over it.
        p.structure_pad(0.0, 0.0, 1.0, 4.0)
        p.solid_box(0.0, 0.0, 0.5, 6.8, -0.05, 0.45, "native_metal", bevel=0.05)
        coast.ribs(p.aerial, -3.1, 3.1, 7, 2.3, 2.9, seed, keel_y=0.35, mat="native_metal", thick=0.19, broken=0.45)
        heaved(p, 2.9, -0.8, 1.2, 1.2, 2.2, 0.4, 0.2, seed=seed + 1, mat="native_metal")
        stalks(p, -2.6, 2.2, 12, 1.0, 0.8, seed + 2, (0.08, 0.08, 0.075), (0.28, 0.29, 0.28))
        return 0.1 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


def basalt_cluster(seed):
    def build(f, p):
        coast.column_field(p, -0.4, -0.2, 0.62, 4, 2, seed, peak=(0, 0), needles=3, gap=0.3)
        p.rock(2.8, 1.8, 1.4, 1.2, 0.7)
        stalks(p, -2.6, 2.4, 9, 0.9, 0.8, seed + 1, (0.08, 0.08, 0.075), (0.28, 0.29, 0.28))
        return 0.08 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


def driftwood_tree(seed):
    def build(f, p):
        dead_tree(p, -0.6, 0.0, 5.6, seed, mat=tk.DEAD)
        fallen(p, 1.4, 1.8, 0.7, [2.4, 1.2], 0.6, seed=seed + 1, mat="bone")
        p.rock(1.9, -1.6, 2.2, 1.8, 1.0)
        p.rock(-2.6, -1.8, 1.2, 1.1, 0.6)
        stalks(p, -1.8, 2.2, 12, 1.2, 0.9, seed + 2, (0.08, 0.08, 0.075), (0.28, 0.29, 0.28))
        return mound(f, seed, height=0.22)
    return build


def basalt_low(seed):
    def build(f, p):
        coast.column_field(p, 0.8, 0.6, 0.55, 3, 2, seed, peak=(1, -1), needles=2, gap=0.45)
        fallen(p, -1.8, -1.8, 0.9, [1.6, 0.9], 0.8, seed=seed + 1, mat="rock")
        p.rock(-2.4, 1.6, 1.5, 1.3, 0.9)
        stalks(p, 2.2, -2.4, 10, 1.0, 0.8, seed + 2, (0.08, 0.08, 0.075), (0.28, 0.29, 0.28))
        return 0.08 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


# ---------------------------------------------------------------------------------------------------------
# Vistas: two blocks by two, one big subject seen from far off (tag "vista")
# ---------------------------------------------------------------------------------------------------------

def vista_grove(seed):
    """A dead grove: trees of very different heights standing close, their fallen ones among them."""
    def build(f, p):
        trees = ((-1.0, -1.5, 13.0), (2.8, 0.6, 9.5), (-4.6, 1.2, 8.0), (0.6, 4.2, 6.0), (5.6, -3.4, 7.2),
                 (-6.2, -4.0, 5.0), (6.4, 4.6, 4.4), (-3.0, 6.0, 3.8))
        for i, (x, z, h) in enumerate(trees):
            dead_tree(p, x, z, h, seed + i)
        fallen(p, 1.6, -5.6, 0.2, [3.6, 1.8], 0.9, seed=seed + 20, mat="rock_brown")
        p.rock(-6.6, 4.6, 2.2, 2.0, 1.1)
        p.rock(3.0, 6.8, 1.6, 1.4, 0.7)
        stalks(p, -2.0, -5.0, 26, 3.4, 2.1, seed + 21)
        stalks(p, 3.8, 3.4, 22, 3.0, 1.7, seed + 22)
        return mound(f, seed, r=8.5, height=0.3)
    return build


def vista_wall(seed):
    """What is left of a gate of the ancients: two high posts, the arch between them, chains, the wall running on."""
    def build(f, p):
        stele(p, -5.2, 0.0, 2.2, 1.6, 11.5, taper=0.82, seed=seed, slant=(0.5, 0.2))
        stele(p, 1.2, 0.0, 2.2, 1.6, 9.0, taper=0.84, seed=seed + 1, slant=(-1.2, 0.3))
        arch = [(-4.6, 9.8, 0.0), (-3.6, 11.5, 0.0), (-2.0, 12.3, 0.0), (-0.3, 11.6, 0.0), (0.6, 9.9, 0.0)]
        lb.sweep(p.aerial, arch, [0.75, 0.66, 0.6, 0.5, 0.34], 4, "native_stone", tint=1.5)
        lb.cable(p.aerial, (-3.6, 10.9, 0.0), (-0.4, 11.0, 0.0), 3.4, 0.12, 9, "native_metal")
        lb.cable(p.aerial, (-4.4, 9.0, 0.45), (-7.8, 2.6, 2.6), 1.8, 0.1, 7, "native_metal")
        lb.sweep(p.aerial, [(-2.0, 7.7, 0.0), (-1.9, 5.6, 0.0), (-2.05, 3.9, 0.0)], [0.09, 0.09, 0.09], 4, "native_metal")
        lb.box_part(p.aerial, [-2.05, 3.55, 0.0, 0.55, 0.7, 0.55], "native_metal", 0.1, p.rng)
        p.structure_pad(5.8, 0.0, 3.4, 1.1)
        lb.wall_run(p, "x", 0.0, 2.6, 8.8, 1.0, [(1.3, 5.6), (1.1, 3.9), (1.3, 4.6), (1.1, 2.2), (1.4, 1.1)], glow_above=99.0)
        fallen(p, -1.4, 4.6, -0.3, [2.8, 1.8, 1.0], 1.2, seed=seed + 2)
        lb.rubble(p, 2.4, -4.0, 4, 2.6, 1.4, 0.6, 1.4, 0.9, avoid=[(2.0, 0.0, 17.0, 2.2)])
        stalks(p, -6.0, -3.6, 18, 2.2, 1.8, seed + 3)
        return mound(f, seed, r=9.0, height=0.2)
    return build


def vista_ridge(seed):
    """A ridge of rock that hides what is behind it: leaning blades from waist to thirteen metres high."""
    def build(f, p):
        blades = ((-6.0, 1.8, 3.6, 2.2, 6.0), (-3.0, 0.8, 4.2, 2.4, 10.0), (0.2, -0.2, 4.6, 2.6, 13.5),
                  (3.4, -0.6, 4.0, 2.2, 9.0), (6.0, -1.8, 3.4, 2.0, 5.4), (-1.0, -2.6, 2.6, 1.8, 6.4))
        for i, (x, z, wx, wz, h) in enumerate(blades):
            stele(p, x, z, wx, wz, h, lean=(1.0 + 0.1 * i, 0.2), yaw=-0.25 + 0.06 * i, taper=0.4, seed=seed + i,
                  mat="rock", slant=(1.6, 0.4), band=False)
        for x, z, sx, sz, sy in ((-7.6, 4.0, 2.6, 2.2, 1.6), (2.2, 3.4, 3.0, 2.4, 2.0), (6.8, 2.0, 2.0, 1.8, 1.1),
                                 (-4.6, -3.8, 2.4, 2.0, 1.3), (4.4, -5.0, 1.8, 1.6, 0.9)):
            p.rock(x, z, sx, sz, sy)
        stalks(p, -2.0, 5.4, 22, 3.0, 1.4, seed + 10)
        return mound(f, seed, r=9.0, height=0.45)
    return build


def vista_ribs(seed):
    """The ribs of something huge, half sunk in the plain."""
    def build(f, p):
        p.structure_pad(0.0, 0.0, 7.8, 1.0)
        p.solid_box(0.0, 0.0, 14.0, 0.9, -0.05, 0.6, "bone", bevel=0.2)
        coast.ribs(p.aerial, -6.6, 6.6, 7, 4.6, 9.0, seed, keel_y=0.5, mat="bone", thick=0.42, broken=0.3)
        for i in range(7):
            x = -6.6 + i * 2.2
            for z in (-3.6, 3.6):
                p.solid_box(x, z, 0.7, 0.9, -0.05, 1.1, "bone", bevel=0.2)
        stele(p, 7.3, 0.4, 1.6, 1.6, 3.2, lean=(0.5, 0.0), taper=0.7, seed=seed + 1, mat="bone", band=False)
        stalks(p, -4.0, 6.4, 22, 2.8, 1.6, seed + 2)
        stalks(p, 3.0, -6.6, 18, 2.4, 1.4, seed + 3)
        return mound(f, seed, r=9.0, height=0.25)
    return build


PLANET1 = (("scene_stones_a", stones_three(3101)), ("scene_stones_b", stone_broad(3102)),
           ("scene_column_a", column_fallen(3103)), ("scene_gate_a", gate_posts(3104)),
           ("scene_wall_a", wall_window(3105)), ("scene_paving_a", paving_torn(3106)),
           ("scene_outcrop_a", outcrop_blade(3107)), ("scene_outcrop_b", outcrop_tree(3108)),
           ("scene_trees_a", tree_pair(3109)), ("scene_stair_a", broken_stair(3110)))

VISTAS = (("vista_grove", vista_grove(3301)), ("vista_wall", vista_wall(3302)),
          ("vista_ridge", vista_ridge(3303)), ("vista_ribs", vista_ribs(3304)))

COAST = (("ac_scene_posts_a", mooring_posts(3201)), ("ac_scene_boat_a", boat_bones(3202)),
         ("ac_scene_basalt_a", basalt_cluster(3203)), ("ac_scene_drift_a", driftwood_tree(3204)),
         ("ac_scene_column_a", column_fallen(3205)), ("ac_scene_basalt_b", basalt_low(3206)),
         ("ac_scene_outcrop_a", outcrop_blade(3207)), ("ac_scene_stones_a", stone_broad(3208)),
         ("ac_scene_gate_a", gate_posts(3209)))


# The pieces with a tree in them.
TREES = {"scene_outcrop_b", "scene_trees_a", "vista_grove", "ac_scene_drift_a"}


def dim_salt(m, ground, seed, moss=0.5):
    """The coast's stain, held down: on broad flat stone the salt crust would read as snow."""
    wood = {i: m.col[i] for i in m.raw}  # the tree kit's own colours: shade, height, tone
    coast.salt_weather(m, ground, seed, moss)
    if "reed" not in m.mat:
        m.col = [(r * 0.56, g * 0.57, b * 0.6) for r, g, b in m.col]
    for i, colour in wood.items():
        m.col[i] = colour


def build_set(out, scenes, weather, vistas=()):
    lb.SPECS.clear()

    def catalogue():
        for pid, build in scenes:
            lb.add(pid, (1, 1), 1.0, ["terrain", "scene"], build)
        for pid, build in vistas:
            lb.add(pid, (2, 2), 1.0, ["terrain", "vista"], build)

    lb.catalogue = catalogue
    lb.weather = weather
    # The game knows the tree kit's materials by their exact names: a second set built in one run would get ".001".
    for material in [m for m in bpy.data.materials if m.name.startswith("tree_")]:
        bpy.data.materials.remove(material)
    sys.argv = sys.argv[:1] + ["--", "--out", out, "--no-scatter", "--no-vista"]
    lb.main()


def main():
    global LIGHTER
    plain = lb.weather
    lb.MATERIALS.update(tk.MATERIALS)
    # The trees are wood of the tree kit, their roots and boughs beyond the boxes of the trunk.
    verify = lb.verify_roundtrip
    lb.verify_roundtrip = lambda pid, *rest: (-1e9, 0.0, -1e9) if pid in TREES else verify(pid, *rest)
    build_set(PLANET1_OUT, PLANET1, plain, VISTAS)
    LIGHTER = 1.22  # the coast's pale ground needs no lifting
    build_set(COAST_OUT, COAST, dim_salt)


if __name__ == "__main__":
    main()
