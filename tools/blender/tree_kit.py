"""The tree kit: wood and leaves for the trees of every planet. Trunks braided of strands that grip the ground as
roots and part into boughs, boughs that thicken at their joints, broken ends, crowns of leaf cards, hanging moss.

Only geometry: everything is added to a level_blocks.Mesh `m`, with UVs, smooth faces and normals of its own. Points
are (x, y, z) in metres, y up. The materials it uses are MATERIALS (a planet's builder adds them to lb.MATERIALS);
in the game mods/core/tree_view.gd draws them with the textures of tree_textures.py, tinted per planet.

- BARK / DEAD  living / bleached wood. UV along the part (u round, v along), colour (shade, near the ground, tone).
- END          the pale wood of a break.
- LEAF         leaf cards and hanging moss (one atlas). Colour (light, sway, hue).

On a planet's builder (root_blocks.py is the example; the textures are shared, built by tree_textures.py):
    lb.MATERIALS.update(tree_kit.MATERIALS)
    root_blocks.part_leaves((tree_kit.LEAF,))             # leaves become "<id>_leaves" nodes, not solid
    root_blocks.keep_boxes("mods/core/level/<planet>")    # pieces written down keep their boxes
then lb.main(). The planet's script dresses its level with mods/core/tree_view.gd, which tints it. Put wood in
props.solid / props.aerial (it is solid to players as drawn) and leaves in props.aerial; what stands 0.45-1.8 m over
the ground should stay where the old wood stood. When you rewrite a builder, keep the order of its random draws, or
what else it places (rocks with boxes of their own) moves off its boxes.

The pieces of the kit:
    tube      any limb: a spine with radii, ridged and twisted, its ends pointed, open or broken.
    braid     a trunk: a core wound with strands; each strand grips the ground as a root and may leave as a bough.
    bough     a branch from a to b, thick at its joint, rising and crooked.
    forked    a bough with side branches; returns the tips for the crown.
    roots     roots over the ground round a trunk (climb=False round a hollow stem).
    pad       one cloud of leaves.          crown   pads over a list of (x, y, z, radius).
    hang      a beard of hanging moss.      splinters   the jagged rim of a break.
    disc      the flat end of a sawn or broken stem, with rings.
"""

import math
import os

import numpy as np

BARK, DEAD, END, LEAF = "tree_bark", "tree_dead", "tree_end", "tree_leaf"
WOOD = (BARK, DEAD, END)
MATERIALS = {
    BARK: ((0.16, 0.135, 0.11), 0.0, False),
    DEAD: ((0.3, 0.28, 0.25), 0.0, False),
    END: ((0.38, 0.3, 0.2), 0.0, False),
    LEAF: ((0.13, 0.2, 0.11), 0.0, True),
}
# Metres the bark tile covers round a part and along it, on a part thick enough to hold it (tools/textures/trees.py).
TILE = (2.0, 4.0)
# The parts of the leaf atlas: (u from, u to).
CLUSTER, MOSS = (0.0, 2 / 3), (2 / 3, 1.0)


def _v(p):
    return np.array(p, float)


def _unit(a):
    return a / max(float(np.linalg.norm(a)), 1e-9)


def _flat_ground(_x, _z):
    return 0.0


# ---------------------------------------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------------------------------------

def smooth_path(pts, radii, step=None, most=5):
    """The spine rounded off (Catmull-Rom), with rings no further apart than `step` (by default as the limb is thick)."""
    pts = [_v(p) for p in pts]
    n = len(pts)
    out, rad = [], []
    for i in range(n - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, n - 1)]
        thick = max(radii[i], radii[i + 1])
        want = step if step else float(np.clip(thick * 2.2, 0.55, 6.0 if thick > 2.0 else 2.2))
        parts = int(np.clip(math.ceil(np.linalg.norm(p2 - p1) / want), 1, most))
        for k in range(parts):
            t = k / parts
            q = 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                       + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t)
            out.append(q)
            rad.append(radii[i] + (radii[i + 1] - radii[i]) * t)
    out.append(pts[-1])
    rad.append(radii[-1])
    return out, rad


def along(pts, t):
    """The point and the direction at part `t` (0..1) of a path's length."""
    pts = [_v(p) for p in pts]
    lengths = [np.linalg.norm(b - a) for a, b in zip(pts[:-1], pts[1:])]
    want = t * sum(lengths)
    for a, b, long in zip(pts[:-1], pts[1:], lengths):
        if want <= long or b is pts[-1]:
            k = min(want / max(long, 1e-9), 1.0)
            return a + (b - a) * k, _unit(b - a)
        want -= long
    return pts[-1], _unit(pts[-1] - pts[-2])


def radius_at(radii, t):
    x = t * (len(radii) - 1)
    i = min(int(x), len(radii) - 2)
    return radii[i] + (radii[i + 1] - radii[i]) * (x - i)


# ---------------------------------------------------------------------------------------------------------
# Parts of a face
# ---------------------------------------------------------------------------------------------------------

def _tri(m, ids, uvs, mat, smooth=True):
    n = len(m.f)
    m.uv[n] = tuple(uvs)
    if smooth:
        m.smooth.add(n)
    m.tri(ids[0], ids[1], ids[2], mat)


def _vert(m, p, col):
    i = m.vert(p, col)
    m.raw.add(i)
    return i


def _wood_col(m, p, shade, tone, ground):
    rel = p[1] - ground(p[0], p[2])
    near = float(np.clip(1.0 - rel / 1.7, 0.0, 1.0))
    return _vert(m, p, (float(np.clip(shade, 0.0, 1.0)), near, float(np.clip(tone, 0.0, 1.0))))


# ---------------------------------------------------------------------------------------------------------
# Keeping to the old solid
# ---------------------------------------------------------------------------------------------------------

# Some pieces are solid as they were before their trees were remade (<model>.solid.res, src/shared/piece_solid.gd).
# Their old solid and ground are kept in solids/<piece id>.npz, and while such a piece is built its limbs are held to
# it where a hero meets them, so that the wood that is drawn is the wood that is solid.
SOLIDS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "solids")
MET = 2.1  # what stands this high over the ground or a solid top is met, metres
LET_BE = 3.0  # above it the wood is as it was built; between, part of the way
PROUD = 0.15  # how far the wood is left outside the solid
THROUGH = 0.4  # wood this far outside the solid is drawn in
FAR = 2.2  # a limb further from the solid than this is lifted over a head, or laid low
HOLLOW = 0.4  # a trunk's core this far behind the solid's face is brought out to it
FILL = 2.6  # but no further than this
FINE = 0.7  # rings of a limb are this far apart where a hero is
_keep = None


