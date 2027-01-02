"""Builds the pieces, the scatter models and the far scenery of a planet of the base game, the Frozen Reach: a planet
that did not die but stopped, ice over everything the ancients left.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/frozen_blocks.py -- --out mods/core/level/frozen_reach

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only brings
its own catalogue. The contract is docs/level-blocks.md.

What makes the pieces of this planet:
- black rock and ice spikes; snow lies on everything that faces up (`rime`), icicles hang from what overhangs;
- the ancients' rings, arches, halls and stairs, stopped where they stood or fell;
- blocks of ice with shapes standing in them, their eyes open: shadows, never clear enough to say who.

Materials of its own (the client draws them with the planet's shaders, mods/core/frozen_view.gd, by their names):
"ice" (clear blue), "snow", "shade" (the shapes in the ice), "eye".
"""

import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402
import tree_kit as tk  # noqa: E402

DEFAULT_OUT = "mods/core/level/frozen_reach"

MATERIALS = {
    "ice": ((0.13, 0.27, 0.48), 0.0, False),
    "ice_dark": ((0.03, 0.08, 0.19), 0.0, False),
    # Ice too far off for the game's ice to be drawn on it: at a kilometre its frost turns to grain.
    "ice_far": ((0.13, 0.27, 0.48), 0.0, False),
    "snow": ((0.3, 0.38, 0.57), 0.0, False),
    "shade": ((0.004, 0.006, 0.012), 0.0, False),
    "eye": ((0.5, 0.7, 0.9), 0.9, False),
}

_BUILD = lb.build_piece
_JSON = lb.piece_json


# ---------------------------------------------------------------------------------------------------------
# Frost: how everything is coloured, and the snow that lies on it
# ---------------------------------------------------------------------------------------------------------

def frost_weather(m, ground, seed, moss=0.5):
    """Colour in the vertex colours: noise, and rime that pales the foot of everything (in place of moss)."""
    if m.empty():
        return
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = lb.value_noise(seed, xs, zs, 5.0) * 0.5 + lb.value_noise(seed + 1, xs + ys * 0.7, zs - ys, 1.7) * 0.5
    fine = lb.value_noise(seed + 2, xs * 1.3 + ys, zs * 1.3, 0.55)
    for i, (x, y, z) in enumerate(m.v):
        if i in m.raw:  # the wood of the trees (tree_kit): its colour is read by its shader
            continue
        k = 0.76 + 0.17 * float(broad[i]) + 0.08 * float(fine[i])
        r, g, b = (c * k for c in m.col[i])
        mix = 0.5 * math.exp(-max(y - ground(x, z), 0.0) / (0.7 + 0.5 * max(float(broad[i]), 0.0)))
        m.col[i] = (min(r * (1 - mix) + 0.7 * mix, 1.0), min(g * (1 - mix) + 0.84 * mix, 1.0), min(b * (1 - mix) + mix, 1.0))


def rime(src, dst, least_up=0.72):
    """Snow on every face of `src` that looks up: a copy of it lifted off, in the material "snow"."""
    for face, mat in zip(src.f, src.mat):
        if mat in ("snow", "ice", "shade", "eye") or mat in tk.WOOD:
            continue
        a, b, c = (np.array(src.v[i]) for i in face)
        normal = np.cross(b - a, c - a)
        length = float(np.linalg.norm(normal))
        if length < 1e-6 or normal[1] / length < least_up:
            continue
        up = normal[1] / length
        lift = np.array([0.0, 0.03 + 0.05 * max(up - 0.9, 0.0) * 10.0, 0.0])
        middle = (a + b + c) / 3.0
        ids = [dst.vert(middle + (p - middle) * 0.94 + lift, (1.0, 1.0, 1.0)) for p in (a, b, c)]
        dst.tri(*ids, "snow", 0.92 + 0.08 * float(up))


def build_frozen(spec):
    """level_blocks.build_piece, then this planet's finish: black rock, and snow on what faces up."""
    f, h, props = _BUILD(spec)
    for mesh in (props.solid, props.aerial):
        for i, mat in enumerate(mesh.mat):
            if mat in ("rock", "rock_brown"):
                mesh.mat[i] = "rock"
                for v in mesh.f[i]:
                    mesh.col[v] = (0.58, 0.62, 0.74)
    snow = lb.Mesh()
    rime(props.solid, snow)
    rime(props.aerial, snow)
    props.decor = lb.merged(props.decor, snow)
    return f, h, props


# ---------------------------------------------------------------------------------------------------------
# Boxes: only a floor may look like one
# ---------------------------------------------------------------------------------------------------------

# level.gd puts chests in the middle of a box's top when the box is this wide both ways (Level.HIGH_SIZE).
HIGH_SIZE = 1.4


def _clip(poly, axis, bound, sign):
    """The part of a convex polygon where sign * (p[axis] - bound) <= 0."""
    out = []
    for n, p in enumerate(poly):
        q = poly[(n + 1) % len(poly)]
        dp, dq = sign * (p[axis] - bound), sign * (q[axis] - bound)
        if dp <= 0.0:
            out.append(p)
        if dp * dq < 0.0:
            out.append(tuple(p[i] + (q[i] - p[i]) * dp / (dp - dq) for i in range(3)))
    return out


def _highest(tris, x0, x1, z0, z1, limit):
    """The highest point of the model within a rectangle that is no higher than `limit`; None over nothing."""
    best = None
    for tri in tris:
        poly = list(tri)
        for axis, bound, sign in ((0, x0, -1.0), (0, x1, 1.0), (2, z0, -1.0), (2, z1, 1.0), (1, limit, 1.0)):
            poly = _clip(poly, axis, bound, sign)
            if not poly:
                break
        if poly:
            high = max(p[1] for p in poly)
            best = high if best is None else max(best, high)
    return best


def _is_floor(tris, x, z, top):
    """Is the middle of a box's top level enough, and open enough, for a chest to be set down there?"""
    for dx in (-0.6, -0.3, 0.0, 0.3, 0.6):
        for dz in (-0.6, -0.3, 0.0, 0.3, 0.6):
            high = _highest(tris, x + dx - 0.01, x + dx + 0.01, z + dz - 0.01, z + dz + 0.01, top + 1.6)
            if high is None or abs(high - top) > 0.3:
                return False
    return True


