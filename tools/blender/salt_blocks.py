"""Builds the pieces, the scatter models and the far scenery of the Salt Waste: the floor of a sea that is not coming
back, the backbones of enormous things on it and the ancients' works standing out of the salt to the waist.

Run without a window (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/salt_blocks.py -- --out mods/core/level/salt_waste

It takes the options of level_blocks.py, and it is level_blocks.py that validates and exports: this file only
brings its own catalogue. The contract is docs/level-blocks.md.

The planet's generator (mods/core/salt_plan.gd) places the pieces
by their tags, so every piece has a tag of its own kind (salt_...).

The great carved things (the colossus, the head, the hand, the skull) are sculpted with stone.py and hung on the
piece over a plain core; salt_cover.py then boxes whatever of the carving stands on the ground beyond the core.
"""

import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_blocks as lb  # noqa: E402
import salt_cover  # noqa: E402
import salt_land  # noqa: E402
import salt_scenes  # noqa: E402
import stone as st  # noqa: E402

DEFAULT_OUT = "mods/core/level/salt_waste"


# ---------------------------------------------------------------------------------------------------------
# What the salt does to things (in place of level_blocks.weather: no moss, a pale foot, bands in the rock)
# ---------------------------------------------------------------------------------------------------------

def facing_down(m):
    """Per vertex, 0 to 1: how much the faces round it look at the ground."""
    pos = np.array(m.v, float)
    normal = np.zeros_like(pos)
    for face in m.f:
        a, b, c = (pos[i] for i in face[:3])
        n = np.cross(b - a, c - a)
        for i in face:
            normal[i] += n
    length = np.maximum(np.linalg.norm(normal, axis=1), 1e-9)
    return np.clip((-normal[:, 1] / length - 0.15) / 0.65, 0.0, 1.0)


def salt_weather(m, ground, seed, moss=0.5):
    """Colour in the vertex colours, which the game multiplies into the materials' textures (values up to 1)."""
    if m.empty():
        return
    xs = np.array([v[0] for v in m.v])
    ys = np.array([v[1] for v in m.v])
    zs = np.array([v[2] for v in m.v])
    broad = lb.value_noise(seed, xs, zs, 5.0) * 0.5 + lb.value_noise(seed + 1, xs + ys * 0.7, zs - ys, 1.7) * 0.5
    fine = lb.value_noise(seed + 2, xs * 1.3 + ys, zs * 1.3, 0.55)
    band = lb.value_noise(seed + 3, ys * 9.0, xs * 0.15 + zs * 0.15, 4.0)
    kinds = [set() for _ in m.v]
    for face, mat in zip(m.f, m.mat):
        for v in face:
            kinds[v].add(mat)
    down = facing_down(m)
    for i, (x, y, z) in enumerate(m.v):
        rel = y - ground(x, z) + 0.15 * float(fine[i])
        # 1 at the salt, fading out over the first metre: whatever stands here has drunk it up.
        near = math.exp(-max(rel, 0.0) / 0.55)
        k = 0.8 + 0.12 * float(broad[i]) + 0.06 * float(fine[i])
        if "rock" in kinds[i]:
            # Old beds of salt and silt, one over another.
            k = 0.82 + 0.16 * float(band[i]) + 0.05 * float(fine[i])
        r, g, b = (c * k for c in m.col[i])
        lift = 0.34 * near
        r, g, b = r * (1 - lift) + lift, g * (1 - lift) + lift * 0.99, b * (1 - lift) + lift * 0.97
        if "bone" in kinds[i]:
            # Years of sun and brine: what was tan is nearly as pale as the floor, cold in it.
            r, g, b = r * 0.35 + 0.65 * 0.62, g * 0.35 + 0.65 * 0.625, b * 0.35 + 0.65 * 0.63
            stain = max(float(broad[i]), 0.0) * 0.22
            r, g, b = r * (1 - stain * 0.5), g * (1 - stain * 0.75), b * (1 - stain)
        # What looks at the floor stands in its own shade, warm with what the salt throws back up.
        under = float(down[i]) * (1.0 - near)
        r, g, b = r * (1 - 0.34 * under), g * (1 - 0.39 * under), b * (1 - 0.44 * under)
        m.col[i] = (min(max(r, 0.0), 1.0), min(max(g, 0.0), 1.0), min(max(b, 0.0), 1.0))


# ---------------------------------------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------------------------------------

def core(p, cx, cz, sx, sz, y0, y1, mat, inset=0.12, tint=1.0):
    """A solid block with cut corners, narrowing a little to its top: a collision box and the mesh in it."""
    box = [round(v, 3) for v in (cx, (y0 + y1) / 2, cz, sx, y1 - y0, sz)]
    p.boxes.append(box)
    own = lb.look_rng(cx, cz, y1, sx, sz)
    e = min(sx, sz) * inset * 0.5
    cut = min(sx, sz) * 0.22
    x0, x1, z0, z1 = cx - sx / 2, cx + sx / 2, cz - sz / 2, cz + sz / 2
    rings = [lb.cut_rect(x0, x1, z0, z1, cut, y0), lb.cut_rect(x0 + e, x1 - e, z0 + e, z1 - e, cut, y1)]
    lb.loft(p.solid, rings, mat, own, tint)
    return box


def chunk(m, cx, cy, cz, sx, sy, sz, yaw, seed, mat="rock", tilt=0.0, chips=2, tint=1.0):
    """A broken block lying as it likes (no collision): a box turned and tipped, its corners knocked off."""
    own = np.random.RandomState(seed)
    ca, sa = math.cos(yaw), math.sin(yaw)

    def at(u, v, w):
        y = v * math.cos(tilt) - w * math.sin(tilt)
        d = v * math.sin(tilt) + w * math.cos(tilt)
        return (cx + u * ca - d * sa, cy + y, cz + u * sa + d * ca)

    rings = [[at(u, v, w) for u, w in ((-sx / 2, -sz / 2), (sx / 2, -sz / 2), (sx / 2, sz / 2), (-sx / 2, sz / 2))]
             for v in (-sy / 2, sy / 2)]
    faces = lb.chip(lb.prism(rings), own, min(sx, sy, sz) * 0.45, chips)
    lb.add_solid(m, faces, mat, own, tint * own.uniform(0.9, 1.06))


def drift(m, cx, cz, rx, rz, height, seed, yaw=0.0, sides=11):
    """A low bank of salt that has grown round the foot of something (no collision)."""
    own = np.random.RandomState(seed)
    wobble = own.uniform(0.72, 1.18, sides)
    ca, sa = math.cos(yaw), math.sin(yaw)

    def ring(y, k):
        out = []
        for i in range(sides):
            a = 2 * math.pi * i / sides
            u, w = rx * k * wobble[i] * math.cos(a), rz * k * wobble[i] * math.sin(a)
            out.append((cx + u * ca - w * sa, y, cz + u * sa + w * ca))
        return out

    lb.loft(m, [ring(-0.05, 1.0), ring(height * 0.55, 0.78), ring(height, 0.42)], "rock", own, 1.12, bottom=False, top=1.1)


def plates_of_crust(p, spots, seed):
    """Slabs of the crust pushed up on edge where the salt has grown against itself (no collision): a broken outline,
    a thickness that varies, split in two by a crack, the side that looks down dim, salt grown along the top."""
    own = np.random.RandomState(seed)
    for n, (x, z, length, high, yaw) in enumerate(spots):
        lean = own.uniform(0.5, 1.0) * (1 if n % 2 else -1)
        along = np.array((math.cos(yaw), 0.0, math.sin(yaw)))
        side = np.array((-math.sin(yaw), 0.0, math.cos(yaw)))
        up = side * math.sin(lean) + np.array((0.0, math.cos(lean), 0.0))
        thick = side * math.cos(lean) - np.array((0.0, math.sin(lean), 0.0))
        base = np.array((x, -0.12, z))
        split = own.uniform(-0.15, 0.25) * length
        steps = max(int(length / 0.34), 6)
        for u0, u1 in ((-length / 2, split - 0.05), (split + 0.05, length / 2)):
            columns = []
            count = max(int(steps * (u1 - u0) / length), 3)
            for k in range(count + 1):
                u = u0 + (u1 - u0) * k / count + own.uniform(-0.06, 0.06)
                edge = max(1.0 - (2.0 * u / length) ** 2, 0.0) ** 0.35
                top = high * 1.25 * (0.3 + 0.7 * edge) * own.uniform(0.68, 1.12)
                t = own.uniform(0.13, 0.3)
                column = []
                for v, part in ((-0.1, 1.15), (top * 0.55, 1.0), (top, 0.5)):
                    at = base + along * (u + own.uniform(-0.05, 0.05)) + up * v
                    column.append((at + thick * t * part * 0.5, at - thick * t * part * 0.5))
                columns.append(column)
            # The face that looks down is in its own shade.
            tones = (0.62, 1.12) if lean > 0 else (1.12, 0.62)
            ids = [[[p.aerial.vert(pt, (tones[f],) * 3) for f, pt in enumerate(row)] for row in column] for column in columns]
            middle = sum(pt for column in columns for row in column for pt in row) / (len(columns) * 6)
            for k in range(len(columns) - 1):
                a, b = ids[k], ids[k + 1]
                for row in range(2):
                    for f in (0, 1):
                        p.aerial.quad(a[row][f], b[row][f], b[row + 1][f], a[row + 1][f], "rock", 1.0, middle)
                for row in (0, 2):
                    p.aerial.quad(a[row][0], b[row][0], b[row][1], a[row][1], "rock", 1.0, middle)
            for end in (0, -1):
                a = ids[end]
                for row in range(2):
                    p.aerial.quad(a[row][0], a[row + 1][0], a[row + 1][1], a[row][1], "rock", 1.0, middle)
            for k in range(1, len(columns), 2):
                at = (columns[k][2][0] + columns[k][2][1]) / 2
                size = own.uniform(0.14, 0.34)
                chunk(p.aerial, at[0], at[1] - size * 0.15, at[2], size * 1.3, size * 0.6, size, own.uniform(0, 3.1),
                      seed * 97 + n * 13 + k, "rock", tilt=own.uniform(-0.5, 0.5), chips=2, tint=1.18)


def sculpted(m, block, faces, mat, tone=1.0, at=(0.0, 0.0, 0.0), yaw=0.0, salt=0.0):
    """What was carved in a stone.Block, as triangles of the piece: its worn edges pale, its hollows dark. The Block
    is in Blender's space (z up, its front +y), the piece in Godot's."""
    obj = block.carve(faces)
    mesh = obj.data
    edge = np.empty(len(mesh.vertices), np.float32)
    hollow = np.empty(len(mesh.vertices), np.float32)
    mesh.attributes["edge"].data.foreach_get("value", edge)
    mesh.attributes["hollow"].data.foreach_get("value", hollow)
    ids = []
    ca, sa = math.cos(yaw), math.sin(yaw)
    for v, e, h in zip(mesh.vertices, edge, hollow):
        k = min(max(tone * (0.84 + 0.2 * float(e) - 0.42 * float(h)), 0.18), 1.0)
        x, y, z = v.co.x, v.co.z, -v.co.y
        # The salt that has crept up from the floor.
        white = salt * math.exp(-max(y, 0.0) / 0.4)
        k = k * (1.0 - white) + white
        ids.append(m.vert((at[0] + x * ca - z * sa, at[1] + y, at[2] + x * sa + z * ca), (k, k, k)))
    for poly in mesh.polygons:
        a, b, c = [ids[i] for i in poly.vertices]
        m.tri(a, b, c, mat)
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(mesh)


