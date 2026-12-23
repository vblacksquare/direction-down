"""The Rotten Tree (the first planet's boss): a huge half-dead tree that got up. A crooked trunk hunched forward, one
side of it stripped to pale wood; a long lean arm of twisted boughs ending in twig fingers and a heavy club of a burl
on the other side; legs of braided roots that spread over the ground; a broken crown, one tall dead spar, a snapped
bough; a face that is only holes and cracks in the bark; moss and vines hanging off it. The one accent is a weak light
of rot deep in the hollow of its chest (and a glint in its eye holes). No red: that is the colour of danger.

Modelled in metres at its size in the game (the top is the 7.2 of its definition, so the game does not scale it).
Every vertex carries two bones and the share of the second (BONE_LAYERS), and what hangs carries where it hangs from
(ANCHOR_LAYER) and how far down (HANG_LAYER): treant_anim.py poses all of it.
Blender space: front +Y, up +Z, the creature's right is +X.
"""

import math

from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

HEIGHT = 7.2

# Materials: (linear RGB, emission). Used in the game as they are (not the recoloured "body" and "neon").
MATERIALS = {
    "bark": ((0.128, 0.066, 0.03), 0.0),  # warm: under the planet's cold light anything less reads as stone
    "bark_dark": ((0.046, 0.024, 0.014), 0.0),
    "heartwood": ((0.27, 0.175, 0.09), 0.0),
    "hollow": ((0.004, 0.005, 0.006), 0.0),
    "tree_moss": ((0.066, 0.08, 0.028), 0.0),
    "moss_rag": ((0.095, 0.105, 0.04), 0.0),
    "fungus": ((0.2, 0.175, 0.14), 0.0),
    "rot_light": ((0.13, 0.46, 0.31), 0.95),
    "rot_spore": ((0.3, 0.66, 0.5), 1.0),
}

SIDES = {"r": 1.0, "l": -1.0}
# Joints of the two arms (shoulder, elbow, wrist) and legs (hip, knee, ankle): the sides are not alike.
ARMS = {
    "r": (Vector((1.42, 0.05, 4.82)), Vector((2.55, -0.28, 3.32)), Vector((2.6, 0.5, 1.72))),
    "l": (Vector((-1.45, -0.02, 4.68)), Vector((-2.25, -0.05, 3.3)), Vector((-2.3, 0.62, 2.0))),
}
LEGS = {
    "r": (Vector((0.68, -0.14, 2.28)), Vector((1.16, 0.45, 1.36)), Vector((1.2, -0.08, 0.38))),
    "l": (Vector((-0.74, -0.14, 2.24)), Vector((-1.2, 0.4, 1.32)), Vector((-1.26, -0.18, 0.4))),
}
PELVIS = Vector((0.04, -0.14, 2.3))
WAIST = Vector((0.08, -0.14, 3.05))
NECK = Vector((-0.1, 0.05, 4.8))
JAW = Vector((-0.12, 0.6, 5.08))
CROWN = Vector((-0.32, 0.05, 6.0))
BOUGH = Vector((0.55, -0.3, 5.25))
BRANCH = Vector((0.45, -0.8, 4.75))
FALL_EDGE = Vector((0.0, 0.9, 0.0))

BONES = ["pelvis", "chest", "head", "jaw", "eye_r", "eye_l", "heart", "crown", "bough", "branch"] + [
    "%s_%s" % (part, side) for side in SIDES
    for part in ("upper", "fore", "hand", "fingers", "thigh", "shin", "foot", "toes", "heel")]
BONE_LAYERS = ("bone", "bone_second", "bone_share")
ANCHOR_LAYER, HANG_LAYER = "hang_anchor", "hang_length"