class _Solid:
    def __init__(self, path):
        from mathutils import Vector
        from mathutils.bvhtree import BVHTree
        data = np.load(path)
        tris = data["faces"].reshape(-1, 3, 3)[:, ::-1]  # Godot winds its faces the other way round
        verts = [Vector(p) for p in tris.reshape(-1, 3).tolist()]
        self.tree = BVHTree.FromPolygons(verts, [(i, i + 1, i + 2) for i in range(0, len(verts), 3)])
        self.heights = data["heights"]
        self.w, self.d = (int(x) for x in data["size"])
        self.vector = Vector
        self.rays = [Vector(v).normalized() for v in ((0.013, 1.0, 0.007), (1.0, 0.011, 0.017), (-0.019, 0.009, -1.0))]

    def ground(self, p):
        cols = self.w * 10 + 1
        i = min(max(int(round(p[0] + self.w * 5)), 0), self.w * 10)
        j = min(max(int(round(p[2] + self.d * 5)), 0), self.d * 10)
        return float(self.heights[j * cols + i])

    def over(self, p):
        """How high `p` is over what a hero stands on under it: the ground, or a top of the solid."""
        low = self.ground(p)
        at, down = self.vector(p), self.vector((0.0, -1.0, 0.0))
        for _ in range(8):
            hit = self.tree.ray_cast(at, down)
            if hit[0] is None or hit[0].y <= low:
                break
            if abs(hit[1].y) > 0.5 and p[1] - hit[0].y > 0.35:
                return p[1] - hit[0].y
            at = hit[0] + down * 0.01
        return p[1] - low

    def _winding(self, p, direction):
        at, travelled, hits = self.vector(p), 0.0, []
        for _ in range(48):
            hit = self.tree.ray_cast(at, direction)
            if hit[0] is None:
                break
            travelled += hit[3] + 0.002
            hits.append((travelled, 1 if hit[1].dot(direction) > 0.0 else -1))
            at = hit[0] + direction * 0.002
        return sum(step for _, step in hits), hits

    def inside(self, p):
        return sum(self._winding(p, d)[0] > 0 for d in self.rays) >= 2

    def way_out(self, p, direction):
        """How far along `direction` from `p`, which is inside, the solid ends; None if it does not."""
        d = self.vector(direction).normalized()
        count, hits = self._winding(p, d)
        for far, step in hits:
            count -= step
            if count <= 0:
                return far
        return None

    def nearest(self, p):
        return np.array(self.tree.find_nearest(self.vector(p))[0])


def keep(pid):
    """The limbs built from now on are those of the piece `pid` (none if it has no old solid)."""
    global _keep
    path = os.path.join(SOLIDS, pid + ".npz") if pid else ""
    _keep = _Solid(path) if os.path.isfile(path) else None


def _finer(spine, rad):
    """More rings where the limb is near the ground, so that it can be held there."""
    out, sizes = [spine[0]], [rad[0]]
    for a, b, ra, rb in zip(spine[:-1], spine[1:], rad[:-1], rad[1:]):
        low = min(a[1] - _keep.ground(a), b[1] - _keep.ground(b)) - max(ra, rb)
        parts = int(np.clip(math.ceil(np.linalg.norm(b - a) / FINE), 1, 12)) if low < LET_BE + 1.0 else 1
        for k in range(1, parts + 1):
            out.append(a + (b - a) * (k / parts))
            sizes.append(ra + (rb - ra) * (k / parts))
    return out, sizes


def _held(spine, rad):
    """The spine, moved into the old solid where it runs outside it at a height a hero meets."""
    shift = [np.zeros(3) for _ in spine]
    for i, (c, r) in enumerate(zip(spine, rad)):
        over = _keep.over(c)
        if over - r > LET_BE or _keep.inside(c):
            continue
        near = _keep.nearest(c)
        away = float(np.linalg.norm(c - near))
        if away + r <= THROUGH:
            continue
        if away - r > FAR:
            floor = c[1] - over
            to = floor + MET + r + 0.3 if over > 1.2 else floor - r * 0.6
            shift[i] = np.array((0.0, to - c[1], 0.0))
        else:
            deep = near + (near - c) / max(away, 1e-6) * min(r, 0.4)
            move = deep - c
            shift[i] = move * min(1.0, (away + r - THROUGH) / max(float(np.linalg.norm(move)), 1e-6))
        weight = float(np.clip((LET_BE - (over - r)) / (LET_BE - MET), 0.0, 1.0))
        shift[i] *= weight
    # The limb bends into place, it does not jump.
    for _ in range(2):
        shift = [shift[i] if float(np.linalg.norm(shift[i])) > 1e-6 else
                 (shift[max(i - 1, 0)] + shift[min(i + 1, len(shift) - 1)]) * 0.3 for i in range(len(shift))]
    return [c + d for c, d in zip(spine, shift)]


def _part(centre, q, fill=False):
    """How far of its way from `centre` the point `q` of a limb's face is to stay: less than 1 where it stands out
    of the old solid, more (with `fill`, for a trunk's core) where the solid's face is well outside it."""
    off = q - centre
    far = float(np.linalg.norm(off))
    over = _keep.over(q)
    if far < 1e-6 or not -0.2 < over < LET_BE:
        return 1.0
    ends = _keep.way_out(centre, off)
    if ends is None:
        return 1.0
    weight = float(np.clip((LET_BE - over) / (LET_BE - MET), 0.0, 1.0))
    if far > ends + THROUGH or (fill and HOLLOW < ends - far < FILL):
        return 1.0 + ((ends + (PROUD if far > ends else -PROUD)) / far - 1.0) * weight
    return 1.0


def _hold(spine, rings, fill):
    """The rings of a limb, drawn in where they stand out of the old solid."""
    part = np.ones((len(rings), len(rings[0])))
    for i, (centre, ring) in enumerate(zip(spine, rings)):
        if _keep.inside(centre):
            part[i] = [_part(centre, q, fill) for q in ring]
    # What is moved takes what is round it along, or the face is left jagged.
    for _ in range(2):
        tall = np.vstack([part[:1], part, part[-1:]])
        mean = (tall[:-2] + tall[2:] + np.roll(part, 1, 1) + np.roll(part, -1, 1)) / 4
        part = np.where(mean < 1.0, np.minimum(part, mean), np.where(part > 1.0, part, (part + mean) / 2))
    return [[centre + (q - centre) * part[i, k] for k, q in enumerate(ring)]
            for i, (centre, ring) in enumerate(zip(spine, rings))]


