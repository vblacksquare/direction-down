"""The Rotten Tree (the first planet's boss): a dead colossus that could not be felled, grown into the ground and growing
still. A cracked trunk that flares into roots; above it a hump of shoulders over its head; a crown of broken antler
boughs; two arms it holds up for its boughs, one ending in long claws of pale dead wood, the other in a club of burls; no face, only a hooded maw of splinters; its chest torn open from
the throat down. Damp dark bark, bone-pale dead wood where it broke, dull moss and dead fungus. The one accent is the
cold light deep in the maw and the chest, and in the cracks that run over it: nearly dark at rest, it rises before a blow
and as it is worn down (materials named "charge*", see docs/modding.md). No red: that is the colour of danger.

Modelled in metres at its size in the game (the tips of the antlers are the 10.6 of its definition, so the game does not
scale it). Every vertex carries two bones and the share of the second (BONE_LAYERS), and what hangs carries where it
hangs from (ANCHOR_LAYER) and how far down (HANG_LAYER): treant_anim.py poses all of it.
Blender space: front +Y, up +Z, the creature's right is +X.
"""

import math

from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

HEIGHT = 10.6

# Materials: (linear RGB, emission). Used in the game as they are (not the recoloured "body" and "neon").
MATERIALS = {
    "bark": ((0.088, 0.05, 0.028), 0.0),  # warm: under the planet's cold light anything less reads as stone
    "bark_dark": ((0.026, 0.018, 0.014), 0.0),
    "deadwood": ((0.52, 0.38, 0.2), 0.0),  # bone: the hood, the antlers' ends, splinters, claws
    "deadwood_dark": ((0.27, 0.185, 0.1), 0.0),
    "hollow": ((0.003, 0.003, 0.004), 0.0),
    "tree_moss": ((0.05, 0.07, 0.038), 0.0),
    "moss_rag": ((0.066, 0.066, 0.035), 0.0),
    "fungus": ((0.17, 0.15, 0.15), 0.0),
    # the cold light: dim at rest, the game raises it (toon_vat.gdshader)
    "charge_vein": ((0.03, 0.11, 0.095), 1.0),
    "charge_core": ((0.1, 0.4, 0.32), 1.0),
}

SIDES = {"r": 1.0, "l": -1.0}
# Joints of the two arms (shoulder, elbow, wrist): the sides are not alike.
ARMS = {
    "r": (Vector((2.1, 0.3, 6.75)), Vector((3.6, -0.2, 4.35)), Vector((3.2, 1.7, 1.75))),
    "l": (Vector((-2.15, 0.2, 6.6)), Vector((-3.4, -0.05, 4.4)), Vector((-3.15, 1.65, 2.05))),
}
PELVIS = Vector((0.0, -0.9, 3.1))
WAIST = Vector((0.05, -0.65, 4.1))
NECK = Vector((-0.05, 0.75, 6.75))
JAW = Vector((-0.05, 1.05, 6.25))
CROWN = Vector((-0.75, 0.75, 7.45))  # the left antler
BOUGH = Vector((0.75, 0.75, 7.4))  # the right antler
BRANCH = Vector((0.4, -1.3, 7.2))  # the dead boughs of the back
# The two halves of the torn chest, and where they swing.
RIBS = {"r": Vector((0.95, 0.55, 4.85)), "l": Vector((-0.95, 0.55, 4.85))}

BONES = ["base", "stem", "pelvis", "chest", "head", "jaw", "eye_r", "eye_l", "heart", "crown", "bough", "branch", "rib_r", "rib_l"] + [
    "%s_%s" % (part, side) for side in SIDES
    for part in ("upper", "fore", "hand", "fingers")]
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
                      [radius * 0.42, radius * 0.24, 0.012], bone, "deadwood" if k % 3 else "bark", 4, 0.05,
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

    def on_front(self, x, z, proud=0.0, side=1.0):
        """The point of the surface seen from the front at (x, z), `proud` metres out of it; side -1: from behind."""
        for step in range(20):  # past the edge of the trunk: in to where there is bark again
            hit = self.surface.ray_cast(Vector((x * (1.0 - 0.05 * step), 9.0 * side, z)), Vector((0, -side, 0)))
            if hit[0] is not None:
                return hit[0] + Vector((0.0, proud * side, 0.0))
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

    def crack(self, points, width, bone, mat="bark_dark", side=1.0, proud=0.04):
        """A deep crack: a sliver along [(x, z)...] on the front (side -1: the back), pointed at both ends."""
        fine = []
        for (x0, z0), (x1, z1) in zip(points, points[1:]):
            steps = max(2, int(math.hypot(x1 - x0, z1 - z0) / 0.24))
            fine += [(x0 + (x1 - x0) * i / steps, z0 + (z1 - z0) * i / steps) for i in range(steps)]
        fine.append(points[-1])
        left, right = [], []
        for i, (x, z) in enumerate(fine):
            (x0, z0), (x1, z1) = fine[max(i - 1, 0)], fine[min(i + 1, len(fine) - 1)]
            way = Vector((x1 - x0, z1 - z0)).normalized()
            wide = width * 0.5 * math.sin(math.pi * (i + 0.35) / (len(fine) - 0.3))
            jag = 0.075 * math.sin(i * 2.7 + x * 9.0)
            left.append(self.vert(self.on_front(x - way.y * (wide + jag), z + way.x * (wide + jag), proud, side), bone))
            right.append(self.vert(self.on_front(x + way.y * (wide - jag), z - way.x * (wide - jag), proud, side), bone))
        for i in range(len(fine) - 1):
            f = self.face((left[i], right[i], right[i + 1], left[i + 1]), mat)
            f.normal_update()
            if f.normal.y * side < 0:
                f.normal_flip()

    def bough(self, points, radius, bone, mat="bark", segments=6, pale=0.35, seed=0, tip=0.05):
        """A branch thinning to a point whose end is bare dead wood: the last `pale` of its last stretch."""
        points = [Vector(p) for p in points]
        cut = points[-2].lerp(points[-1], 1.0 - pale)
        path = points[:-1] + [cut, points[-1]]
        n = len(path)
        radii = [radius * (1.0 - (1.0 - tip) * i / (n - 1)) for i in range(n)]
        seed = seed or len(self.m.bm.verts) % 19
        self.tube(path[:-1], radii[:-1], bone, mat, segments, 0.1, seed, 0.25, caps=(False, False))
        self.tube([cut, points[-1]], [radii[-2] * 0.92, 0.012], bone, "deadwood", segments, 0.05, seed,
                  caps=(False, True))