class Grower:
    """Adds parts to the Model and says which bones hold them."""

    def __init__(self, m):
        self.m = m
        verts = m.bm.verts.layers
        self.bone = verts.int.new(BONE_LAYERS[0])
        self.second = verts.int.new(BONE_LAYERS[1])
        self.share = verts.float.new(BONE_LAYERS[2])
        self.anchor = verts.float_vector.new(ANCHOR_LAYER)
        self.drop = verts.float.new(HANG_LAYER)
        self.surface = None

    def vert(self, p, held):
        """A new vertex held by `held`: a bone, or (bone, bone, share of the second)."""
        v = self.m.bm.verts.new(p)
        self.hold(v, held)
        return v

    def hold(self, v, held):
        a, b, share = held if isinstance(held, tuple) else (held, held, 0.0)
        v[self.bone], v[self.second], v[self.share] = BONES.index(a) + 1, BONES.index(b) + 1, share

    def give(self, name):
        """Every vertex added since the last call belongs to bone `name`."""
        for v in self.m.bm.verts:
            if v[self.bone] == 0:
                self.hold(v, name)

    def face(self, verts, mat):
        f = self.m.bm.faces.new(verts)
        f.material_index = self.m._index(mat, mat)
        return f

    def tube(self, points, radii, held, mat="bark", segments=9, rough=0.07, seed=0, twist=0.12, scale=(1.0, 1.0),
             cracks=(), paint=None, caps=(True, True)):
        """A limb of wood through `points`, a radius each; held: a bone for all or one per point. Its sides are large
        flat planes a little out of round (`rough`). cracks: (side, first ring, last ring, depth) grooves running
        along it. paint(centre, normal) -> material or None repaints a face. Returns the rings."""
        points = [Vector(p) for p in points]
        held = held if isinstance(held, list) else [held] * len(points)
        side = Vector((1, 0, 0))
        rings = []
        for i, p in enumerate(points):
            way = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            if abs(side.dot(way)) > 0.9:
                side = Vector((0, 1, 0))
            side = (side - way * side.dot(way)).normalized()
            up = way.cross(side)
            ring = []
            for k in range(segments):
                a = math.tau * k / segments + twist * i
                r = radii[i] * (1.0 + rough * noise.noise(Vector((k * 1.9 + seed * 5.3, i * 0.45, seed * 2.1))) * 2.2)
                for crack, first, last, depth in cracks:
                    if k == crack and first <= i <= last:
                        r *= 1.0 - depth * (1.0 if first < i < last else 0.45)
                ring.append(self.vert(p + side * (math.cos(a) * r * scale[0]) + up * (math.sin(a) * r * scale[1]),
                                      held[i]))
            rings.append(ring)
        faces = []
        for i, (a, b) in enumerate(zip(rings, rings[1:])):
            for k in range(segments):
                n = (k + 1) % segments
                faces.append(self.face((a[k], a[n], b[n], b[k]), mat))
        for ring, at, h, wanted in ((rings[0], 0, held[0], caps[0]), (rings[-1], -1, held[-1], caps[1])):
            if wanted:
                tip = self.vert(points[at], h)
                for k in range(segments):
                    a, b = ring[k], ring[(k + 1) % segments]
                    faces.append(self.face((b, a, tip) if at == 0 else (a, b, tip), mat))
        if paint:
            for f in faces:
                f.normal_update()
                name = paint(f.calc_center_median(), f.normal)
                if name:
                    f.material_index = self.m._index(name, name)
        return rings

    def twig(self, points, radius, bone, mat="bark", segments=5, tip=0.07, seed=0):
        """A bare branch or a root, thinning to a point."""
        n = len(points)
        radii = [radius * (1.0 - (1.0 - tip) * i / (n - 1)) for i in range(n)]
        self.tube(points, radii, bone, mat, segments, 0.08, seed or len(self.m.bm.verts) % 19, 0.2, caps=(False, True))

    def splinters(self, at, axis, radius, bone, count=6, long=0.45, seed=0):
        """The pale torn end of a snapped bough."""
        at, axis = Vector(at), Vector(axis).normalized()
        side = axis.orthogonal().normalized()
        for k in range(count):
            a = math.tau * k / count + seed
            out = side * math.cos(a) + axis.cross(side) * math.sin(a)
            high = long * (0.45 + 0.55 * abs(math.sin(k * 2.3 + seed)))
            base = at + out * radius * 0.62
            self.tube([base - axis * 0.08, base + axis * high * 0.5 + out * 0.02, base + axis * high + out * 0.06],
                      [radius * 0.42, radius * 0.24, 0.012], bone, "heartwood" if k % 3 else "bark", 4, 0.05,
                      seed + k, caps=(False, True))

    def knot(self, at, size, bone, mat="bark", seed=0, cuts=3):
        """A burl: a chipped lump of wood."""
        self.m.rock(size, at, mat=mat, seed=seed, cuts=cuts, rough=0.16, detail=1)
        self.give(bone)

    def hang(self, anchor, length, width, bone, mat="moss_rag", lean=(0.0, 0.0), rings=4, seed=0):
        """A strand of moss or a dead vine hanging from `anchor`, which rides on `bone`. It hangs down whatever the
        bone does (treant_anim.py)."""
        anchor = Vector(anchor)
        way = Vector((math.cos(seed * 2.4), math.sin(seed * 2.4), 0.0))
        across = way.cross(Vector((0, 0, 1)))
        loops = []
        for i in range(rings):
            u = i / (rings - 1)
            wide = width * (1.0 - 0.8 * u * u) * (1.0 + 0.25 * math.sin(i * 2.9 + seed * 5.1))
            centre = anchor + Vector((lean[0] * u, lean[1] * u, -length * u)) + way * (0.05 * math.sin(u * 6.0 + seed))
            loop = []
            for offset in (way * wide, across * wide * 0.28 - way * wide * 0.4, -across * wide * 0.28 - way * wide * 0.4):
                v = self.vert(centre + offset, bone)
                v[self.anchor] = anchor
                v[self.drop] = max(length * u, 0.001)
                loop.append(v)
            loops.append(loop)
        for a, b in zip(loops, loops[1:]):
            for k in range(3):
                self.face((a[k], b[k], b[(k + 1) % 3], a[(k + 1) % 3]), mat)
        self.face((loops[-1][0], loops[-1][2], loops[-1][1]), mat)

    # ------------------------------------------------------------ on the skin of the trunk

    def take_surface(self):
        """What holes and cracks are laid on from now: everything built so far."""
        self.m.bm.normal_update()
        self.surface = BVHTree.FromBMesh(self.m.bm)

    def on_front(self, x, z, proud=0.0):
        """The point of the surface seen from the front at (x, z), `proud` metres out of it."""
        for step in range(20):  # past the edge of the trunk: in to where there is bark again
            hit = self.surface.ray_cast(Vector((x * (1.0 - 0.05 * step), 6.0, z)), Vector((0, -1, 0)))
            if hit[0] is not None:
                return hit[0] + Vector((0.0, proud, 0.0))
        raise ValueError("no surface at x %.2f z %.2f" % (x, z))

    def hole(self, centre, outline, rings, held, fill, ragged=0.0):
        """A hole in the bark seen from the front: `outline` [(x, z)...] around `centre` (x, z), and rings from the
        outside in of (size next to the outline, how proud of the bark, material of the band up to the next ring).
        `fill` closes the middle. held(x, z) says which bones hold a vertex. ragged: how unevenly torn the lips are."""
        cx, cz = centre
        loops = []
        for i, (size, proud, _) in enumerate(rings):
            loop = []
            for k, (x, z) in enumerate(outline):
                torn = noise.noise(Vector((k * 1.7 + cx * 3.0, i * 1.3, cz))) * 2.0 if ragged else 0.0
                wide, out = size * (1.0 + ragged * torn), proud * max(0.0, 1.0 + 3.0 * ragged * torn)
                loop.append(self.vert(self.on_front(cx + x * wide, cz + z * wide, out), held(x * wide, z * wide)))
            loops.append(loop)
        n = len(outline)
        for i in range(len(loops) - 1):
            for k in range(n):
                j = (k + 1) % n
                self.face((loops[i][k], loops[i + 1][k], loops[i + 1][j], loops[i][j]), rings[i][2])
        middle = self.vert(self.on_front(cx, cz, rings[-1][1] + 0.01), held(0.0, 0.0))
        for k in range(n):
            self.face((loops[-1][k], middle, loops[-1][(k + 1) % n]), fill)

    def crack(self, points, width, bone, mat="bark_dark"):
        """A deep crack: a dark sliver along [(x, z)...] on the front, pointed at both ends."""
        fine = []
        for (x0, z0), (x1, z1) in zip(points, points[1:]):
            steps = max(2, int(math.hypot(x1 - x0, z1 - z0) / 0.16))
            fine += [(x0 + (x1 - x0) * i / steps, z0 + (z1 - z0) * i / steps) for i in range(steps)]
        fine.append(points[-1])
        left, right = [], []
        for i, (x, z) in enumerate(fine):
            (x0, z0), (x1, z1) = fine[max(i - 1, 0)], fine[min(i + 1, len(fine) - 1)]
            way = Vector((x1 - x0, z1 - z0)).normalized()
            wide = width * 0.5 * math.sin(math.pi * (i + 0.35) / (len(fine) - 0.3))
            jag = 0.045 * math.sin(i * 2.7 + x * 9.0)
            left.append(self.vert(self.on_front(x - way.y * (wide + jag), z + way.x * (wide + jag), 0.035), bone))
            right.append(self.vert(self.on_front(x + way.y * (wide - jag), z - way.x * (wide - jag), 0.035), bone))
        for i in range(len(fine) - 1):
            f = self.face((left[i], right[i], right[i + 1], left[i + 1]), mat)
            f.normal_update()
            if f.normal.y < 0:
                f.normal_flip()


