"""The Salt Colossus (the Salt Waste's boss): a sluice that walks. The ancients set it on the white floor to hold back a
water that is long gone. A black hunched mantle for head and shoulders with a small carved face in its hood, two great
open rings where the shoulders would be, long flat arms hung from the bottom of the rings, a pale smooth body scored
with fine slanted lines, and long shins that end in blades with no feet. Pale stone and black stone like old iron, salt
grown up its legs. The one light is amber: its eyes, and the inner rim of the rings, which wakes before a blow.

Modelled in metres at the 12 m of its definition (the game makes it half as large again). Every part belongs to one bone
(army.Kit) for salt_colossus_anim.py, which bakes bones. Blender space: front +Y, up +Z, the creature's right is +X.
"""

import math
import os
import sys

from mathutils import Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import army  # noqa: E402
import salt_kit as salt  # noqa: E402

HEIGHT = 12.0

STONE = "colossus_stone"
DIM = "colossus_dim"
IRON = "colossus_iron"
WORN = "colossus_iron_worn"
GLOW = "charge_salt"  # "charge*": brightens in the game before a blow (EnemyDef.charge)

MATERIALS = dict(salt.MATERIALS)
MATERIALS.update({
    STONE: ((0.52, 0.37, 0.2), 0.0),
    DIM: ((0.24, 0.155, 0.08), 0.0),
    IRON: ((0.036, 0.022, 0.018), 0.0),
    WORN: ((0.1, 0.06, 0.038), 0.0),
    GLOW: ((1.0, 0.45, 0.05), 1.0),
})

SIDES = {"r": 1.0, "l": -1.0}

# Joints of the right side; the left mirrors x.
HIP = Vector((0.66, 0.0, 7.05))
KNEE = Vector((0.98, 0.78, 4.25))
TIP = Vector((1.22, -0.12, 0.0))
RING = Vector((1.98, 0.0, 10.0))  # the middle of a ring
RING_OUT, RING_TUBE = 1.05, 0.31  # to the middle of its tube, and the tube
MOUNT = Vector((1.98, 0.0, 8.72))  # where the arm grips the bottom of its ring
ELBOW = Vector((2.3, -0.32, 6.4))
HAND = Vector((2.46, 0.5, 2.85))  # the tip of the arm's blade
WAIST = Vector((0.0, 0.0, 8.05))
CHEST = Vector((0.0, 0.0, 9.3))
NECK = Vector((0.0, 0.45, 10.9))
FACE = Vector((0.0, 1.08, 11.12))
LINKS = 6  # of the chain an arm hangs on once it comes off its ring


def mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


def _verts(k, since):
    return list(k.m.bm.verts)[since:]


def slab(k, a, b, profile, grooves, chevron=0.0, sides=10, mat=STONE, seed=0.0, rough=0.03, mats=None, thick=1.13):
    """A long flat limb from a to b. profile: [(share of the way, half width, half depth)]; grooves: shares of the way
    where a fine line is cut round it; chevron: how far the middle of every ring lies further along than its edges, so
    the lines run slanted. mats(share) -> material of the band starting there."""
    a, b = Vector(a), Vector(b)
    way = b - a
    length = way.length
    d = way.normalized()
    u = Vector((1.0, 0.0, 0.0))
    u = (u - d * u.dot(d)).normalized()
    v = d.cross(u)

    def size(t):
        for (t0, w0, h0), (t1, w1, h1) in zip(profile, profile[1:]):
            if t <= t1:
                f = max(0.0, (t - t0) / max(t1 - t0, 1e-6))
                return w0 + (w1 - w0) * f, h0 + (h1 - h0) * f
        return profile[-1][1], profile[-1][2]

    half = 0.04 / length
    cuts = [(t, 1.0, False) for t, _, _ in profile if all(abs(t - g) > 2.2 * half for g in grooves)]
    for g in grooves:
        cuts += [(g - half, 1.0, True), (g, 0.92, True), (g + half, 1.0, False)]
    cuts.sort()
    rings, kinds = [], []
    for t, pinch, dim in cuts:
        w, h = size(t)
        ring = salt.ring(a + way * t, u, v, w * pinch * thick, h * pinch * thick, sides, rough=rough, seed=seed)
        if chevron and 0.02 < t < 0.98:
            ring = [p + d * chevron * (1.0 - abs(math.cos(math.tau * (i + 0.5) / sides))) for i, p in enumerate(ring)]
        rings.append(ring)
        kinds.append((t, dim))
    bands = salt.loft(k.m, rings, mat)
    for (t, dim), band in zip(kinds, bands):
        name = DIM if dim else (mats(t) if mats else None)
        if name:
            salt.put(k.m, band, name)


