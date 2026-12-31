"""The Holder (mods/core/threshold_holder.gd), the boss of the Threshold: the last of the station's guards. A colossus of
cracked grey stone and old dark metal, bowed by what it carries. Its left arm is wound to the shoulder in chains that
run back to the black hole; the right hand is bare, huge, and fights. Under a torn stone cowl it has no face: a black
hole of its own, a thin ring of amber light and a few stones circling it.

The stone is carved by formula (stone.py), one block for every bone; chains, straps and rags are plain meshes. The
vertex colours carry the worn edges and the hollows, the materials the colours. Posed and baked by
threshold_holder_anim.py.

Modelled in metres at the size of its definition (13 high; the game makes it half as large again).
Blender space: front +Y, up +Z, the creature's right is +X.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \\
        --python tools/blender/threshold_holder.py -- [--out mods/core/models] [--still FILE.png]

--still draws the rest pose from four sides and bakes nothing.
"""

import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

sys.path.append(os.path.dirname(os.path.abspath(__file__)))

import build_models as bm  # noqa: E402
import stone  # noqa: E402

NAME = "threshold_holder"

# The surfaces: (colour as it is seen lit, emission). Their names are what the game keeps.
STONE = "hold_stone"
COWL = "hold_cowl"
DARK = "hold_metal"
RUST = "hold_rust"
CHAIN = "hold_chain"
VOID = "hold_void"
RING = "charge_hold_ring"
MATERIALS = {
    STONE: ((0.245, 0.255, 0.28), 0.0),
    COWL: ((0.14, 0.148, 0.175), 0.0),
    DARK: ((0.085, 0.078, 0.082), 0.0),
    RUST: ((0.16, 0.105, 0.075), 0.0),
    CHAIN: ((0.19, 0.175, 0.175), 0.0),
    VOID: ((0.0012, 0.0012, 0.0016), 0.0),
    RING: ((1.0, 0.45, 0.07), 1.6),
}


def v(x, y, z):
    return Vector((x, y, z))


def mirror(p, s):
    return Vector((p.x * s, p.y, p.z))


# Joints. Right side; the left arm has its own, pulled back by the chain.
CORE = v(0.0, -0.2, 5.3)
CHEST = v(0.0, -0.1, 6.3)
NECK = v(0.0, 1.0, 9.9)
FACE = v(0.0, 2.75, 10.45)
HIP = v(1.65, -0.3, 5.1)
KNEE = v(2.3, 0.65, 2.85)
ANKLE = v(2.45, -0.1, 0.95)
SHOULDER_R = v(3.55, 0.45, 9.35)
ELBOW_R = v(5.1, 0.6, 6.25)
WRIST_R = v(4.75, 1.95, 3.45)
SHOULDER_L = v(-3.55, 0.35, 9.35)
ELBOW_L = v(-5.45, -0.75, 7.15)
WRIST_L = v(-5.7, -2.85, 5.45)
# Where the chain leaves the left fist, running back to the hole (the game draws it from here).
GRIP = v(-5.75, -3.75, 5.2)
# Where that chain meets the deck behind it: the game's own chain goes on from here (Fx.TAIL), so this end stays put
# whatever the body does.
TAIL = v(-6.6, -7.0, 0.3)
# The stones round the face: how far out, and the tilt of their ring.
ORBIT = 2.15
ORBIT_TILT = math.radians(12.0)
ORBS = 5
FINGERS = 4


def orbit_point(k, turn=0.0):
    a = math.tau * k / ORBS + turn + 0.5
    p = v(math.cos(a) * ORBIT, math.sin(a) * ORBIT * 0.62, 0.0)
    # Low in front, so that none passes before the face.
    p.z = math.cos(a) * math.sin(ORBIT_TILT) * ORBIT - 1.45 * math.sin(a) + 0.1 * math.sin(a * 3.0)
    return FACE + p


def finger_line(k):
    """The right hand's finger k (0: by the thumb): knuckle, middle joint, tip."""
    x = 3.75 + 0.66 * k
    return v(x, 2.55, 2.55 - 0.05 * k), v(x + 0.06, 3.25, 1.62), v(x + 0.05, 3.05, 0.62 + 0.09 * abs(k - 1.5))


def left_finger_line(k):
    """The left fist's finger k, from the top: knuckle, middle joint, tip, curled round the chain."""
    z = 6.2 - 0.6 * k
    return v(-6.45, -3.3, z), v(-6.2, -4.15, z - 0.08), v(-5.35, -4.05, z - 0.12)


# --- Making parts ------------------------------------------------------------------------------------------------

class Parts:
    def __init__(self):
        self.made = []   # (object or Bits, bone)

    def add(self, what, bone):
        self.made.append((what, bone))