def _paint(co):
    """Bark: long calm streaks, darker and damper towards the ground."""
    streak = 0.93 + 0.2 * noise.noise(Vector((co.x * 1.9, co.y * 1.9, co.z * 0.45)))
    low = 0.6 + 0.4 * max(0.0, min(1.0, (co.z - 0.2) / 4.2))
    v = streak * low
    return (v, v * 0.99, v * 0.98)


def build(m):
    """Adds the tree's parts to the Model `m` (build_models.py)."""
    m.sharp_angle = 62.0  # large planes, and few vertex ids: a smaller animation texture
    m.ao = 0.65
    m.ao_distance = 0.6
    m.paint = _paint
    g = Grower(m)
    _trunk(m, g)
    _head(m, g)
    _chest_hollow(m, g)
    _crown(m, g)
    _arm_bough(m, g)
    _arm_burl(m, g)
    for side in SIDES:
        _leg(m, g, side)
    # quads may have a face turned the wrong way round a twisted ring
    for f in m.bm.faces:
        f.smooth = True


def _trunk(m, g):
    p, c = "pelvis", "chest"

    def paint(centre, normal):
        # One flank stripped of its bark: pale dead wood, with a torn edge.
        angle = math.atan2(normal.x, normal.y)
        up = (centre.z - 1.9) / 3.2
        wide = 0.85 * math.sin(math.pi * up) ** 0.7 if 0.0 < up < 1.0 else 0.0  # pointed at both ends
        edge = 0.45 * noise.noise(centre * 1.9)
        if abs(angle - (-1.2 + 0.35 * (up - 0.5) + edge)) < wide:
            return "heartwood"
        if normal.z > 0.55 and centre.z > 4.6:
            return "tree_moss"
        return None

    g.tube([(0.04, -0.14, 1.7), (0.05, -0.15, 2.15), (0.12, -0.14, 2.65), (0.14, -0.16, 3.15), (0.02, -0.14, 3.65),
            (-0.08, -0.14, 4.15), (-0.14, -0.2, 4.65), (-0.16, -0.28, 5.05), (-0.12, -0.36, 5.38), (-0.1, -0.4, 5.55)],
           [0.62, 1.04, 0.92, 0.9, 1.04, 1.16, 1.27, 1.15, 0.72, 0.28],
           [p, p, (p, c, 0.25), (p, c, 0.6), c, c, c, c, c, c], segments=13, rough=0.09, seed=3, twist=0.09,
           scale=(1.16, 0.93), cracks=((3, 1, 6, 0.2), (8, 3, 8, 0.18), (11, 0, 4, 0.16)), paint=paint)
    # roots that climbed the trunk and died there: two thick ones, wound the same way, not a cage
    for start, turns, thick, z0, z1 in ((0.3, 0.75, 0.2, 1.75, 4.5), (2.9, 0.6, 0.15, 1.9, 4.2), (4.6, -0.45, 0.17, 2.4, 5.0)):
        points = []
        for i in range(8):
            u = i / 7
            z = z0 + (z1 - z0) * u
            wide = 0.74 + 0.52 * max(0.0, min(1.0, (z - 2.9) / 1.5)) + (0.18 if z < 2.4 else 0.0)
            a = start + math.tau * turns * u
            points.append((0.02 + math.sin(a) * wide * 1.12, -0.16 + math.cos(a) * wide * 0.92, z))
        held = [p if q[2] < 2.5 else (p, c, 0.6) if q[2] < 3.3 else c for q in points]
        g.tube(points, [thick * (0.45 + 0.55 * math.sin(math.pi * (i + 0.6) / 8.2)) for i in range(8)], held, "bark", 6,
               0.1, seed=int(start * 7), twist=0.25)
    # burls
    g.knot((1.0, 0.25, 4.95), (0.55, 0.45, 0.4), c, seed=21)
    g.knot((0.75, -0.85, 3.9), (0.42, 0.36, 0.5), c, seed=8)
    g.knot((-0.95, -0.75, 4.75), (0.6, 0.5, 0.46), c, seed=13)
    g.knot((-0.35, -1.15, 4.3), (0.34, 0.3, 0.36), c, "bark_dark", seed=30)
    # clumps of moss on the hump and the shoulders
    for x, y, z, r, h in ((1.0, -0.05, 5.38, 0.5, 0.16), (-1.05, -0.18, 5.34, 0.62, 0.2), (0.25, -0.85, 5.3, 0.55, 0.2),
                          (-0.45, -0.95, 4.95, 0.45, 0.22)):
        m.rock((r, r * 0.85, h * 0.75), (x, y, z - h * 0.15), rot=(0, x * 16, 0), mat="tree_moss",
               seed=int(z * 10 + x * 7), cuts=4, rough=0.36, detail=1)
        g.give(c)
    # pale shelves of dead fungus, down one flank only
    for at, out, size, bone in (((1.08, -0.2, 3.55), (1, 0.1), 0.36, c), ((1.05, -0.05, 3.2), (1, 0.25), 0.26, c),
                                ((0.92, -0.1, 2.85), (1, 0.15), 0.2, p)):
        at, out = Vector(at), Vector((out[0], out[1], 0)).normalized()
        turn = math.degrees(math.atan2(-out.x, out.y))
        m.cone(size * 0.62, size, size * 0.2, at + out * size * 0.4, rot=(8, 0, turn), mat="fungus", segments=7)
        g.give(bone)
    # old broken stubs on the back
    for base, tip, r in (((0.5, -0.95, 3.3), (0.95, -1.7, 3.55), 0.24), ((-0.55, -0.9, 3.75), (-0.8, -1.6, 3.7), 0.2)):
        a, b = Vector(base), Vector(tip)
        g.tube([a, a.lerp(b, 0.6), b], [r * 1.25, r, r * 0.85], c, "bark", 7, 0.08, seed=int(a.z * 9), caps=(False, False))
        g.splinters(b, b - a, r * 0.85, c, 5, 0.3, seed=int(a.z))
    # moss hanging off the hump, a ragged curtain
    for i, (x, y, z, long, wide) in enumerate(((0.92, -0.74, 4.85, 1.45, 0.26), (-0.08, -1.3, 4.55, 1.85, 0.34),
                                              (-0.9, -0.95, 4.58, 1.35, 0.3), (1.28, -0.3, 4.6, 0.8, 0.18),
                                              (-1.4, -0.14, 4.45, 1.05, 0.2))):
        g.hang((x, y, z), long, wide, c, seed=i + 1)