def _paint(co):
    """Bark: long calm streaks, darker and damper towards the ground, paler up where the weather reaches."""
    streak = 0.92 + 0.22 * noise.noise(Vector((co.x * 1.5, co.y * 1.5, co.z * 0.35)))
    low = 0.55 + 0.45 * max(0.0, min(1.0, (co.z - 0.3) / 7.0))
    v = streak * low
    return (v, v * 0.99, v * 0.98)


def build(m):
    """Adds the tree's parts to the Model `m` (build_models.py)."""
    m.sharp_angle = 62.0  # large planes, and few vertex ids: a smaller animation texture
    m.ao = 0.7
    m.ao_distance = 0.9
    m.paint = _paint
    g = Grower(m)
    _trunk(m, g)
    _chest(m, g)
    _head(m, g)
    _antlers(m, g)
    _back(m, g)
    _arm_claw(m, g)
    _arm_burl(m, g)
    _stem(m, g)
    _collar(m, g)
    # quads may have a face turned the wrong way round a twisted ring
    for f in m.bm.faces:
        f.smooth = True


def _trunk(m, g):
    """A gaunt waist under shoulders far too broad, bent forward into a hump higher than the head."""
    p, c = "pelvis", "chest"

    def paint(centre, normal):
        # one flank stripped to the dead wood, with a torn edge
        angle = math.atan2(normal.x, normal.y)
        up = (centre.z - 2.6) / 4.6
        wide = 0.6 * math.sin(math.pi * up) ** 0.7 if 0.0 < up < 1.0 else 0.0
        if abs(angle - (-1.35 + 0.4 * (up - 0.5) + 0.5 * noise.noise(centre * 1.5))) < wide:
            return "deadwood"
        if normal.z > 0.6 and centre.z > 6.9:
            return "tree_moss"
        return None

    g.tube([(0.0, -0.95, 2.5), (0.04, -0.9, 3.2), (0.1, -0.72, 3.95), (0.08, -0.55, 4.7), (0.0, -0.35, 5.55),
            (-0.05, -0.2, 6.4), (-0.1, -0.2, 7.15), (-0.12, -0.35, 7.75), (-0.12, -0.6, 8.15)],
           [0.85, 1.12, 0.86, 1.08, 1.5, 1.86, 1.7, 1.1, 0.35],
           [p, p, (p, c, 0.4), (p, c, 0.8), c, c, c, c, c], segments=13, rough=0.1, seed=3, twist=0.11,
           scale=(1.22, 0.95), cracks=((8, 2, 6, 0.2), (11, 0, 4, 0.18)), paint=paint)
    # dead roots that climbed it, wound the same way: thick cords across the planes of the trunk
    for start, turns, thick, z0, z1 in ((0.3, 0.7, 0.25, 2.4, 6.6), (2.7, 0.55, 0.2, 2.6, 6.2), (4.5, -0.45, 0.22, 3.4, 7.2)):
        points = []
        for i in range(8):
            u = i / 7
            z = z0 + (z1 - z0) * u
            wide = 0.82 + 0.98 * max(0.0, min(1.0, (z - 4.2) / 2.0)) + (0.2 if z < 3.4 else 0.0)
            a = start + math.tau * turns * u
            points.append((math.sin(a) * wide * 1.18, -0.6 + 0.4 * u + math.cos(a) * wide * 0.92, z))
        held = [p if q[2] < 3.4 else (p, c, 0.6) if q[2] < 4.4 else c for q in points]
        g.tube(points, [thick * (0.45 + 0.55 * math.sin(math.pi * (i + 0.6) / 8.2)) for i in range(8)], held,
               "bark_dark", 6, 0.1, seed=int(start * 7), twist=0.25)
    # the shoulders: slabs of bark heaped on both sides, the masses that make its outline
    for side, s in SIDES.items():
        at = ARMS[side][0]
        g.knot(at + Vector((-s * 0.25, -0.2, 0.35)), (0.95, 0.9, 0.78), c, seed=20 + int(s), cuts=5)
        g.knot(at + Vector((-s * 0.85, -0.55, 0.75)), (0.72, 0.7, 0.55), c, "bark_dark", seed=23 + int(s), cuts=5)
        for k, (dx, dy, dz, length, r) in enumerate(((0.45, -0.25, 0.85, 1.25, 0.3), (0.0, -0.7, 0.95, 0.9, 0.24),
                                                     (0.75, -0.55, 0.3, 0.85, 0.22))):
            base = at + Vector((s * dx * 0.7, dy * 0.7, dz * 0.75))
            out = Vector((s * dx, dy - 0.15, dz)).normalized()
            g.bough([base - out * 0.25, base + out * length * 0.55, base + out * length + Vector((0, -0.1, 0.12))],
                    r * (1.15 if s < 0 else 1.0), c, seed=31 + k + int(s), pale=0.5)
    g.knot((0.3, -1.45, 6.9), (0.8, 0.7, 0.75), c, seed=8, cuts=5)
    g.knot((-0.75, -1.35, 6.1), (0.6, 0.55, 0.62), c, "bark_dark", seed=13, cuts=4)
    for x, y, z, r, h in ((1.35, -0.45, 7.7, 0.75, 0.24), (-1.5, -0.55, 7.65, 0.85, 0.28), (0.1, -1.25, 7.55, 0.8, 0.3),
                          (-0.35, -1.7, 6.55, 0.6, 0.3)):
        m.rock((r, r * 0.85, h), (x, y, z), rot=(0, x * 14, 0), mat="tree_moss", seed=int(z * 10 + x * 7), cuts=4,
               rough=0.36, detail=1)
        g.give(c)
    # shelves of dead fungus down one flank
    for at, out, size, bone in (((1.4, -0.45, 5.6), (1, 0.15), 0.55, c), ((1.28, -0.35, 5.05), (1, 0.3), 0.4, c),
                                ((1.02, -0.6, 4.5), (1, 0.2), 0.3, p), ((1.55, -0.85, 6.2), (1, -0.4), 0.42, c)):
        at, out = Vector(at), Vector((out[0], out[1], 0)).normalized()
        turn = math.degrees(math.atan2(-out.x, out.y))
        m.cone(size * 0.62, size, size * 0.2, at + out * size * 0.4, rot=(8, 0, turn), mat="fungus", segments=7)
        g.give(bone)
    # veins of light down the back, seen by whoever flanks it
    g.take_surface()
    g.crack([(0.1, 7.7), (-0.25, 7.0), (0.1, 6.3), (-0.2, 5.6), (0.05, 4.7)], 0.3, c, "charge_vein", side=-1.0)
    g.crack([(-0.2, 7.0), (-0.9, 6.7), (-1.35, 6.1)], 0.18, c, "charge_vein", side=-1.0)
    g.crack([(0.05, 6.3), (0.75, 5.95), (1.0, 5.3)], 0.17, c, "charge_vein", side=-1.0)