def only_floors(props):
    """The boxes of a piece, those a chest could be set on although their top is no floor (a tipped slate, a broken
    wall) cut into slices too narrow for one, each as high as the stone in it: nothing is set down inside the stone."""
    tris = [[props.solid.v[i] for i in face] for face in props.solid.f]
    out = []
    for box in props.boxes:
        x, y, z, sx, sy, sz = box[:6]
        walkable = len(box) < 7 or box[6]
        if min(sx, sz) < HIGH_SIZE or not walkable or _is_floor(tris, x, z, y + sy / 2):
            out.append(box)
            continue
        axis = 0 if sx <= sz else 2
        count = int(box[axis + 3] // (HIGH_SIZE - 0.05)) + 1
        wide = box[axis + 3] / count
        for n in range(count):
            part = list(box)
            part[axis] = box[axis] - box[axis + 3] / 2 + wide * (n + 0.5)
            part[axis + 3] = wide
            high = _highest(tris, part[0] - part[3] / 2, part[0] + part[3] / 2, part[2] - part[5] / 2,
                            part[2] + part[5] / 2, y + sy / 2)
            if high is None or high <= y - sy / 2 + 0.05:
                continue  # no stone here
            part[1], part[4] = (y - sy / 2 + high) / 2, high - (y - sy / 2)
            out.append([round(float(v), 3) if i < 6 else v for i, v in enumerate(part)])
    return out


def floors_json(spec, h, props, has_glb):
    """level_blocks.piece_json with the boxes as the game gets them; the model has been verified against the whole ones."""
    out = _JSON(spec, h, props, has_glb)
    out["boxes"] = only_floors(props) + getattr(props, "climbs", [])  # frozen_land.climb, not checked against the mesh
    return out


# ---------------------------------------------------------------------------------------------------------
# Parts: ice
# ---------------------------------------------------------------------------------------------------------

def icicles(m, a, b, count, longest, seed):
    """Spikes of ice hanging from the edge a -> b."""
    rng = np.random.RandomState(seed)
    a, b = np.array(a, float), np.array(b, float)
    along = (b - a) / max(float(np.linalg.norm(b - a)), 1e-6)
    side = np.array([-along[2], 0.0, along[0]])
    for i in range(count):
        at = a + (b - a) * ((i + rng.uniform(0.15, 0.85)) / count)
        length = rng.uniform(0.25, longest) * (0.5 if rng.uniform() < 0.4 else 1.0)
        r = 0.05 + 0.06 * length / longest
        ring = [at + along * r, at + side * r, at - along * r, at - side * r]
        tip = at - np.array([rng.uniform(-0.04, 0.04), length, rng.uniform(-0.04, 0.04)])
        ids = [m.vert(p) for p in ring] + [m.vert(tip)]
        centre = tuple(at - np.array([0.0, length * 0.3, 0.0]))
        for k in range(4):
            m.tri(ids[k], ids[(k + 1) % 4], ids[4], "ice", 1.0 + 0.15 * (k % 2), centre)


def crystal(m, x, z, y0, y1, r, lean, seed, mat="ice", sides=6):
    """A pointed shard of ice from y0 to y1, its tip pushed `lean` (dx, dz) aside."""
    rng = np.random.RandomState(seed)
    turn = rng.uniform(0, 6.28)
    wide = [rng.uniform(0.7, 1.15) for _ in range(sides)]

    def ring(y, k, shift):
        return [(x + lean[0] * shift + r * k * wide[i] * math.cos(turn + i * 2 * math.pi / sides), y,
                 z + lean[1] * shift + r * k * wide[i] * math.sin(turn + i * 2 * math.pi / sides)) for i in range(sides)]

    mid = y0 + (y1 - y0) * rng.uniform(0.55, 0.72)
    lb.add_solid(m, lb.prism([ring(y0, 1.0, 0.0), ring(mid, 0.72, (mid - y0) / (y1 - y0)), ring(y1, 0.04, 1.0)], 1.15),
                 mat, rng, rng.uniform(0.85, 1.15))


def spike(p, x, z, r, solid, height, seed, lean=(0.0, 0.0), mat="ice"):
    """A shard with collision: a blunt foot up to `solid` metres, the point above it out of anybody's reach."""
    rng = np.random.RandomState(seed)
    p.structure_pad(x, z, r, r)
    box = [round(v, 3) for v in (x, (solid - 0.05) / 2, z, 2 * r, solid + 0.05, 2 * r)]
    p.boxes.append(box)
    lb.add_solid(p.solid, lb.prism([[(x + r * k * cx, y, z + r * k * cz) for cx, cz in
                                     ((1, 0.45), (0.45, 1), (-0.45, 1), (-1, 0.45), (-1, -0.45), (-0.45, -1), (0.45, -1), (1, -0.45))]
                                    for y, k in ((-0.05, 1.0), (solid, 0.82))], 1.2), mat, rng, rng.uniform(0.9, 1.1))
    crystal(p.aerial, x, z, solid - 0.25, height, r * 0.8, lean, seed + 1, mat)


def figure(m, x, z, y0, h, face, seed):
    """A shadow of something that stands: too thin and too tall to say what it was, its eyes open toward `face`."""
    rng = np.random.RandomState(seed)
    fx, fz = math.cos(face), math.sin(face)
    sway = rng.uniform(-0.12, 0.12) * h / 3.0

    def ring(t, wide, deep):
        cx, cz = x - fz * sway * t * t, z + fx * sway * t * t
        out = []
        for k in range(7):
            a = k * 2 * math.pi / 7
            u, v = math.cos(a) * deep, math.sin(a) * wide
            out.append((cx + fx * u - fz * v, y0 + h * t, cz + fz * u + fx * v))
        return out

    s = h / 3.0
    for lo, hi in (((0.0, 0.2, 0.16), (0.42, 0.14, 0.12)), ((0.42, 0.14, 0.12), (0.72, 0.3, 0.16)),
                   ((0.72, 0.3, 0.16), (0.82, 0.07, 0.07)), ((0.82, 0.07, 0.07), (0.9, 0.15, 0.17)),
                   ((0.9, 0.15, 0.17), (1.0, 0.06, 0.08))):
        lb.add_solid(m, lb.prism([ring(lo[0], lo[1] * s, lo[2] * s), ring(hi[0], hi[1] * s, hi[2] * s)], 1.0),
                     "shade", rng, 1.0)
    # long arms that hang to the knees
    for side in (-1, 1):
        sx, sz = -fz * side, fx * side
        top = (x + sx * 0.28 * s - fz * sway * 0.5, y0 + h * 0.72, z + sz * 0.28 * s + fx * sway * 0.5)
        low = (x + sx * (0.36 + rng.uniform(0, 0.1)) * s, y0 + h * rng.uniform(0.28, 0.4), z + sz * 0.42 * s)
        lb.sweep(m, [top, low], [0.055 * s, 0.02 * s], 5, "shade")
    head = y0 + h * 0.91
    for side in (-1, 1):
        ex = x + fx * 0.19 * s - fz * (side * 0.08 * s + sway)
        ez = z + fz * 0.19 * s + fx * (side * 0.08 * s + sway)
        lb.icosphere(m, (ex, head, ez), 0.052 * s, "eye", rng, 0.6, 0.1)


def ice_block(p, cx, cz, sx, sz, top, seed, figures=(), cuts=5, lump=False, heaved=False):
    """A great block of clear ice with its corners broken off; figures: (dx, dz, height, face) standing in it."""
    rng = np.random.RandomState(seed)
    p.structure_pad(cx, cz, sx / 2, sz / 2)
    box = [round(v, 3) for v in (cx, (top - 0.05) / 2, cz, sx, top + 0.05, sz)]
    p.boxes.append(box)
    if lump:
        # A lump the frost broke off, not a box: eight uneven sides, wider at the foot.
        corners = [(math.cos(a), math.sin(a)) for a in ((k + 0.5) * math.pi / 4 + rng.uniform(-0.2, 0.2) for k in range(8))]
        rings = []
        for y, wide in ((-0.05, 1.0), (top * 0.55, rng.uniform(0.9, 0.96)), (top, rng.uniform(0.86, 0.94))):
            ring = []
            for u, v in corners:
                # Out to the square the box has, a little inside it, and never the same twice.
                out = wide * rng.uniform(0.9, 1.0) / max(abs(u), abs(v), 0.8)
                ring.append((cx + u * out * sx / 2, y, cz + v * out * sz / 2))
            rings.append(ring)
        if heaved:
            # A plate tipped up: its head stands aslant and uneven, never above what can be stood on.
            way = rng.uniform(0, 6.28)
            tip = 0.12  # the box the game stands on stays within a finger of it
            rings[-1] = [(x, y - tip * (0.5 + 0.5 * math.cos(math.atan2(z - cz, x - cx) - way)) - rng.uniform(0, 0.08), z)
                         for x, y, z in rings[-1]]
            # A splinter of the next plate leans on its side.
            a = way + math.pi
            crystal(p.decor, cx + math.cos(a) * sx * 0.56, cz + math.sin(a) * sz * 0.56, -0.15, top + 0.55,
                    min(sx, sz) * 0.2, (-math.cos(a) * 0.7, -math.sin(a) * 0.7), seed * 3 + 1, sides=4)
    else:
        rings = [[(cx - sx / 2, y, cz - sz / 2), (cx + sx / 2, y, cz - sz / 2), (cx + sx / 2, y, cz + sz / 2),
                  (cx - sx / 2, y, cz + sz / 2)] for y in (-0.05, top)]
    faces = lb.prism(rings, 1.2)
    faces = lb.chip(faces, rng, min(sx, sz) * 0.3, cuts, up=0.7)
    lb.add_solid(p.solid, faces, "ice", rng, 1.0)
    for n, (dx, dz, h, face) in enumerate(figures):
        figure(p.decor, cx + dx, cz + dz, 0.0, min(h, top - 0.25), face, seed * 7 + n)


# ---------------------------------------------------------------------------------------------------------
# Pieces: ground, rock, ice
# ---------------------------------------------------------------------------------------------------------

def rocks(seed, spots, amp=0.3, shards=()):
    """Slate breaking out of the snow, all of it leaning the way the wind goes: (cx, cz, sx, sz, sy); shards:
    (x, z, y1, r, lean x, lean z) of ice."""
    def build(f, p):
        from frozen_land import stone  # noqa: PLC0415 (it builds on this module)
        rng = np.random.RandomState(seed)
        for cx, cz, sx, sz, sy in spots:
            p.structure_pad(cx, cz, sx / 2 + 0.3, sz / 2 + 0.3)
            stone(p, rng, "rock", (cx, sy * 0.4, cz), (sx * 0.85, sy * 1.2, sz * 0.7), rng.uniform(-0.4, 0.4),
                  rng.uniform(-0.2, 0.2), -rng.uniform(0.14, 0.34), 0.55, 5, min(sx, sz, sy) * 0.5)
            stone(p, rng, "rock", (cx + sx * 0.28, sy * 0.2, cz + sz * 0.3), (sx * 0.45, sy * 0.7, sz * 0.4),
                  rng.uniform(-0.6, 0.6), rng.uniform(-0.3, 0.3), -rng.uniform(0.25, 0.5), 0.5, 3, min(sx, sz, sy) * 0.25)
        for n, (x, z, y1, r, lx, lz) in enumerate(shards):
            spike(p, x, z, r, min(1.6, y1 * 0.5), y1, seed * 11 + n, (lx, lz))
        return amp * f.noise(seed, 6.0, 2, 2.0, seed % 180) * f.window(2.0)
    return build


def spikes(seed, spots, amp=0.25):
    """A thicket of ice: (x, z, r, solid, height, lean x, lean z) each."""
    def build(f, p):
        rng = p.rng
        for n, (x, z, r, solid, height, lx, lz) in enumerate(spots):
            spike(p, x, z, r, solid, height, seed * 13 + n, (lx, lz))
            for k in range(3):
                a = rng.uniform(0, 6.28)
                crystal(p.decor, x + math.cos(a) * r * 1.1, z + math.sin(a) * r * 1.1, -0.1,
                        rng.uniform(0.5, 1.4), r * 0.3, (math.cos(a) * 0.5, math.sin(a) * 0.5), seed + n * 5 + k)
        return amp * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def floes(seed, spots):
    """Plates of old ice heaved up: low blocks that can be climbed, (x, z, sx, sz, top)."""
    def build(f, p):
        rng = p.rng
        for n, (x, z, sx, sz, top) in enumerate(spots):
            ice_block(p, x, z, sx, sz, top, seed * 17 + n, cuts=4, lump=True, heaved=True)
            # What broke off it as it rose: slivers standing and lying about its foot.
            for k in range(5):
                a = rng.uniform(0, 6.28)
                out = rng.uniform(0.55, 0.75)
                crystal(p.decor, x + math.cos(a) * sx * out, z + math.sin(a) * sz * out, -0.1, rng.uniform(0.25, 0.9),
                        rng.uniform(0.18, 0.4), (math.cos(a) * 0.6, math.sin(a) * 0.6), seed * 23 + n * 7 + k, sides=4)
        return 0.12 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


def held(seed, blocks):
    """Blocks of ice with shapes in them: (cx, cz, sx, sz, top, figures)."""
    def build(f, p):
        rng = p.rng
        for n, (cx, cz, sx, sz, top, figures) in enumerate(blocks):
            ice_block(p, cx, cz, sx, sz, top, seed * 19 + n, figures, lump=True)
            for k in range(4):
                a = rng.uniform(0, 6.28)
                crystal(p.decor, cx + math.cos(a) * sx * 0.62, cz + math.sin(a) * sz * 0.62, -0.1,
                        rng.uniform(0.4, 1.1), 0.22, (math.cos(a) * 0.35, math.sin(a) * 0.35), seed + n * 7 + k)
        return 0.12 * f.noise(seed, 5.0, 2) * f.window(2.0)
    return build


# ---------------------------------------------------------------------------------------------------------
# Structures of the ancients, stopped
# ---------------------------------------------------------------------------------------------------------

def frozen_walls(seed, layout):
    base = lb.make_walls(seed, layout)

    def build(f, p):
        h = base(f, p)
        for n, (axis, c, lo, hi, thick, _) in enumerate(layout):
            y = 1.55
            if axis == "x":
                icicles(p.decor, (lo, y, c + thick / 2), (hi, y, c + thick / 2), int((hi - lo) * 1.6), 0.9, seed + n)
            else:
                icicles(p.decor, (c + thick / 2, y, lo), (c + thick / 2, y, hi), int((hi - lo) * 1.6), 0.9, seed + n)
        return h
    return build


def ring_stones(seed):
    """A ring of standing stones round a block of ice; one stone has fallen."""
    def build(f, p):
        rng = p.rng
        for k in range(9):
            a = k * 2 * math.pi / 9 + 0.2
            x, z = 7.2 * math.cos(a), 7.2 * math.sin(a)
            if k == 3:
                p.structure_pad(x * 0.82, z * 0.82, 1.6, 1.6)
                p.solid_box(x * 0.82, z * 0.82, 2.6, 1.1, -0.05, 0.85, "native_stone", bevel=0.12, worn=True)
                continue
            top = float(rng.uniform(3.6, 5.6))
            p.structure_pad(x, z, 0.8, 0.8)
            p.solid_box(x, z, 1.3, 1.3, -0.05, round(top, 2), "native_stone", bevel=0.1, worn=k % 3 == 0)
            if k % 2:
                crystal(p.decor, x, z, round(top, 2) - 0.2, top + rng.uniform(0.7, 1.6), 0.5, (0.1, 0.1), seed + k)
        ice_block(p, 0.0, 0.0, 2.8, 2.4, 3.6, seed + 40, figures=((0.0, 0.0, 3.2, 1.9),))
        return 0.08 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def arch(seed):
    """A gate of the ancients, its lintel still up and hung with ice."""
    def build(f, p):
        for x in (-4.6, 4.6):
            p.structure_pad(x, 0.0, 1.8, 1.8)
            lb.ribbed_box(p, x, 0.0, 2.6, 2.6, -0.05, 7.5, "native_stone", ribs=1, seams=False)
        lb.box_part(p.aerial, [0.0, 8.4, 0.0, 12.6, 1.8, 3.0], "native_stone", 0.2, p.rng)
        lb.box_part(p.aerial, [-2.2, 9.8, 0.0, 5.0, 1.1, 2.2], "native_stone", 0.15, p.rng, worn=True)
        for z in (-1.45, 1.45):
            icicles(p.decor, (-3.2, 7.5, z), (3.2, 7.5, z), 14, 2.6, seed + int(z > 0))
        rubble_at(p, seed, ((-1.6, 3.6, 1.4, 1.0, 0.7), (2.4, -3.8, 1.8, 1.2, 0.5), (6.8, 4.4, 1.2, 1.2, 0.9)))
        return 0.1 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def rubble_at(p, seed, spots):
    for x, z, sx, sz, sy in spots:
        p.structure_pad(x, z, sx / 2, sz / 2)
        p.solid_box(x, z, sx, sz, -0.05, sy, "native_stone", bevel=0.08, worn=True)


def stairway(seed):
    """A stair that climbs to a floor that is no longer there; on its last slab something stands in the ice."""
    def build(f, p):
        p.structure_pad(0.0, 2.6, 2.6, 6.4)
        top = lb.stairs(p, 0.0, -1.0, (0, 1), 7, 0.9, 3.0)
        p.structure_pad(0.0, -3.6, 3.4, 3.2)
        lb.ribbed_box(p, 0.0, -3.6, 5.2, 5.2, -0.05, top, "native_stone", ribs=2, seams=False)
        p.lookouts.append((0.0, -2.0, top))
        for x in (-3.6, 3.6):
            p.structure_pad(x, -6.4, 0.7, 0.7)
            p.solid_box(x, -6.4, 1.1, 1.1, -0.05, top + 3.2, "native_stone", bevel=0.08, worn=True)
        for x, face in ((-1.5, 1.6), (1.6, 1.3)):
            figure(p.decor, x, -5.2, top, 2.6, face, seed + int(x > 0))
            crystal(p.decor, x, -5.2, top - 0.1, top + 3.4, 0.75, (0.1, -0.2), seed + 3 + int(x > 0))
        icicles(p.decor, (-2.6, top, -1.0), (2.6, top, -1.0), 10, 1.4, seed)
        return 0.06 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def watch(seed):
    """A watch tower, iced over on one side."""
    def build(f, p):
        p.structure_pad(0.0, 0.0, 6.2, 6.2)
        top = lb.stair_tower(p, 0.0, 0.0, 2, 1.5, 11, 1)
        for x, z in ((-4.6, -4.8), (-3.2, -5.4)):
            crystal(p.decor, x * 0.72, z * 0.72, -0.2, top + 2.0 + x * 0.2, 0.9, (1.2, 1.4), seed + int(-z * 3))
        for a, b in (((-1.5, top, -1.55), (1.5, top, -1.55)), ((-1.55, top, -1.5), (-1.55, top, 1.5))):
            icicles(p.decor, a, b, 8, 1.8, seed + int(a[0] + a[2]))
        return 0.0 * f.X
    return build


def hall(seed):
    """A hall whose roof is gone; its columns stand, and in the middle the ice has kept those who were in it."""
    def build(f, p):
        p.structure_pad(0.0, 0.0, 12.0, 10.0)
        for axis, c, lo, hi, heights in (("x", -9.0, -11.0, 11.0, (4.4, 3.2, 0.0, 5.0, 3.6)),
                                         ("x", 9.0, -11.0, 11.0, (1.6, 0.0, 0.0, 2.4, 1.2)),
                                         ("z", -11.0, -9.0, 9.0, (3.6, 4.6, 0.0, 2.6)),
                                         ("z", 11.0, -9.0, 9.0, (2.0, 0.0, 3.4, 4.2))):
            step = (hi - lo) / len(heights)
            for i, top in enumerate(heights):
                if top <= 0.0:
                    continue
                mid = lo + step * (i + 0.5)
                if axis == "x":
                    p.solid_box(mid, c, step - 0.2, 1.1, -0.05, top, "native_stone", bevel=0.08, worn=i % 2 == 0)
                    icicles(p.decor, (mid - step / 2 + 0.3, top - 0.1, c + 0.56), (mid + step / 2 - 0.3, top - 0.1, c + 0.56), 5, 1.2, seed + i)
                else:
                    p.solid_box(c, mid, 1.1, step - 0.2, -0.05, top, "native_stone", bevel=0.08, worn=i % 2 == 1)
                    icicles(p.decor, (c + 0.56, top - 0.1, mid - step / 2 + 0.3), (c + 0.56, top - 0.1, mid + step / 2 - 0.3), 5, 1.2, seed + i + 9)
        for x in (-6.0, 6.0):
            for z in (-4.5, 3.5):
                p.solid_box(x, z, 1.2, 1.2, -0.05, 5.4 if x * z > 0 else 3.0, "native_stone", bevel=0.1, worn=x * z <= 0)
        ice_block(p, 0.0, -2.0, 5.4, 3.4, 3.9, seed + 60,
                  figures=((-1.5, 0.2, 3.2, 1.5), (0.1, -0.5, 3.6, 1.6), (1.6, 0.4, 2.7, 1.9)), cuts=7)
        return 0.0 * f.X
    return build


def obelisk(seed):
    """A needle of the ancients with the ice grown up one side of it."""
    def build(f, p):
        p.structure_pad(0.0, 0.0, 2.2, 2.2)
        p.solid_box(0.0, 0.0, 3.2, 3.2, -0.05, 1.0, "native_stone", bevel=0.14)
        p.solid_box(0.0, 0.0, 2.0, 2.0, 0.9, 6.0, "native_stone", bevel=0.1)
        lb.frustum(p.aerial, 0.0, 0.0, 5.9, 12.5, 1.3, 0.55, 4, "native_stone", rot=math.pi / 4)
        lb.frustum(p.aerial, 0.0, 0.0, 9.4, 9.6, 0.95, 0.93, 4, "native_glow", rot=math.pi / 4)
        crystal(p.decor, -1.3, -0.4, -0.2, 8.5, 0.9, (0.9, 0.2), seed)
        crystal(p.decor, -0.9, 1.1, -0.2, 5.0, 0.7, (0.4, -0.5), seed + 1)
        return 0.15 * f.noise(seed, 6.0, 2) * f.window(2.0)
    return build


def gate_mega(seed):
    """A gate as tall as a hill, stopped while it fell: blocks of its crown hang in the air, held by the ice."""
    def build(f, p):
        rng = p.rng
        for x in (-11.0, 11.0):
            p.structure_pad(x, 0.0, 4.6, 4.6)
            lb.ribbed_box(p, x, 0.0, 7.6, 7.6, -0.05, 9.0, "native_stone", ribs=2)
            lb.sq_frustum(p.aerial, x, 0.0, 9.0, 26.0 if x < 0 else 21.0, 3.2, 2.5, "native_stone", rng=rng)
        lb.box_part(p.aerial, [-6.4, 27.4, 0.0, 14.0, 3.4, 5.6], "native_stone", 0.4, rng)
        lb.box_part(p.aerial, [-10.0, 30.2, 0.0, 5.0, 2.4, 4.0], "native_stone", 0.3, rng, worn=True)
        for n, (x, y, z, sx, sy, sz) in enumerate(((3.0, 21.5, 0.8, 4.6, 3.0, 5.0), (7.2, 16.0, -0.6, 3.6, 2.4, 4.0),
                                                   (2.2, 11.5, 1.6, 2.6, 2.0, 2.8), (5.0, 7.6, -1.8, 1.8, 1.6, 2.0))):
            lb.box_part(p.aerial, [x, y, z, sx, sy, sz], "native_stone", 0.2, rng, worn=True)
            icicles(p.decor, (x - sx / 2, y - sy / 2, z), (x + sx / 2, y - sy / 2, z), 6, 3.0, seed + n)
        # the ice that caught them, standing on the ground under the fall
        for n, (x, z, r, height, lx) in enumerate(((2.6, 0.9, 1.5, 21.0, 0.2), (6.6, -0.8, 1.2, 15.5, 0.5), (3.6, -3.4, 0.9, 8.0, -0.6))):
            spike(p, x, z, r, 2.6, height, seed + 30 + n, (lx, 0.0))
        for z in (-2.8, 2.8):
            icicles(p.decor, (-13.0, 25.7, z), (0.4, 25.7, z), 20, 5.0, seed + int(z > 0) + 50)
        rubble_at(p, seed, ((-4.0, 9.0, 3.0, 2.2, 1.4), (6.0, 10.0, 2.2, 2.4, 1.0), (1.0, -11.0, 4.0, 2.0, 1.8),
                            (-3.0, -8.0, 1.6, 1.6, 0.9), (13.0, -12.0, 2.4, 2.4, 1.2)))
        return 0.1 * f.noise(seed, 8.0, 2) * f.window(3.0)
    return build


def wave_mega(seed):
    """A wave that stopped as it broke over a wall of the ancients."""
    def build(f, p):
        rng = p.rng
        p.structure_pad(0.0, -4.0, 17.0, 5.0)
        steps = 13
        for i in range(steps):
            x = -15.6 + 2.6 * i
            swell = math.sin(math.pi * (i + 0.7) / (steps + 0.4)) ** 0.7
            top = 4.0 + 10.0 * swell + rng.uniform(-0.8, 0.8)
            zf = -7.0 + rng.uniform(-0.5, 0.5)
            p.solid_box(x, zf, 2.6, 3.4, -0.05, 2.4, "ice", collide=True)
            path = [(x, 2.0, zf), (x, top * 0.62, zf + 0.6), (x, top * 0.92, zf + 2.6),
                    (x, top, zf + 5.2 * swell + 1.0), (x, top * 0.86, zf + 7.6 * swell + 1.4)]
            thick = [1.7, 1.55, 1.2, 0.8, 0.12]
            lb.sweep(p.aerial, path, thick, 6, "ice", rng=rng)
            icicles(p.decor, (x - 1.2, path[-1][1], path[-1][2]), (x + 1.2, path[-1][1], path[-1][2]), 4, 3.4 * swell, seed + i)
        for x, top in ((-9.0, 4.2), (-3.4, 2.6), (4.0, 3.6), (10.0, 1.8)):
            p.structure_pad(x, 4.5, 2.6, 0.8)
            p.solid_box(x, 4.5, 4.4, 1.2, -0.05, top, "native_stone", bevel=0.1, worn=True)
        figure(p.decor, -5.8, -5.0, 2.4, 3.4, 1.6, seed)
        figure(p.decor, 6.4, -5.2, 2.4, 3.0, 1.4, seed + 1)
        return 0.0 * f.X
    return build


def spire(seed, towers, shards, rock=()):
    """Black needles of rock sheathed in ice: towers as for make_monoliths, shards (x, z, height, r, lx, lz)."""
    base = lb.make_monoliths(seed, towers, rock)

    def build(f, p):
        h = base(f, p)
        for n, (x, z, height, r, lx, lz) in enumerate(shards):
            spike(p, x, z, r, 2.4, height, seed * 23 + n, (lx, lz))
        return h
    return build


# ---------------------------------------------------------------------------------------------------------
# The catalogue
# ---------------------------------------------------------------------------------------------------------

def catalogue():
    add = lb.add

    def piece(pid, size, weight, tags, build, level=None):
        add("fr_" + pid, size, weight, tags, build, level)

    # --- snow and drifts ---
    # A block of bare snow still has a shape of its own: hummocks, scoops the wind has dug, its ruts, drifts. Shape
    # only: the planet lays its dunes over these, and anything set down on them would be left in the air.
    piece("flat_1x1_a", (1, 1), 9.0, ["terrain"], lb.relief(3101, 6, 0.9, 1.7, 0.15, 0.3, noise=0.04, margin=1.0))
    piece("flat_1x1_b", (1, 1), 8.0, ["terrain"], lb.relief(3102, 2, 2.2, 3.0, -0.45, -0.3, noise=0.04, margin=0.5))
    piece("flat_1x1_c", (1, 1), 7.0, ["terrain"], lb.gentle(3103, 0.2, 2.4, 2, 1.5, 4.5, 30))
    piece("drift_1x1_a", (1, 1), 4.0, ["terrain"], lb.gentle(3111, 0.5, 5.5, 3, 2.0, 2.8, 25))
    piece("drift_1x1_b", (1, 1), 4.0, ["terrain"], lb.relief(3112, 3, 1.8, 2.8, 0.3, 0.45, noise=0.06, margin=0.8))
    piece("drift_1x1_c", (1, 1), 4.0, ["terrain"], lb.gentle(3113, 0.4, 3.2, 2, 1.8, 4.0, 12))
    piece("drift_2x2_a", (2, 2), 2.5, ["terrain"], lb.gentle(3121, 0.6, 9.0, 3, 2.5, 2.8, 30))
    piece("field_3x3_a", (3, 3), 0.6, ["terrain"], lb.gentle(3122, 0.55, 11.0, 3, 3.0, 2.4, 120))

    # --- black rock and ice ---
    piece("rock_1x1_a", (1, 1), 0.3, ["rocks"], rocks(3131, ((-1.4, 1.0, 4.0, 2.4, 1.3), (1.9, -1.9, 2.2, 1.6, 0.7))))
    piece("rock_1x1_b", (1, 1), 0.3, ["rocks"],
          rocks(3132, ((0.6, -0.4, 3.0, 4.2, 1.35), (-2.6, -2.4, 1.4, 1.4, 0.55)), shards=((-2.2, 2.4, 4.2, 0.6, -0.5, 0.6),)))
    piece("rock_2x2_a", (2, 2), 0.2, ["rocks"],
          rocks(3133, ((-3.0, -2.0, 5.6, 4.2, 2.5), (1.0, -2.0, 2.0, 2.6, 1.2), (2.8, 3.0, 3.6, 4.0, 1.3), (4.4, -4.4, 2.2, 1.8, 0.8)),
                shards=((-0.2, 1.4, 6.5, 0.9, 0.8, 0.9), (1.2, 0.2, 3.8, 0.6, 1.0, -0.2))))
    piece("spikes_1x1_a", (1, 1), 0.3, ["rocks"],
          spikes(3141, ((-1.6, -0.8, 0.8, 2.0, 5.4, -0.9, -0.3), (0.8, 0.6, 0.65, 1.4, 3.6, 0.6, 0.4), (-0.4, 2.2, 0.5, 0.9, 2.4, -0.2, 0.7))))
    piece("spikes_1x1_b", (1, 1), 0.25, ["rocks"],
          spikes(3142, ((1.2, -1.4, 0.9, 2.4, 7.0, 1.2, -0.5), (-1.8, 1.2, 0.7, 1.6, 4.0, -0.7, 0.5))))
    piece("spikes_2x2_a", (2, 2), 0.12, ["rocks"],
          spikes(3143, ((-3.2, -3.0, 1.3, 2.8, 10.5, -1.6, -1.0), (-0.6, -1.4, 0.9, 2.2, 6.0, -0.3, -1.2), (2.4, 1.0, 1.1, 2.6, 8.0, 1.4, 0.4),
                        (3.8, 4.2, 0.7, 1.2, 3.4, 0.7, 0.9), (-4.4, 3.4, 0.6, 0.9, 2.6, -0.8, 0.5)), 0.35))
    piece("floe_1x1_a", (1, 1), 0.14, ["rocks"], floes(3151, ((-1.6, -1.2, 3.6, 3.0, 0.5), (1.4, 1.4, 3.0, 3.2, 1.0), (2.2, -2.4, 2.0, 1.8, 1.5))))
    piece("floe_1x1_b", (1, 1), 0.12, ["rocks"], floes(3152, ((0.0, 0.2, 4.6, 2.6, 0.5), (-2.4, -2.6, 2.2, 2.0, 1.2))))

    # --- what the ice has kept ---
    piece("held_1x1_a", (1, 1), 0.09, ["rocks"], held(3161, ((0.0, 0.0, 2.2, 2.0, 3.6, ((0.0, 0.0, 3.0, 1.6),)),)))
    piece("held_1x1_b", (1, 1), 0.07, ["rocks"],
          held(3162, ((-1.4, 0.8, 1.9, 1.8, 3.2, ((0.0, 0.0, 2.6, 0.4),)), (1.8, -1.6, 1.6, 1.6, 2.4, ((0.0, 0.0, 1.9, 2.8),)))))
    piece("held_2x2_a", (2, 2), 0.08, ["rocks"],
          held(3163, ((-3.6, -1.0, 2.2, 2.2, 4.0, ((0.0, 0.0, 3.3, 1.2),)), (0.4, 1.8, 3.8, 2.4, 3.8, ((-0.9, 0.0, 3.1, 1.6), (0.9, 0.2, 2.6, 1.5))),
                      (4.0, -2.8, 2.0, 2.0, 3.0, ((0.0, 0.0, 2.4, 2.2),)), (1.2, -5.0, 1.6, 1.6, 2.2, ((0.0, 0.0, 1.7, 1.8),)))))

    # --- the ancients, stopped ---
    piece("walls_1x1_a", (1, 1), 0.9, ["structure"],
          frozen_walls(3201, [("x", -2.4, -3.4, 3.0, 1.0, 4), ("z", -2.8, -1.6, 3.4, 1.0, 3)]))
    piece("walls_1x1_b", (1, 1), 0.9, ["structure"],
          frozen_walls(3202, [("z", 2.4, -3.5, 3.4, 1.0, 4), ("x", 2.6, -3.0, 1.4, 1.0, 3)]))
    piece("ring_2x2_a", (2, 2), 0.8, ["structure"], ring_stones(3203))
    piece("arch_2x2_a", (2, 2), 0.8, ["structure"], arch(3204))
    piece("stairs_2x2_a", (2, 2), 0.7, ["structure"], stairway(3205))
    piece("watch_2x2_a", (2, 2), 0.9, ["structure"], watch(3206))
    piece("hall_3x3_a", (3, 3), 0.6, ["structure"], hall(3207))
    piece("obelisk_1x1_a", (1, 1), 0.7, ["structure"], obelisk(3208))

    # --- the great things ---
    piece("mega_gate_4x4_a", (4, 4), 0.4, ["structure", "mega"], gate_mega(3301))
    piece("mega_wave_4x4_a", (4, 4), 0.4, ["structure", "mega"], wave_mega(3302))
    piece("spire_2x2_a", (2, 2), 0.5, ["terrain", "rocks"],
          spire(3401, [(0.6, -0.8, 3.6, 3.2, 28.0, 2.0, 1.0)], ((-4.6, 3.4, 9.0, 1.3, -1.2, 1.0), (4.8, 4.4, 5.0, 0.8, 0.8, 0.8)),
                ((-5.4, -5.2, 2.4, 2.0, 1.2),)))
    piece("spire_3x3_a", (3, 3), 0.4, ["terrain", "rocks"],
          spire(3402, [(-5.0, -3.6, 4.4, 4.0, 38.0, -3.0, 1.5), (5.6, 3.4, 3.0, 2.8, 22.0, 2.0, 1.0), (-1.6, 8.2, 2.0, 2.0, 12.0, 0.4, 1.4)],
                ((2.4, -7.4, 14.0, 1.8, 2.4, -1.6), (-10.0, 5.0, 7.0, 1.1, -1.4, 0.4), (10.2, -4.4, 5.0, 0.9, 1.0, -0.6)),
                ((8.6, 9.0, 2.6, 2.4, 1.3),)))

    # --- the land, the scenes and what is seen from afar ---
    import frozen_land  # noqa: PLC0415 (it builds on this module)
    frozen_land.add_to(piece)


# ---------------------------------------------------------------------------------------------------------
# Scatter: splinters of ice, lumps of snow, black stones, frozen grass
# ---------------------------------------------------------------------------------------------------------

def splinters(seed, count, hmax, colour):
    """Shards of ice broken off short. The scatter is lit as the ground is, every face alike, so what tells one face
    from another is painted into its corners."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    sun = np.array((-0.55, 0.65, -0.52))
    for n in range(count):
        a, r = rng.uniform(0, 6.28), 0.0 if n == 0 else rng.uniform(0.06, 0.2)
        x, z = r * math.cos(a), r * math.sin(a)
        h = rng.uniform(0.4, 1.0) * hmax * (1.0 if n == 0 else 0.7)
        w = h * 0.17
        lean = np.array((math.cos(a) * h * 0.4, 0.0, math.sin(a) * h * 0.4))
        turn = rng.uniform(0, 6.28)
        wide = [rng.uniform(0.6, 1.2) for _ in range(4)]
        foot, shoulder = [], []
        for k in range(4):
            u = np.array((math.cos(turn + k * math.pi / 2), 0.0, math.sin(turn + k * math.pi / 2))) * wide[k]
            foot.append(np.array((x, 0.0, z)) + u * w)
            shoulder.append(np.array((x, h * rng.uniform(0.5, 0.72), z)) + u * w * 0.75 + lean * 0.6)
        tip = np.array((x, h, z)) + lean

        def face(points, shades, centre=np.array((x, h * 0.4, z))):
            normal = np.cross(points[1] - points[0], points[2] - points[0])
            normal /= max(np.linalg.norm(normal), 1e-6)
            if np.dot(normal, points[0] - centre) < 0.0:
                normal = -normal
            lit = 0.45 + 0.85 * max(float(np.dot(normal, sun)), 0.0)
            ids = [m.vert(tuple(q), tuple(min(c * lit * t, 1.0) for c in colour)) for q, t in zip(points, shades)]
            m.tri(ids[0], ids[1], ids[2], "scatter", 1.0, tuple(centre))

        for k in range(4):
            nxt = (k + 1) % 4
            face((foot[k], foot[nxt], shoulder[nxt]), (0.5, 0.5, 1.0))
            face((foot[k], shoulder[nxt], shoulder[k]), (0.5, 1.0, 1.0))
            face((shoulder[k], shoulder[nxt], tip), (1.0, 1.0, 1.5))
    return m


def lumps(seed, count):
    return lb.pebbles(seed, count, 0.08, 0.2, (0.34, 0.42, 0.6), 0.3)


def frozen_tuft(seed, count=9, hmax=0.3):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        ang, r = rng.uniform(0, 2 * math.pi), 0.1 * math.sqrt(rng.uniform())
        lb.thin_blade(m, (r * math.cos(ang), 0.0, r * math.sin(ang)), rng.uniform(hmax * 0.4, hmax), 0.016, rng.uniform(0, 6.28),
                      rng.uniform(0.2, 0.7), "scatter", (0.04, 0.05, 0.07), (0.34, 0.45, 0.66))
    return m


SCATTER = {
    "flower": [
        ("rime_tuft_a", lambda: frozen_tuft(61)),
        ("rime_tuft_b", lambda: frozen_tuft(62, 6, 0.22)),
        ("splinter_small", lambda: splinters(63, 4, 0.26, (0.22, 0.4, 0.66))),
        ("rime_tuft_c", lambda: frozen_tuft(64, 12, 0.36)),
    ],
    "bush": [
        ("splinters_a", lambda: splinters(71, 5, 0.6, (0.13, 0.26, 0.47))),
        ("splinters_b", lambda: splinters(72, 3, 0.85, (0.1, 0.21, 0.4))),
        ("frozen_thorn", lambda: lb.shrub(73, 14, 0.7, 0.4, 1, (0.1, 0.13, 0.2), (0.3, 0.4, 0.6), bark=(0.02, 0.024, 0.035),
                                          leaf_size=(0.02, 0.05), dead=0.9)),
    ],
    "pebble": [
        ("black_stones_a", lambda: lb.pebbles(81, 3, 0.05, 0.11, (0.025, 0.028, 0.04))),
        ("black_stones_b", lambda: lb.pebbles(82, 2, 0.08, 0.15, (0.035, 0.04, 0.055))),
        ("snow_lumps", lambda: lumps(83, 4)),
    ],
    "debris": [
        ("ice_chips", lambda: splinters(91, 7, 0.16, (0.3, 0.5, 0.78))),
        ("snow_heap", lambda: lumps(92, 4)),
        ("black_shard", lambda: splinters(93, 2, 0.45, (0.03, 0.035, 0.05))),
    ],
}


# ---------------------------------------------------------------------------------------------------------
# Far scenery: black ranges, walls of glacier, a wave that never fell, a tower in the ice
# ---------------------------------------------------------------------------------------------------------

def vista_glacier(seed, length, height):
    """A wall of ice cliffs, snow on its head."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    x = -length / 2
    while x < length / 2:
        w = rng.uniform(length * 0.035, length * 0.08)
        h = height * rng.uniform(0.6, 1.0) * min(1.0, 0.4 + 2.0 * (1.0 - abs(x) / (length / 2)))
        z = rng.uniform(-0.04, 0.04) * length
        d = w * rng.uniform(0.7, 1.3)

        def ring(y, k, shift, w=w, d=d, x=x, z=z):
            return [(x + shift - w * k, y, z - d * k), (x + shift + w * k, y, z - d * k * 0.7),
                    (x + shift + w * k * 0.8, y, z + d * k), (x + shift - w * k * 0.9, y, z + d * k)]

        lean = rng.uniform(-0.2, 0.2) * w
        lb.add_solid(m, lb.prism([ring(0.0, 1.0, 0.0), ring(h * 0.9, 0.78, lean)], 1.0), "ice_dark", rng, rng.uniform(0.8, 1.3))
        lb.add_solid(m, lb.prism([ring(h * 0.9, 0.8, lean), ring(h, 0.5, lean)], 1.0), "snow", rng, 1.0)
        x += w * 1.6
    return m


def vista_wave(seed, width, height):
    """A wave as high as a mountain, curled and never fallen."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    steps = 15
    for i in range(steps):
        x = -width / 2 + width * (i + 0.5) / steps
        swell = math.sin(math.pi * (i + 0.6) / (steps + 0.2)) ** 0.8
        top = height * swell * rng.uniform(0.9, 1.05)
        # Each tongue of it stands a little before or behind the next: two faces of two colours in one place flicker.
        back = height * 0.05 * (i % 2)
        path = [(x, 0.0, -height * 0.35 - back), (x, top * 0.55, -height * 0.18 - back), (x, top * 0.9, height * 0.05 - back),
                (x, top, height * 0.32 * swell - back), (x, top * 0.82, height * 0.52 * swell - back)]
        r = width / steps
        lb.sweep(m, path, [r * 1.15, r * 0.9, r * 0.72, r * 0.45, r * 0.05], 6, "ice_dark", rng=rng)
    m.v = [(x, max(y, 0.0), z) for x, y, z in m.v]  # its foot stands on the ground, not under it
    return m


def vista_needles(seed, count, spread, hmin, hmax):
    """A stand of black needles."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        x = (n - (count - 1) / 2) * spread + rng.uniform(-0.3, 0.3) * spread
        z = rng.uniform(-0.6, 0.6) * spread
        h = rng.uniform(hmin, hmax) * (1.0 if n == count // 2 else 0.65)
        half = h * rng.uniform(0.06, 0.11)
        lb.rock_mass(m, x, z, 0.0, h, half, half * rng.uniform(0.7, 1.2), half * 0.14, half * 0.12, seed * 10 + n, "rock",
                     lean=(rng.uniform(-0.1, 0.1) * h * 0.3, rng.uniform(-0.08, 0.08) * h * 0.3), columns=4)
    return m


def vista_tower():
    """One of the ancients' towers, held in ice up to its middle."""
    m = lb.Mesh()
    H, W = 860.0, 44.0
    for i, (y0, y1, h0, h1) in enumerate(((0, 420, 1.3, 0.92), (350, 660, 0.82, 0.55), (610, H, 0.45, 0.18))):
        lb.shards(m, 0, 0, y0, y1, h0 * W, h1 * W, 240 + i, rot=i * math.pi / 4, glow=False)
    m.mat = ["native_stone"] * len(m.mat)
    rng = np.random.RandomState(17)
    for k in range(7):
        a = k * 2 * math.pi / 7 + 0.3
        h = rng.uniform(140.0, 380.0)
        crystal(m, 1.5 * W * math.cos(a), 1.5 * W * math.sin(a), 0.0, h, W * rng.uniform(0.6, 1.0),
                (-math.cos(a) * W, -math.sin(a) * W), 300 + k, "ice_far")
    return m


VISTA = [
    ("tower_held", vista_tower, {"min_distance": 1100, "max_distance": 2600, "count": [1, 1]}),
    ("wave_great", lambda: vista_wave(51, 1100.0, 430.0), {"min_distance": 1100, "max_distance": 2400, "count": [1, 1]}),
    ("glacier_a", lambda: vista_glacier(52, 1700.0, 190.0), {"min_distance": 800, "max_distance": 2000, "count": [1, 2]}),
    ("glacier_b", lambda: vista_glacier(53, 900.0, 130.0), {"min_distance": 640, "max_distance": 1300, "count": [1, 2]}),
    ("needles_a", lambda: vista_needles(54, 5, 120.0, 160.0, 420.0), {"min_distance": 700, "max_distance": 2200, "count": [1, 2]}),
    ("range_black", lambda: lb.vista_mountains(55, 3200.0, 420.0, 520.0), {"min_distance": 2000, "max_distance": 4200, "count": [2, 3]}),
]


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", DEFAULT_OUT]
    lb.MATERIALS.update(MATERIALS)
    lb.MATERIALS.update(tk.MATERIALS)
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = frost_weather
    lb.build_piece = build_frozen
    lb.piece_json = floors_json
    lb.SCATTER = SCATTER
    import frozen_land  # noqa: PLC0415
    lb.VISTA = VISTA + frozen_land.VISTA
    lb.main()


if __name__ == "__main__":
    main()