def _head(m, g):
    """The upper trunk, which carries the face and snapped off at the top. It is a piece of its own: it can split
    from the rest."""
    h = "head"
    g.tube([(-0.1, -0.14, 4.5), (-0.1, 0.16, 4.95), (-0.1, 0.34, 5.38), (-0.13, 0.33, 5.82), (-0.2, 0.22, 6.14)],
           [0.95, 0.94, 0.8, 0.62, 0.44], h, segments=11, rough=0.08, seed=8, twist=0.07, scale=(1.08, 0.98),
           cracks=((5, 1, 4, 0.22),), caps=(True, False))
    top = Vector((-0.2, 0.22, 6.14))
    g.splinters(top, (0.1, -0.2, 1.0), 0.43, h, 7, 0.3, seed=1)
    g.face([g.vert(top + Vector((math.sin(a) * 0.43, math.cos(a) * 0.4, 0.02)), h)
            for a in (math.tau * -k / 8 for k in range(8))], "heartwood")
    g.take_surface()

    # the eyes: two hollows that do not match, the lids of bark sagging outwards
    def held(x, z):
        return h

    left = [(-0.2, 0.08), (-0.08, 0.17), (0.09, 0.15), (0.19, 0.04), (0.17, -0.1), (0.04, -0.15), (-0.13, -0.14),
            (-0.22, -0.05)]
    right = [(-0.15, 0.1), (-0.01, 0.13), (0.12, 0.05), (0.17, -0.08), (0.08, -0.13), (-0.05, -0.1), (-0.16, -0.01)]
    for centre, outline in (((-0.46, 5.57), left), ((0.24, 5.5), right)):
        g.hole(centre, outline, [(1.45, 0.0, "bark"), (1.08, 0.13, "bark_dark"), (0.9, 0.05, "hollow"),
                                 (0.5, 0.04, "hollow")], held, "hollow")
    for bone, x, z, r in (("eye_l", -0.44, 5.54, 0.055), ("eye_r", 0.23, 5.475, 0.04)):
        at = g.on_front(x, z, 0.08)
        m.blob((r, r * 0.7, r * 1.15), at, mat="rot_spore", detail=1)
        g.give(bone)
    # brows: ridges of bark, high by the nose and drooping far out, so it looks worn and sorry
    for points, radius in (([(-0.08, 5.8), (-0.3, 5.82), (-0.55, 5.74), (-0.78, 5.53)], 0.125),
                           ([(-0.02, 5.74), (0.18, 5.72), (0.4, 5.62), (0.58, 5.42)], 0.105)):
        g.tube([g.on_front(x, z, 0.07) for x, z in points], [radius * 0.55, radius, radius * 0.85, radius * 0.3], h,
               "bark", 6, 0.1, seed=int(radius * 90), twist=0.2)
    g.take_surface()
    # the ridge that parts them, split
    g.tube([g.on_front(-0.08, 5.74, 0.02), g.on_front(-0.1, 5.46, 0.14), g.on_front(-0.14, 5.22, 0.04)],
           [0.07, 0.13, 0.08], h, "bark", 5, 0.1, seed=41)
    g.take_surface()

    # the mouth: a long torn crack that opens downwards
    def mouth(x, z):
        drop = max(0.0, min(1.0, (0.02 - z) / 0.1))
        return (h, "jaw", drop) if drop else h

    g.hole((-0.13, 5.06), [(-0.34, -0.05), (-0.2, 0.06), (-0.05, 0.11), (0.08, 0.04), (0.24, 0.07), (0.31, -0.02),
                           (0.17, -0.09), (0.05, -0.2), (-0.09, -0.13), (-0.22, -0.16)],
           [(1.35, 0.0, "bark"), (1.05, 0.11, "bark_dark"), (0.86, 0.045, "hollow")], mouth, "hollow")
    # cracks running from the face down the wood
    g.crack([(-0.62, 5.36), (-0.58, 5.12), (-0.66, 4.9), (-0.6, 4.68)], 0.07, h)
    g.crack([(0.34, 5.3), (0.42, 5.08), (0.37, 4.88)], 0.055, h)
    g.crack([(0.02, 6.06), (-0.04, 5.95), (0.02, 5.86)], 0.06, h)
    # a beard of moss and dead roots off the lower lip
    for i, (x, z, long, wide) in enumerate(((-0.42, 5.0, 0.9, 0.12), (-0.22, 4.88, 0.75, 0.15), (0.14, 4.95, 0.55, 0.11))):
        g.hang(g.on_front(x, z, 0.08), long, wide, "jaw", seed=i + 11, rings=5)
    g.hang((-0.82, 0.5, 5.45), 0.9, 0.12, h, seed=16)
    g.hang((0.62, 0.55, 5.9), 0.55, 0.09, h, seed=17)