def _chest(m, g):
    """Torn open from the throat to the belly: dark inside, the cold light deep in it, the two halves of bark and
    splintered wood around the tear, which it can spread (bones "rib_r", "rib_l")."""
    c = "chest"
    g.take_surface()
    outline = [(-0.2, 1.3), (0.16, 1.12), (0.46, 0.62), (0.4, 0.1), (0.56, -0.32), (0.26, -0.82), (0.02, -1.2),
               (-0.22, -0.86), (-0.52, -0.44), (-0.4, 0.06), (-0.55, 0.55)]
    centre = (0.0, 4.8)
    g.hole(centre, outline, [(1.45, 0.0, "bark"), (1.14, 0.22, "bark_dark"), (0.96, 0.1, "bark_dark"),
                             (0.74, 0.05, "hollow"), (0.36, 0.035, "hollow")], lambda x, z: c, "hollow", ragged=0.22)
    heart = g.on_front(centre[0], centre[1] + 0.05, 0.08)
    m.rock((0.34, 0.2, 0.56), heart, rot=(0, 12, 0), mat="charge_core", seed=5, cuts=4, rough=0.3, detail=1)
    g.give("heart")
    for dx, dz, r in ((-0.22, -0.55, 0.13), (0.2, 0.52, 0.11), (0.24, -0.34, 0.09)):
        m.rock((r, r * 0.8, r * 1.6), g.on_front(centre[0] + dx, centre[1] + dz, 0.07), rot=(0, dx * 90, 0),
               mat="charge_core", seed=int(r * 90), cuts=3, rough=0.3, detail=1)
        g.give("heart")
    # the halves round the tear: thick torn bark with fangs of pale wood reaching across
    g.take_surface()
    for side, s in SIDES.items():
        bone = "rib_" + side
        edge = [(0.44, 5.95), (0.74, 5.45), (0.66, 4.85), (0.82, 4.35), (0.5, 3.75)]
        points = [g.on_front(s * x, z, 0.13) for x, z in edge]
        g.tube(points, [0.12, 0.32, 0.3, 0.34, 0.1], bone, "bark", 7, 0.12, seed=40 + int(s), twist=0.25,
               scale=(1.0, 0.72))
        for k, (z, reach, lift, r) in enumerate(((5.6, 0.46, -0.3, 0.11), (5.05, 0.62, -0.16, 0.13),
                                                 (4.45, 0.55, 0.14, 0.12), (3.98, 0.4, 0.3, 0.1))):
            z += 0.14 * (s < 0)
            x = 0.7 if 4.2 < z < 5.3 else 0.55
            a = g.on_front(s * x, z, 0.16)
            b = g.on_front(s * (x - reach), z + lift, 0.02) + Vector((0.0, 0.3, 0.0))
            g.tube([a, a.lerp(b, 0.55) + Vector((0.0, 0.14, 0.0)), b], [r, r * 0.62, 0.01], bone, "deadwood", 4, 0.06,
                   seed=44 + k, caps=(False, True))
    g.take_surface()
    for x, z, path, width in ((0, 0, [(0.5, 5.9), (0.86, 6.35), (0.8, 6.8), (1.15, 7.1)], 0.2),
                              (0, 0, [(-0.55, 5.7), (-1.0, 6.1), (-1.55, 6.15)], 0.19),
                              (0, 0, [(0.08, 3.6), (0.26, 3.15), (0.1, 2.75)], 0.2),
                              (0, 0, [(0.75, 4.3), (1.05, 3.85), (0.9, 3.35)], 0.13),
                              (0, 0, [(-0.78, 4.55), (-1.1, 4.1), (-0.85, 3.55)], 0.14),
                              (0, 0, [(-1.0, 5.55), (-1.4, 5.15), (-1.3, 4.65)], 0.13)):
        g.crack(path, width, c, "charge_vein")
    g.hang(g.on_front(-0.5, 5.6, 0.25), 1.5, 0.16, c, seed=21, rings=5)
    g.hang(g.on_front(0.4, 3.65, 0.2), 1.3, 0.14, c, seed=22, rings=5)