def torus(k, centre, radius, tube, mat, around=26, sides=8, knobs=0, knob_mat=None, depth=1.0, rough=0.05, seed=0.0):
    """A ring standing in the XZ plane. knobs: so many thicker places round it, so that its turning is seen."""
    c = Vector(centre)
    rings = []
    swollen = []
    for i in range(around + 1):
        a = math.tau * (i % around) / around
        out = Vector((math.sin(a), 0.0, math.cos(a)))
        big = knobs and (i % around) % (around // knobs) < 2
        r = tube * (1.2 if big else 1.0) * (1.0 + rough * noise.noise(Vector((math.cos(a) * 3.0 + seed, math.sin(a) * 3.0,
                                                                              seed))))
        swollen.append(big)
        # u x v points along the way round.
        along = Vector((math.cos(a), 0.0, -math.sin(a)))
        v = along.cross(out)
        rings.append(salt.ring(c + out * radius, out, v, r, r * depth, sides, turn=0.0))
    vs = [[k.m.bm.verts.new(p) for p in ring] for ring in rings[:-1]]
    index = k.m._index(mat, mat)
    knob = k.m._index(knob_mat or mat, mat)
    for i in range(around):
        low, high = vs[i], vs[(i + 1) % around]
        for j in range(sides):
            f = k.m.bm.faces.new((low[j], low[(j + 1) % sides], high[(j + 1) % sides], high[j]))
            f.material_index = knob if swollen[i] and swollen[(i + 1) % around] else index
            f.smooth = True


def _torso(k):
    m = k.m

    def band(rows, sides, mat, grooved=True, chevron=0.34):
        """Rings of (z, half width, half depth, y): the lines run down to the middle."""
        rings, dims = [], []
        for i, (z, w, h, y) in enumerate(rows):
            def ring(dz, pinch):
                pts = salt.ring(Vector((0.0, y, z + dz)), Vector((1.0, 0.0, 0.0)), Vector((0.0, 1.0, 0.0)), w * pinch,
                                h * pinch, sides, rough=0.025, seed=z)
                return [p - Vector((0.0, 0.0, chevron * (1.0 - abs(p.x) / max(w, 1e-3)))) for p in pts]

            if grooved and 0 < i < len(rows) - 1:
                rings += [ring(-0.035, 1.0), ring(0.0, 0.94), ring(0.035, 1.0)]
                dims += [True, True, False]
            else:
                rings.append(ring(0.0, 1.0))
                dims.append(False)
        bands = salt.loft(m, rings, mat)
        for dim, faces in zip(dims, bands):
            if dim:
                salt.put(m, faces, DIM)

    k.part("hips")
    band([(6.82, 0.3, 0.24, 0.0), (7.1, 0.66, 0.42, 0.0), (7.5, 0.82, 0.52, 0.0), (7.9, 0.62, 0.45, 0.0),
          (8.3, 0.44, 0.36, 0.0)], 12, STONE)
    # The black stone at its hips, over the joints.
    for s in SIDES.values():
        k.rock((0.4, 0.46, 0.52), mirror(HIP, s) + Vector((s * 0.04, 0.0, 0.08)), IRON, seed=3 + int(s), cuts=4,
               rot=(0, s * 22.0, 0))
        k.rock((0.24, 0.3, 0.4), Vector((s * 0.72, 0.26, 7.42)), WORN, seed=9 + int(s), cuts=4, rot=(10, s * 34.0, 0))
    k.part("chest")
    band([(8.18, 0.42, 0.34, 0.0), (8.55, 0.5, 0.42, 0.02), (9.05, 0.78, 0.56, 0.05), (9.55, 0.98, 0.66, 0.06),
          (10.05, 0.9, 0.6, 0.0), (10.5, 0.6, 0.45, -0.05)], 12, STONE)
    # The line down its breast and belly.
    k.tube([(0.0, 0.66, 9.55), (0.0, 0.57, 9.0), (0.0, 0.42, 8.4), (0.0, 0.46, 7.8), (0.0, 0.52, 7.3)], 0.045, DIM, sides=4)
    # Thick ropes of stone from the waist round to the rings.
    for s in SIDES.values():
        path = salt.Spline([mirror(Vector(p), s) for p in ((0.34, -0.1, 8.2), (1.02, 0.12, 7.42), (1.52, 0.12, 7.72),
                                                          (1.62, 0.02, 8.34), (1.86, 0.0, 8.82))], steps=8)
        points = [path.at(path.length * i / 12)[0] for i in range(13)]
        k.tube(points, 0.11, IRON, sides=6)
        for i in (3, 9):
            k.lump((0.17, 0.17, 0.14), points[i], WORN, rot=(0, s * 30.0, 0), sides=7)


def _mantle(k):
    m = k.m
    k.part("mantle")
    rows = [(9.55, 0.82, 0.62, 0.08), (9.95, 1.22, 0.86, -0.02), (10.45, 1.46, 0.98, -0.18), (10.95, 1.16, 0.96, -0.2),
            (11.35, 0.72, 0.78, -0.02), (11.62, 0.42, 0.55, 0.14)]
    rings = [salt.ring(Vector((0.0, y, z)), Vector((1.0, 0.0, 0.0)), Vector((0.0, 1.0, 0.0)), w, h, 14, rough=0.12,
                       seed=z * 1.3) for z, w, h, y in rows]
    salt.loft(m, rings, IRON)
    # Its hump, high and far back.
    k.rock((1.08, 0.82, 0.86), (0.0, -0.95, 10.9), IRON, seed=5, cuts=6, rough=0.1)
    k.rock((0.55, 0.5, 0.42), (0.12, -1.3, 11.42), IRON, seed=8, cuts=5, rough=0.1)
    # The shoulders: drawn out over the tops of the rings like a heavy cloth, falling from the hood.
    for s in SIDES.values():
        path = salt.Spline([mirror(Vector(p), s) for p in ((0.3, -0.04, 11.75), (1.05, -0.08, 11.45), (1.82, -0.04, 11.4),
                                                          (2.5, -0.02, 11.02), (3.0, 0.0, 10.34))], steps=10)
        wide = [(0.66, 0.34), (0.66, 0.29), (0.58, 0.22), (0.44, 0.18), (0.3, 0.15), (0.16, 0.1), (0.03, 0.03)]
        rings = []
        for i, (depth, thick) in enumerate(wide):
            p, out, side, t = path.frame(path.length * i / (len(wide) - 1))
            # u x v along the way; side is the world's X made square to it, so (out, side) on the right arm.
            u, v = (out, side) if out.cross(side).dot(t) > 0 else (side, out)
            ru, rv = (thick, depth) if u is out else (depth, thick)
            rings.append(salt.ring(p, u, v, ru, rv, 8, rough=0.14, seed=i + s * 7.0))
        salt.loft(m, rings, IRON)
        k.rock((0.34, 0.52, 0.26), mirror(Vector((1.14, -0.06, 11.55)), s), WORN, seed=13 + int(s), cuts=5,
               rot=(0, s * 20.0, 0))
    # The grate of a sluice across its back.
    for x in (-0.62, -0.2, 0.22, 0.64):
        k.tube([(x, -1.62, 10.3), (x * 1.06, -1.86, 10.86), (x, -1.66, 11.42)], 0.085, WORN, sides=6)
    for z, y in ((10.52, -1.8), (11.14, -1.84)):
        k.tube([(-0.86, y + 0.22, z), (0.0, y - 0.06, z), (0.86, y + 0.22, z)], 0.1, WORN, sides=6)
    # The torn hem of the mantle.
    for i, (x, y, z, long) in enumerate(((-1.18, -0.42, 10.15, 1.0), (-0.66, -0.86, 10.1, 1.35), (0.02, -0.98, 10.05, 1.1),
                                         (0.7, -0.84, 10.12, 1.45), (1.2, -0.4, 10.16, 0.9))):
        k.horn([(x, y, z), (x * 1.04, y - 0.12, z - long * 0.55), (x * 1.02, y - 0.06, z - long)], 0.2, IRON, sides=5)
    # Salt grown in its folds and on its shoulders.
    for i, (at, size) in enumerate((((-1.62, -0.06, 11.55), 0.42), ((1.34, -0.3, 11.6), 0.32), ((0.34, -1.16, 11.66), 0.4),
                                    ((-0.5, -0.7, 11.58), 0.26))):
        salt.crystals(m, at, 5, size, seed=40 + i, spread=0.14, lean=0.5)
    # Folds down its breast, one under another.
    for n, (span, top, low, y, r, mat) in enumerate((
            (1.3, 10.95, 10.28, 0.78, 0.15, WORN), (1.18, 10.52, 9.72, 0.8, 0.17, IRON),
            (0.94, 10.1, 9.36, 0.72, 0.14, WORN), (0.7, 9.76, 9.02, 0.58, 0.11, IRON))):
        pts = [(-span, y - 0.42, top), (-span * 0.55, y - 0.04, (top + low) / 2 + 0.06), (0.0, y + 0.14, low),
               (span * 0.55, y - 0.04, (top + low) / 2 + 0.06), (span, y - 0.42, top)]
        k.tube(pts, r, mat, sides=6)
    k.part("head")
    # The hood round its face, drawn up to a point.
    k.tube([(-0.62, 0.7, 10.58), (-0.68, 0.92, 11.22), (-0.42, 0.98, 11.76), (0.0, 0.94, 12.02), (0.42, 0.98, 11.76),
            (0.68, 0.92, 11.22), (0.62, 0.7, 10.58)], 0.21, IRON, sides=7)
    k.rock((0.58, 0.62, 0.48), (0.0, 0.46, 11.56), IRON, seed=21, cuts=5, rough=0.08)
    k.horn([(0.0, 0.6, 11.85), (0.0, 0.35, 12.12), (0.0, -0.08, 12.16)], 0.26, IRON, sides=6)
    # The face: a small mask of pale stone, long and narrow at the chin.
    big = 1.18
    face = [(10.56, 0.06, 0.06), (10.8, 0.23, 0.16), (11.12, 0.36, 0.21), (11.4, 0.35, 0.2), (11.6, 0.18, 0.13)]
    salt.loft(m, [salt.ring(Vector((0.0, FACE.y - 0.06, FACE.z + (z - FACE.z) * big)), Vector((1.0, 0.0, 0.0)),
                            Vector((0.0, 1.0, 0.0)), w * big, h * big, 10, turn=0.0) for z, w, h in face], STONE)
    y = FACE.y + 0.2
    for s in SIDES.values():
        # A heavy brow that drops to the middle, and under it a slit of amber.
        k.tube([(s * 0.43, y - 0.12, 11.45), (s * 0.24, y + 0.05, 11.37), (s * 0.04, y + 0.07, 11.25)], 0.085, IRON,
               sides=5)
        k.lump((0.16, 0.06, 0.058), (s * 0.2, y + 0.02, 11.21), salt.AMBER, rot=(0, -s * 17.0, 0), sides=6)
        for n in range(2):
            k.tube([(s * (0.08 + 0.12 * n), y - 0.02 - 0.05 * n, 10.92), (s * (0.07 + 0.1 * n), y - 0.06 - 0.05 * n,
                                                                        10.72)], 0.025, DIM, sides=4)
    k.tube([(0.0, y + 0.05, 11.28), (0.0, y + 0.11, 11.0), (0.0, y - 0.01, 10.86)], 0.06, STONE, sides=5)


def _ring(k, side, s):
    k.part("ring_" + side)
    c = mirror(RING, s)
    torus(k, c, RING_OUT, RING_TUBE, IRON, around=30, sides=9, knobs=5, knob_mat=WORN, depth=1.1, seed=2.0 + s)
    torus(k, c, RING_OUT - RING_TUBE - 0.02, 0.055, GLOW, around=26, sides=5, rough=0.0)
    for i in range(5):
        a = math.tau * (i + 0.6) / 5
        out = Vector((math.sin(a), 0.0, math.cos(a)))
        for face in (1.0, -1.0):
            k.stud(c + out * RING_OUT + Vector((0.0, face * RING_TUBE * 1.08, 0.0)), 0.13, 0.13, 0.07 * face, STONE,
                   sides=6)


def _icicles(k, s):
    """Salt that ran off the rings and stayed."""
    c = mirror(RING, s)
    for i, (deg, long) in enumerate(((118, 0.75), (136, 0.5), (232, 0.42), (96, 0.45))):
        a = math.radians(deg if s > 0 else 360 - deg)
        root = c + Vector((math.sin(a), 0.0, math.cos(a))) * (RING_OUT + RING_TUBE * 0.82)
        k.horn([root, root + Vector((0.0, 0.03, -long * 0.6)), root + Vector((0.0, 0.0, -long))], 0.11, salt.CRUST,
               sides=5)


def _arm(k, side, s):
    mount, elbow, hand = (mirror(v, s) for v in (MOUNT, ELBOW, HAND))
    k.part("arm_" + side)
    # The collar that grips the ring from below.
    k.rock((0.46, 0.52, 0.34), mount + Vector((0.0, 0.0, -0.2)), IRON, seed=31 + int(s), cuts=5)
    for face in (1.0, -1.0):
        k.horn([mount + Vector((0.0, face * 0.36, -0.2)), mount + Vector((0.0, face * 0.5, 0.2)),
                mount + Vector((0.0, face * 0.3, 0.52))], 0.17, IRON, sides=6)
    slab(k, mount + Vector((0.0, 0.0, -0.28)), elbow,
         [(0.0, 0.3, 0.22), (0.2, 0.4, 0.24), (0.55, 0.36, 0.22), (1.0, 0.26, 0.19)], (0.36, 0.62, 0.8), chevron=0.16,
         seed=4.0 + s, mats=lambda t: IRON if t < 0.3 else None)
    k.lump((0.28, 0.3, 0.3), elbow, WORN, sides=8)
    k.part("fore_" + side)
    slab(k, elbow + Vector((0.0, 0.0, -0.08)), hand,
         [(0.0, 0.27, 0.19), (0.1, 0.42, 0.22), (0.45, 0.4, 0.2), (0.74, 0.44, 0.17), (0.88, 0.36, 0.12),
          (1.0, 0.05, 0.04)], (0.3, 0.52, 0.64, 0.74, 0.83), chevron=0.24, seed=8.0 + s,
         mats=lambda t: WORN if t > 0.83 else None)
    # A black spur behind the elbow, and the salt that has taken to the blade.
    k.horn([elbow + Vector((s * 0.06, -0.16, -0.1)), elbow + Vector((s * 0.12, -0.42, 0.16)),
            elbow + Vector((s * 0.14, -0.5, 0.6))], 0.14, IRON, sides=5)
    for i, t in enumerate((0.72, 0.86)):
        at = elbow.lerp(hand, t) + Vector((s * (0.3 - 0.12 * i), 0.02, 0.0))
        salt.crystals(k.m, at, 4, 0.26, seed=int(s) * 5 + i, spread=0.07, lean=0.6)


def _leg(k, side, s):
    hip, knee, tip = (mirror(v, s) for v in (HIP, KNEE, TIP))
    since = len(k.m.bm.verts)
    k.part("thigh_" + side)
    slab(k, hip + Vector((0.0, 0.0, 0.1)), knee,
         [(0.0, 0.34, 0.32), (0.18, 0.46, 0.36), (0.6, 0.34, 0.27), (1.0, 0.25, 0.22)], (0.2, 0.33, 0.46, 0.7),
         chevron=0.22, seed=12.0 + s, mats=lambda t: WORN if t < 0.19 else None)
    k.lump((0.3, 0.34, 0.34), knee, IRON, sides=8)
    k.part("shin_" + side)
    bulge = knee.lerp(tip, 0.18) + Vector((s * 0.02, 0.04, 0.0))
    slab(k, knee + Vector((0.0, 0.0, -0.06)), bulge,
         [(0.0, 0.25, 0.22), (1.0, 0.4, 0.27)], (), seed=16.0 + s)
    slab(k, bulge, tip,
         [(0.0, 0.4, 0.27), (0.22, 0.33, 0.21), (0.52, 0.25, 0.16), (0.8, 0.2, 0.12), (1.0, 0.03, 0.025)],
         (0.14, 0.62, 0.71), chevron=0.2, seed=17.0 + s, sides=9)
    # A black edge down the back of the blade.
    k.horn([bulge + Vector((s * 0.04, -0.2, 0.3)), bulge.lerp(tip, 0.3) + Vector((s * 0.02, -0.3, 0.0)),
            bulge.lerp(tip, 0.62) + Vector((0.0, -0.17, 0.0))], 0.12, IRON, sides=5)
    k.close()
    legs = _verts(k, since)
    salt.crust(k.m, 2.35, ragged=0.75, seed=3 + int(s), scale=1.4, verts=legs)
    salt.crystals(k.m, knee + Vector((s * 0.2, 0.1, 0.12)), 4, 0.3, seed=int(s) * 9, spread=0.08, lean=0.7)
    for i, (t, n) in enumerate(((0.56, 5), (0.74, 4))):
        at = bulge.lerp(tip, t) + Vector((s * (0.2 - 0.05 * i), 0.03, -0.1))
        salt.crystals(k.m, at, n, 0.34 - 0.06 * i, seed=int(s) * 7 + i, spread=0.1, lean=0.55)


def _chain(k):
    """The links the arms hang on once they come off their rings: folded away inside the collars until then."""
    for side, s in SIDES.items():
        for i in range(LINKS):
            k.part("link_%s%d" % (side, i))
            # Each a little smaller than the last: folded together at one place, equal links would be welded into one.
            torus(k, mirror(MOUNT, s) + Vector((0.0, 0.0, -0.2)), 0.2 - 0.007 * i, 0.07 - 0.002 * i, WORN, around=10,
                  sides=5, rough=0.0)


def build(m):
    """Adds the Colossus to the Model `m` (build_models.py)."""
    k = army.Kit(m, ao=0.6, ao_distance=0.5)
    m.sharp_angle = 50.0  # hard chipped facets on the big masses
    m.paint = salt.paint(0.84, 3.5, 1.5)
    k.joints.update({"hips": Vector((0.0, 0.0, 7.4)), "chest": WAIST, "mantle": CHEST, "head": NECK})
    for side, s in SIDES.items():
        k.joints.update({"ring_" + side: mirror(RING, s), "arm_" + side: mirror(MOUNT, s),
                         "fore_" + side: mirror(ELBOW, s), "thigh_" + side: mirror(HIP, s),
                         "shin_" + side: mirror(KNEE, s)})
        for i in range(LINKS):
            k.joints["link_%s%d" % (side, i)] = mirror(MOUNT, s) + Vector((0.0, 0.0, -0.2))
    _torso(k)
    _mantle(k)
    for side, s in SIDES.items():
        _ring(k, side, s)
        _icicles(k, s)
        _arm(k, side, s)
        _leg(k, side, s)
    _chain(k)
    k.close()
    salt.close(m)
    # Salt lying on whatever faces the sky, in patches.
    salt.crust(m, -10.0, patches=0.08, seed=11)
    missing = [v for v in m.bm.verts if v[k.layer] == 0]
    if missing:
        raise ValueError("salt_colossus: %d vertices have no bone" % len(missing))