def _chest_hollow(m, g):
    """The one light of it: deep in a hole rotted into its chest."""
    c = "chest"
    g.take_surface()
    outline = [(-0.14, 0.64), (0.12, 0.52), (0.34, 0.3), (0.42, -0.04), (0.3, -0.34), (0.14, -0.56),
               (-0.14, -0.54), (-0.32, -0.28), (-0.42, 0.04), (-0.34, 0.38)]
    centre = (0.12, 3.7)
    g.hole(centre, outline, [(1.55, 0.0, "bark"), (1.14, 0.19, "bark"), (0.98, 0.1, "bark_dark"),
                             (0.8, 0.05, "hollow"), (0.4, 0.035, "hollow")], lambda x, z: c, "hollow", ragged=0.2)
    heart = g.on_front(centre[0] - 0.03, centre[1] - 0.08, 0.04)
    m.rock((0.21, 0.13, 0.29), heart, rot=(0, 14, 0), mat="rot_light", seed=5, cuts=3, rough=0.24, detail=1)
    g.give("heart")
    # pale splinters where the wood tore
    for x, z, dx, dz in ((-0.34, 4.12, 0.1, -0.24), (0.52, 3.42, -0.24, 0.08), (-0.22, 3.2, 0.06, 0.22)):
        a, b = g.on_front(x, z, 0.1), g.on_front(x + dx, z + dz, 0.0) + Vector((0.0, 0.12, 0.0))
        g.tube([a, a.lerp(b, 0.5), b], [0.085, 0.05, 0.006], c, "heartwood", 4, 0.05, seed=int(z * 10), caps=(False, True))
    # ribs of dead wood across the hole, the light behind them
    front = heart.y + 0.2
    for a, b, r in (((-0.22, 4.3), (0.4, 3.3), 0.07), ((0.46, 3.92), (0.12, 3.62), 0.045)):
        mid = Vector(((a[0] + b[0]) / 2, front + 0.02, (a[1] + b[1]) / 2))
        g.tube([g.on_front(a[0], a[1], 0.08), mid, g.on_front(b[0], b[1], 0.08)], [r, r * 1.15, r * 0.7], c, "bark", 5,
               0.1, seed=int(r * 300), twist=0.3)
    # cracks running out of it
    g.take_surface()
    g.crack([(0.46, 4.22), (0.6, 4.44), (0.64, 4.7), (0.76, 4.9)], 0.09, c)
    g.crack([(0.04, 2.98), (0.12, 2.74), (0.06, 2.52), (0.14, 2.3)], 0.09, c)
    g.crack([(0.66, 3.5), (0.84, 3.32), (0.86, 3.1)], 0.07, c)
    g.crack([(-0.62, 4.5), (-0.56, 4.05), (-0.68, 3.6), (-0.6, 3.05)], 0.085, c)
    g.crack([(-0.82, 3.55), (-0.74, 3.2), (-0.8, 2.75)], 0.06, c)
    g.hang(g.on_front(-0.26, 4.2, 0.12), 0.6, 0.09, c, seed=21)