def _head(m, g):
    """No face: a hood of broken wood thrust out of the shoulders, hooked at the tip, and a forked lower jaw hanging
    under it. Splinters for teeth; in the throat the light, and above it, far back, a few cold points."""
    h = "head"
    def hood(centre, normal):
        # bare where it broke, the bark still on it behind and along the middle
        if centre.y < 1.0 + 0.5 * noise.noise(centre * 2.3):
            return None
        return "deadwood_dark" if abs(centre.x + 0.05) < 0.1 or normal.z < -0.1 else "deadwood"

    g.tube([(-0.05, 0.35, 6.75), (-0.05, 1.05, 7.16), (-0.08, 1.95, 7.18), (-0.06, 2.65, 6.86), (-0.02, 3.02, 6.2)],
           [0.95, 0.98, 0.76, 0.44, 0.09], h, segments=10, rough=0.11, seed=8, twist=0.08, scale=(1.16, 0.66),
           cracks=((5, 0, 3, 0.24),), caps=(False, True), paint=hood)
    # the crest: snapped wood raked back over it
    for base, tip, r in (((-0.45, 1.6, 7.45), (-1.05, 0.55, 8.35), 0.2), ((0.3, 1.45, 7.52), (0.75, 0.4, 8.6), 0.22),
                         ((0.0, 1.0, 7.65), (-0.15, -0.15, 8.75), 0.24), ((0.55, 1.9, 7.25), (1.15, 1.35, 7.75), 0.15)):
        a, b = Vector(base), Vector(tip)
        g.bough([a, a.lerp(b, 0.55) + Vector((0, 0, 0.12)), b], r, h, seed=int(r * 90), pale=0.45)
    # the brow: two ridges like the rim of a skull
    for s in (-1.0, 1.0):
        g.tube([(s * 0.14, 2.66, 7.04), (s * 0.66, 2.2, 7.06), (s * 1.02, 1.42, 6.9), (s * 0.98, 0.75, 6.55)],
               [0.12, 0.23, 0.23, 0.1], h, "deadwood_dark", 6, 0.12, seed=12 + int(s), twist=0.2)
    # the dark of the throat, a hollow funnel behind the jaws
    g.tube([(-0.05, 1.9, 6.35), (-0.05, 1.15, 6.3), (-0.05, 0.55, 6.35)], [0.74, 0.6, 0.2], h, "hollow", 9, 0.06,
           seed=4, scale=(1.05, 0.78), caps=(False, True))
    m.rock((0.27, 0.18, 0.24), (-0.05, 0.98, 6.2), mat="charge_core", seed=9, cuts=3, rough=0.3, detail=1)
    g.give(h)
    # cold points far back above it: not a pair, and not where eyes would be
    for bone, x, z, r in (("eye_l", -0.34, 6.66, 0.055), ("eye_l", -0.14, 6.74, 0.032), ("eye_r", 0.36, 6.6, 0.045)):
        m.blob((r, r * 0.7, r * 1.3), Vector((x, 1.55, z)), mat="charge_core", detail=1)
        g.give(bone)
    # the upper fangs
    for k, (x, y, z, long, r) in enumerate(((-0.6, 1.75, 6.78, 0.55, 0.11), (-0.42, 2.25, 6.68, 0.85, 0.13),
                                            (-0.14, 2.62, 6.56, 0.34, 0.08), (0.16, 2.56, 6.54, 0.62, 0.1),
                                            (0.46, 2.18, 6.66, 0.95, 0.14), (0.66, 1.62, 6.76, 0.45, 0.1),
                                            (-0.72, 1.3, 6.7, 0.4, 0.09), (0.74, 1.15, 6.7, 0.6, 0.11))):
        a = Vector((x, y, z))
        g.tube([a, a + Vector((-x * 0.08, 0.06, -long * 0.6)), a + Vector((-x * 0.22, -0.02, -long))], [r, r * 0.55, 0.008],
               h, "deadwood", 4, 0.05, seed=50 + k, caps=(False, True))
    # the lower jaw: two prongs of one broken bough that do not meet
    for s, tip in ((-1.0, (-0.28, 2.55, 5.55)), (1.0, (0.42, 2.3, 5.72))):
        path = [(s * 0.72, 0.75, 6.2), (s * 0.78, 1.35, 5.62), (s * 0.55, 2.05, 5.38), tip]
        g.tube(path, [0.3, 0.3, 0.2, 0.05], "jaw", "bark", 7, 0.1, seed=60 + int(s), twist=0.2, caps=(True, True))
        for k, (u, long, r) in enumerate(((0.22, 0.42, 0.1), (0.5, 0.6, 0.11), (0.74, 0.32, 0.08), (0.95, 0.5, 0.09))):
            i = min(int(u * 3), 2)
            a = Vector(path[i]).lerp(Vector(path[i + 1]), u * 3 - i) + Vector((-s * 0.06, 0.0, 0.14))
            g.tube([a, a + Vector((-s * 0.08, 0.05, long * 0.6)), a + Vector((-s * 0.2, 0.0, long))],
                   [r, r * 0.55, 0.008], "jaw", "deadwood", 4, 0.05, seed=64 + k + int(s), caps=(False, True))
    # what hangs from the jaw: dead roots, not a beard
    for i, (at, long, wide) in enumerate((((-0.62, 1.7, 5.35), 1.5, 0.09), ((-0.4, 2.1, 5.3), 0.75, 0.07),
                                          ((0.58, 1.85, 5.35), 1.15, 0.08), ((0.1, 0.9, 5.7), 1.6, 0.1))):
        g.hang(at, long, wide, "jaw", "bark_dark", seed=i + 11, rings=5)