def ground_block(low, high, step):
    return st.Block(low, high, step)


def carved_stone(m, x, z, sx, sz, high, seed, yaw=0.0, faces=800, broken=True, flat_side=0, salt=0.55, y=0.0):
    """A dressed stone of the ancients, its edges worn, a band and a few marks cut in it, its top broken. `flat_side`
    (-1 or 1): the face on that side of x keeps a slot for the game's light and no marks."""
    own = np.random.RandomState(seed)
    b = ground_block((-sx / 2 - 0.35, -sz / 2 - 0.35, -0.5), (sx / 2 + 0.35, sz / 2 + 0.35, high + 0.5), 0.055)
    b.melt([st.slab((0.0, 0.0, (high - 0.4) / 2), (sx / 2, sz / 2, (high + 0.4) / 2), soft=0.1)])
    # A plinth at the foot and a lip under the top.
    b.melt([st.slab((0.0, 0.0, 0.12), (sx / 2 + 0.1, sz / 2 + 0.1, 0.22), soft=0.08)], 0.05)
    for level in (high * 0.72, high * 0.72 + 0.22):
        for s in (-1.0, 1.0):
            b.cut([st.slab((0.0, s * sz / 2, level), (sx / 2 + 0.2, 0.07, 0.045), soft=0.02)], 0.02)
            if s != flat_side:
                b.cut([st.slab((s * sx / 2, 0.0, level), (0.07, sz / 2 + 0.2, 0.045), soft=0.02)], 0.02)
    # Marks: short cuts in a column on the faces, as on everything they built.
    for s in (-1.0, 1.0):
        level = high * 0.62
        while level > 0.55:
            wide = own.uniform(0.16, 0.42) * min(sx, sz)
            off = own.uniform(-0.1, 0.1) * sx
            b.cut([st.slab((off, s * sz / 2, level), (wide / 2, 0.06, 0.05), soft=0.01)], 0.015)
            if own.uniform() < 0.5:
                b.cut([st.slab((off + wide / 2, s * sz / 2, level - 0.13), (0.05, 0.06, 0.13), soft=0.01)], 0.015)
            level -= own.uniform(0.3, 0.46)
    if flat_side:
        b.cut([st.slab((flat_side * sx / 2, 0.0, 2.35), (0.11, 0.22, 1.95), soft=0.01)], 0.01)
    if broken:
        cx, cy = own.uniform(-0.4, 0.4) * sx, own.uniform(-0.4, 0.4) * sz
        size = min(sx, sz)
        b.cut([st.rock((cx, cy, high + size * 0.12), (size * 0.62, size * 0.62, size * 0.36), seed + 1)], 0.03)
    b.chisel(int(26 + high * 14), size=0.5, depth=(0.015, 0.05), seed=seed + 2)
    b.chips(int(8 + high * 4), (0.08, 0.24), seed=seed + 3)
    b.d += 0.02 * b.noise(0.35, seed + 4)
    footing(b, -0.3)
    sculpted(m, b, faces, "native_stone", at=(x, y, z), yaw=yaw, salt=salt)


def crusted(p, x, z, rx, rz, seed, count=7):
    """Lumps of salt grown round a foot (no collision)."""
    own = np.random.RandomState(seed)
    for n in range(count):
        a = own.uniform(0.0, 2.0 * math.pi)
        k = own.uniform(0.92, 1.2)
        size = own.uniform(0.18, 0.5)
        chunk(p.aerial, x + math.cos(a) * rx * k, size * 0.18, z + math.sin(a) * rz * k, size * own.uniform(1.0, 1.8),
              size * 0.55, size, own.uniform(0, 3.1), seed * 31 + n, "rock", tilt=own.uniform(-0.3, 0.3), chips=2, tint=1.2)


def footing(b, k=-0.6):
    """Cuts away what would be far under the salt."""
    b.trim(lambda x, y, z: k - z + 0.0 * x + 0.0 * y)
    return b


# ---------------------------------------------------------------------------------------------------------
# The bones
# ---------------------------------------------------------------------------------------------------------

def blade_bone(m, x, z, y0, y1, wide, long, lean, seed):
    """The tall process of a vertebra: a blade narrowing upwards, leaning along the spine, split, its tip broken."""
    own = np.random.RandomState(seed)
    high = y1 - y0
    reach = abs(lean) + long
    b = ground_block((-wide - 0.4, -reach, y0 - 0.9), (wide + 0.4, reach, y1 + 0.6), 0.09)
    steps = 6
    for i in range(steps):
        t0, t1 = i / steps, (i + 1) / steps
        # Blender's y is the other way from the piece's z.
        a = (0.0, -lean * t0 * t0, y0 + high * t0 - 0.35)
        c = (0.0, -lean * t1 * t1, y0 + high * t1)
        mid = tuple((a[k] + c[k]) / 2 for k in range(3))
        slope = math.degrees(math.atan2(c[1] - a[1], c[2] - a[2]))
        half_long = long * 0.5 * (1.0 - 0.45 * (t0 + t1) / 2)
        half_wide = wide * 0.5 * (1.0 - 0.5 * (t0 + t1) / 2)
        length = math.hypot(c[1] - a[1], c[2] - a[2])
        b.melt([st.slab(mid, (half_wide, half_long, length / 2 + 0.12), (-slope, 0, 0), soft=0.22)], 0.2)
        # Its thicker front edge.
        b.melt([st.limb((0.0, a[1] - half_long * 0.82, a[2]), (0.0, c[1] - half_long * 0.82, c[2]), half_wide * 1.25,
                        half_wide * 1.15)], 0.18)
    top = (0.0, -lean, y1)
    for n in range(3):
        b.cut([st.rock((own.uniform(-wide, wide) * 0.5, top[1] + own.uniform(-0.5, 0.5) * long, top[2] + own.uniform(-0.1, 0.4)),
                       (wide * 1.6, long * own.uniform(0.18, 0.32), high * own.uniform(0.07, 0.15)), seed + 5 + n)], 0.02)
    b.crack((0.0, -lean * 0.2, y0 + high * own.uniform(0.35, 0.6)), (0.1, 1.0, own.uniform(0.3, 0.9)), wide=0.07, deep=0.3,
            wander=0.45, seed=seed + 1, size=0.9)
    b.chisel(60, size=0.8, depth=(0.02, 0.08), seed=seed + 2)
    b.chips(26, (0.14, 0.4), seed=seed + 3)
    b.d += 0.035 * b.noise(0.6, seed + 4)
    sculpted(m, b, 900, "bone", tone=1.06, at=(x, 0.0, z))


def vertebra(p, x, z, s=1.0, seed=1, spike=1.0, sides=True):
    """One bone of a backbone that runs along z: a drum, the blade over it, two wings. `spike`: how much of the
    blade is left."""
    own = np.random.RandomState(seed)
    core(p, x, z, 2.6 * s, 2.6 * s, -0.1, 2.4 * s, "bone")
    wide = 5.2 if sides else 2.4
    b = ground_block((-wide * s, -2.6 * s, -0.5), (wide * s, 2.6 * s, 3.9 * s), 0.11)
    b.melt(st.root([(0.0, -1.55 * s, 1.05 * s, 1.95 * s), (0.0, -0.6 * s, 1.05 * s, 1.55 * s),
                    (0.0, 0.6 * s, 1.05 * s, 1.55 * s), (0.0, 1.55 * s, 1.05 * s, 1.95 * s)], 4), 0.4)
    b.melt([st.ball((0.0, 0.0, 2.2 * s), (0.9 * s, 1.2 * s, 0.75 * s))], 0.5)
    # The dished faces of the drum, where it met its neighbours.
    for end in (-1.0, 1.0):
        b.cut([st.ball((0.0, end * 3.0 * s, 1.05 * s), (1.25 * s, 1.4 * s, 1.25 * s))], 0.2)
    if sides:
        for side in (-1.0, 1.0):
            reach = own.uniform(3.6, 4.8)
            b.melt(st.root([(side * 1.3 * s, 0.0, 1.7 * s, 0.7 * s), (side * 2.8 * s, 0.2 * s, 2.45 * s, 0.46 * s),
                            (side * reach * s, 0.7 * s, 2.7 * s, 0.24 * s)], 4), 0.45)
    b.crack((0.3 * s, 0.0, 1.8 * s), (1.0, own.uniform(-0.5, 0.5), 0.4), wide=0.07, deep=0.35, wander=0.45, seed=seed + 1,
            size=1.0)
    b.chisel(110, size=0.9, depth=(0.025, 0.1), seed=seed + 2)
    b.chips(34, (0.18, 0.5), seed=seed + 4)
    b.d += 0.05 * b.noise(0.55, seed + 5)
    footing(b, -0.4)
    sculpted(p.aerial, b, 2400 if sides else 1500, "bone", tone=1.06, at=(x, 0.0, z))
    blade_bone(p.aerial, x, z - 0.1 * s, 2.4 * s, (2.6 + 5.0 * spike) * s, 0.75 * s, 2.1 * s, -1.6 * s * spike, seed + 3)


def rib(p, x0, y0, z, side, reach, rise, seed, whole=1.0, thick=0.7, mat="bone"):
    """A rib from the spine (x0, y0) out and down to the salt, `reach` to the side. `whole` < 1: broken off."""
    own = np.random.RandomState(seed)
    path, radii = [], []
    n = 12
    for i in range(n + 1):
        t = i / n * whole
        x = x0 + side * reach * math.sin(t * math.pi * 0.5) ** 0.9
        y = y0 * (1.0 - t) - 0.5 * t + rise * math.sin(math.pi * min(t * 1.15, 1.0)) ** 0.8 * (1.0 - 0.3 * t)
        path.append((x, y, z + own.uniform(-0.08, 0.08) - 0.9 * t * t))
        radii.append(thick * (1.0 - 0.45 * t) * own.uniform(0.86, 1.14))
    lb.sweep(p.aerial, path, radii, 7, mat, rng=own, caps=(True, True))
    if whole >= 1.0:
        fx, fz = path[-2][0], path[-2][2]
        core(p, fx, fz, thick * 1.5, thick * 1.5, -0.1, 1.7, mat)
        drift(p.aerial, fx, fz, 1.5, 1.2, 0.34, seed + 40)


def spine_piece(f, p):
    for n, z in enumerate((-5.0, 5.0)):
        vertebra(p, 0.0, z, 1.0, 310 + n, spike=(1.0, 0.8)[n])
    for n, z in enumerate((0.0, 9.2, -9.2)):
        drum = [(0.0, 0.85, z - 0.7), (0.0, 0.85, z + 0.7)]
        lb.sweep(p.aerial, drum, [0.75, 0.75], 8, "bone")
    drift(p.aerial, 0.6, -5.0, 3.2, 2.6, 0.4, 311)
    drift(p.aerial, -0.5, 5.2, 3.0, 2.4, 0.45, 312)
    return np.zeros_like(f.X)