def _crown(m, g):
    """Broken: one tall dead spar on the left, a snapped bough low on the right, one long branch drooping behind."""
    c, b, d = "crown", "bough", "branch"
    # the spar: the highest thing on it, standing clear of the head so that it reads far off
    g.tube([(-0.55, 0.0, 5.55), (-1.22, -0.1, 6.0), (-1.26, -0.22, 6.55), (-1.66, -0.24, 6.88), (-1.62, -0.34, HEIGHT - 0.06)],
           [0.44, 0.33, 0.27, 0.2, 0.11], c, "bark", 7, 0.1, seed=2, twist=0.25, caps=(False, True))
    g.splinters((-1.62, -0.34, HEIGHT - 0.24), (0.1, -0.2, 1.0), 0.1, c, 3, 0.16, seed=5)
    g.twig([(-1.22, -0.1, 6.0), (-1.8, 0.08, 6.08), (-2.08, 0.04, 6.46), (-2.55, 0.14, 6.56)], 0.16, c)
    g.twig([(-1.26, -0.22, 6.52), (-0.84, -0.52, 6.66), (-0.74, -0.74, 6.98)], 0.1, c)
    # the second spar, out of the hump behind the left shoulder
    g.twig([(-0.9, -0.55, 5.0), (-1.45, -0.85, 5.6), (-1.5, -1.0, 6.15), (-1.95, -1.05, 6.55)], 0.3, c, tip=0.1,
           segments=7, seed=9)
    g.twig([(-1.46, -0.86, 5.62), (-2.0, -0.72, 5.82), (-2.45, -0.8, 6.2)], 0.11, c)
    # the snapped bough
    end = Vector((1.82, -0.36, 6.0))
    g.tube([(0.5, -0.3, 5.1), (1.02, -0.45, 5.62), (1.45, -0.42, 5.9), end], [0.4, 0.33, 0.29, 0.26], b, "bark", 8, 0.1,
           seed=14, caps=(False, False))
    g.splinters(end, (1.0, 0.05, 0.42), 0.26, b, 6, 0.48, seed=4)
    g.twig([(1.05, -0.46, 5.64), (1.05, -0.3, 6.16), (1.36, -0.2, 6.42), (1.3, -0.1, 6.72)], 0.13, b)
    g.twig([(1.44, -0.42, 5.9), (1.8, -0.75, 6.12), (2.25, -0.82, 6.02), (2.55, -0.9, 6.2)], 0.09, b)
    # the long branch that droops behind the right shoulder
    g.twig([(0.4, -0.85, 4.7), (1.0, -1.5, 5.25), (1.78, -1.75, 5.3), (2.42, -1.62, 4.85), (2.72, -1.45, 4.3)], 0.27, d,
           tip=0.12, segments=7, seed=23)
    g.twig([(1.02, -1.5, 5.26), (0.75, -1.9, 5.55), (0.82, -2.08, 5.98)], 0.1, d)
    for i, (at, long, wide, bone) in enumerate((((-2.02, 0.05, 6.4), 1.2, 0.17, c), ((-1.98, -0.74, 5.8), 1.5, 0.22, c),
                                               ((1.45, -0.42, 5.68), 1.15, 0.24, b), ((1.75, -1.75, 5.14), 1.7, 0.25, d),
                                               ((2.4, -1.62, 4.72), 1.1, 0.18, d))):
        g.hang(at, long, wide, bone, seed=i + 31)