def _antlers(m, g):
    """Its crown: two broken boughs spread like antlers, the left one tall, the right one wide and snapped short. Dark
    where they leave the shoulders, bare bone outwards."""
    l, r = "crown", "bough"
    g.tube([(-0.6, 0.72, 7.35), (-1.55, 0.55, 8.3), (-2.7, 0.35, 8.8)], [0.62, 0.48, 0.36], l,
           "bark", 7, 0.12, seed=2, twist=0.3, caps=(False, False))
    g.tube([(-2.7, 0.35, 8.8), (-3.25, 0.4, 9.65), (-3.15, 0.65, 10.15)], [0.36, 0.25, 0.14], l,
           "deadwood_dark", 7, 0.1, seed=9, twist=0.3, caps=(False, False))
    g.bough([(-3.15, 0.65, 10.15), (-2.65, 0.95, HEIGHT - 0.02)], 0.14, l, mat="deadwood", pale=0.9)
    for path, radius, seed in (([(-1.55, 0.55, 8.3), (-1.75, 1.45, 8.9), (-1.6, 2.0, 9.55), (-1.15, 2.2, 9.95)], 0.29, 3),
                              ([(-2.7, 0.35, 8.8), (-3.8, 0.15, 9.0), (-4.6, 0.35, 9.7), (-4.75, 0.75, 10.3)], 0.27, 4),
                              ([(-3.2, 0.4, 9.55), (-3.85, 0.05, 10.0), (-4.0, -0.1, 10.55)], 0.17, 5),
                              ([(-1.95, 0.48, 8.55), (-2.1, -0.3, 9.2), (-1.75, -0.65, 9.8)], 0.2, 6)):
        g.bough(path, radius, l, mat="deadwood_dark", seed=seed, pale=0.95)

    g.tube([(0.6, 0.72, 7.3), (1.7, 0.65, 8.05), (3.0, 0.45, 8.4)], [0.6, 0.48, 0.38], r, "bark", 7, 0.12, seed=14,
           twist=-0.25, caps=(False, False))
    g.tube([(3.0, 0.45, 8.4), (4.25, 0.7, 8.32)], [0.38, 0.33], r, "deadwood_dark", 7, 0.1, seed=18, caps=(False, False))
    g.splinters((4.25, 0.7, 8.32), (1.0, 0.25, -0.05), 0.33, r, 7, 0.85, seed=4)
    for path, radius, seed in (([(1.7, 0.65, 8.05), (1.85, 1.45, 8.85), (2.45, 1.8, 9.5), (2.5, 1.75, 10.15)], 0.3, 15),
                              ([(3.0, 0.45, 8.4), (3.55, 0.1, 9.25), (3.3, -0.05, 9.95), (3.7, 0.0, 10.5)], 0.29, 16),
                              ([(3.45, 0.55, 8.4), (4.1, 0.45, 9.05), (4.8, 0.5, 9.3)], 0.17, 17),
                              ([(4.3, 0.72, 8.32), (4.85, 0.9, 8.5), (5.25, 1.0, 8.2)], 0.12, 19)):
        g.bough(path, radius, r, mat="deadwood_dark", seed=seed, pale=0.95)
    for i, (at, long, wide, bone) in enumerate((((-2.6, 0.35, 8.6), 2.1, 0.22, l), ((-3.75, 0.15, 8.85), 1.5, 0.18, l),
                                               ((-1.65, 1.4, 8.75), 1.2, 0.13, l), ((2.9, 0.45, 8.15), 2.3, 0.24, r),
                                               ((1.85, 1.45, 8.7), 1.3, 0.14, r), ((4.1, 0.7, 8.05), 1.4, 0.16, r))):
        g.hang(at, long, wide, bone, "moss_rag" if i % 2 == 0 else "bark_dark", seed=i + 31, rings=5)


def _back(m, g):
    """Dead boughs out of the hump, raked back, and a curtain of rot hanging off it."""
    c, d = "chest", "branch"
    g.bough([(0.35, -1.25, 7.2), (0.95, -2.1, 8.0), (1.8, -2.4, 8.25), (2.55, -2.3, 7.95)], 0.36, d, seed=23, segments=7)
    g.bough([(0.95, -2.1, 8.0), (0.8, -2.6, 8.7), (1.15, -2.75, 9.4)], 0.16, d, seed=24)
    g.bough([(-0.55, -1.35, 7.0), (-1.3, -2.15, 7.45), (-2.05, -2.35, 8.2), (-2.2, -2.3, 8.95)], 0.3, d, seed=25,
            segments=7)
    g.bough([(-0.1, -1.4, 6.3), (-0.3, -2.35, 6.45), (-0.15, -2.85, 7.05)], 0.22, c, seed=26)
    for base, tip_, r in (((0.6, -1.5, 5.4), (1.2, -2.4, 5.6), 0.3), ((-0.7, -1.3, 4.8), (-1.05, -2.1, 4.7), 0.25)):
        a, b = Vector(base), Vector(tip_)
        g.tube([a, a.lerp(b, 0.6), b], [r * 1.25, r, r * 0.85], c, "bark", 7, 0.08, seed=int(a.z * 9), caps=(False, False))
        g.splinters(b, b - a, r * 0.85, c, 5, 0.42, seed=int(a.z))
    for i, (x, y, z, long, wide) in enumerate(((1.45, -1.3, 6.9, 2.4, 0.34), (0.15, -2.05, 6.6, 3.0, 0.44),
                                              (-1.25, -1.55, 6.8, 2.2, 0.36), (2.05, -0.55, 6.5, 1.5, 0.22),
                                              (-2.2, -0.4, 6.35, 1.8, 0.24), (0.9, -1.75, 5.9, 1.7, 0.2))):
        g.hang((x, y, z), long, wide, c, seed=i + 1, rings=5)