def held(centre, q):
    """A point of a face made by hand (not a tube), drawn towards `centre` if it stands out of the old solid."""
    centre, q = _v(centre), _v(q)
    if _keep is None or not _keep.inside(centre):
        return q
    return centre + (q - centre) * _part(centre, q)


# ---------------------------------------------------------------------------------------------------------
# The drawn wood against the old solid, at every height
# ---------------------------------------------------------------------------------------------------------

# The limbs are held to the old solid as they are built only where a hero walks. What is climbed, flown by, shot at and
# seen past reaches to the top, so a finished piece is gone over once more (level_blocks.main): wood far from the solid
# is cut away, the solid the new wood does not cover is drawn in bark of its own, and the leaves follow the wood.
STRAY = 0.55  # wood this far outside the solid is drawn in
GONE = 0.3  # a limb with more of itself than this out there is not drawn at all
BARE = 0.35  # solid this far from anything drawn is bare
WHOLE = 0.15  # a limb of the solid with more of itself than this bare is drawn whole, or it shows as loose bits
LIMB = 45.0  # a part of the solid with less face than this, square metres, is a limb; a stem is only patched
PIECE = 0.7  # the solid is drawn in triangles no longer than this
ADRIFT = 0.8  # a pad of leaves this far from all wood is brought to it
DARK = "bone"  # the dark of a mouth, a cleft or a knot hole (mire_trees.py)
LOOSE = 0.45  # a dark patch this far from all wood is left out


def has_old(pid):
    return os.path.isfile(os.path.join(SOLIDS, pid + ".npz"))


class _Join:
    def __init__(self):
        self.up = {}

    def root(self, a):
        while self.up.setdefault(a, a) != a:
            self.up[a] = self.up[self.up[a]]
            a = self.up[a]
        return a

    def join(self, a, b):
        self.up[self.root(a)] = self.root(b)


def _at(p):
    return (round(p[0], 3), round(p[1], 3), round(p[2], 3))


def _tree_of(points, faces):
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromPolygons([Vector(p) for p in points], faces) if faces else None


def _draw_in(m, solid):
    """`m` without the limbs that stand out of the solid, and with the rest of its wood kept near it. The dark of a
    hollow goes with the wood it lies in."""
    wood = [i for i, mat in enumerate(m.mat) if mat in WOOD or mat == DARK]
    join = _Join()
    for i in wood:
        a, b, c = (_at(m.v[v]) for v in m.f[i])
        join.join(a, b)
        join.join(b, c)
    out = {}
    for i in wood:
        for v in m.f[i]:
            key = _at(m.v[v])
            if key not in out:
                p = _v(m.v[v])
                far = float(np.linalg.norm(p - solid.nearest(p)))
                out[key] = far if far > STRAY and p[1] > solid.ground(p) and not solid.inside(p) else 0.0
    parts = {}
    for key in out:
        parts.setdefault(join.root(key), []).append(key)
    gone = {root for root, keys in parts.items() if sum(out[k] > 0.0 for k in keys) > GONE * len(keys)}
    drop = {i for i in wood if join.root(_at(m.v[m.f[i][0]])) in gone}
    for v in {v for i in wood if i not in drop for v in m.f[i]}:
        p = _v(m.v[v])
        if out.get(_at(p), 0.0) > 0.0:
            near = solid.nearest(p)
            m.v[v] = tuple(float(x) for x in near + _unit(p - near) * 0.12)
            m.nrm.pop(v, None)
    if not drop:
        return m
    kept = type(m)()
    moved = {}
    for i in range(len(m.f)):
        if i not in drop:
            kept.take(m, i, moved)
    return kept


def _drop_loose(m):
    """`m` without the dark patches that no longer lie on any wood, or they hang in the air as black shapes."""
    from mathutils import Vector
    wood = [m.f[i] for i, mat in enumerate(m.mat) if mat in WOOD]
    dark = [i for i, mat in enumerate(m.mat) if mat == DARK]
    if not wood or not dark:
        return m
    tree = _tree_of(m.v, [tuple(f) for f in wood])
    join = _Join()
    for i in dark:
        a, b, c = (_at(m.v[v]) for v in m.f[i])
        join.join(a, b)
        join.join(b, c)
    parts = {}
    for i in dark:
        parts.setdefault(join.root(_at(m.v[m.f[i][0]])), []).append(i)
    drop = set()
    for faces in parts.values():
        away = [tree.find_nearest(Vector(m.v[v]))[3] for i in faces for v in m.f[i]]
        if float(np.median(away)) > LOOSE:
            drop.update(faces)
    if not drop:
        return m
    kept = type(m)()
    moved = {}
    for i in range(len(m.f)):
        if i not in drop:
            kept.take(m, i, moved)
    return kept


def _pieces_of(a, b, c):
    long = max(np.linalg.norm(b - a), np.linalg.norm(c - b), np.linalg.norm(a - c))
    n = max(int(math.ceil(long / PIECE)), 1)
    grid = [[a + (b - a) * (i / n) + (c - a) * (j / n) for j in range(n + 1 - i)] for i in range(n + 1)]
    for i in range(n):
        for j in range(n - i):
            yield grid[i][j], grid[i + 1][j], grid[i][j + 1]
            if j < n - i - 1:
                yield grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]