def _arm_bough(m, g):
    """The right arm: long, lean, two boughs twisted round each other, and long fingers of dead twigs."""
    u, f, h, t = "upper_r", "fore_r", "hand_r", "fingers_r"
    sh, el, wr = ARMS["r"]
    root = Vector((0.85, -0.05, 4.75))
    g.tube([root, sh, sh.lerp(el, 0.4) + Vector((0.06, 0.06, 0)), sh.lerp(el, 0.78), el],
           [0.5, 0.46, 0.27, 0.25, 0.34], [("chest", u, 0.35), u, u, u, u], segments=9, rough=0.1, seed=50, twist=0.3,
           cracks=((2, 1, 3, 0.2),))
    g.tube([el + Vector((0.0, 0.0, 0.1)), el.lerp(wr, 0.22), el.lerp(wr, 0.55) + Vector((0.07, 0.0, 0)), el.lerp(wr, 0.84), wr],
           [0.3, 0.24, 0.29, 0.36, 0.27], f, segments=9, rough=0.11, seed=53, twist=0.35)
    # the second bough wound round both
    for points, bone, r in (([(1.1, 0.28, 5.0), (1.95, 0.34, 4.35), (2.34, -0.18, 3.88), (2.82, -0.36, 3.42)], u, 0.17),
                            ([(2.78, -0.3, 3.45), (2.34, -0.06, 2.92), (2.42, 0.42, 2.42), (2.84, 0.5, 1.9)], f, 0.15)):
        g.tube(points, [r * 0.7, r, r * 0.9, r * 0.55], bone, "bark_dark", 6, 0.1, seed=int(r * 100), twist=0.3)
    g.knot(el + Vector((0.04, -0.08, 0.02)), (0.42, 0.42, 0.45), u, seed=57)
    # a broken spur off the elbow and a bare one off the shoulder
    g.tube([el, el + Vector((0.42, -0.48, 0.14)), el + Vector((0.58, -0.74, 0.36))], [0.2, 0.14, 0.1], u, "bark", 6, 0.08,
           seed=58, caps=(False, False))
    g.splinters(el + Vector((0.58, -0.74, 0.36)), (0.3, -0.5, 0.45), 0.1, u, 4, 0.26, seed=2)
    g.twig([sh.lerp(el, 0.15), sh + Vector((0.55, -0.32, 0.48)), sh + Vector((0.6, -0.45, 0.95)),
            sh + Vector((0.95, -0.5, 1.2))], 0.16, u)
    g.twig([el.lerp(wr, 0.45), el.lerp(wr, 0.45) + Vector((0.5, -0.08, 0.1)), el.lerp(wr, 0.45) + Vector((0.72, -0.05, 0.45))],
           0.09, f)
    m.rock((0.56, 0.52, 0.34), sh + Vector((0.06, -0.02, 0.34)), rot=(0, 24, 0), mat="tree_moss", seed=59, cuts=3,
           rough=0.2, detail=1)
    g.give(u)
    # the hand: a knot, three long crooked fingers and a thumb, none alike
    g.knot(wr + Vector((0.02, 0.04, -0.16)), (0.34, 0.32, 0.34), h, seed=61)
    fingers = (
        ([(0.2, 0.12, -0.2), (0.44, 0.34, -0.55), (0.52, 0.66, -0.85), (0.4, 0.82, -1.35), (0.34, 0.74, -1.62)], 0.15),
        ([(0.02, 0.2, -0.26), (0.02, 0.56, -0.56), (-0.04, 0.92, -0.92), (-0.02, 0.98, -1.45), (-0.08, 0.84, -1.68)], 0.17),
        ([(-0.18, 0.14, -0.24), (-0.34, 0.34, -0.62), (-0.34, 0.5, -1.05), (-0.44, 0.46, -1.45)], 0.13),
        ([(-0.14, -0.1, -0.2), (-0.42, 0.02, -0.5), (-0.6, 0.26, -0.72), (-0.54, 0.4, -1.02)], 0.12),
    )
    for i, (path, r) in enumerate(fingers):
        n = len(path)
        points = [wr + Vector(p) for p in path]
        radii = [r * (1.0 - 0.9 * (k / (n - 1)) ** 1.4) + (0.035 if k == 2 else 0.0) for k in range(n)]
        held = [h if k == 0 else (h, t, 0.55) if k == 1 else t for k in range(n)]
        g.tube(points, radii, held, "bark_dark" if i % 2 else "bark", 6, 0.08, seed=62 + i, caps=(False, True))
    g.twig([wr + Vector((0.5, 0.64, -0.86)), wr + Vector((0.74, 0.72, -0.95)), wr + Vector((0.84, 0.66, -1.2))], 0.055, t)
    for i, (at, long, wide, bone) in enumerate(((sh.lerp(el, 0.55) + Vector((0.05, 0.22, -0.18)), 1.2, 0.2, u),
                                               (el.lerp(wr, 0.3) + Vector((0.22, -0.1, -0.1)), 0.85, 0.14, f))):
        g.hang(at, long, wide, bone, seed=i + 51)


def _arm_burl(m, g):
    """The left arm: a trunk of its own that ends in a club of burls, heavier than the rest of it."""
    u, f, h, t = "upper_l", "fore_l", "hand_l", "fingers_l"
    sh, el, wr = ARMS["l"]
    root = Vector((-0.85, -0.1, 4.62))
    g.tube([root, sh, sh.lerp(el, 0.5) + Vector((-0.08, -0.02, 0)), el],
           [0.62, 0.62, 0.45, 0.5], [("chest", u, 0.35), u, u, u], segments=10, rough=0.11, seed=70, twist=-0.2,
           cracks=((4, 0, 3, 0.18),))
    g.tube([el + Vector((0.0, -0.02, 0.14)), el.lerp(wr, 0.35), el.lerp(wr, 0.75), wr, wr + (wr - el).normalized() * 0.42],
           [0.46, 0.5, 0.72, 0.82, 0.46], f, segments=10, rough=0.13, seed=73, twist=-0.25, cracks=((6, 1, 4, 0.2), (1, 2, 4, 0.16)))
    g.knot(el + Vector((-0.02, -0.14, 0.0)), (0.55, 0.52, 0.55), u, seed=74)
    club = wr + Vector((0.0, 0.1, -0.1))
    g.knot(club + Vector((-0.52, 0.02, 0.04)), (0.5, 0.46, 0.5), f, seed=75, cuts=4)
    g.knot(club + Vector((0.3, -0.36, 0.2)), (0.46, 0.42, 0.44), f, "bark_dark", seed=76, cuts=4)
    g.knot(club + Vector((-0.1, 0.42, -0.34)), (0.44, 0.4, 0.4), h, seed=77, cuts=4)
    # three stubby root claws under the club
    for i, (base, mid, tip) in enumerate((((-0.34, 0.36, -0.42), (-0.52, 0.66, -0.8), (-0.48, 0.66, -1.2)),
                                         ((0.12, 0.46, -0.46), (0.2, 0.84, -0.82), (0.14, 0.86, -1.26)),
                                         ((0.34, 0.1, -0.44), (0.52, 0.24, -0.86), (0.4, 0.34, -1.12)))):
        g.tube([wr + Vector(base), wr + Vector(mid), wr + Vector(tip)], [0.22, 0.15, 0.02], [h, (h, t, 0.6), t],
               "bark_dark", 6, 0.08, seed=78 + i, caps=(False, True))
    # snapped branches out of the shoulder, one still long
    stub = sh + Vector((-0.55, -0.2, 0.72))
    g.tube([sh, sh + Vector((-0.32, -0.12, 0.45)), stub], [0.34, 0.24, 0.19], u, "bark", 7, 0.08, seed=80,
           caps=(False, False))
    g.splinters(stub, (-0.55, -0.15, 0.8), 0.19, u, 5, 0.4, seed=3)
    g.twig([sh.lerp(el, 0.3), sh + Vector((-0.85, -0.3, 0.12)), sh + Vector((-1.25, -0.35, 0.34)),
            sh + Vector((-1.45, -0.3, 0.78))], 0.15, u)
    g.twig([el, el + Vector((-0.45, -0.42, 0.06)), el + Vector((-0.58, -0.62, 0.42))], 0.14, u)
    m.rock((0.74, 0.68, 0.34), sh + Vector((-0.12, -0.04, 0.44)), rot=(0, -20, 0), mat="tree_moss", seed=82, cuts=3,
           rough=0.24, detail=1)
    g.give(u)
    for i, (at, long, wide, bone) in enumerate(((sh.lerp(el, 0.35) + Vector((-0.42, 0.14, -0.05)), 1.55, 0.26, u),
                                               (sh + Vector((-1.2, -0.35, 0.28)), 0.95, 0.16, u),
                                               (el.lerp(wr, 0.7) + Vector((-0.6, -0.2, -0.1)), 0.85, 0.15, f))):
        g.hang(at, long, wide, bone, seed=i + 71)