def _arm_claw(m, g):
    """The right arm: two boughs twisted round each other, and four long claws of dead wood that rake the ground."""
    u, f, h, t = "upper_r", "fore_r", "hand_r", "fingers_r"
    sh, el, wr = ARMS["r"]
    root = Vector((1.2, 0.0, 6.55))
    g.tube([root, sh, sh.lerp(el, 0.4) + Vector((0.08, 0.08, 0)), sh.lerp(el, 0.78), el],
           [0.85, 0.72, 0.4, 0.36, 0.52], [("chest", u, 0.35), u, u, u, u], segments=9, rough=0.11, seed=50, twist=0.3,
           cracks=((2, 1, 3, 0.2),))
    g.tube([el + Vector((0.0, 0.0, 0.15)), el.lerp(wr, 0.22), el.lerp(wr, 0.55) + Vector((0.1, 0.0, 0)), el.lerp(wr, 0.84), wr],
           [0.46, 0.34, 0.42, 0.56, 0.4], f, segments=9, rough=0.12, seed=53, twist=0.35)
    for points, bone, r in (([(1.6, 0.6, 7.05), (2.8, 0.62, 6.0), (3.35, -0.25, 5.3), (3.95, -0.5, 4.55)], u, 0.27),
                            ([(3.95, -0.4, 4.6), (3.25, -0.05, 3.7), (3.3, 0.95, 2.85), (3.75, 1.55, 2.0)], f, 0.24)):
        g.tube(points, [r * 0.7, r, r * 0.9, r * 0.55], bone, "bark_dark", 6, 0.1, seed=int(r * 100), twist=0.3)
    g.knot(el + Vector((0.06, -0.12, 0.02)), (0.66, 0.66, 0.7), u, seed=57)
    g.bough([el, el + Vector((0.6, -0.75, 0.25)), el + Vector((0.85, -1.25, 0.7))], 0.3, u, seed=58, pale=0.55)
    g.bough([sh.lerp(el, 0.1), sh + Vector((0.95, -0.4, 0.55)), sh + Vector((1.25, -0.55, 1.3))], 0.26, u, seed=59,
            pale=0.45)
    g.bough([el.lerp(wr, 0.4), el.lerp(wr, 0.4) + Vector((0.72, -0.2, 0.1)), el.lerp(wr, 0.4) + Vector((1.0, -0.15, 0.72))],
            0.14, f, seed=60, pale=0.5)
    # veins up the forearm and the shoulder
    g.take_surface()
    g.crack([(3.45, 4.0), (3.2, 3.35), (3.35, 2.6), (3.15, 2.1)], 0.17, f, "charge_vein", proud=0.05)
    g.crack([(2.35, 6.5), (2.7, 5.9), (2.6, 5.45)], 0.15, u, "charge_vein", proud=0.05)
    # the hand: a knot, three long hooked claws and a thumb, none alike
    g.knot(wr + Vector((0.02, 0.06, -0.2)), (0.54, 0.5, 0.52), h, seed=61)
    claws = (
        ([(0.3, 0.2, -0.3), (0.72, 0.55, -0.7), (0.95, 1.1, -1.05), (0.9, 1.6, -1.45), (0.72, 1.85, -1.72)], 0.24),
        ([(0.02, 0.34, -0.38), (0.05, 0.95, -0.72), (0.0, 1.62, -1.05), (-0.02, 2.05, -1.45), (-0.1, 2.2, -1.74)], 0.27),
        ([(-0.3, 0.22, -0.34), (-0.6, 0.62, -0.82), (-0.68, 1.1, -1.28), (-0.8, 1.42, -1.73)], 0.22),
        ([(-0.22, -0.18, -0.3), (-0.68, -0.05, -0.7), (-0.95, 0.35, -1.12), (-0.9, 0.7, -1.62)], 0.2),
    )
    for i, (path, r) in enumerate(claws):
        points = [wr + Vector(p) for p in path]
        n = len(points)
        radii = [r * (1.0 - 0.55 * (k / (n - 1))) + (0.05 if k == 2 else 0.0) for k in range(n)]
        held = [h if k == 0 else (h, t, 0.55) if k == 1 else t for k in range(n)]
        g.tube(points[:-1], radii[:-1], held[:-1], "bark_dark", 6, 0.08, seed=62 + i, caps=(False, False))
        # the claw itself: a long hook of bare wood
        g.tube([points[-2], points[-2].lerp(points[-1], 0.6) + Vector((0, 0.06, 0.06)), points[-1] + Vector((0, 0.1, -0.04))],
               [radii[-2] * 0.95, radii[-2] * 0.62, 0.01], t, "deadwood", 5, 0.05, seed=66 + i, caps=(False, True))
    for i, (at, long, wide, bone) in enumerate(((sh.lerp(el, 0.55) + Vector((0.08, 0.32, -0.25)), 2.2, 0.26, u),
                                               (el.lerp(wr, 0.3) + Vector((0.35, -0.15, -0.15)), 1.6, 0.2, f),
                                               (el + Vector((0.5, -0.6, 0.0)), 1.7, 0.14, u))):
        g.hang(at, long, wide, bone, "moss_rag" if i != 2 else "bark_dark", seed=i + 51, rings=5)