def spine_low(f, p):
    """A stretch where the blades are broken off and the bones have slid apart: a way through."""
    for n, (x, z, s) in enumerate(((-1.2, -6.0, 0.85), (1.3, 6.5, 0.75))):
        vertebra(p, x, z, s, 320 + n, spike=0.12, sides=n == 0)
    chunk(p.aerial, 1.8, 0.35, -0.6, 3.4, 0.7, 1.3, 0.7, 321, "bone", tilt=0.25)
    chunk(p.aerial, -2.4, 0.2, 2.2, 1.6, 0.5, 0.8, -0.9, 322, "bone", tilt=-0.2)
    drift(p.aerial, -1.2, -6.0, 2.9, 2.3, 0.45, 323)
    drift(p.aerial, 1.3, 6.5, 2.6, 2.2, 0.4, 324)
    return np.zeros_like(f.X)


def spine_ribs(f, p):
    """The chest of the thing: the backbone in the middle, its ribs coming down to the salt on both sides."""
    for n, z in enumerate((-5.0, 5.0)):
        vertebra(p, 0.0, z, 1.15, 330 + n, spike=(0.9, 1.0)[n], sides=False)
    own = np.random.RandomState(331)
    for n, z in enumerate((-6.4, -1.4, 3.6, 8.2)):
        for side in (-1, 1):
            gone = (n * 2 + (side + 1) // 2) in (3, 6)
            rib(p, side * 1.6, 3.0, z, side, own.uniform(9.4, 10.8), own.uniform(6.4, 8.6), 340 + n * 2 + side,
                whole=0.55 if gone else 1.0, thick=0.72)
    for n, z in enumerate((0.0, -9.3)):
        lb.sweep(p.aerial, [(0.0, 1.0, z - 0.7), (0.0, 1.0, z + 0.7)], [0.85, 0.85], 8, "bone")
    drift(p.aerial, 0.0, -5.0, 3.6, 3.0, 0.5, 332)
    drift(p.aerial, 0.2, 5.0, 3.4, 2.8, 0.45, 333)
    return np.zeros_like(f.X)


def ribs_fallen(f, p):
    """A few ribs of another, standing out of the salt as they fell."""
    own = np.random.RandomState(351)
    for n, (x, z, side, reach) in enumerate(((-6.0, -4.0, 1, 7.0), (-5.2, 0.5, 1, 8.4), (-4.4, 5.2, 1, 6.2))):
        rib(p, x, 0.0, z, side, reach, own.uniform(4.0, 6.0), 352 + n, whole=(1.0, 0.72, 1.0)[n], thick=0.5)
        core(p, x, z, 0.8, 0.8, -0.1, 1.4, "bone")
    rib(p, 6.5, 0.3, 2.0, -1, 4.0, 2.2, 357, whole=0.8, thick=0.34)
    chunk(p.aerial, 4.4, 0.3, -4.8, 3.2, 0.6, 0.9, 1.1, 358, "bone", tilt=0.3)
    drift(p.aerial, -5.3, 0.6, 2.0, 6.4, 0.35, 359)
    return np.zeros_like(f.X)


def skull(f, p):
    """The head the backbone ends in: half sunk, its jaw full of salt, as big as a house."""
    b = ground_block((-8.0, -13.0, -0.8), (8.0, 13.0, 11.0), 0.2)
    b.melt([st.ball((0.0, -3.0, 3.6), (4.3, 5.0, 3.9))])
    b.melt(st.root([(0.0, -1.0, 3.6, 3.2), (0.0, 3.6, 2.9, 2.35), (0.0, 7.8, 2.0, 1.7), (0.0, 10.4, 1.3, 1.15)], 4), 1.0)
    for s in (-1.0, 1.0):
        # The rim of the eye, the cheek, the crest swept back.
        b.melt(st.root([(s * 0.5, 3.0, 5.1, 0.7), (s * 2.6, 1.6, 6.0, 0.95), (s * 3.9, -0.4, 4.8, 0.85),
                        (s * 3.5, 0.6, 2.6, 0.8), (s * 1.9, 3.4, 2.2, 0.6)], 4), 0.5)
        b.melt(st.root([(s * 2.4, -4.0, 6.2, 1.25), (s * 4.0, -7.6, 7.4, 0.8), (s * 4.8, -11.2, 8.4, 0.22)], 4), 0.6)
        b.melt(st.root([(s * 3.0, -3.6, 1.6, 1.3), (s * 3.3, 1.4, 0.7, 0.8), (s * 1.9, 6.4, 0.3, 0.6),
                        (s * 0.6, 10.0, 0.2, 0.5)], 4), 0.3)
        b.cut([st.ball((s * 3.0, 1.3, 4.1), (1.6, 1.7, 1.45))], 0.35)
        b.cut([st.ball((s * 4.4, -3.6, 3.9), (1.5, 2.1, 1.7))], 0.6)
        b.cut([st.ball((s * 0.75, 9.9, 2.3), (0.45, 0.8, 0.5))], 0.15)
    b.cut([st.slab((0.0, 7.2, 0.85), (1.05, 4.4, 0.32), (6, 0, 0))], 0.3)
    for s in (-1.0, 1.0):
        for n, y in enumerate((3.4, 4.7, 6.0, 7.3, 8.5, 9.5)):
            wide = 2.25 - 0.2 * n
            high = 1.75 - 0.15 * n
            b.melt([st.limb((s * wide, y, high), (s * wide * 0.96, y + 0.25, high - 1.15 + 0.06 * n), 0.34 - 0.02 * n, 0.05)], 0.06)
    b.crack((0.6, -2.0, 7.0), (1.0, 0.35, 0.1), wide=0.14, deep=0.7, wander=0.7, seed=3, size=1.6)
    b.crack((-1.5, 4.0, 3.0), (0.2, 1.0, 0.5), wide=0.09, deep=0.45, wander=0.5, seed=8, size=1.1)
    b.chisel(260, size=1.4, depth=(0.04, 0.12), seed=5)
    b.chips(50, (0.25, 0.6), seed=6)
    b.d += 0.07 * b.noise(0.9, 11)
    footing(b)
    sculpted(p.aerial, b, 13000, "bone")
    core(p, 0.0, 3.0, 6.2, 6.0, -0.1, 5.0, "bone")
    core(p, 0.0, -4.0, 4.2, 7.0, -0.1, 2.6, "bone")
    core(p, 0.0, -9.0, 2.2, 3.0, -0.1, 1.4, "bone")
    for n, (x, z, rx, rz, h) in enumerate(((-3.0, 2.0, 3.4, 5.0, 0.55), (3.4, 4.0, 3.0, 4.2, 0.45), (0.0, -9.6, 3.4, 2.6, 0.4))):
        drift(p.aerial, x, z, rx, rz, h, 360 + n)
    return np.zeros_like(f.X)


# ---------------------------------------------------------------------------------------------------------
# The works of the ancients, standing out of the salt to the waist
# ---------------------------------------------------------------------------------------------------------

def colossus(f, p):
    """One of them, waist deep: the head bowed, one hand laid on the salt, the other arm broken off."""
    b = ground_block((-10.5, -5.5, -0.8), (10.5, 10.5, 18.5), 0.22)
    b.melt(st.root([(0.0, -0.2, -1.0, 3.2), (0.0, 0.0, 3.0, 2.7), (0.0, 0.2, 6.0, 3.0), (0.0, 0.3, 8.4, 3.4)], 4), 0.6)
    b.melt([st.ball((0.0, 0.3, 8.8), (4.8, 2.7, 3.0))], 1.0)
    for s in (-1.0, 1.0):
        b.melt([st.limb((s * 1.6, 0.1, 10.6), (s * 5.4, 0.0, 10.2), 1.7, 1.55)], 0.8)
        b.cut([st.ball((s * 2.4, 3.6, 7.4), (2.0, 1.2, 0.5), (0, s * 12, 0))], 0.4)
    # The arm that holds it up: upper arm, forearm, the hand spread on the salt.
    b.melt(st.root([(5.4, 0.0, 10.2, 1.55), (6.9, 0.6, 7.6, 1.25), (7.5, 1.7, 4.9, 1.15)], 4), 0.4)
    b.melt(st.root([(7.5, 1.7, 4.9, 1.2), (7.0, 4.0, 2.6, 0.95), (6.4, 6.2, 0.9, 0.75)], 4), 0.3)
    b.melt([st.slab((6.2, 7.0, 0.45), (1.3, 1.1, 0.42), (0, 0, 10), soft=0.25)], 0.25)
    for n, x in enumerate((5.2, 5.9, 6.6, 7.3)):
        b.melt([st.limb((x, 7.6, 0.5), (x - 0.1 * (n - 1.5), 9.5 - 0.15 * abs(n - 1.5), 0.15), 0.36, 0.24)], 0.06)
    # The other, gone below the elbow.
    b.melt(st.root([(-5.4, 0.0, 10.2, 1.55), (-7.0, 0.3, 7.8, 1.25), (-7.6, 0.9, 6.0, 1.2)], 4), 0.4)
    b.cut([st.rock((-8.0, 1.3, 4.6), (2.1, 2.1, 1.7), 21)], 0.05)
    # The neck, the head bowed over, the hood of stone that falls to the shoulders.
    b.melt([st.limb((0.0, 0.2, 11.0), (0.0, 1.0, 13.0), 1.25, 1.05)], 0.3)
    b.melt([st.ball((0.0, 1.5, 14.1), (1.75, 1.9, 2.3), (-20, 0, 0))], 0.25)
    hood = st.ball((0.0, 0.7, 14.5), (2.55, 2.6, 2.85), (-14, 0, 0))
    b.melt([hood], 0.15)
    for s in (-1.0, 1.0):
        b.melt(st.root([(s * 1.9, 0.6, 14.2, 0.9), (s * 2.5, 0.5, 12.2, 0.8), (s * 2.9, 0.4, 10.9, 0.55)], 4), 0.3)
    b.cut([st.ball((0.0, 3.5, 13.6), (1.55, 1.7, 2.05), (-20, 0, 0))], 0.12)
    b.melt([st.ball((0.0, 1.85, 13.75), (1.35, 1.35, 1.9), (-20, 0, 0))], 0.08)
    # The face: brow, nose, closed eyes, a shut mouth.
    b.melt(st.root([(-1.0, 2.75, 14.3, 0.22), (0.0, 3.1, 14.45, 0.3), (1.0, 2.75, 14.3, 0.22)], 4), 0.12)
    b.melt([st.limb((0.0, 3.15, 14.25), (0.0, 3.4, 13.3), 0.16, 0.27)], 0.14)
    for s in (-1.0, 1.0):
        b.cut([st.ball((s * 0.62, 3.2, 13.9), (0.42, 0.32, 0.26))], 0.1)
        b.melt([st.ball((s * 0.6, 2.86, 13.86), (0.34, 0.26, 0.17))], 0.04)
    b.cut([st.limb((-0.55, 3.05, 12.72), (0.55, 3.05, 12.72), 0.07, 0.07)], 0.06)
    # A collar, a band under the chest, and what the years have split.
    for n in range(13):
        a = math.pi * (0.1 + 0.8 * n / 12.0)
        b.melt([st.slab((math.cos(a) * 3.0, 0.5 + math.sin(a) * 2.45, 10.55 - math.sin(a) * 1.35), (0.34, 0.2, 0.52),
                        (-16, 0, math.degrees(a) - 90.0), soft=0.08)], 0.05)
    b.cut([st.limb((-3.4, 2.5, 5.2), (0.0, 3.35, 4.7), 0.16, 0.16), st.limb((0.0, 3.35, 4.7), (3.4, 2.5, 5.2), 0.16, 0.16)], 0.08)
    b.crack((1.2, 0.0, 8.0), (1.0, 0.1, 0.42), wide=0.18, deep=0.9, wander=0.8, seed=13, size=1.8)
    b.crack((-2.0, 0.0, 3.0), (0.3, 0.1, 1.0), wide=0.11, deep=0.5, wander=0.5, seed=17, size=1.2)
    b.chisel(380, size=1.5, depth=(0.04, 0.14), seed=23)
    b.chips(80, (0.3, 0.75), seed=29)
    footing(b)
    sculpted(p.aerial, b, 17000, "native_stone")
    core(p, 0.0, -0.1, 5.2, 3.6, -0.1, 7.0, "native_stone")
    core(p, 7.2, -2.4, 1.6, 1.8, -0.1, 4.0, "native_stone")
    core(p, 6.9, -4.6, 1.3, 2.2, -0.1, 2.0, "native_stone")
    core(p, 6.2, -7.4, 2.6, 2.6, -0.1, 0.9, "native_stone")
    # What fell from the broken arm.
    chunk(p.aerial, -7.6, 0.8, -5.0, 2.4, 2.0, 4.4, 0.5, 371, "native_stone", tilt=0.16, chips=4)
    core(p, -7.6, -5.0, 2.0, 2.6, -0.1, 1.6, "native_stone")
    chunk(p.aerial, -5.2, 0.4, -8.4, 1.6, 1.0, 1.4, 1.3, 372, "native_stone", tilt=-0.35, chips=3)
    for n, (x, z, rx, rz, h) in enumerate(((0.0, 0.0, 6.0, 4.8, 0.55), (6.4, -6.0, 3.0, 4.2, 0.3), (-7.4, -5.2, 2.8, 3.6, 0.45),
                                           (-4.0, 2.6, 3.4, 2.6, 0.4))):
        drift(p.aerial, x, z, rx, rz, h, 373 + n)
    return np.zeros_like(f.X)


def head(f, p):
    """A head as high as a house, sunk to the lips and tipped, its eyes shut."""
    b = ground_block((-7.5, -7.5, -0.8), (7.5, 7.5, 11.0), 0.18)
    tip = (-9, 20, 0)
    turn = st.turned(tip)
    foot = np.array((0.0, 0.0, 2.2))

    def at(x, y, z):
        return tuple(foot + turn @ np.array((x, y, z), float))

    b.melt([st.ball(at(0, 0, 1.4), (3.6, 4.0, 5.2), tip)])
    b.melt([st.ball(at(0, 1.2, 0.2), (3.1, 3.3, 3.6), tip)], 0.8)
    b.melt(st.root([(*at(-3.2, 2.0, 3.6), 0.6), (*at(-1.6, 3.7, 4.1), 0.75), (*at(0.0, 3.95, 3.8), 0.7),
                    (*at(1.6, 3.7, 4.1), 0.75), (*at(3.2, 2.0, 3.6), 0.6)], 4), 0.45)
    b.melt([st.limb(at(0, 4.0, 3.6), at(0, 4.9, 1.2), 0.42, 0.72)], 0.35)
    for s in (-1.0, 1.0):
        b.cut([st.ball(at(s * 1.6, 4.1, 2.7), (1.15, 0.8, 0.72), tip)], 0.25)
        b.melt([st.ball(at(s * 1.55, 3.25, 2.6), (0.95, 0.75, 0.5), tip)], 0.1)
        b.cut([st.limb(at(s * 0.75, 4.1, 2.42), at(s * 2.4, 3.6, 2.55), 0.08, 0.06)], 0.05)
        b.melt([st.ball(at(s * 0.45, 4.35, 1.15), (0.36, 0.36, 0.3), tip)], 0.12)
    b.melt(st.root([(*at(-1.3, 3.75, -0.1), 0.28), (*at(0.0, 4.3, 0.15), 0.45), (*at(1.3, 3.75, -0.1), 0.28)], 4), 0.2)
    b.cut([st.limb(at(-1.45, 4.3, -0.32), at(1.45, 4.3, -0.32), 0.12, 0.12)], 0.1)
    # A band over the brow, the crown broken open.
    for n in range(15):
        a = math.pi * (-0.05 + 1.1 * n / 14.0)
        b.melt([st.slab(at(math.cos(a) * 3.45, math.sin(a) * 3.75, 5.0), (0.34, 0.34, 0.55), (-9, 20, math.degrees(a) - 90.0),
                        soft=0.1)], 0.05)
    b.cut([st.rock(at(1.8, -0.6, 7.0), (3.2, 3.0, 2.0), 31)], 0.08)
    b.crack(at(0.9, 0.0, 3.0), tuple(turn @ np.array((1.0, 0.15, 0.3))), wide=0.14, deep=0.8, wander=0.7, seed=33, size=1.5)
    b.chisel(300, size=1.2, depth=(0.03, 0.11), seed=35)
    b.chips(60, (0.25, 0.6), seed=37)
    footing(b)
    sculpted(p.aerial, b, 14000, "native_stone")
    core(p, 0.6, 0.0, 5.6, 5.8, -0.1, 5.0, "native_stone")
    for n, (x, z, rx, rz, h) in enumerate(((0.0, 0.0, 6.6, 6.4, 0.6), (-3.4, -3.0, 3.6, 2.8, 0.45), (4.6, 2.4, 2.8, 3.4, 0.35))):
        drift(p.aerial, x, z, rx, rz, h, 381 + n)
    chunk(p.aerial, 7.0, 0.5, -5.6, 2.6, 1.4, 1.8, 0.4, 385, "native_stone", tilt=0.4, chips=4)
    core(p, 7.0, -5.6, 1.8, 1.4, -0.1, 1.0, "native_stone")
    return np.zeros_like(f.X)


def hand(f, p):
    """A hand as tall as a tower, held up out of the salt."""
    b = ground_block((-6.5, -4.5, -0.8), (6.5, 7.0, 13.5), 0.17)
    b.melt(st.root([(0.0, 0.0, -1.0, 2.2), (0.0, 0.0, 2.0, 1.85), (0.0, 0.2, 4.2, 1.7)], 4), 0.4)
    b.melt([st.ball((0.0, 0.35, 5.9), (2.45, 1.15, 2.2))], 0.8)
    fingers = (
        [(-1.65, 0.3, 6.8, 0.7), (-2.1, 0.5, 8.6, 0.6), (-2.35, 1.3, 9.9, 0.52), (-2.45, 2.4, 10.2, 0.36)],
        [(-0.55, 0.3, 7.2, 0.76), (-0.7, 0.3, 9.6, 0.64), (-0.75, 0.7, 11.4, 0.54), (-0.8, 1.6, 12.4, 0.38)],
        [(0.6, 0.3, 7.2, 0.74), (0.75, 0.2, 9.4, 0.64), (0.85, 0.3, 11.2, 0.54), (0.9, 0.9, 12.3, 0.4)],
        [(1.75, 0.3, 6.8, 0.68), (2.25, 0.4, 8.3, 0.56), (2.6, 1.2, 9.4, 0.48), (2.7, 2.3, 9.5, 0.34)],
    )
    for n, line in enumerate(fingers):
        b.melt(st.root(line, 4), 0.14)
        for k in (1, 2):
            x, y, z, r = line[k]
            b.melt([st.ball((x, y, z), (r * 1.18, r * 1.18, r * 0.75))], 0.08)
            b.cut([st.limb((x - r, y + r * 1.02, z + 0.28), (x + r, y + r * 1.02, z + 0.28), 0.07, 0.07)], 0.06)
    b.melt(st.root([(1.5, 0.7, 4.6, 0.95), (3.3, 1.5, 5.7, 0.72), (3.9, 2.4, 7.0, 0.55), (3.8, 3.1, 7.9, 0.4)], 4), 0.35)
    b.cut([st.ball((0.0, 1.9, 5.9), (1.6, 0.6, 1.7))], 0.5)
    b.crack((0.0, 0.0, 3.6), (0.15, 0.2, 1.0), wide=0.12, deep=0.6, wander=0.45, seed=41, size=1.0)
    b.chisel(220, size=0.9, depth=(0.025, 0.09), seed=43)
    b.chips(40, (0.2, 0.45), seed=47)
    footing(b)
    sculpted(p.aerial, b, 9000, "native_stone")
    core(p, 0.0, -0.1, 3.0, 2.8, -0.1, 5.6, "native_stone")
    for n, (x, z, rx, rz, h) in enumerate(((0.0, 0.0, 4.2, 3.6, 0.55), (3.2, 2.6, 2.6, 2.2, 0.35))):
        drift(p.aerial, x, z, rx, rz, h, 391 + n)
    return np.zeros_like(f.X)


def great_ring(f, p):
    """A ring as wide as a square, sunk past its middle and leaning: the way goes through it."""
    radius, lean = 12.0, 0.22
    pts = []
    for i in range(25):
        a = math.pi * (-0.09 + 1.18 * i / 24.0)
        y = math.sin(a) * radius
        pts.append((math.cos(a) * radius, y * math.cos(lean) + 0.4, y * math.sin(lean)))
    lb.segmented(p.aerial, pts, [1.35] * len(pts), "native_stone", 401)
    inner = []
    for i in range(19):
        a = math.pi * (0.04 + 0.72 * i / 18.0)
        y = math.sin(a) * (radius - 2.4)
        inner.append((math.cos(a) * (radius - 2.4), y * math.cos(lean) + 0.4, y * math.sin(lean)))
    lb.sweep(p.aerial, inner, [0.34] * len(inner), 6, "native_metal")
    for side in (-1, 1):
        core(p, side * 11.7, -0.1, 2.2, 2.4, -0.1, 3.2, "native_stone")
        drift(p.aerial, side * 11.7, 0.0, 3.4, 3.0, 0.55, 402 + side)
    chunk(p.aerial, -3.4, 0.55, 6.4, 3.6, 1.5, 2.0, 0.35, 404, "native_stone", tilt=0.3, chips=4)
    core(p, -3.4, 6.4, 2.4, 1.6, -0.1, 0.95, "native_stone")
    return np.zeros_like(f.X)


def column(p, x, z, top, seed, fallen=False):
    """A round column of the ancients, drum on drum."""
    own = np.random.RandomState(seed)
    core(p, x, z, 1.5, 1.5, -0.1, min(top, 3.4), "native_stone", inset=0.05)
    y, n = -0.1, 0
    while y < top - 0.3:
        high = min(own.uniform(1.3, 1.9), top - y)
        r = 0.98 - 0.012 * y
        ox, oz = own.uniform(-0.07, 0.07), own.uniform(-0.07, 0.07)
        ring = [[(x + ox + r * k * math.cos(2 * math.pi * i / 10), yy, z + oz + r * k * math.sin(2 * math.pi * i / 10))
                 for i in range(10)] for yy, k in ((y + 0.02, 0.94), (y + 0.16, 1.0), (y + high - 0.16, 0.98), (y + high - 0.02, 0.9))]
        if y + high >= top - 0.3:
            faces = lb.chip(lb.prism([ring[0], ring[1], ring[2], ring[3]]), own, 0.7, 2, up=1.0)
            lb.add_solid(p.aerial, faces, "native_stone", own, own.uniform(0.92, 1.05))
        else:
            lb.loft(p.aerial, ring, "native_stone", own, own.uniform(0.9, 1.06), bottom=False)
        y += high
        n += 1


def colonnade(f, p):
    """Two rows of columns sunk to half their height, a lintel still on two of them."""
    tops = {(-6.0, -4.0): 6.4, (-2.0, -4.0): 6.4, (2.0, -4.0): 4.1, (6.0, -4.0): 2.2,
            (-6.0, 4.0): 3.0, (-2.0, 4.0): 5.1, (2.0, 4.0): 6.4, (6.0, 4.0): 6.4}
    for n, ((x, z), top) in enumerate(sorted(tops.items())):
        column(p, x, z, top, 410 + n)
        drift(p.aerial, x, z, 1.9, 1.7, 0.3, 420 + n)
    for x, z, yaw in ((-4.0, -4.0, 0.0), (4.0, 4.0, 0.0)):
        chunk(p.aerial, x, 6.95, z, 5.8, 1.1, 1.8, yaw, 430 + int(z), "native_stone", chips=3)
    # One drum lies where it rolled.
    lb.sweep(p.aerial, [(5.2, 0.55, -0.9), (7.4, 0.55, 0.3)], [0.95, 0.95], 10, "native_stone")
    core(p, 6.3, -0.3, 1.8, 1.6, -0.1, 0.9, "native_stone")
    return np.zeros_like(f.X)


def steps(f, p):
    """A stepped platform, all but its upper courses under the salt: the only height for a long way round. Each
    course is laid in dressed blocks of uneven length; some have slid off and lie where they fell."""
    own = np.random.RandomState(439)
    top = 0.0
    fallen = 0
    for n in range(8):
        half_x, half_z = 11.0 - 1.05 * n, 8.0 - 0.8 * n
        top = 0.5 * (n + 1)
        core(p, 0.0, 0.0, half_x * 2 - 1.9, half_z * 2 - 1.9, top - 0.55, top, "native_stone", inset=0.02)
        for side in range(4):
            along = half_x if side < 2 else half_z - 1.15
            sign = 1.0 if side % 2 == 0 else -1.0
            at = -along
            run = None  # the stretch of laid blocks that one box stands for
            while at < along - 0.4:
                wide = min(own.uniform(1.5, 3.6), along - at)
                if along - at - wide < 0.9:
                    wide = along - at
                out = (half_z if side < 2 else half_x) - 0.575 + own.uniform(-0.14, 0.08)
                mid = at + wide / 2
                x, z = (mid, sign * out) if side < 2 else (sign * out, mid)
                sx, sz = (wide - 0.09, 1.15) if side < 2 else (1.15, wide - 0.09)
                at += wide
                if n > 0 and own.uniform() < 0.12:
                    if fallen < 7:
                        fx, fz = (x * 1.1, sign * (8.9 + own.uniform(0.0, 0.9))) if side < 2 else (sign * (11.9 + own.uniform(0.0, 0.9)), z * 1.2)
                        chunk(p.aerial, fx, 0.2, fz, min(wide, 2.2), 0.55, 1.0, own.uniform(0.0, 3.1), 4390 + fallen,
                              "native_stone", tilt=0.25, chips=3)
                        fallen += 1
                    if run is not None:
                        course_box(p, run, side, sign, (half_z if side < 2 else half_x), top)
                        run = None
                    continue
                lb.box_part(p.solid, [x, top - 0.275, z, sx, 0.55, sz], "native_stone", 0.07, p.rng, own.uniform(0.84, 1.04), True)
                run = [mid - wide / 2, mid + wide / 2] if run is None else [run[0], mid + wide / 2]
            if run is not None:
                course_box(p, run, side, sign, (half_z if side < 2 else half_x), top)
    p.lookouts.append((2.2, 0.8, top))
    core(p, 0.0, -0.4, 1.1, 1.1, top - 0.05, top + 3.4, "native_stone")
    carved_stone(p.aerial, 0.0, -0.4, 1.35, 1.35, 4.2, 441, faces=1100, salt=0.0, y=top - 0.15)
    for n, (x, z, rx, rz, h) in enumerate(((-11.0, 2.0, 2.6, 6.0, 0.9), (10.6, -3.0, 2.8, 5.4, 0.8), (2.0, 8.2, 7.0, 2.2, 0.75),
                                           (-6.0, -8.0, 5.0, 1.8, 0.55))):
        drift(p.aerial, x, z, rx, rz, h, 442 + n)
    crusted(p, -10.0, 7.4, 2.2, 1.6, 447)
    crusted(p, 10.4, 6.8, 1.6, 2.2, 448)
    return np.zeros_like(f.X)


def course_box(p, run, side, sign, half, top):
    """One collision box for a stretch of a course's blocks: a box for each of them costs the server its tick."""
    mid, long, out = (run[0] + run[1]) / 2, run[1] - run[0], sign * (half - 0.605)
    x, z = (mid, out) if side < 2 else (out, mid)
    sx, sz = (long, 1.37) if side < 2 else (1.37, long)
    p.boxes.append([round(v, 3) for v in (x, top - 0.275, z, sx, 0.55, sz)])


def needle(f, p):
    """A lone standing stone of the ancients, thin as a pin, seen from the far end of the waste."""
    core(p, 0.0, 0.0, 2.0, 2.0, -0.1, 4.0, "native_stone")
    own = np.random.RandomState(451)
    rings = []
    for y, half, ox in ((-0.1, 1.08, 0.0), (6.0, 0.86, 0.14), (12.0, 0.62, 0.3), (15.4, 0.42, 0.4)):
        rings.append(lb.cut_rect(ox - half, ox + half, -half, half, half * 0.45, y))
    lb.add_solid(p.aerial, lb.chip(lb.prism(rings), own, 1.1, 2, up=1.0), "native_stone", own)
    for y in (4.4, 10.2):
        lb.add_solid(p.aerial, lb.prism([lb.cut_rect(-1.15 + y * 0.03, 1.15 - y * 0.012, -1.15 + y * 0.03, 1.15 - y * 0.03, 0.4, yy)
                                         for yy in (y, y + 0.35)]), "native_metal", own)
    drift(p.aerial, 0.0, 0.0, 2.8, 2.4, 0.5, 452)
    return np.zeros_like(f.X)


def cut_blocks(f, p):
    """Dressed blocks from something that stood here: low cover."""
    for n, (x, z, sx, sz, h) in enumerate(((-1.8, -1.2, 2.8, 1.8, 1.7), (1.6, 1.4, 1.8, 1.8, 1.1), (2.4, -2.2, 1.2, 1.4, 0.55),
                                           (-2.6, 2.6, 1.4, 1.2, 0.8))):
        core(p, x, z, sx * 0.85, sz * 0.85, -0.1, h * 0.9, "native_stone", inset=0.05)
        carved_stone(p.aerial, x, z, sx + 0.08, sz + 0.08, h + 0.04, 462 + n, faces=650, broken=n != 1)
        drift(p.aerial, x, z, sx * 0.95, sz * 0.95, 0.24, 461 + n)
        crusted(p, x, z, sx * 0.55, sz * 0.55, 470 + n, 5)
    chunk(p.aerial, -0.2, 1.95, -1.4, 1.8, 0.7, 1.2, 0.5, 466, "native_stone", tilt=0.2)
    return np.zeros_like(f.X)


# ---------------------------------------------------------------------------------------------------------
# The salt itself
# ---------------------------------------------------------------------------------------------------------

def salt_mass(p, x, z, half_x, half_z, top, seed, peak=0.0):
    """A block of old salt in beds: solid to `top`, and a broken crag above it if `peak` is higher."""
    core(p, x, z, half_x * 2, half_z * 2, -0.1, top, "rock", inset=0.14)
    own = np.random.RandomState(seed)
    # Ledges of the beds standing out of its sides.
    y = own.uniform(0.35, 0.6)
    while y < top - 0.35:
        ring = [lb.cut_rect(x - half_x * k, x + half_x * k, z - half_z * k, z + half_z * k, min(half_x, half_z) * 0.6, yy)
                for yy, k in ((y, 0.99), (y + 0.1, 1.09), (y + 0.24, 1.07), (y + 0.3, 0.98))]
        lb.loft(p.aerial, ring, "rock", own, own.uniform(0.95, 1.12), bottom=True)
        y += own.uniform(0.7, 1.1)
    if peak > top:
        lb.rock_mass(p.aerial, x, z, top - 0.4, peak, half_x * 0.72, half_z * 0.72, half_x * 0.24, half_z * 0.24, seed + 5,
                     "rock", columns=5)


def ridge(f, p):
    """A spine of old salt rock: something to put at your back, and a ledge to climb to."""
    salt_mass(p, -4.6, -2.0, 3.0, 2.2, 3.4, 501, peak=8.6)
    salt_mass(p, 0.4, 0.2, 2.8, 1.9, 2.2, 502)
    salt_mass(p, 4.6, 2.6, 2.6, 1.8, 3.0, 503, peak=6.4)
    salt_mass(p, 0.8, 3.0, 1.5, 1.2, 1.0, 504)
    salt_mass(p, -7.4, 0.6, 1.3, 1.1, 1.1, 505)
    drift(p.aerial, -3.0, -1.0, 6.4, 3.8, 0.5, 506, 0.35)
    drift(p.aerial, 3.8, 2.6, 5.0, 3.4, 0.45, 507, 0.35)
    plates_of_crust(p, ((-8.0, -4.6, 2.0, 1.0, 0.4), (7.6, 0.2, 2.2, 1.1, 1.3), (-1.4, 6.6, 1.8, 0.8, -0.3)), 508)
    return np.zeros_like(f.X)


def ridge_long(f, p):
    """The longer one: a wall with one gap in it."""
    salt_mass(p, -10.4, 1.2, 2.6, 2.0, 2.4, 511, peak=5.0)
    salt_mass(p, -5.6, 0.0, 2.8, 2.2, 3.6, 512, peak=9.8)
    salt_mass(p, -1.2, -1.2, 2.0, 1.6, 1.2, 513)
    salt_mass(p, 6.4, -0.4, 3.0, 2.0, 2.6, 514, peak=7.2)
    salt_mass(p, 10.8, 1.8, 2.0, 1.6, 1.2, 515)
    drift(p.aerial, -7.0, 0.4, 7.4, 3.6, 0.5, 516, -0.1)
    drift(p.aerial, 7.4, 0.2, 6.2, 3.2, 0.45, 517, 0.2)
    plates_of_crust(p, ((2.0, -3.4, 2.4, 1.1, 0.2), (-12.4, -2.6, 1.8, 0.9, -0.6), (3.0, 4.2, 2.0, 0.8, 0.8)), 518)
    return np.zeros_like(f.X)


def spires_a(f, p):
    salt_mass(p, -0.8, -0.4, 1.5, 1.4, 2.6, 521, peak=10.5)
    salt_mass(p, 1.8, 1.5, 1.0, 1.0, 1.1, 522, peak=4.6)
    salt_mass(p, -2.6, 2.2, 0.7, 0.7, 0.6, 523)
    drift(p.aerial, 0.0, 0.4, 4.0, 3.4, 0.45, 524)
    return np.zeros_like(f.X)


def spires_b(f, p):
    salt_mass(p, 1.2, -1.4, 1.2, 1.2, 2.0, 531, peak=7.8)
    salt_mass(p, -1.6, 0.8, 1.3, 1.1, 1.8, 532, peak=6.0)
    salt_mass(p, 1.0, 2.6, 0.8, 0.8, 1.0, 533)
    drift(p.aerial, -0.2, 0.4, 3.8, 3.8, 0.4, 534)
    plates_of_crust(p, ((-3.4, -2.8, 1.6, 0.8, 0.9),), 535)
    return np.zeros_like(f.X)


def spires_wide(f, p):
    """A stand of needles with ways between them."""
    own = np.random.RandomState(541)
    for n, (x, z) in enumerate(((-5.4, -4.2), (1.4, -5.6), (5.8, -0.8), (-1.2, 0.6), (-6.2, 4.6), (3.2, 5.4))):
        size = own.uniform(0.9, 1.6)
        salt_mass(p, x, z, size, size * own.uniform(0.8, 1.1), own.uniform(1.2, 3.0), 542 + n,
                  peak=own.uniform(5.0, 12.0) if n != 3 else 0.0)
        drift(p.aerial, x, z, size * 2.4, size * 2.2, 0.36, 550 + n)
    return np.zeros_like(f.X)


def crust_plates(f, p):
    """Where the crust has buckled: slabs on edge, nothing more than knee and shoulder high."""
    salt_mass(p, -1.6, -1.0, 1.4, 0.8, 1.2, 561)
    salt_mass(p, 2.0, 1.6, 1.0, 1.2, 0.7, 562)
    plates_of_crust(p, ((-2.0, -1.2, 3.4, 1.5, 0.1), (1.8, 1.4, 2.8, 1.2, 1.7), (-2.6, 2.4, 2.2, 0.9, -0.7),
                        (2.8, -2.6, 2.0, 1.0, 0.8), (0.2, 0.4, 2.4, 0.7, -1.3)), 563)
    return np.zeros_like(f.X)


# ---------------------------------------------------------------------------------------------------------
# What the ancients laid out for the plates and what they shut
# ---------------------------------------------------------------------------------------------------------

def court(f, p):
    """The paved round about the sealed work: a ring of stumps, two gaps of it wide, the middle bare."""
    own = np.random.RandomState(601)
    for i in range(14):
        a = 2 * math.pi * (i + 0.5) / 14
        x, z = math.cos(a) * 12.4, math.sin(a) * 12.4
        if i in (2, 9):
            continue
        high = own.uniform(1.1, 3.0)
        core(p, x, z, 1.3, 1.3, -0.1, high * 0.85, "native_stone", inset=0.05)
        carved_stone(p.aerial, x, z, 1.6, 1.6, high + 0.1, 602 + i, faces=750)
        drift(p.aerial, x, z, 1.8, 1.8, 0.3, 620 + i)
        crusted(p, x, z, 1.15, 1.15, 650 + i, 6)
    for i in range(28):
        a = 2 * math.pi * i / 28
        chunk(p.aerial, math.cos(a) * 9.2, 0.02, math.sin(a) * 9.2, 2.0, 0.14, 1.1, a + math.pi / 2, 640 + i, "native_stone", chips=1)
    for i in range(8):
        a = 2 * math.pi * i / 8 + 0.2
        chunk(p.aerial, math.cos(a) * 6.4, 0.01, math.sin(a) * 6.4, 2.6, 0.1, 0.5, a, 670 + i, "native_metal", chips=1)
    return np.zeros_like(f.X)


def plate_site(f, p):
    """Round a plate: a few paving stones and two low stones at its sides."""
    for i in range(12):
        a = 2 * math.pi * i / 12
        chunk(p.aerial, math.cos(a) * 3.0, 0.02, math.sin(a) * 3.0, 1.45, 0.14, 0.8, a + math.pi / 2, 680 + i, "native_stone", chips=1)
    for side in (-1, 1):
        # Two standing stones: what their carving shows of the plate is drawn by the game (salt_seal_view.gd).
        core(p, side * 3.4, 0.0, 0.62, 1.1, -0.1, 4.3, "native_stone", inset=0.02)
        carved_stone(p.aerial, side * 3.4, 0.0, 0.8, 1.3, 4.9, 696 + side, faces=1400, flat_side=-side)
        drift(p.aerial, side * 3.4, 0.0, 1.3, 1.9, 0.22, 690 + side)
        crusted(p, side * 3.4, 0.0, 0.7, 1.0, 698 + side, 7)
    return np.zeros_like(f.X)


def catalogue():
    add = lb.add
    salt_land.register(sys.modules[__name__], add)
    salt_scenes.register(sys.modules[__name__], add)
    add("sw_skull", (3, 3), 1.0, ["mega", "salt_skull"], salt_scenes.scaled(skull, 1.25))
    add("sw_spine", (1, 2), 1.0, ["structure", "salt_spine"], spine_piece)
    add("sw_spine_low", (1, 2), 1.0, ["structure", "salt_spine_low"], spine_low)
    add("sw_spine_ribs", (3, 2), 1.0, ["mega", "salt_spine_ribs"], spine_ribs)
    add("sw_ribs", (2, 2), 1.0, ["structure", "salt_ribs"], ribs_fallen)
    add("sw_colossus", (4, 4), 1.0, ["mega", "salt_work", "salt_colossus"], salt_scenes.scaled(colossus, 1.6))
    add("sw_head", (3, 3), 1.0, ["structure", "salt_work", "salt_head"], salt_scenes.scaled(head, 1.45))
    add("sw_hand", (2, 2), 1.0, ["structure", "salt_work", "salt_hand"], salt_scenes.scaled(hand, 1.55))
    add("sw_ring", (5, 5), 1.0, ["mega", "salt_work", "salt_ring"], salt_scenes.scaled(great_ring, 1.6))
    add("sw_colonnade", (2, 2), 1.0, ["structure", "salt_colonnade"], colonnade)
    add("sw_steps", (3, 3), 1.0, ["structure", "salt_steps"], steps)
    add("sw_needle", (1, 1), 1.0, ["structure", "salt_needle"], needle)
    add("sw_blocks", (1, 1), 1.0, ["rocks", "salt_small"], cut_blocks)
    add("sw_ridge", (2, 2), 1.0, ["rocks", "salt_ridge"], ridge)
    add("sw_ridge_long", (3, 2), 1.0, ["rocks", "salt_ridge"], ridge_long)
    add("sw_spires_a", (1, 1), 1.0, ["rocks", "salt_spires"], spires_a)
    add("sw_spires_b", (1, 1), 1.0, ["rocks", "salt_spires"], spires_b)
    add("sw_spires_wide", (2, 2), 1.0, ["rocks", "salt_stand"], spires_wide)
    add("sw_crust", (1, 1), 1.0, ["rocks", "salt_small"], crust_plates)
    add("sw_court", (3, 3), 1.0, ["structure", "salt_court"], court)
    add("sw_plate", (1, 1), 1.0, ["structure", "salt_plate"], plate_site)


# ---------------------------------------------------------------------------------------------------------
# Small things lying about, and what stands on the far side of the world
# ---------------------------------------------------------------------------------------------------------

def crystals(seed, count, high, spread):
    """A clump of salt crystals on the cushion they grew from: short, thick, six-sided, blunt-pointed, so that each
    has a lit side and a shaded one from anywhere. None stands above a walker's knee."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)

    def ring(x, z, y, r, turn, k):
        return [m.vert((x + r * math.cos(turn + n * math.pi / 3), y + rng.uniform(-0.01, 0.01),
                        z + r * math.sin(turn + n * math.pi / 3)), (k, k * 1.01, k * 1.05)) for n in range(6)]

    def band(low, up, axis):
        for n in range(6):
            m.quad(low[n], low[(n + 1) % 6], up[(n + 1) % 6], up[n], "scatter", rng.uniform(0.84, 1.0), axis)

    for n in range(count):
        a = 2 * math.pi * n / max(count - 1, 1) + rng.uniform(-0.4, 0.4)
        off = 0.0 if n == 0 else rng.uniform(0.55, 1.0) * spread
        x, z = off * math.cos(a), off * math.sin(a)
        h = high * (1.0 if n == 0 else rng.uniform(0.4, 0.75))
        r = h * rng.uniform(0.3, 0.42)
        lean = (0.0 if n == 0 else rng.uniform(0.2, 0.45)) * h
        sx, sz = x + math.cos(a) * lean, z + math.sin(a) * lean
        foot = ring(x, z, 0.0, r, a, 0.52)
        shoulder = ring(sx, sz, h * 0.7, r * 0.82, a, 0.74)
        band(foot, shoulder, (x, h * 0.3, z))
        tip = m.vert((sx + math.cos(a) * lean * 0.3 + rng.uniform(-0.3, 0.3) * r, h,
                      sz + math.sin(a) * lean * 0.3 + rng.uniform(-0.3, 0.3) * r), (0.86, 0.87, 0.9))
        for k in range(6):
            m.tri(shoulder[k], shoulder[(k + 1) % 6], tip, "scatter", rng.uniform(0.9, 1.0), (sx, h * 0.5, sz))
    wide = spread + high * 0.45
    rim = ring(0.0, 0.0, 0.0, wide, 0.3, 0.6)
    crown = ring(0.0, 0.0, high * 0.14, wide * 0.6, 0.3, 0.7)
    band(rim, crown, (0.0, -0.2, 0.0))
    top = m.vert((0.0, high * 0.17, 0.0), (0.72, 0.73, 0.76))
    for k in range(6):
        m.tri(crown[k], crown[(k + 1) % 6], top, "scatter", rng.uniform(0.9, 1.0), (0.0, -0.2, 0.0))
    return m


def shards(seed, count, size):
    """Broken pieces of the crust lying flat, one edge lifted."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        a = rng.uniform(0, 2 * math.pi)
        off = 0.0 if n == 0 else rng.uniform(0.6, 1.4) * size
        x, z = off * math.cos(a), off * math.sin(a)
        lift = rng.uniform(0.04, 0.16)
        pts = []
        for k in range(4):
            b = a + k * math.pi / 2 + rng.uniform(-0.3, 0.3)
            r = size * rng.uniform(0.5, 1.0)
            pts.append((x + r * math.cos(b), 0.012 + (lift if k == 0 else 0.0), z + r * math.sin(b)))
        top = [m.vert(p, (0.8, 0.8, 0.8)) for p in pts]
        low = [m.vert((p[0], p[1] - 0.04, p[2]), (0.52, 0.53, 0.55)) for p in pts]
        m.quad(*top, "scatter", 1.0, (x, -1.0, z))
        for k in range(4):
            m.quad(low[k], low[(k + 1) % 4], top[(k + 1) % 4], top[k], "scatter", 1.0, (x, 0.0, z))
    return m


def bone_bits(seed, count, long):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    pale = (0.62, 0.57, 0.47)
    for n in range(count):
        a = rng.uniform(0, math.pi)
        x, z = rng.uniform(-0.35, 0.35) * n, rng.uniform(-0.35, 0.35) * n
        half = long * rng.uniform(0.35, 0.6)
        pts = [(x - half * math.cos(a), 0.05, z - half * math.sin(a)), (x, 0.08, z), (x + half * math.cos(a), 0.05, z + half * math.sin(a))]
        lb.sweep(m, pts, [long * 0.14, long * 0.07, long * 0.11], 5, "scatter", col_fn=lambda *_: pale)
    return m


SCATTER = {
    # The names are the game's kinds of scatter; here they are all things of the dead floor.
    "flower": [("salt_bloom_a", lambda: crystals(701, 4, 0.1, 0.12)), ("salt_bloom_b", lambda: crystals(702, 3, 0.13, 0.09))],
    "bush": [("salt_tuft_a", lambda: crystals(711, 8, 0.24, 0.24)), ("salt_tuft_b", lambda: crystals(712, 5, 0.32, 0.18))],
    "pebble": [("salt_shards_a", lambda: shards(721, 3, 0.2)), ("salt_shards_b", lambda: shards(722, 5, 0.13))],
    "debris": [("salt_bones", lambda: bone_bits(731, 3, 0.55)), ("salt_bone_one", lambda: bone_bits(732, 1, 0.9))],
}


def vista_backbone(seed, count, pitch, high):
    """A backbone as long as a range of hills, far off."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    half = count * pitch / 2
    for n in range(count):
        x = -half + n * pitch
        swell = 0.45 + 0.55 * math.sin(math.pi * (n + 0.5) / count)
        r = high * 0.11 * swell
        lb.sweep(m, [(x - pitch * 0.34, r, 0.0), (x + pitch * 0.34, r, 0.0)], [r * 1.15, r * 1.15], 6, "bone", rng=rng)
        lb.sweep(m, [(x, r, 0.0), (x - pitch * 0.2, r + high * 0.3 * swell, 0.0), (x - pitch * 0.55, r + high * 0.46 * swell, 0.0)],
                 [r * 0.5, r * 0.3, r * 0.1], 4, "bone", rng=rng)
        if 2 < n < count - 3 and n % 2 == 0:
            for side in (-1, 1):
                path = [(x, r, side * r), (x, r + high * 0.62 * swell, side * high * 0.42 * swell),
                        (x, high * 0.5 * swell, side * high * 0.8 * swell), (x, -4.0, side * high * 0.9 * swell)]
                lb.sweep(m, path, [r * 0.5, r * 0.42, r * 0.3, r * 0.16], 5, "bone", rng=rng)
    return m


def vista_needles(seed, count, spread, hmin, hmax):
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for n in range(count):
        x = (n - (count - 1) / 2) * spread + rng.uniform(-0.3, 0.3) * spread
        z = rng.uniform(-0.8, 0.8) * spread
        h = rng.uniform(hmin, hmax) * (1.0 if n == count // 2 else 0.65)
        lb.sq_frustum(m, x, z, -4.0, h, h * 0.035, h * 0.008, "native_stone", rng=rng)
    return m


def vista_waist():
    """One of the great figures, a mountain high, to the waist in the white: far off it is only a shape."""
    m = lb.Mesh()
    rng = np.random.RandomState(741)
    stone = "native_stone"
    lb.frustum(m, 0, 0, -8, 190, 66, 78, 9, stone, rng=rng)
    lb.frustum(m, 0, 0, 190, 270, 108, 92, 9, stone, rng=rng)
    lb.frustum(m, 0, 18, 262, 320, 30, 24, 8, stone, rng=rng)
    lb.icosphere(m, (0, 352, 34), 50, stone, rng, 1.2, 0.12)
    for s, down in ((-1, 0.0), (1, 110.0)):
        lb.sweep(m, [(s * 100, 260, 0), (s * 138, 170, 14), (s * 142, down, 62)], [30, 22, 16], 6, stone, rng=rng)
    return m


def vista_table(seed, length, high):
    """A shore that was: a long flat-topped bluff of salt rock on the rim of the world."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    x = -length / 2
    while x < length / 2:
        wide = rng.uniform(0.1, 0.24) * length
        h = high * rng.uniform(0.6, 1.0)
        lb.sq_frustum(m, x + wide / 2, rng.uniform(-0.05, 0.05) * length, -6.0, h, wide * 0.62, wide * 0.5, "rock", rng=rng)
        x += wide * rng.uniform(0.85, 1.05)
    return m


VISTA = [
    ("backbone_a", lambda: vista_backbone(751, 22, 46.0, 150.0), {"min_distance": 700, "max_distance": 1800, "count": [1, 1]}),
    ("backbone_b", lambda: vista_backbone(752, 16, 60.0, 190.0), {"min_distance": 1600, "max_distance": 3400, "count": [0, 1]}),
    ("waist", vista_waist, {"min_distance": 1300, "max_distance": 2900, "count": [1, 1]}),
    ("needles_a", lambda: vista_needles(753, 4, 70.0, 150.0, 340.0), {"min_distance": 700, "max_distance": 2200, "count": [1, 2]}),
    ("needles_b", lambda: vista_needles(754, 2, 130.0, 220.0, 420.0), {"min_distance": 1400, "max_distance": 3600, "count": [1, 1]}),
    ("shore_a", lambda: vista_table(755, 1500.0, 90.0), {"min_distance": 2400, "max_distance": 3900, "count": [2, 3]}),
    ("shore_b", lambda: vista_table(756, 900.0, 60.0), {"min_distance": 2000, "max_distance": 3600, "count": [1, 2]}),
]


# ---------------------------------------------------------------------------------------------------------
# What the game moves: the sealed work and a plate (mods/core/salt_seal_view.gd)
# ---------------------------------------------------------------------------------------------------------

def prop_shutter():
    """One leaf of the sealed work: hinged at the origin, rising +y, its outer face at z = 0 and the rest inward.
    Carved: a moulding round it, a rib with the socket of an eye, three bands of the ancients' relief."""
    m = lb.Mesh()
    own = np.random.RandomState(801)
    b = ground_block((-2.0, -0.45, -0.2), (2.0, 0.95, 7.45), 0.045)
    b.melt([st.slab((0.0, 0.38, 3.6), (1.7, 0.37, 3.6), soft=0.05)])
    heights = [0.0, 2.3, 4.7, 7.2]
    halves = [1.7, 1.35, 0.975, 0.55]
    b.trim(lambda x, y, z: np.abs(x) - np.interp(z, heights, halves))

    def half(z):
        return float(np.interp(z, heights, halves))

    # The moulding round the face; blender's -y is outward.
    for s in (-1.0, 1.0):
        for z0, z1 in zip(heights, heights[1:]):
            b.melt([st.limb((s * (half(z0 + 0.2) - 0.16), 0.0, z0 + 0.2), (s * (half(z1 - 0.2) - 0.16), 0.0, z1 - 0.2), 0.09,
                            0.09)], 0.03)
    for z in (0.18, 7.03):
        b.melt([st.limb((-half(z) + 0.16, 0.0, z), (half(z) - 0.16, 0.0, z), 0.09, 0.09)], 0.03)
    # The courses, a deep shadow line between.
    for z in (2.3, 4.7):
        b.cut([st.slab((0.0, 0.0, z), (2.0, 0.17, 0.07), soft=0.02)], 0.02)
    # The rib up the middle and the eye's socket on it.
    b.melt([st.slab((0.0, -0.05, 3.5), (0.2, 0.16, 3.2), soft=0.06)], 0.04)
    for i in range(14):
        a0, a1 = 2 * math.pi * i / 14, 2 * math.pi * (i + 1) / 14
        b.melt([st.limb((0.66 * math.cos(a0), -0.17, 2.7 + 0.66 * math.sin(a0)), (0.66 * math.cos(a1), -0.17,
                        2.7 + 0.66 * math.sin(a1)), 0.13, 0.13)], 0.05)
    b.cut([st.ball((0.0, -0.3, 2.7), (0.5, 0.2, 0.5))], 0.03)
    # Below: figures bowed towards the rib, one over another.
    for s in (-1.0, 1.0):
        for n, z in enumerate((0.55, 1.45)):
            x = s * (0.85 - 0.05 * n)
            b.melt([st.ball((x - s * 0.12, -0.02, z + 0.56), (0.13, 0.09, 0.14))], 0.02)
            b.melt([st.limb((x + s * 0.12, -0.0, z), (x - s * 0.08, -0.0, z + 0.4), 0.14, 0.09)], 0.03)
            b.melt([st.limb((x - s * 0.04, -0.02, z + 0.3), (x - s * 0.42, -0.02, z + 0.14), 0.05, 0.035)], 0.02)
    # Above: rows of marks, then rays going out from a small ring.
    for n, z in enumerate((3.55, 3.95, 4.35)):
        for s in (-1.0, 1.0):
            x = 0.34
            while x < half(z) - 0.4:
                wide = own.uniform(0.08, 0.24)
                b.cut([st.slab((s * (x + wide / 2), 0.0, z + own.uniform(-0.05, 0.05)), (wide / 2, 0.09, 0.06), soft=0.01)], 0.01)
                x += wide + 0.1
    for i in range(9):
        a = math.pi * (0.06 + 0.88 * i / 8.0)
        b.cut([st.limb((0.34 * math.cos(a), 0.0, 5.35 + 0.34 * math.sin(a)), (0.6 * math.cos(a), 0.0, 5.35 + 1.15 * math.sin(a)),
                       0.045, 0.03)], 0.015)
    b.crack((0.5, 0.0, 5.4), (0.6, 0.2, 1.0), wide=0.06, deep=0.3, wander=0.4, seed=803, size=0.8)
    b.chisel(130, size=0.6, depth=(0.012, 0.045), seed=805)
    b.chips(44, (0.09, 0.3), seed=807)
    b.d += 0.016 * b.noise(0.4, 809)
    sculpted(m, b, 5200, "native_stone", tone=1.04, salt=0.6)
    lb.sweep(m, [(0.0, 2.7, -0.05), (0.0, 2.7, 0.2)], [0.5, 0.5], 10, "native_metal", rng=own)
    return m


def prop_floor():
    """What the leaves stand on: a low eight-sided slab, a ring and spokes cut in it, salt crusted round its rim."""
    m = lb.Mesh()
    rng = np.random.RandomState(821)
    lb.frustum(m, 0, 0, -0.2, 0.14, 4.9, 4.6, 8, "native_stone", rot=math.pi / 8, rng=rng)
    ring = [(2.3 * math.cos(2 * math.pi * i / 16), 0.15, 2.3 * math.sin(2 * math.pi * i / 16)) for i in range(16)]
    lb.sweep(m, ring, [0.09] * 16, 4, "native_metal", closed=True, rng=rng)
    for i in range(6):
        a = 2 * math.pi * (i + 0.5) / 6
        lb.sweep(m, [(math.cos(a) * 2.4, 0.14, math.sin(a) * 2.4), (math.cos(a) * 4.3, 0.14, math.sin(a) * 4.3)], [0.07, 0.05],
                 4, "native_metal", rng=rng)
    for n in range(46):
        a = rng.uniform(0.0, 2.0 * math.pi)
        r = rng.uniform(4.55, 5.5)
        size = rng.uniform(0.2, 0.62)
        chunk(m, math.cos(a) * r, size * 0.12, math.sin(a) * r, size * rng.uniform(1.1, 2.0), size * 0.42, size,
              rng.uniform(0, 3.1), 900 + n, "rock", tilt=rng.uniform(-0.25, 0.25), tint=1.25)
    return m


def prop_ridge(seed, long=8.0):
    """A stretch of pressure ridge, along x: slabs of crust shoved up on edge against one another, knee high."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    x = -long / 2
    n = 0
    while x < long / 2:
        wide = rng.uniform(0.7, 1.7)
        high = rng.uniform(0.18, 0.5) * math.sin(math.pi * min(max((x + long / 2) / long, 0.08), 0.92)) ** 0.5
        for side in (-1, 1):
            chunk(m, x + wide / 2, high * 0.34, side * rng.uniform(0.1, 0.34), wide, 0.09, high * 1.9,
                  rng.uniform(-0.25, 0.25), seed * 41 + n, "scatter", tilt=side * rng.uniform(0.55, 0.95), chips=2,
                  tint=rng.uniform(0.92, 1.0))
            n += 1
        x += wide * rng.uniform(0.75, 1.15)
    return m


def prop_track(seed, long=8.0):
    """A stretch of an old road, along x: two ruts in the crust, packed dark, broken where the salt has grown over."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    for z in (-1.0, 1.0):
        x = -long / 2
        while x < long / 2:
            step = rng.uniform(0.5, 1.4)
            end = min(x + step, long / 2)
            if rng.uniform() < 0.86:
                w = rng.uniform(0.16, 0.28)
                off = z + rng.uniform(-0.05, 0.05)
                tone = rng.uniform(0.46, 0.58)
                pts = [(x, 0.018, off - w), (end, 0.018, off - w * rng.uniform(0.7, 1.2)), (end, 0.018, off + w),
                       (x, 0.018, off + w * rng.uniform(0.7, 1.2))]
                ids = [m.vert(p, (tone, tone, tone * 1.05)) for p in pts]
                m.quad(*ids, "scatter", 1.0, (x, -1.0, off))
            x = end + rng.uniform(0.0, 0.12)
    return m


def prop_round(seed):
    """The old mooring round the party comes down on: small dressed stones laid flush, a hub, three rings and the
    spokes between, some of them gone under the salt. A flat model of its own: the ground climbs over what the
    pieces hold this low, and nothing would be seen. A stone is a flat face, speckled, and a narrow dark side all
    round, which is what makes it a stone and not a stain."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)

    def colour(k):
        return (k, k * 0.93, k * 0.86)

    def stone(point, tone, nu, nv):
        """`point(u, v)` -> (x, z) over the stone, u and v from 0 to 1."""
        top = 0.045
        jitter = [(rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05)) for _ in range((nu + 1) * (nv + 1))]

        def at(i, j):
            x, z = point(i / nu, j / nv)
            if i in (0, nu) or j in (0, nv):
                dx, dz = jitter[j * (nu + 1) + i]
                # The corners are knocked off.
                if i in (0, nu) and j in (0, nv):
                    cx, cz = point(0.5, 0.5)
                    x, z = x + (cx - x) * 0.16, z + (cz - z) * 0.16
                x, z = x + dx, z + dz
            return (x, z)

        def face(corners, k):
            ids = [m.vert((x, y, z), colour(k)) for x, y, z in corners]
            cx = sum(c[0] for c in corners) / 4
            cz = sum(c[2] for c in corners) / 4
            m.quad(*ids, "scatter", 1.0, (cx, -1.0, cz))

        # Each cell has corners of its own: one tone to a cell, a grain and no smooth shading from one to the next.
        for j in range(nv):
            for i in range(nu):
                four = [at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)]
                face([(x, top, z) for x, z in four], tone * rng.uniform(0.93, 1.07))
        rim = [at(i, 0) for i in range(nu)] + [at(nu, j) for j in range(nv)]
        rim += [at(i, nv) for i in range(nu, 0, -1)] + [at(0, j) for j in range(nv, 0, -1)]
        cx, cz = point(0.5, 0.5)
        for n, a in enumerate(rim):
            b = rim[(n + 1) % len(rim)]
            reach = 0.07
            out = [(p[0] + (p[0] - cx) / max(math.hypot(p[0] - cx, p[1] - cz), 0.01) * reach,
                    p[1] + (p[1] - cz) / max(math.hypot(p[0] - cx, p[1] - cz), 0.01) * reach) for p in (a, b)]
            face([(a[0], top, a[1]), (b[0], top, b[1]), (out[1][0], 0.004, out[1][1]), (out[0][0], 0.004, out[0][1])],
                 tone * 0.55)

    def sector(inner, outer, a0, a1):
        def point(u, v):
            r, a = inner + (outer - inner) * v, a0 + (a1 - a0) * u
            return (r * math.cos(a), r * math.sin(a))
        return point

    def cells(long, wide):
        return max(int(round(long / 0.3)), 2), max(int(round(wide / 0.3)), 2)

    for inner, outer, count, gone in ((0.42, 1.0, 6, 0.0), (2.75, 3.5, 20, 0.08), (7.2, 8.0, 44, 0.14),
                                      (10.9, 11.8, 58, 0.3)):
        for i in range(count):
            gap = (0.07 / outer)
            a0, a1 = 2 * math.pi * i / count + gap, 2 * math.pi * (i + 1) / count - gap
            if rng.uniform() < gone:
                continue
            ragged = rng.uniform(-0.08, 0.08)
            stone(sector(inner, outer + ragged, a0, a1), rng.uniform(0.3, 0.4),
                  *cells((a1 - a0) * outer, outer - inner))
    for n in range(12):
        a = 2 * math.pi * n / 12
        for r0, r1, gone in ((3.85, 4.9, 0.05), (5.05, 5.9, 0.15), (6.05, 6.9, 0.2), (8.35, 9.3, 0.25), (9.45, 10.5, 0.4)):
            if rng.uniform() < gone:
                continue

            def point(u, v, r0=r0, r1=r1, a=a):
                r, off = r0 + (r1 - r0) * u, (v - 0.5) * 0.42
                return (r * math.cos(a) - off * math.sin(a), r * math.sin(a) + off * math.cos(a))

            stone(point, rng.uniform(0.3, 0.4), *cells(r1 - r0, 0.42))
    return m


def prop_channel(seed, lumps):
    """Two metres of the channel the ancients cut from a plate to their work, along z: a row of dressed stones on each
    side of a dark bed (the game lays its light in it), with `lumps` of salt grown across."""
    m = lb.Mesh()
    rng = np.random.RandomState(seed)
    chunk(m, 0.0, -0.03, 0.0, 0.5, 0.08, 2.02, 0.0, seed, "native_stone", chips=0, tint=0.6)
    n = 0
    for side in (-1, 1):
        z = -1.0
        while z < 0.7:
            long = min(rng.uniform(0.55, 1.15), 1.0 - z)
            if 1.0 - z - long < 0.35:
                long = 1.0 - z
            high = rng.uniform(0.17, 0.27)
            chunk(m, side * (0.4 + rng.uniform(-0.02, 0.03)), high * 0.3, z + long / 2, rng.uniform(0.26, 0.34), high,
                  long - 0.05, rng.uniform(-0.04, 0.04), seed * 53 + n, "native_stone", tilt=side * rng.uniform(-0.05, 0.1),
                  chips=2, tint=rng.uniform(1.1, 1.3))
            z += long
            n += 1
    for k in range(lumps):
        z = rng.uniform(-0.75, 0.75)
        x = rng.uniform(-0.2, 0.2)
        for j in range(3):
            chunk(m, x + rng.uniform(-0.3, 0.3), 0.07, z + rng.uniform(-0.18, 0.18), rng.uniform(0.2, 0.5), rng.uniform(0.09, 0.17),
                  rng.uniform(0.14, 0.32), rng.uniform(0.0, 3.1), seed * 71 + k * 5 + j, "scatter", tilt=rng.uniform(-0.3, 0.3),
                  chips=2, tint=rng.uniform(0.92, 1.0))
    for k in range(5):
        side = 1 if rng.uniform() < 0.5 else -1
        chunk(m, side * rng.uniform(0.55, 0.85), 0.03, rng.uniform(-0.9, 0.9), rng.uniform(0.15, 0.36), 0.09,
              rng.uniform(0.12, 0.3), rng.uniform(0.0, 3.1), seed * 79 + k, "scatter", chips=2, tint=0.96)
    return m


def prop_plate():
    """A pressure plate: a round stone in a collar, rings cut in its face."""
    m = lb.Mesh()
    rng = np.random.RandomState(831)
    lb.frustum(m, 0, 0, -0.45, 0.3, 1.8, 1.68, 14, "native_stone", rng=rng)
    for r, mat in ((1.25, "native_metal"), (0.62, "native_metal")):
        ring = [(r * math.cos(2 * math.pi * i / 16), 0.31, r * math.sin(2 * math.pi * i / 16)) for i in range(16)]
        lb.sweep(m, ring, [0.06] * 16, 4, mat, closed=True, rng=rng)
    return m


PROPS = [("shutter", prop_shutter), ("floor", prop_floor), ("plate", prop_plate),
         ("ridge_a", lambda: prop_ridge(911)), ("ridge_b", lambda: prop_ridge(912)), ("ridge_c", lambda: prop_ridge(913)),
         ("track_a", lambda: prop_track(921)), ("track_b", lambda: prop_track(922)),
         ("channel_a", lambda: prop_channel(931, 0)), ("channel_b", lambda: prop_channel(932, 0)),
         ("channel_c", lambda: prop_channel(933, 2)), ("round", lambda: prop_round(941))]


def export_props(out_dir):
    folder = os.path.join(out_dir, "props")
    os.makedirs(folder, exist_ok=True)
    materials = lb.make_materials()
    for name, make in PROPS:
        m = make()
        lb.weather_far(m)
        lb._clear_scene()
        lb.export_objects(os.path.join(folder, name + ".glb"), [lb.mesh_object(name, m, materials)])
        print("[prop] %-8s %5d tris" % (name, m.tris()))


def main():
    lb.SPECS.clear()
    lb.catalogue = catalogue
    lb.weather = salt_weather
    lb.SCATTER = SCATTER
    lb.VISTA = VISTA + salt_scenes.VISTA
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--out" not in argv:
        sys.argv += (["--"] if "--" not in sys.argv else []) + ["--out", DEFAULT_OUT]
    lb.main()
    argv = sys.argv[sys.argv.index("--") + 1:]
    export_props(argv[argv.index("--out") + 1])
    # Boxes wherever the carved stone reaches beyond its plain cores, or enemies and chests would not know of it.
    # Last: it reads the models back, and what it loads would rename the materials of an export after it.
    salt_cover.cover(argv[argv.index("--out") + 1])


if __name__ == "__main__":
    main()