def _bare(solid, faces, meshes):
    """The triangles of the old solid to draw: every part of it (a limb, a root) that the new wood leaves bare."""
    points, drawn = [], []
    for m in meshes:
        base = len(points)
        points.extend(m.v)
        drawn.extend(tuple(base + v for v in m.f[i]) for i, mat in enumerate(m.mat) if mat != LEAF)
    tree = _tree_of(points, drawn)
    new = _Solid.__new__(_Solid)  # the drawn wood, asked the same questions as the old solid
    new.tree, new.vector, new.rays = tree, solid.vector, solid.rays
    join = _Join()
    for a, b, c in faces:
        join.join(_at(a), _at(b))
        join.join(_at(b), _at(c))
    parts = {}
    for a, b, c in faces:
        part = parts.setdefault(join.root(_at(a)), [])
        for x, y, z in _pieces_of(a, b, c):
            normal = np.cross(y - x, z - x)
            if float(np.linalg.norm(normal)) < 1e-6:
                continue
            middle = (x + y + z) / 3
            if middle[1] < solid.ground(middle) + 0.2:
                continue
            # A face within other wood of the solid is never seen, unless the drawn wood there is thinner.
            if solid.inside(middle + _unit(normal) * 0.06) and (tree is None or new.inside(middle)):
                continue
            samples = (middle, (x + middle) / 2, (y + middle) / 2, (z + middle) / 2)
            bare = tree is None or any(tree.find_nearest(solid.vector(p))[3] > BARE for p in samples)
            part.append((x, y, z, bare))
    out = []
    for part in parts.values():
        face = sum(float(np.linalg.norm(np.cross(y - x, z - x))) * 0.5 for x, y, z, _ in part)
        whole = face < LIMB and sum(bare for *_, bare in part) > WHOLE * len(part)
        out.extend((x, y, z) for x, y, z, bare in part if bare or whole)
    return out


def _skin(m, solid, tris, mat):
    """Draws `tris` of the old solid in bark: rounded off, ridged, with UVs laid on from the side each looks to."""
    at, points, normals, faces = {}, [], [], []
    for a, b, c in tris:
        normal = _unit(np.cross(b - a, c - a))
        face = []
        for p in (a, b, c):
            key = _at(p)
            if key not in at:
                at[key] = len(points)
                points.append(p)
                normals.append(np.zeros(3))
            face.append(at[key])
            normals[at[key]] = normals[at[key]] + normal
        faces.append((face, normal))
    ids = []
    for p, n in zip(points, normals):
        n = _unit(n)
        ridge = math.sin(p[0] * 7.3 + p[2] * 5.9 + math.sin(p[1] * 1.7) * 1.3)
        q = p + n * (0.04 + 0.05 * ridge)
        tone = 0.5 + 0.35 * math.sin(p[0] * 2.1 + p[1] * 1.3) * math.sin(p[2] * 1.9 - p[1] * 0.7)
        ids.append(_wood_col(m, q, 0.72 + 0.2 * ridge, tone, lambda x, z: solid.ground((x, 0.0, z))))
    for face, normal in faces:
        uvs = []
        for i in face:
            x, y, z = points[i]
            if abs(normal[1]) > 0.75:
                uvs.append((x / TILE[0], z / TILE[1]))
            else:
                uvs.append(((z if abs(normal[0]) > abs(normal[2]) else x) / TILE[0], y / TILE[1]))
        _tri(m, [ids[i] for i in face], uvs, mat)


def _bring_leaves(meshes):
    """Moves the pads of leaves that hang in the air to the nearest wood that is still drawn."""
    points, wood = [], []
    for m in meshes:
        base = len(points)
        points.extend(m.v)
        wood.extend(tuple(base + v for v in m.f[i]) for i, mat in enumerate(m.mat) if mat in WOOD)
    tree = _tree_of(points, wood)
    if tree is None:
        return
    from mathutils import Vector
    for m in meshes:
        join = _Join()
        for i, mat in enumerate(m.mat):
            if mat == LEAF:
                a, b, c = m.f[i]
                join.join(a, b)
                join.join(b, c)
        cards = {}
        for v in list(join.up):
            cards.setdefault(join.root(v), []).append(v)
        # Cards close to one another are one pad, and move as one.
        pads, cells = _Join(), {}
        for root, verts in cards.items():
            centre = np.mean([m.v[v] for v in verts], axis=0)
            cell = tuple(int(math.floor(c / 0.9)) for c in centre)
            pads.root(root)
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for dz in (-1, 0, 1):
                        for other, there in cells.get((cell[0] + dx, cell[1] + dy, cell[2] + dz), []):
                            if float(np.linalg.norm(there - centre)) < 0.9:
                                pads.join(root, other)
            cells.setdefault(cell, []).append((root, centre))
        grown = {}
        for root, verts in cards.items():
            grown.setdefault(pads.root(root), []).extend(verts)
        for verts in grown.values():
            best = None
            for v in verts:
                hit = tree.find_nearest(Vector(m.v[v]))
                if best is None or hit[3] < best[0]:
                    best = (hit[3], _v(hit[0]) - _v(m.v[v]))
            if best[0] > ADRIFT:
                for v in verts:
                    m.v[v] = tuple(float(x) for x in _v(m.v[v]) + best[1])


def conform(pid, solid_mesh, aerial_mesh):
    """The two meshes of a finished piece's props, made to agree with its old solid at every height: (solid, aerial).
    A piece with no old solid is left as it is."""
    if not has_old(pid):
        return solid_mesh, aerial_mesh
    old = _Solid(os.path.join(SOLIDS, pid + ".npz"))
    data = np.load(os.path.join(SOLIDS, pid + ".npz"))
    faces = data["faces"].reshape(-1, 3, 3)[:, ::-1].astype(float)
    meshes = [_drop_loose(_draw_in(solid_mesh, old)), _drop_loose(_draw_in(aerial_mesh, old))]
    mats = [mat for m in meshes for mat in m.mat if mat in (BARK, DEAD)]
    mat = DEAD if mats.count(DEAD) > mats.count(BARK) else BARK
    _skin(meshes[1], old, _bare(old, faces, meshes), mat)
    _bring_leaves(meshes)
    return meshes[0], meshes[1]


# ---------------------------------------------------------------------------------------------------------
# Wood
# ---------------------------------------------------------------------------------------------------------