def _leg(m, g, side):
    """A leg of roots grown together, and a foot of roots spread over the ground. The right one is two thick roots
    braided, the left one a stump split by a crack."""
    hip, knee, ankle = LEGS[side]
    s = SIDES[side]
    t, n, f, toes, heel = ("%s_%s" % (part, side) for part in ("thigh", "shin", "foot", "toes", "heel"))
    thick = 1.0 if s > 0 else 1.14
    braided = s > 0
    g.tube([hip + Vector((-s * 0.14, 0, 0.3)), hip, hip.lerp(knee, 0.55), knee + Vector((0, 0, 0.04))],
           [r * thick for r in (0.42, 0.55, 0.4, 0.44)], [("pelvis", t, 0.4), t, t, t], segments=9, rough=0.1,
           seed=90 + int(s), twist=0.24 * s, cracks=() if braided else ((2, 0, 3, 0.2),))
    g.tube([knee + Vector((0, 0, 0.1)), knee.lerp(ankle, 0.45), ankle + Vector((0, 0, 0.08)), ankle + Vector((0, 0.02, -0.28))],
           [r * thick for r in (0.4, 0.34, 0.46, 0.66)], [n, n, (n, f, 0.6), f], segments=9, rough=0.11, seed=93 + int(s),
           twist=0.2 * s, cracks=() if braided else ((2, 0, 3, 0.18),))
    if braided:
        g.tube([hip + Vector((0.1, 0.3, 0.3)), hip.lerp(knee, 0.5) + Vector((0.34, -0.16, 0)), knee + Vector((0.1, -0.36, 0))],
               [0.24, 0.22, 0.17], [t, t, t], "bark_dark", 7, 0.1, seed=96)
        g.tube([knee + Vector((0.08, -0.36, 0.05)), knee.lerp(ankle, 0.55) + Vector((0.28, 0.2, 0)), ankle + Vector((0.14, 0.4, -0.16))],
               [0.18, 0.2, 0.16], [n, n, f], "bark_dark", 7, 0.1, seed=97)
    g.knot(knee + Vector((s * 0.02, 0.2, 0.0)), (0.34 * thick, 0.3 * thick, 0.42 * thick), n, "bark", seed=98 + int(s))
    g.hang(knee + Vector((s * 0.3, 0.3, 0.05)), 0.75, 0.11, n, seed=99 + int(s))
    # the roots of the foot: (angle round from the front, outwards, degrees; length; thickness)
    spread = ((-30, 1.22, 0.29), (28, 1.0, 0.25), (88, 0.95, 0.22), (158, 0.8, 0.24), (228, 0.62, 0.2)) if s > 0 else \
             ((-6, 1.08, 0.34), (58, 1.15, 0.24), (132, 0.72, 0.25), (196, 1.0, 0.27), (290, 0.68, 0.24))
    for k, (angle, long, r) in enumerate(spread):
        a = math.radians(angle) * s
        out = Vector((math.sin(a), math.cos(a), 0))
        side_way = Vector((out.y, -out.x, 0))
        bend = 0.12 * math.sin(k * 2.1 + s)
        bone = toes if out.y > -0.2 else heel
        base = ankle + out * 0.24 + Vector((0, 0, -0.08))
        points = [base, base + out * long * 0.34 + side_way * bend + Vector((0, 0, -0.04)),
                  Vector((base.x, base.y, 0.11)) + out * long * 0.7 - side_way * bend * 0.4,
                  Vector((base.x, base.y, 0.015)) + out * long]
        g.tube(points, [r, r * 0.74, r * 0.45, 0.015], [f, (f, bone, 0.55), bone, bone], "bark" if k % 2 else "bark_dark",
               6, 0.1, seed=100 + k + int(s) * 7, caps=(True, True))