def _arm_burl(m, g):
    """The left arm: a trunk of its own that ends in a ram of burls, heavier than the rest of it."""
    u, f, h, t = "upper_l", "fore_l", "hand_l", "fingers_l"
    sh, el, wr = ARMS["l"]
    root = Vector((-1.2, -0.05, 6.45))
    g.tube([root, sh, sh.lerp(el, 0.5) + Vector((-0.12, -0.02, 0)), el],
           [0.98, 0.9, 0.62, 0.7], [("chest", u, 0.35), u, u, u], segments=10, rough=0.12, seed=70, twist=-0.2,
           cracks=((4, 0, 3, 0.18),))
    g.tube([el + Vector((0.0, -0.02, 0.2)), el.lerp(wr, 0.35), el.lerp(wr, 0.75), wr, wr + (wr - el).normalized() * 0.62],
           [0.66, 0.72, 1.02, 1.16, 0.66], f, segments=10, rough=0.14, seed=73, twist=-0.25,
           cracks=((6, 1, 4, 0.2), (1, 2, 4, 0.16)))
    g.knot(el + Vector((-0.04, -0.2, 0.0)), (0.82, 0.78, 0.82), u, seed=74)
    club = wr + Vector((0.0, 0.12, -0.14))
    g.knot(club + Vector((-0.72, 0.04, 0.06)), (0.72, 0.66, 0.72), f, seed=75, cuts=5)
    g.knot(club + Vector((0.45, -0.5, 0.3)), (0.66, 0.6, 0.62), f, "bark_dark", seed=76, cuts=5)
    g.knot(club + Vector((-0.12, 0.6, -0.5)), (0.64, 0.58, 0.58), h, seed=77, cuts=5)
    for k, (base, out) in enumerate((((-0.95, 0.1, 0.25), (-1.0, 0.2, 0.25)), ((-0.6, 0.55, -0.2), (-0.55, 0.85, -0.1)),
                                     ((0.2, 0.95, -0.3), (0.15, 1.0, -0.15)), ((0.65, 0.25, 0.1), (0.9, 0.4, 0.0)),
                                     ((-0.5, -0.45, 0.45), (-0.6, -0.7, 0.4)))):
        a, out = club + Vector(base), Vector(out).normalized()
        g.tube([a - out * 0.1, a + out * 0.42, a + out * 0.82], [0.2, 0.11, 0.008], f if k != 2 else h, "deadwood", 4,
               0.05, seed=84 + k, caps=(False, True))
    # three root claws under the club
    for i, (base, mid, tip_) in enumerate((((-0.46, 0.5, -0.58), (-0.72, 0.95, -1.1), (-0.66, 1.15, -1.95)),
                                          ((0.16, 0.66, -0.64), (0.3, 1.25, -1.15), (0.2, 1.45, -2.0)),
                                          ((0.48, 0.14, -0.6), (0.74, 0.36, -1.2), (0.6, 0.62, -1.92)))):
        g.tube([wr + Vector(base), wr + Vector(mid)], [0.34, 0.22], [h, (h, t, 0.6)], "bark_dark", 6, 0.08, seed=78 + i,
               caps=(False, False))
        g.tube([wr + Vector(mid), wr + Vector(tip_)], [0.2, 0.012], [(h, t, 0.6), t], "deadwood", 5, 0.05, seed=81 + i,
               caps=(False, True))
    stub = sh + Vector((-0.82, -0.3, 1.05))
    g.tube([sh, sh + Vector((-0.48, -0.18, 0.68)), stub], [0.52, 0.38, 0.3], u, "bark", 7, 0.08, seed=80,
           caps=(False, False))
    g.splinters(stub, (-0.55, -0.15, 0.8), 0.3, u, 6, 0.65, seed=3)
    g.bough([sh.lerp(el, 0.3), sh + Vector((-1.2, -0.45, 0.1)), sh + Vector((-1.75, -0.55, 0.5)),
             sh + Vector((-1.9, -0.5, 1.3))], 0.26, u, seed=81, pale=0.6)
    g.bough([el, el + Vector((-0.7, -0.65, 0.05)), el + Vector((-0.9, -0.95, 0.65))], 0.22, u, seed=82, pale=0.6)
    g.take_surface()
    g.crack([(-3.5, 3.7), (-3.25, 3.05), (-3.55, 2.4), (-3.3, 1.75)], 0.2, f, "charge_vein", proud=0.05)
    g.crack([(-2.5, 6.4), (-2.85, 5.85), (-2.8, 5.25)], 0.17, u, "charge_vein", proud=0.05)
    for i, (at, long, wide, bone) in enumerate(((sh.lerp(el, 0.35) + Vector((-0.62, 0.2, -0.1)), 2.5, 0.34, u),
                                               (sh + Vector((-1.6, -0.52, 0.4)), 1.6, 0.2, u),
                                               (el.lerp(wr, 0.6) + Vector((-0.95, -0.3, -0.15)), 1.3, 0.2, f))):
        g.hang(at, long, wide, bone, "moss_rag" if i != 1 else "bark_dark", seed=i + 71, rings=5)


# Where the ground is on the trunk as it stands (treant_anim.py lifts the whole of it by as much).
SOIL = -1.0