def box(points, room):
    """The corners of the box round the points, `room` metres to spare."""
    pts = np.array([tuple(p) for p in points], float)
    return pts.min(axis=0) - room, pts.max(axis=0) + room


def block(low, high, step=0.075):
    return stone.Block(np.array(low, float) - 0.25, np.array(high, float) + 0.25, step=step)


def weather(b, seed, chips=26, cracks=(), chisel=40, bite=(0.1, 0.24), grain=1.0):
    """What the ages do: flat cuts, bites out of the edges, splits, and a fine unevenness."""
    b.d += (b.noise(0.8, seed) * 0.014 * grain).astype(np.float32)
    b.d += (b.noise(1.9, seed + 1) * 0.045 * grain).astype(np.float32)
    if chisel:
        b.chisel(chisel, size=0.9, depth=(0.02, 0.08), seed=seed + 2)
    for through, way, wide, deep in cracks:
        b.crack(through, way, wide=wide, deep=deep, seed=seed + 3, size=1.2, wander=0.3)
    if chips:
        b.chips(chips * 2 // 3, size=bite, seed=seed + 4)


def lump(at, size, seed, planes=11):
    return stone.rock(at, size, seed, planes)


def torus(at, major, minor, rot, name, surface, sides=40, tube=8):
    mesh = bpy.data.meshes.new(name)
    work = bmesh.new()
    rings = []
    turn = rot.to_matrix() if hasattr(rot, "to_matrix") else rot
    for i in range(sides):
        a = math.tau * i / sides
        ring = []
        for j in range(tube):
            c = math.tau * j / tube
            p = Vector(((major + math.cos(c) * minor) * math.cos(a), math.sin(c) * minor,
                        (major + math.cos(c) * minor) * math.sin(a)))
            ring.append(work.verts.new(at + turn @ p))
        rings.append(ring)
    for i in range(sides):
        for j in range(tube):
            work.faces.new((rings[i][j], rings[(i + 1) % sides][j], rings[(i + 1) % sides][(j + 1) % tube],
                            rings[i][(j + 1) % tube]))
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    bmesh.ops.triangulate(work, faces=work.faces)
    work.to_mesh(mesh)
    work.free()
    return plain(mesh, name, surface)


def sphere(at, radius, name, surface, detail=4):
    mesh = bpy.data.meshes.new(name)
    work = bmesh.new()
    bmesh.ops.create_icosphere(work, subdivisions=detail, radius=radius, matrix=Matrix.Translation(at))
    bmesh.ops.triangulate(work, faces=work.faces)
    work.to_mesh(mesh)
    work.free()
    return plain(mesh, name, surface)


def plain(mesh, name, surface):
    mesh.materials.append(stone.material(surface))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    stone.keep(mesh, np.zeros(len(mesh.vertices)), np.zeros(len(mesh.vertices)))
    return obj


def big_link(bits, at, along, flat, long=1.35, wide=0.82, wire=0.19, surface=CHAIN):
    """One link of a chain thicker than a man: a flattened loop, `along` its length, `flat` across it."""
    along, flat = along.normalized(), flat.normalized()
    ring = []
    reach = long * 0.5 - wide * 0.5
    for k in range(12):
        a = math.tau * (k + 0.5) / 12
        ahead = math.cos(a)
        p = at + along * ((reach if ahead > 0 else -reach) + wide * 0.5 * ahead) + flat * (wide * 0.5 * math.sin(a))
        ring.append((*p, wire))
    bits.tube(ring, surface, sides=5, steps=1, close=True)


def chain_line(bits, points, long=1.25, wide=0.78, wire=0.18, surface=CHAIN):
    """Links one into the next along a line through the points."""
    line = [Vector(p[:3]) for p in stone.curve([tuple(p) for p in points], 24)]
    pitch = long - 3.1 * wire
    gone, want = 0.0, 0.0
    for n, (a, b) in enumerate(zip(line, line[1:])):
        gone += (b - a).length
        if gone < want:
            continue
        way = (b - a).normalized()
        side = way.cross(v(0, 0, 1) if abs(way.z) < 0.9 else v(1, 0, 0)).normalized()
        if int(round(want / pitch)) % 2:
            side = way.cross(side)
        big_link(bits, b, way, side, long, wide, wire, surface)
        want += pitch


def coil(bits, a, b, r0, r1, turns, start=0.0, **how):
    """The chain wound round a limb from a to b."""
    axis = (b - a).normalized()
    u = axis.orthogonal().normalized()
    w = axis.cross(u)
    points = []
    steps = int(turns * 10) + 1
    for i in range(steps):
        t = i / (steps - 1)
        ang = start + math.tau * turns * t
        r = r0 + (r1 - r0) * t
        points.append(a.lerp(b, t) + (u * math.cos(ang) + w * math.sin(ang)) * r)
    chain_line(bits, points, **how)


def rag(bits, top, width, drop, seed, surface=COWL, lean=(0.0, -0.3)):
    """A torn strip hanging from `top`: flat, ragged at its end."""
    rng = random.Random(seed)
    rings = []
    rows = 9
    for i in range(rows):
        t = i / (rows - 1)
        # Eaten away down its length, to a point at the end.
        half = width * 0.5 * (1.0 - 0.8 * t ** 1.6) * rng.uniform(0.68, 1.18)
        aside = rng.uniform(-0.12, 0.12) + 0.18 * math.sin(t * 6.0 + seed)
        at = top + v(aside + lean[0] * t, lean[1] * t + 0.14 * math.sin(t * 5.0 + seed), -drop * t)
        thick = 0.09 * (1.0 - 0.5 * t)
        tear = drop * 0.1 * rng.uniform(-1.0, 1.0) if i >= rows - 3 else 0.0
        rings.append([at + v(-half, -thick, tear), at + v(half, -thick, -tear),
                      at + v(half, thick, -tear), at + v(-half, thick, tear)])
    bits.rings(rings, surface)


# --- The body ----------------------------------------------------------------------------------------------------

def pelvis(parts):
    b = block((-3.0, -2.3, 3.2), (3.0, 2.0, 6.9))
    b.melt([stone.ball(CORE, (2.35, 1.6, 1.3))])
    b.melt([stone.limb((0, -0.25, 5.4), (0, -0.05, 6.5), 1.55, 1.65)], k=0.6)
    b.melt([stone.limb(mirror(HIP, s), CORE, 1.05, 1.0) for s in (-1, 1)], k=0.4)
    # The plates that hang over its thighs, front and back.
    for at, half, tilt in (((0.0, 1.5, 4.3), (0.85, 0.22, 1.15), (-8, 0, 0)),
                           ((-1.55, 1.3, 4.6), (0.6, 0.22, 0.9), (-8, -14, 0)),
                           ((1.6, 1.3, 4.55), (0.62, 0.22, 0.95), (-8, 13, 0)),
                           ((0.0, -1.85, 4.45), (1.2, 0.24, 1.05), (9, 0, 0))):
        b.melt([stone.slab(at, half, rot=tilt, soft=0.12)], k=0.1)
    for x in (-0.3, 0.3):
        b.cut([stone.limb((x, 1.8, 5.1), (x * 1.2, 1.75, 3.2), 0.07, 0.09)])
    weather(b, 11, chips=34, cracks=[((0.4, 0, 4.4), (1, 0, 0.35), 0.06, 0.3)])
    parts.add(b.carve(2000, STONE), "pelvis")
    belt = block((-3.0, -2.2, 5.2), (3.0, 2.0, 6.5))
    belt.melt([stone.ball((0, -0.2, 5.82), (2.5, 1.82, 0.62))])
    belt.cut([stone.ball((0, -0.2, 5.82), (2.0, 1.35, 1.6))])
    belt.trim(lambda x, y, z: np.abs(z - 5.82) - 0.36)
    belt.cut([lump((2.3, 0.9, 6.1), 0.5, 3), lump((-1.2, -2.0, 5.6), 0.45, 5)])
    weather(belt, 13, chips=14, chisel=0)
    parts.add(belt.carve(800, DARK), "pelvis")


def chest(parts):
    b = block((-4.9, -3.3, 6.0), (4.9, 2.9, 12.0))
    b.melt([stone.limb((0, -0.1, 6.5), (0, 0.15, 7.6), 1.6, 2.0)])
    b.melt([stone.ball((0, 0.15, 8.35), (2.95, 1.95, 1.85))], k=0.6)
    # The bowed back: higher than the head is, and humped to the left, where the weight pulls.
    b.melt([stone.ball((-0.35, -0.75, 9.75), (2.75, 1.85, 1.55))], k=0.7)
    b.melt([stone.ball(mirror(v(3.0, 0.2, 9.25), s), (1.55, 1.45, 1.3)) for s in (-1, 1)], k=0.55)
    b.melt([lump((-1.3, -1.7, 10.4), (1.5, 1.1, 0.9), 21), lump((1.5, -1.5, 9.9), (1.2, 1.0, 0.85), 23),
            lump((0.2, -2.2, 8.6), (1.3, 0.8, 1.0), 25)], k=0.12)
    # Breast plates of the carving, and the groove between them.
    b.melt([stone.slab((s * 1.35, 1.75, 8.6), (1.05, 0.32, 0.8), rot=(-14, s * 9, -s * 16), soft=0.22)
            for s in (-1, 1)], k=0.2)
    b.cut([stone.limb((0, 2.4, 9.3), (0, 2.25, 7.2), 0.12, 0.08)], k=0.15)
    for z in (6.95, 7.45):
        b.cut([stone.limb((-1.7, 1.55, z + 0.2), (0.0, 2.0, z - 0.12), 0.08, 0.09),
               stone.limb((0.0, 2.0, z - 0.12), (1.7, 1.55, z + 0.2), 0.09, 0.08)], k=0.08)
    # Where the neck sets in, under the cowl.
    b.cut([stone.ball((0, 2.45, 10.45), (1.2, 1.2, 1.15))], k=0.3)
    weather(b, 31, chips=60, chisel=90, cracks=[((0.7, 0, 8.6), (1.0, 0.0, -0.55), 0.09, 0.5),
                                                 ((-2.4, 0, 9.0), (0.55, 0.3, 1.0), 0.07, 0.4),
                                                 ((0, -1.6, 9.0), (0.3, 1.0, 0.25), 0.06, 0.35)])
    carved = b.carve(5200, STONE)
    # A yoke and straps of old dark metal, lying on the stone.
    straps = block((-4.6, -3.2, 6.4), (4.6, 2.8, 11.6), step=0.07)
    lines = [
        [(-3.3, 1.2, 10.2), (-1.7, 1.9, 9.45), (0.0, 2.4, 8.1), (1.6, 2.0, 7.2), (2.4, 1.0, 6.7)],
        [(3.2, 1.2, 10.1), (2.2, 1.7, 9.5), (1.3, 2.2, 9.0)],
        [(-3.4, -0.2, 10.7), (-1.6, -1.9, 10.9), (0.6, -2.3, 10.2), (2.0, -2.0, 8.6), (2.2, -0.9, 7.0)],
    ]
    for points in lines:
        line = b.cling([(*p, 0.0) for p in points], off=0.04)
        for (x0, y0, z0, _), (x1, y1, z1, _) in zip(line, line[1:]):
            straps.melt([stone.limb((x0, y0, z0), (x1, y1, z1), 0.17, 0.17)])
    for at in ((0.0, 2.45, 8.1), (-2.5, 1.6, 9.9), (2.0, 1.95, 9.35)):
        straps.melt([stone.ball(at, (0.42, 0.3, 0.42))], k=0.05)
        straps.cut([stone.ball((at[0], at[1] + 0.3, at[2]), 0.16)])
    weather(straps, 37, chips=20, chisel=0)
    parts.add(carved, "chest")
    parts.add(straps.carve(1400, RUST), "chest")
    # The collar that holds the chain: a heavy half ring of metal on the left shoulder.
    iron = block((-5.0, -1.9, 8.6), (-1.6, 2.0, 11.6), step=0.07)
    iron.melt([stone.ball((-3.25, 0.25, 9.75), (1.75, 1.7, 1.25))])
    iron.cut([stone.ball((-3.25, 0.25, 9.3), (1.48, 1.45, 1.35))])
    iron.trim(lambda x, y, z: 9.55 - z + 0.25 * (x + 3.3))
    iron.cut([lump((-4.6, 1.3, 10.4), 0.55, 41), lump((-2.0, -1.0, 10.6), 0.5, 43)])
    weather(iron, 39, chips=18, chisel=0)
    parts.add(iron.carve(800, DARK), "chest")


def cowl(parts):
    at = v(0.0, 2.3, 10.75)
    b = block((-3.1, -0.3, 8.4), (3.1, 5.2, 13.4))
    b.melt([stone.ball(at, (2.12, 1.85, 1.92))])
    b.melt([stone.limb(mirror(v(1.3, 1.7, 10.9), s), mirror(v(2.45, 1.2, 9.55), s), 0.75, 0.42) for s in (-1, 1)],
           k=0.5)
    b.melt([stone.limb((0, 1.9, 11.9), (0, 0.6, 12.55), 1.15, 0.35)], k=0.5)
    b.melt([stone.limb(mirror(v(1.35, 2.5, 10.6), s), mirror(v(1.75, 2.1, 9.35), s), 0.5, 0.36) for s in (-1, 1)],
           k=0.35)
    # The opening, deep and wider than high at the bottom; what hangs under the chin is cut away.
    b.cut([stone.ball((0, 3.45, 10.4), (1.55, 1.8, 1.55))], k=0.12)
    b.cut([stone.ball((0, 3.4, 9.3), (1.15, 1.6, 0.9))], k=0.3)
    b.cut([stone.ball((0, 2.75, 10.45), 1.32)], k=0.1)
    b.trim(lambda x, y, z: 9.0 - z + 0.14 * np.abs(x))
    # Folds of the cloth it was carved as.
    for s in (-1, 1):
        for a, c, r in (((0.55, 3.75, 11.85), (1.55, 2.7, 9.6), 0.1), ((0.25, 2.5, 12.55), (1.85, 1.6, 10.3), 0.12),
                        ((0.75, 1.0, 12.2), (1.6, 0.8, 10.0), 0.14)):
            b.cut(stone.root([(a[0] * s, a[1], a[2], r), ((a[0] + c[0]) * 0.56 * s, (a[1] + c[1]) * 0.51,
                                                          (a[2] + c[2]) * 0.5, r), (c[0] * s, c[1], c[2], r * 0.7)]),
                  k=0.1)
    # Torn: bites out of the rim, one big.
    b.cut([lump((1.45, 3.75, 11.2), (0.6, 0.7, 0.55), 51), lump((-0.45, 4.0, 11.95), (0.42, 0.5, 0.36), 53),
           lump((-1.75, 3.0, 9.7), (0.5, 0.55, 0.6), 55), lump((0.35, 0.3, 12.7), (0.5, 0.45, 0.4), 57)])
    weather(b, 61, chips=24, chisel=26, cracks=[((0.3, 2.0, 11.5), (1.0, 0.25, 0.35), 0.06, 0.4)])
    parts.add(b.carve(3000, COWL), "head")
    bits = stone.Bits()
    for x, y, z, w, drop, seed in ((-1.7, 2.2, 9.55, 0.75, 1.9, 1), (-1.2, 2.8, 9.3, 0.5, 1.2, 2),
                                   (1.65, 2.35, 9.5, 0.7, 2.3, 3), (1.15, 2.9, 9.3, 0.45, 0.9, 4)):
        rag(bits, v(x, y, z), w, drop, seed, lean=(x * 0.12, 0.25))
    parts.add(bits, "head")


def face(parts):
    parts.add(sphere(FACE, 0.98, "void", VOID), "head")
    tilt = Matrix.Rotation(math.radians(14.0), 3, "Y") @ Matrix.Rotation(math.radians(-7.0), 3, "X")
    parts.add(torus(FACE, 1.2, 0.06, tilt, "ring", RING, sides=48, tube=6), "ring")
    parts.add(torus(FACE, 1.03, 0.022, tilt, "inner", RING, sides=48, tube=5), "ring")
    for k in range(ORBS):
        at = orbit_point(k)
        size = 0.34 + 0.11 * ((k * 3) % 4) / 3.0
        b = block(at - v(0.7, 0.7, 0.7), at + v(0.7, 0.7, 0.7), step=0.05)
        b.melt([lump(at, (size * 1.15, size, size * 0.9), 70 + k, planes=9)])
        weather(b, 80 + k, chips=0, chisel=8)
        parts.add(b.carve(160, STONE), "orb%d" % k)


def legs(parts):
    for side, s in (("l", -1.0), ("r", 1.0)):
        hip, knee, ankle = mirror(HIP, s), mirror(KNEE, s), mirror(ANKLE, s)
        t = block(*box((hip, knee), 1.6))
        t.melt([stone.limb(hip, knee, 1.12, 0.86)])
        t.melt([lump(hip.lerp(knee, 0.35) + v(s * 0.3, 0.2, 0), (0.95, 0.9, 1.1), 91)], k=0.25)
        weather(t, 93 + int(s), chips=14, chisel=20, cracks=[(tuple(hip.lerp(knee, 0.5)), (0.3, 0.2, 1.0), 0.05, 0.3)])
        parts.add(t.carve(850, STONE), "thigh_" + side)
        sh = block(*box((knee, ankle), 1.8))
        sh.melt([stone.limb(knee, ankle, 0.82, 1.12)])
        sh.melt([stone.ball(knee + v(0, 0.55, 0.05), (0.72, 0.5, 0.85))], k=0.12)
        sh.melt([stone.ball(ankle + v(0, 0.05, 0.25), (1.2, 1.15, 0.7))], k=0.2)
        sh.cut([stone.limb(knee + v(-0.9, 0.95, -0.75), knee + v(0.9, 0.95, -0.75), 0.11, 0.11)])
        weather(sh, 95 + int(s), chips=18, chisel=24)
        parts.add(sh.carve(1100, STONE), "shin_" + side)
        greave = block(ankle - v(1.6, 1.6, 1.6), ankle + v(1.6, 1.6, 1.9), step=0.07)
        greave.melt([stone.ball(ankle + v(0, 0.05, 0.6), (1.28, 1.25, 0.3))])
        greave.cut([stone.ball(ankle + v(0, 0.05, 0.6), (0.9, 0.9, 1.0))])
        weather(greave, 97 + int(s), chips=8, chisel=0)
        parts.add(greave.carve(320, DARK), "shin_" + side)
        f = block(ankle - v(1.9, 1.6, 1.4), ankle + v(1.9, 2.4, 0.6))
        base = v(ankle.x, ankle.y + 0.45, 0.45)
        f.melt([stone.slab(base, (1.05, 1.35, 0.45), rot=(0, 0, -s * 9), soft=0.3)])
        f.melt([lump(base + v(s * 0.55, 1.25, -0.05), (0.55, 0.65, 0.42), 101),
                lump(base + v(-s * 0.45, 1.35, -0.08), (0.5, 0.6, 0.4), 103),
                lump(base + v(0, -0.9, 0.15), (0.8, 0.7, 0.55), 105)], k=0.15)
        f.trim(lambda x, y, z: -z)
        weather(f, 107 + int(s), chips=12, chisel=10)
        f.trim(lambda x, y, z: -z)
        parts.add(f.carve(600, STONE), "foot_" + side)


def arm(parts, side, shoulder, elbow, wrist, seed):
    u = block(*box((shoulder, elbow), 1.7))
    u.melt([stone.limb(shoulder, elbow, 1.05, 0.78)])
    u.melt([stone.ball(shoulder.lerp(elbow, 0.34), (1.05, 1.05, 1.15))], k=0.45)
    weather(u, seed, chips=16, chisel=26)
    parts.add(u.carve(1000, STONE), "arm_" + side)
    f = block(*box((elbow, wrist), 2.0))
    f.melt([stone.limb(elbow, wrist, 0.82, 0.95)])
    f.melt([stone.ball(elbow.lerp(wrist, 0.62), (1.22, 1.2, 1.3))], k=0.55)
    f.melt([lump(elbow + (elbow - wrist).normalized() * 0.35, (0.85, 0.85, 0.8), seed + 3)], k=0.15)
    weather(f, seed + 5, chips=22, chisel=34,
            cracks=[(tuple(elbow.lerp(wrist, 0.45)), tuple((wrist - elbow).normalized() + v(0.4, 0.1, 0)), 0.05, 0.35)])
    parts.add(f.carve(1500, STONE), "fore_" + side)


def bands(parts, bone, a, b, spots, r, surface=DARK):
    """Metal rings shrunk round a limb."""
    axis = (b - a).normalized()
    turn = v(0, 1, 0).rotation_difference(axis).to_matrix()
    for i, t in enumerate(spots):
        parts.add(torus(a.lerp(b, t), r, 0.17, turn, "band%s%d" % (bone, i), surface, sides=20, tube=5), bone)


def right_hand(parts):
    palm = (WRIST_R + finger_line(1)[0]) * 0.5 + v(0.1, 0.1, 0.0)
    h = block(*box((palm,), 2.4), step=0.065)
    h.melt([stone.limb(WRIST_R, palm + v(0, 0.25, -0.25), 0.9, 1.05)])
    h.melt([stone.slab(palm + v(0, 0.18, -0.2), (1.35, 0.55, 0.78), rot=(-26, 0, 0), soft=0.42)], k=0.35)
    h.melt([stone.ball(finger_line(k)[0], 0.46) for k in range(FINGERS)], k=0.2)
    weather(h, 121, chips=6, chisel=18, bite=(0.08, 0.18))
    parts.add(h.carve(1200, STONE), "hand_r")
    f = block(v(2.8, 1.5, 0.0), v(6.6, 4.2, 3.3), step=0.055)
    for k in range(FINGERS):
        knuckle, middle, tip = finger_line(k)
        f.melt([stone.limb(knuckle, middle, 0.36, 0.3), stone.limb(middle, tip, 0.3, 0.22)])
        f.cut([stone.ball(middle + v(0, 0.33, 0.06), (0.36, 0.08, 0.07))])
        f.melt([stone.ball(middle + v(0, 0.1, 0), 0.3)], k=0.05)
    weather(f, 123, chips=0, chisel=10, grain=0.3)
    parts.add(f.carve(1400, STONE), "fing_r")
    t = block(v(2.0, 1.2, 0.6), v(4.8, 4.4, 4.0), step=0.055)
    t.melt(stone.root([(4.0, 1.9, 3.0, 0.5), (3.05, 2.55, 2.45, 0.38), (2.95, 3.2, 1.7, 0.24)]))
    weather(t, 125, chips=0, chisel=5, grain=0.3)
    parts.add(t.carve(420, STONE), "thumb_r")


def left_hand(parts):
    palm = v(-5.95, -3.35, 5.35)
    h = block(*box((palm,), 2.0), step=0.06)
    h.melt([stone.limb(WRIST_L, palm, 0.88, 0.95)])
    h.melt([stone.slab(palm + v(-0.28, -0.1, 0), (0.55, 0.72, 1.12), rot=(0, 0, 8), soft=0.38)], k=0.35)
    weather(h, 131, chips=10, chisel=12)
    parts.add(h.carve(850, STONE), "hand_l")
    for k in range(FINGERS):
        knuckle, middle, tip = left_finger_line(k)
        f = block(*box((knuckle, middle, tip), 0.6), step=0.045)
        f.melt([stone.limb(knuckle, middle, 0.33, 0.28), stone.limb(middle, tip, 0.28, 0.2),
                stone.ball(middle, 0.29)], k=0.04)
        weather(f, 133 + k, chips=0, chisel=4, grain=0.3)
        parts.add(f.carve(280, STONE), "fl%d" % k)
    t = block(v(-7.2, -4.8, 4.4), v(-4.4, -2.4, 7.2), step=0.05)
    t.melt(stone.root([(-5.6, -2.95, 6.2, 0.42), (-5.05, -3.6, 6.55, 0.32), (-5.0, -4.3, 6.1, 0.2)]))
    weather(t, 139, chips=0, chisel=4, grain=0.3)
    parts.add(t.carve(320, STONE), "thumb_l")


def chains(parts):
    """Wound from the wrist to the shoulder of the left arm, thicker than a man."""
    upper = stone.Bits()
    coil(upper, SHOULDER_L.lerp(ELBOW_L, 0.12), SHOULDER_L.lerp(ELBOW_L, 0.96), 1.36, 1.1, 1.75, start=0.6)
    parts.add(upper, "coil_u")
    fore = stone.Bits()
    coil(fore, ELBOW_L.lerp(WRIST_L, 0.06), ELBOW_L.lerp(WRIST_L, 0.94), 1.16, 1.3, 2.4, start=2.0)
    parts.add(fore, "coil_f")
    hand = stone.Bits()
    # Round the wrist, through the fist, and out behind it: where the game's chain takes over.
    coil(hand, WRIST_L.lerp(ELBOW_L, 0.08), WRIST_L + v(-0.1, -0.35, -0.05), 1.12, 1.05, 1.0, start=4.2,
         long=1.05, wide=0.66, wire=0.15)
    chain_line(hand, [v(-4.6, -2.7, 4.6), v(-5.65, -3.75, 5.2), GRIP + v(0.0, -0.75, 0.0)], long=1.3, wide=0.82)
    parts.add(hand, "coil_h")
    # From the fist down to the deck behind, where the game's chain takes over: stretched after the fist (anim).
    tail = stone.Bits()
    chain_line(tail, [GRIP + v(0.0, 0.2, 0.0), GRIP.lerp(TAIL, 0.5) + v(0.0, 0.0, -0.7), TAIL], long=1.3, wide=0.82,
               wire=0.19)
    parts.add(tail, "tail")
    # What has slipped off it and hangs.
    loose = stone.Bits()
    chain_line(loose, [ELBOW_L + v(-0.9, -0.2, -0.3), ELBOW_L + v(-1.2, -0.7, -2.0), ELBOW_L + v(-0.75, -1.5, -3.0),
                       ELBOW_L + v(-0.4, -1.9, -2.2)], long=0.95, wide=0.6, wire=0.13)
    parts.add(loose, "loop")


def cape(parts):
    """The rags of what it wore, down its back."""
    groups = {}
    for x, y, z, w, drop, seed in ((-2.75, -1.45, 9.9, 0.72, 3.4, 11), (-2.05, -2.15, 10.2, 0.8, 5.0, 17),
                                   (-1.25, -2.55, 10.0, 0.66, 3.7, 12), (-0.45, -2.75, 9.8, 0.9, 5.6, 18),
                                   (0.4, -2.7, 9.9, 0.62, 3.0, 13), (1.2, -2.55, 10.0, 0.85, 5.9, 14),
                                   (2.0, -2.15, 9.9, 0.7, 4.0, 19), (2.7, -1.5, 9.8, 0.66, 2.9, 15),
                                   (0.55, -2.4, 11.0, 0.6, 1.8, 16)):
        bone = "cape0" if x < -0.8 else ("cape1" if x < 0.9 else "cape2")
        bits = groups.setdefault(bone, stone.Bits())
        rag(bits, v(x, y, z), w, drop, seed, lean=(x * 0.08, -0.75))
    for bone, bits in groups.items():
        parts.add(bits, bone)


def build():
    parts = Parts()
    pelvis(parts)
    chest(parts)
    cowl(parts)
    face(parts)
    legs(parts)
    arm(parts, "r", SHOULDER_R, ELBOW_R, WRIST_R, 141)
    arm(parts, "l", SHOULDER_L, ELBOW_L, WRIST_L, 151)
    bands(parts, "fore_r", ELBOW_R, WRIST_R, (0.72, 0.93), 1.1)
    bands(parts, "arm_r", SHOULDER_R, ELBOW_R, (0.66,), 0.98, RUST)
    right_hand(parts)
    left_hand(parts)
    chains(parts)
    cape(parts)
    return parts


# --- One mesh ----------------------------------------------------------------------------------------------------

def join(parts):
    """All parts as one object, each vertex tagged with its bone, coloured with the wear of the stone."""
    bones = []
    made = []
    for what, bone in parts.made:
        obj = what.make() if isinstance(what, stone.Bits) else what
        if bone not in bones:
            bones.append(bone)
        layer = obj.data.attributes.new("bone", "INT", "POINT")
        layer.data.foreach_set("value", np.full(len(obj.data.vertices), bones.index(bone) + 1, np.int32))
        made.append(obj)
    obj = stone.finish(made, NAME, reach=1.3)
    paint(obj, 1.0, 9.0)
    return obj, bones


def paint(obj, low, tall):
    """The vertex colours the game multiplies its surfaces by: worn edges, dark hollows, blotches of age; darker
    from `low` down than `tall` metres above it."""
    mesh = obj.data
    colors = mesh.color_attributes[bm.COLOR_LAYER]
    flat = np.empty(len(mesh.loops) * 4, np.float32)
    colors.data.foreach_get("color", flat)
    flat = flat.reshape(-1, 4)
    corners = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", corners)
    # Blotches of age, the same for both runs of the script.
    mottle = np.array([noise.noise(p.co * 0.55) + 0.5 * noise.noise(p.co * 1.9 + Vector((7.0, 3.0, 1.0)))
                       for p in mesh.vertices], np.float32)[corners]
    edge, open_ = 1.0 - flat[:, 0], flat[:, 1]
    light = (0.44 + 0.34 * open_ + 0.42 * edge) * (1.0 + 0.2 * mottle)
    # Darker towards the ground, warmer and paler up where the light of the hole has reached it.
    high = np.array([p.co.z for p in mesh.vertices], np.float32)[corners]
    light *= 0.86 + 0.2 * np.clip((high - low) / tall, 0.0, 1.0)
    out = np.ones((len(corners), 4), np.float32)
    out[:, 0] = np.clip(light * (1.0 + 0.02 * edge), 0.0, 1.0)
    out[:, 1] = np.clip(light, 0.0, 1.0)
    out[:, 2] = np.clip(light * (1.04 - 0.03 * edge), 0.0, 1.0)
    colors.data.foreach_set("color", out.ravel())
    for poly in mesh.polygons:
        poly.use_smooth = True
    mesh.set_sharp_from_angle(angle=math.radians(24.0))
    mesh.update()


def surfaces():
    for name, (color, glow) in MATERIALS.items():
        bm._material(name, color, glow)


def still(obj, path):
    """The rest pose from four sides, for the eye alone."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 900, 1000
    scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.045, 0.05, 0.075, 1.0)
    for name, rot, energy, color in (("sun", (48, 0, 150), 3.2, (1.0, 0.86, 0.68)),
                                     ("fill", (60, 0, -70), 1.1, (0.55, 0.66, 1.0))):
        light = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
        light.data.energy, light.data.color = energy, color
        light.rotation_euler = [math.radians(a) for a in rot]
        scene.collection.objects.link(light)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 15.5
    scene.collection.objects.link(cam)
    scene.camera = cam
    for i, turn in enumerate((0.0, 45.0, 120.0, 180.0)):
        a = math.radians(turn)
        cam.location = (math.sin(a) * 40.0, math.cos(a) * 40.0, 8.5)
        cam.rotation_euler = (math.radians(87.0), 0.0, math.pi - a)
        scene.render.filepath = path.replace(".png", "_%d.png" % i)
        bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    surfaces()
    obj, bones = join(build())
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print("[models] %s: %d triangles, %d vertices, %d bones" % (NAME, tris, len(obj.data.vertices), len(bones)))
    if "--still" in argv:
        still(obj, os.path.abspath(argv[argv.index("--still") + 1]))
        return
    import threshold_holder_anim
    threshold_holder_anim.animate(obj, bones, out)


if __name__ == "__main__":
    main()