def tube(m, pts, radii, seed, sides=None, mat=BARK, depth=0.18, lobes=None, twist=0.2, shade=1.0, cap0="point",
         cap1="point", step=None, ground=_flat_ground, smooth=True, shade0=None, fill=False):
    """A limb along `pts` with `radii`: its face ridged in `lobes` rounded strands `depth` deep that wind `twist`
    radians a metre. Caps: "point", "broken" (splintered) or None (the end lies hidden in other wood). `shade0`
    darkens the start, where it leaves another part. Returns the smoothed spine and radii."""
    rng = np.random.RandomState(seed)
    if smooth:
        spine, rad = smooth_path(pts, radii, step)
    else:
        spine, rad = [_v(p) for p in pts], list(radii)
    if _keep is not None:
        spine, rad = _finer(spine, rad)
        spine = _held(spine, rad)
    n = len(spine)
    thick = max(rad)
    if sides is None:
        sides = int(np.clip(round(5.0 + thick * 5.0), 5, 16))
    if lobes is None:
        lobes = 2 if sides < 7 else (3 if sides < 10 else 4 if sides < 14 else 5)
    mean = float(np.mean(rad))
    # The grain of a thick trunk slants no more than that of a thin one, or the bark is drawn out in smears.
    twist = float(np.clip(twist, -0.32 / max(mean, 0.1), 0.32 / max(mean, 0.1)))
    reps = max(1, int(round(2 * math.pi * mean * 1.1 / TILE[0])))
    vlen = float(np.clip(2 * math.pi * mean / reps * TILE[1] / TILE[0], 0.9, 5.0))
    u0, v0 = rng.uniform(), rng.uniform()
    tone = rng.uniform()
    phase, phase2 = rng.uniform(0, 6.28), rng.uniform(0, 6.28)
    knots = rng.uniform(-1, 1, n)
    u = None
    faces, lit, shades, runs = [], [], [], []
    s = 0.0
    for i in range(n):
        t = _unit(spine[min(i + 1, n - 1)] - spine[max(i - 1, 0)])
        if u is None:
            u = np.cross(t, (1.0, 0.0, 0.0) if abs(t[1]) > 0.9 else (0.0, 1.0, 0.0))
        u = _unit(u - t * float(np.dot(u, t)))
        v = np.cross(t, u)
        if i:
            s += float(np.linalg.norm(spine[i] - spine[i - 1]))
        runs.append(s)
        k0 = 1.0 if shade0 is None else float(np.clip(shade0 + (1.0 - shade0) * s / max(rad[0] * 2.5, 0.3), 0, 1))
        places, lights = [], []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            turn = a + twist * s
            wave = abs(math.sin(turn * lobes * 0.5 + phase * 0.5 + 0.7 * math.sin(turn + phase2)))
            ridge = wave ** 0.55 - 0.68  # broad backs, narrow furrows
            r = rad[i] * (1.0 + depth * 1.35 * ridge + depth * 0.25 * math.sin(2 * turn + phase2 + s * 0.6)
                          + 0.05 * knots[i] + 0.035 * rng.uniform(-1, 1))
            q = spine[i] + r * (math.cos(a) * u + math.sin(a) * v)
            places.append(q)
            lights.append(shade * k0 * (1.0 - min(depth * 1.9, 0.4) * (1.0 - wave ** 0.55)))
        faces.append(places)
        lit.append(lights)
        shades.append(shade * k0)
    if _keep is not None:
        faces = _hold(spine, faces, fill)
    rings = [[_wood_col(m, q, light, tone, ground) for q, light in zip(places, lights)]
             for places, lights in zip(faces, lit)]

    def uv(k, i):
        # The grain follows the twist of the ridges.
        return (u0 + (k / sides + twist * runs[i] / (2 * math.pi)) * reps, v0 + runs[i] / vlen)

    for i in range(n - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            _tri(m, (rings[i][k], rings[i][k2], rings[i + 1][k2]), (uv(k, i), uv(k + 1, i), uv(k + 1, i + 1)), mat)
            _tri(m, (rings[i][k], rings[i + 1][k2], rings[i + 1][k]), (uv(k, i), uv(k + 1, i + 1), uv(k, i + 1)), mat)
    for end, cap, out in ((0, cap0, -1.0), (n - 1, cap1, 1.0)):
        if cap is None:
            continue
        d = _unit(spine[end] - spine[end - 1 if end else 1])
        ring = rings[end]
        if cap == "broken":
            splinters(m, [m.v[i] for i in ring], spine[end], d, rad[end], seed + 11, mat, ground,
                      reverse=end == 0)
            continue
        tip = _wood_col(m, spine[end] + d * rad[end] * 0.9, shades[end], tone, ground)
        for k in range(sides):
            k2 = (k + 1) % sides
            a, b = uv(k, end), uv(k + 1, end)
            top = ((a[0] + b[0]) / 2, a[1] + out * rad[end] * 1.2 / vlen)
            if end:
                _tri(m, (ring[k], ring[k2], tip), (a, b, top), mat)
            else:
                _tri(m, (ring[k2], ring[k], tip), (b, a, top), mat)
    return spine, rad


def splinters(m, ring, centre, direction, radius, seed, mat=BARK, ground=_flat_ground, reach=1.7, reverse=False,
              floor=True):
    """The rim of a break: long splinters of uneven height off `ring` (points), pale wood within them."""
    rng = np.random.RandomState(seed)
    centre, d = _v(centre), _unit(_v(direction))
    ring = [_v(p) for p in ring]
    if reverse:
        ring = ring[::-1]
    n = len(ring)
    rise = rng.uniform(0.15, 0.7, n)
    rise[rng.randint(n)] = 1.0
    rise[rng.randint(n)] = 0.85
    rise = rise * radius * reach
    base = [_wood_col(m, p, 0.9, 0.5, ground) for p in ring]
    for k in range(n):
        k2 = (k + 1) % n
        mid = (ring[k] + ring[k2]) / 2
        tall = max(rise[k], rise[k2])
        tip_p = centre + (mid - centre) * rng.uniform(0.86, 1.04) + d * tall
        low = (rise[k] + rise[k2]) * 0.12
        inner = centre + (mid - centre) * 0.55 - d * radius * 0.35
        tip = _wood_col(m, tip_p, 1.0, 0.5, ground)
        a = _wood_col(m, ring[k] + d * low, 0.95, 0.5, ground)
        b = _wood_col(m, ring[k2] + d * low, 0.95, 0.5, ground)
        u = k / n * 2.0
        _tri(m, (base[k], base[k2], b), ((u, 0.6), (u + 2 / n, 0.6), (u + 2 / n, 0.4)), mat, False)
        _tri(m, (base[k], b, a), ((u, 0.6), (u + 2 / n, 0.4), (u, 0.4)), mat, False)
        _tri(m, (a, b, tip), ((u, 0.4), (u + 2 / n, 0.4), (u + 1 / n, 0.0)), mat, False)
        # The pale face of the splinter and of the hollow below it.
        deep = _wood_col(m, inner, 0.45, 0.5, ground)
        pa = _wood_col(m, ring[k] + d * low, 0.85, 0.5, ground)
        pb = _wood_col(m, ring[k2] + d * low, 0.85, 0.5, ground)
        pt = _wood_col(m, tip_p, 1.0, 0.5, ground)
        _tri(m, (pb, pa, pt), ((u + 2 / n, 0.7), (u, 0.7), (u + 1 / n, 0.0)), END, False)
        _tri(m, (pa, pb, deep), ((u, 0.7), (u + 2 / n, 0.7), (u + 1 / n, 1.0)), END, False)
    # The floor of the break (left out where something else closes it).
    if not floor:
        return
    mid_id = _wood_col(m, centre - d * radius * 0.45, 0.35, 0.5, ground)
    inner = [_wood_col(m, centre + ((ring[k] + ring[(k + 1) % n]) / 2 - centre) * 0.55 - d * radius * 0.35, 0.45, 0.5,
                       ground) for k in range(n)]
    for k in range(n):
        _tri(m, (inner[k - 1], inner[k], mid_id), ((0.0, 0.0), (0.3, 0.0), (0.15, 0.4)), END, False)


def disc(m, centre, radius, sides, seed, y_noise=0.08, ground=_flat_ground, dish=0.06, rim=1.0):
    """The flat top of a stem broken or sawn across, facing up: rings of old wood, a rough heart."""
    rng = np.random.RandomState(seed)
    c = _v(centre)
    levels = ((rim, 0.62), (0.74, 1.0), (0.52, 0.72), (0.3, 0.95), (0.12, 0.6))
    rings = []
    wob = 1.0 + 0.09 * rng.uniform(-1, 1, sides)
    for f, light in levels:
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            p = c + (math.cos(a) * radius * f * wob[k], -dish * (1 - f) + y_noise * rng.uniform(-1, 1) * (f < rim),
                     math.sin(a) * radius * f * wob[k])
            ring.append((_wood_col(m, p, light, 0.5, ground), (0.5 + p[0] / 2.0, 0.5 + p[2] / 4.0)))
        rings.append(ring)
    for a, b in zip(rings[:-1], rings[1:]):
        for k in range(sides):
            k2 = (k + 1) % sides
            for ids in ((a[k], b[k2], a[k2]), (a[k], b[k], b[k2])):
                _tri(m, [i for i, _ in ids], [q for _, q in ids], END, False)
    mid = (_wood_col(m, c - (0, dish + 0.02, 0), 0.4, 0.5, ground), (0.5 + c[0] / 2.0, 0.5 + c[2] / 4.0))
    for k in range(sides):
        ids = (rings[-1][k], mid, rings[-1][(k + 1) % sides])
        _tri(m, [i for i, _ in ids], [q for _, q in ids], END, False)


# ---------------------------------------------------------------------------------------------------------
# Boughs, trunks and roots
# ---------------------------------------------------------------------------------------------------------

def crooked(a, b, seed, rise=0.16, kink=0.1, points=5):
    """A line from a to b that climbs in an arch and turns this way and that."""
    rng = np.random.RandomState(seed)
    a, b = _v(a), _v(b)
    long = float(np.linalg.norm(b - a))
    pts = [a]
    for i in range(1, points - 1):
        t = i / (points - 1)
        p = a + (b - a) * t
        p[1] += long * rise * math.sin(math.pi * t)
        p += rng.uniform(-1, 1, 3) * long * kink * (1.0 if i % 2 else 0.6)
        pts.append(p)
    pts.append(b)
    return pts


def bough(m, a, b, r0, r1, seed, rise=0.16, kink=0.08, mat=BARK, points=5, sides=None, cap1="point", twist=0.35,
          collar=1.5, depth=0.16, ground=_flat_ground):
    """A branch from `a` (inside the wood it leaves) to `b`: swollen where it joins, thinner outward. Returns its
    spine and radii."""
    pts = crooked(a, b, seed, rise, kink, points)
    radii = [r0 + (r1 - r0) * (i / (len(pts) - 1)) ** 0.85 for i in range(len(pts))]
    long = np.linalg.norm(_v(b) - _v(a))
    # One ring close by the joint, wide, and the branch draws in fast from it.
    neck, _ = along(pts, min(r0 * 2.0 / max(long, 0.1), 0.22))
    pts = [pts[0], neck] + [p for p in pts[1:] if np.linalg.norm(p - pts[0]) > np.linalg.norm(neck - pts[0]) * 1.2]
    radii = [r0 * collar, r0 * 1.04] + [float(np.interp(i, [1, len(pts) - 1], [r0 * 0.95, r1]))
                                        for i in range(2, len(pts))]
    return tube(m, pts, radii, seed, sides, mat, depth, twist=twist, cap0=None, cap1=cap1, shade0=0.72,
                ground=ground)


def forked(m, a, b, r0, seed, twigs=2, reach=0.45, rise=0.16, kink=0.1, mat=BARK, r1=None, cap1="point", up=0.35,
           ground=_flat_ground):
    """A bough with side branches that leave it in its outer half. Returns the tips [(point, radius)], the bough's
    own first."""
    rng = np.random.RandomState(seed)
    r1 = r0 * 0.22 if r1 is None else r1
    spine, rad = bough(m, a, b, r0, r1, seed, rise, kink, mat, cap1=cap1, ground=ground)
    long = float(np.linalg.norm(_v(b) - _v(a)))
    tips = [(spine[-1], rad[-1])]
    for k in range(twigs):
        t = 0.42 + 0.36 * (k + rng.uniform(0, 0.6)) / max(twigs, 1)
        at, d = along(spine, t)
        r = radius_at(rad, t) * 0.75
        side = _unit(np.cross(d, (0.0, 1.0, 0.0)) + rng.uniform(-0.2, 0.2, 3)) * (1.0 if k % 2 else -1.0)
        tip = at + (side * 0.8 + d * 0.55 + np.array([0.0, up + rng.uniform(-0.2, 0.3), 0.0])) * long * reach \
            * rng.uniform(0.75, 1.15)
        s2, r2 = bough(m, at, tip, max(r, 0.05), max(r * 0.2, 0.025), seed + 7 + k, 0.12, kink * 1.3, mat, 4,
                       cap1=cap1, collar=1.25, ground=ground)
        tips.append((s2[-1], r2[-1]))
    return tips


def braid(m, seed, radius, top, strands=5, axis=None, turn=2.4, mat=BARK, outs=(), ground_y=0.0, foot=1.5,
          core=0.56, crest=0.14, sides=None, ground=_flat_ground, root_top=0.4, swell=()):
    """A trunk: a core and strands wound round it. Each strand comes out of the ground as a root `foot` trunk
    radii out, climbs `turn` radians round the axis and ends at `top`: inside the crown of the trunk, or as a bough
    to its target in `outs` [(point, end radius)]. `axis(y)` -> (x, z) of the middle at height y. Returns the spines
    of the strands (and so of the boughs), [(spine, radii)]."""
    rng = np.random.RandomState(seed)
    axis = axis or (lambda _y: (0.0, 0.0))

    def at(y, ang, far):
        x, z = axis(max(y, 0.0))
        return np.array([x + math.cos(ang) * far, y + ground_y, z + math.sin(ang) * far])

    # The core.
    ys = [-0.6, top * 0.06, top * 0.22, top * 0.48, top * 0.75, top * 1.02]
    widths = [radius * 1.12, radius * 0.86, radius * core, radius * core * 0.95, radius * core * 0.9,
              radius * core * 0.5]
    # `swell`: how wide the core is at its lowest rings instead, in trunk radii.
    widths[:len(swell)] = [radius * w for w in swell]
    tube(m, [at(y, 0.0, 0.0) for y in ys], widths, seed, sides, mat, 0.22, twist=turn / max(top, 1.0), shade=0.55,
         cap0=None, cap1="point", ground=ground, fill=True)
    out = []
    start = rng.uniform(0, 6.28)
    for k in range(strands):
        a = start + 2 * math.pi * k / strands + rng.uniform(-0.25, 0.25)
        tw = turn * rng.uniform(0.8, 1.2)
        thick = radius * rng.uniform(0.38, 0.48) * (1.0 if strands < 6 else 0.9)
        far = radius * rng.uniform(0.58, 0.68)
        pts = [at(-0.4, a - 0.5, radius * foot * rng.uniform(0.9, 1.08)),
               at(min(radius * 0.2, root_top * 0.6), a - 0.34, radius * (0.45 + 0.55 * foot)),
               at(min(radius * 0.75, top * 0.14), a - 0.1, radius * 0.72),
               at(top * 0.34, a + tw * 0.28, far),
               at(top * 0.66, a + tw * 0.62, far * 0.96),
               at(top * 0.94, a + tw, far)]
        radii = [thick * 0.35, thick * 0.85, thick * 1.1, thick, thick * 0.92, thick * 0.85]
        target = outs[k] if k < len(outs) else None
        if target is None:
            pts.append(at(top * 1.12, a + tw * 1.1, far * 0.7))
            radii.append(thick * 0.3)
        else:
            end, r1 = _v(target[0]), target[1]
            from_p = pts[-1]
            flat = end - from_p
            flat[1] = 0.0
            elbow = from_p + flat * 0.4 + np.array([0.0, (end[1] - from_p[1]) * 0.62 + np.linalg.norm(flat) * crest, 0.0])
            elbow += rng.uniform(-0.6, 0.6, 3) * radius * 0.5
            knee = elbow + (end - elbow) * 0.55 + rng.uniform(-0.6, 0.6, 3) * radius * 0.6
            pts += [elbow, knee, end]
            radii += [max(thick * 0.6, r1), max(thick * 0.42, r1), r1]
        out.append(tube(m, pts, radii, seed + 31 * (k + 1), sides, mat, 0.16, twist=tw / max(top, 1.0) * 1.5,
                        shade=1.0, cap0="point", cap1="point", ground=ground))
    return out


def roots(m, cx, cz, start, count, reach, thick, seed, mat=BARK, ground=_flat_ground, fork=True, climb=True):
    """Roots that run out over the ground from round a trunk, climbing it where they begin (not with `climb` off, for a
    stem that is hollow), and dive in. The spines are those of root_blocks.surface_roots, drawn with the same numbers,
    so the boxes of a piece still hold them."""
    rng, more = np.random.RandomState(seed), np.random.RandomState(seed + 991)
    for k in range(count):
        a = 2 * math.pi * (k + rng.uniform(-0.3, 0.3)) / count
        turn = rng.uniform(-0.7, 0.7)
        long = reach * rng.uniform(0.7, 1.1)
        pts, radii = [], []
        if climb:
            # Up the side of the trunk, so it grows out of it and is not stuck on.
            pts.append((cx + math.cos(a) * start * 0.6, thick * 3.2, cz + math.sin(a) * start * 0.6))
            radii.append(thick * 0.75)
        bumps = more.uniform(0, 6.28)
        for i in range(8):
            t = i / 7.0
            r = start + long * t
            ang = a + turn * t * t
            y = thick * (1.4 * (1 - t) ** 3 + 0.35 - 0.8 * t) + thick * 0.35 * math.sin(t * 9.0 + bumps) * (1 - t) * t * 3
            pts.append((cx + math.cos(ang) * r, y, cz + math.sin(ang) * r))
            radii.append(thick * (1.18 - 0.92 * t))
        spine, rad = tube(m, pts, radii, seed * 13 + k, int(np.clip(round(6 + thick * 3), 6, 10)), mat, 0.15,
                          twist=0.7, cap0="point", cap1="point", ground=ground, step=max(long / 7.0, 0.6))
        # A lesser root that parts from it and goes into the earth: low, so it is stepped over.
        if fork and k % 2 == 0 and long > 2.0:
            from_p, d = along(spine, 0.45)
            r0 = min(radius_at(rad, 0.45) * 0.55, 0.3)
            side = np.cross(d, (0.0, 1.0, 0.0)) * more.choice((-1.0, 1.0))
            tip = from_p + (d * 0.5 + _unit(side) * 0.75) * long * 0.28
            tip[1] = -r0
            mid = (from_p + tip) / 2
            mid[1] = r0 * 0.4
            tube(m, [from_p, mid, tip], [r0, r0 * 0.75, 0.03], seed * 13 + 50 + k, 5, mat, 0.12, cap0=None,
                 ground=ground)


# ---------------------------------------------------------------------------------------------------------
# Leaves and moss
# ---------------------------------------------------------------------------------------------------------

def _card(m, corners, uvs, normals, cols):
    ids = []
    for p, nrm, col in zip(corners, normals, cols):
        i = _vert(m, p, col)
        m.nrm[i] = tuple(float(x) for x in _unit(nrm))
        ids.append(i)
    _tri(m, (ids[0], ids[1], ids[2]), (uvs[0], uvs[1], uvs[2]), LEAF, False)
    _tri(m, (ids[0], ids[2], ids[3]), (uvs[0], uvs[2], uvs[3]), LEAF, False)


def heart(m, centre, rx, ry, seed, light=0.25):
    """The dark leaves within a crown: a few clusters that cross, so that less of the sky shows through it."""
    rng = np.random.RandomState(seed)
    c = _v(centre)
    u0, u1 = CLUSTER
    turn = rng.uniform(0, 6.28)
    for k in range(4):
        # One lies flat, three stand round the middle.
        face = np.array([0.15, 1.0, 0.1]) if k == 0 else np.array([math.cos(turn + k * 2.1), 0.35,
                                                                   math.sin(turn + k * 2.1)])
        face = _unit(face)
        t = _unit(np.cross(face, (0.0, 1.0, 0.0) if k else (1.0, 0.0, 0.0)))
        b = np.cross(face, t)
        w, h = rx * 1.5, (rx if k == 0 else ry * 1.7)
        at = c + rng.uniform(-0.15, 0.15, 3) * rx
        corners = [at - t * w - b * h, at + t * w - b * h, at + t * w + b * h, at - t * w + b * h]
        _card(m, corners, [(u0, 1.0), (u1, 1.0), (u1, 0.0), (u0, 0.0)], [_unit(q - c) + (0.0, 0.4, 0.0) for q in corners],
              [(light, 0.0, 0.5)] * 4)


def pad(m, centre, rx, ry, seed, light=1.0, cards=None, core=True, size=None, hue=None):
    """One cloud of leaves, `rx` wide and `ry` tall: cards laid in layers over its face, darker underneath."""
    rng = np.random.RandomState(seed)
    c = _v(centre)
    n = int(np.clip(round(7 + rx * 5.5), 9, 34)) if cards is None else cards
    size = rx * float(np.interp(rx, [0.8, 2.0, 5.0], [1.25, 0.98, 0.76])) if size is None else size
    hue = rng.uniform() if hue is None else hue
    if core:
        heart(m, c, rx * 0.55, ry * 0.5, seed + 1, 0.3 * light)
    golden = math.pi * (3 - 5 ** 0.5)
    spin = rng.uniform(0, 6.28)
    for i in range(n):
        y = 1.0 - 1.4 * (i + 0.5) / n  # from the top to a little under the middle
        r = math.sqrt(max(1.0 - y * y, 0.0))
        a = spin + i * golden
        d = np.array([math.cos(a) * r, y, math.sin(a) * r])
        far = rng.uniform(0.68, 1.02) + (0.16 if i % 5 == 0 else 0.0)
        p = c + d * np.array([rx, ry, rx]) * far
        # The card leans between the face of the cloud and the level: leaves lie in layers.
        face = _unit(d * np.array([0.7, 1.0, 0.7]) + np.array([0.0, 0.75, 0.0]) + rng.uniform(-0.55, 0.55, 3))
        t = _unit(np.cross(face, rng.normal(0, 1, 3)))
        b = np.cross(face, t)
        s = size * rng.uniform(0.8, 1.2) * 0.5
        corners = [p - t * s - b * s, p + t * s - b * s, p + t * s + b * s, p - t * s + b * s]
        u0, u1 = CLUSTER
        uvs = [(u0, 1.0), (u1, 1.0), (u1, 0.0), (u0, 0.0)]
        if rng.uniform() < 0.5:
            uvs = uvs[1:] + uvs[:1]
        lit = light * float(np.clip(0.62 + 0.42 * y + rng.uniform(-0.1, 0.1), 0.12, 1.0))
        # Lit as a part of the whole cloud.
        normals = [(q - c) / np.array([rx * rx, ry * ry, rx * rx]) * np.array([1.0, 0.7, 1.0]) for q in corners]
        normals = [_unit(q) + np.array([0.0, 0.5, 0.0]) for q in normals]
        _card(m, corners, uvs, normals, [(lit, 0.12, hue)] * 4)


def crown(m, masses, seed, light=1.0, cards=1.0, moss=0.0, size=1.0):
    """Pads of leaves at `masses` [(x, y, z, radius)], darker low in the crown; `moss` of them trail beards."""
    rng = np.random.RandomState(seed)
    top = max(y for _, y, _, _ in masses)
    low = min(y for _, y, _, _ in masses)
    for n, (x, y, z, r) in enumerate(masses):
        h = (y - low) / max(top - low, 1.0)
        rx = r * 1.22 * size
        pad(m, (x, y, z), rx, r * 0.72 * size, seed + n * 7, light * (0.74 + 0.3 * h),
            max(int(round((7 + rx * 5.5) * cards)), 6))
        if rng.uniform() < moss:
            a = rng.uniform(0, 6.28)
            hang(m, (x + math.cos(a) * rx * 0.55, y - r * 0.25, z + math.sin(a) * rx * 0.55),
                 min(rng.uniform(0.8, 1.6) * r, max(y - 2.2, 0.3)), r * rng.uniform(0.5, 0.8), seed + n * 11 + 3, light)


def hang(m, at, length, width, seed, light=1.0):
    """A beard of moss hung from `at`: two strips that cross, each bent once, so it has a body from any side."""
    if length < 0.3:
        return
    rng = np.random.RandomState(seed)
    top = _v(at)
    yaw = rng.uniform(0, math.pi)
    drift = np.array([rng.uniform(-0.12, 0.12), 0.0, rng.uniform(-0.12, 0.12)]) * length
    hue = rng.uniform()
    u0, u1 = MOSS
    for k in range(2):
        a = yaw + k * math.pi / 2
        side = np.array([math.cos(a), 0.0, math.sin(a)]) * width * 0.5
        out = np.array([-side[2], 0.35 * width, side[0]])
        mid = top + np.array([0.0, -length * 0.5, 0.0]) + drift * 0.35
        end = top + np.array([0.0, -length, 0.0]) + drift
        flip = rng.uniform() < 0.5
        a0, a1 = (u1, u0) if flip else (u0, u1)
        for (p0, p1, v0, v1) in ((top, mid, 0.0, 0.5), (mid, end, 0.5, 1.0)):
            _card(m, [p0 - side, p0 + side, p1 + side, p1 - side], [(a0, v0), (a1, v0), (a1, v1), (a0, v1)], [out] * 4,
                  [(0.85 * light, v0, hue), (0.85 * light, v0, hue), (0.7 * light, v1, hue), (0.7 * light, v1, hue)])