def _stem(m, g):
    """The trunk it stands on, from the waist down: cracked through, flaring into the ground, and under the ground the
    torn plate of its roots, which is seen only when it falls. The top follows the hips, the foot the bone "stem"."""
    t, p = "stem", "pelvis"

    def held(z):
        u = max(0.0, min(1.0, (z - 0.2) / 2.8))
        return (t, p, u * u * (3 - 2 * u)) if 0.0 < u < 1.0 else (p if u >= 1.0 else t)

    line = [((0.0, -0.95, 3.5), 1.0), ((0.05, -0.95, 2.7), 1.06), ((0.0, -0.9, 1.9), 1.0), ((-0.08, -0.8, 1.1), 1.08),
            ((-0.05, -0.72, 0.3), 1.28), ((0.0, -0.66, -0.45), 1.62), ((0.0, -0.62, SOIL), 2.15), ((0.0, -0.6, -1.6), 2.3),
            ((0.0, -0.6, -2.2), 1.7), ((0.0, -0.6, -2.7), 0.7)]

    def paint(centre, normal):
        if centre.z < SOIL - 0.35:
            return "bark_dark"
        angle = math.atan2(normal.x, normal.y)
        if abs(angle - 2.2 - 0.3 * noise.noise(centre * 1.4)) < 0.5 * max(0.0, math.sin(math.pi * (centre.z + 0.9) / 3.6)):
            return "deadwood"
        return None

    g.tube([q for q, _ in line], [r for _, r in line], [held(q[2]) for q, _ in line], segments=14, rough=0.13, seed=91,
           twist=0.1, scale=(1.2, 1.0), cracks=((2, 0, 7, 0.22), (7, 1, 7, 0.24), (11, 0, 6, 0.18)), paint=paint)
    # old roots wound round it, as thick as a man
    for start, turns, thick, z0, z1 in ((0.9, 0.45, 0.3, -1.2, 3.6), (3.4, -0.4, 0.26, -1.2, 3.2), (5.0, 0.35, 0.3, -1.3, 2.4)):
        points = []
        for i in range(8):
            z = z0 + (z1 - z0) * i / 7
            wide = 1.06 + 1.0 * max(0.0, min(1.0, (0.4 - z) / 1.5)) ** 1.3
            a = start + math.tau * turns * i / 7
            points.append((math.sin(a) * wide * 1.2, -0.75 + math.cos(a) * wide, z))
        g.tube(points, [thick * (1.25 - 0.9 * i / 7) for i in range(8)], [held(q[2]) for q in points], "bark_dark", 6, 0.12,
               seed=int(start * 9), twist=0.25)
    for at, size, seed in (((0.85, 0.1, 1.5), (0.5, 0.45, 0.6), 161), ((-1.15, -0.5, 0.5), (0.6, 0.6, 0.55), 162),
                           ((0.5, -1.8, 1.9), (0.5, 0.45, 0.5), 163)):
        g.knot(Vector(at), size, held(at[2]), "bark", seed=seed, cuts=4)
    g.bough([(1.0, -0.7, 2.0), (1.75, -0.5, 2.35), (2.1, -0.35, 3.0)], 0.24, p, seed=164, pale=0.6)
    g.bough([(-1.0, -1.1, 1.5), (-1.7, -1.5, 1.7), (-2.0, -1.8, 2.3)], 0.22, held(1.5), seed=165, pale=0.6)
    # the plate: roots torn off short, pale where they broke
    for k in range(17):
        a = math.tau * k / 17 + 0.3 * math.sin(k * 1.7)
        low = 0.35 + 0.65 * abs(math.sin(k * 2.3))
        out = Vector((math.sin(a), math.cos(a), 0.0))
        base = Vector((0.0, -0.6, SOIL - 0.45 - 0.6 * low)) + out * (1.9 - 0.8 * low)
        way = (out * (1.1 - 0.6 * low) + Vector((0, 0, -0.5 - 0.7 * low))).normalized()
        long = 1.0 + 1.1 * abs(math.sin(k * 3.7))
        bend = Vector((out.y, -out.x, 0.0)) * 0.3 * math.sin(k * 2.9)
        g.bough([base - way * 0.3, base + way * long * 0.5 + bend, base + way * long], 0.3 + 0.14 * math.cos(k * 2.1), t,
                "bark_dark" if k % 2 else "bark", seed=170 + k, pale=0.5, tip=0.12)
    g.take_surface()
    g.crack([(0.35, 3.1), (0.15, 2.4), (0.45, 1.7), (0.2, 0.9), (0.5, 0.1), (0.3, -0.7)], 0.24, held(1.2), "charge_vein", proud=0.05)
    g.crack([(-0.55, 1.9), (-0.75, 1.2), (-0.5, 0.5), (-0.85, -0.2)], 0.2, held(0.9), "charge_vein", proud=0.05)
    for at, long, wide, seed in (((0.95, -0.2, 2.9), 1.7, 0.26, 191), ((-1.15, -0.9, 2.8), 1.5, 0.24, 192)):
        g.hang(at, long, wide, p, seed=seed)


def _collar(m, g):
    """What it is grown into the ground by: thick roots that come down off the trunk and run away through the earth in
    humps, forking. Bone "base": it stays in the ground when the tree falls. In the world's own height: the ground is 0."""
    middle = Vector((0.0, -0.65, 0.0))
    for k in range(11):
        a = math.tau * k / 11 + 0.3 * math.sin(k * 2.7)
        out = Vector((math.sin(a), math.cos(a), 0.0))
        along = Vector((out.y, -out.x, 0.0))
        long = 0.85 + 0.45 * abs(math.sin(k * 1.9 + 0.4))
        high = 1.0 + 0.7 * abs(math.sin(k * 2.3))
        thick = 0.42 + 0.2 * abs(math.cos(k * 1.3))
        bend = 0.55 * math.sin(k * 3.1 + 0.5)
        path = ((1.25, high, 0.0), (1.85, high * 0.72, 0.15), (2.45, 0.3, 0.5), (3.2, 0.1, 1.0), (4.0, 0.3, 0.8), (4.8, 0.0, 0.1),
                (5.6, -0.35, -0.5))
        points = [middle + out * (1.25 + (far - 1.25) * long) + along * bend * side + Vector((0, 0, z)) for far, z, side in path]
        g.tube(points, [thick * r for r in (1.0, 1.1, 0.95, 0.8, 0.62, 0.42, 0.06)], "base", "bark" if k % 3 else "bark_dark",
               7, 0.13, seed=130 + k, twist=0.22, caps=(True, True))
        fork = points[3]
        way = (out * 0.75 + along * (0.8 if k % 2 else -0.8)).normalized()
        g.tube([fork - way * 0.2, fork + way * 0.8 + Vector((0, 0, 0.12)), fork + way * 1.7 + Vector((0, 0, -0.3))],
               [thick * 0.55, thick * 0.4, 0.05], "base", "bark_dark", 5, 0.12, seed=145 + k, twist=0.2)
        if k % 2:
            g.knot(middle + out * 1.9 + along * 0.55 + Vector((0, 0, 0.1)), (0.8, 0.75, 0.42), "base", "bark_dark", seed=150 + k, cuts=4)
