"""What is worn on the head."""
from clay import P, ball, box, gauss, hoop, pillow, plate, spike, spun, tube  # noqa: F401

FACE = [(112, 6), (128, 8), (155, 9), (185, 24), (203, 46), (211, 76), (212, 100), (209, 140), (200, 172), (188, 206), (168, 233), (146, 246),
        (112, 246), (92, 232), (72, 204), (58, 172), (50, 140), (46, 105), (48, 72), (60, 44), (85, 22)]


def shell(deep=83.0, front=38.0, half=84.0, top=62.0):
    """How a mask bends round a face."""
    def bend(x, up):
        side = (abs(x) / half) ** 2.3
        brow = (abs(up - 20).clip(top, None) - top) / 60.0
        return front - deep * side - 26.0 * brow ** 2
    return bend


def on(bend, px, py, out=0.0):
    import numpy as np
    x, _, up = P(px, py)
    return (x, float(bend(np.float64(x), np.float64(up))) + out, up)


def death_mask(it):
    icon = it.look()
    it.scale = 0.00098
    b = shell()
    at = lambda px, py, out=0.0: on(b, px, py, out)  # noqa: E731
    c = it.clay((-88, -62, -122), (88, 82, 126), 1.7)
    c.melt(plate(icon.mask(FACE), -5, 5, 3.0, b))
    for s in (-1, 1):
        m = lambda px, py, out=0.0: at(128 + s * px, py, out)  # noqa: E731, B023
        c.cut(ball(m(33, 112, 9), (25, 11, 13)), 6)  # the hollow of the eye
        c.melt(ball(m(33, 114, 0), (19, 10, 9.5)), 3)  # the lid
        c.melt(tube([m(8, 98, 3), m(22, 87, 6), m(42, 86, 4), m(60, 98, 1)], [3, 5, 5, 2]), 6)  # the brow
        c.melt(ball(m(40, 146, -2), (24, 11, 20)), 10)  # the cheek
        c.melt(ball(m(12, 165, 5), (8, 8, 7)), 4)  # the nostril
        c.cut(tube([m(18, 116, 9), m(33, 121, 10), m(49, 116, 7)], 1.7), 1)
        c.cut(tube([m(23, 172, 6), m(32, 186, 5)], 2.5), 4)
    c.melt(tube([at(128, 92, 3), at(128, 125, 12), at(128, 158, 21)], [6, 7, 9]), 6)
    c.melt(ball(at(128, 161, 17), (11, 10, 9)), 4)
    c.melt(tube([at(98, 196, 1), at(116, 190, 6), at(128, 192, 7), at(140, 190, 6), at(159, 196, 1)], [2, 4.5, 4.5, 4.5, 2]), 3)
    c.melt(tube([at(106, 203, 2), at(128, 207, 6), at(150, 203, 2)], [3, 6, 3]), 3)
    c.cut(tube([at(97, 197, 5), at(118, 197, 11), at(128, 198, 12), at(138, 197, 11), at(160, 197, 5)], 1.6), 1)
    c.melt(ball(at(128, 230, 0), (22, 10, 12)), 8)
    c.cut(tube([at(105, 20, 5), at(112, 45, 5), at(118, 65, 5), at(113, 88, 6)], 1.9), 0.5)
    c.cut(tube([at(126, 113, 12), at(118, 130, 6), at(100, 152, 7), at(92, 175, 6), at(62, 187, 6)], 1.9), 0.5)
    it.part("", c, 2200)


ITEMS = {"death_mask": death_mask}


# --- Helpers ------------------------------------------------------------------

def mesh_of(verts, faces, outward=None):
    """A mesh of points (x, out, up). Faces look away from the middle of a closed solid; an open sheet says which way with
    outward(centre)."""
    import bmesh
    import bpy
    import numpy as np
    verts = np.asarray(verts, float)
    faces = [list(f) for f in faces]
    if outward:
        for f in faces:
            p = verts[f]
            n = sum(np.cross(p[i] - p[0], p[i + 1] - p[0]) for i in range(1, len(p) - 1))
            if np.dot(n, outward(p.mean(axis=0))) < 0:
                f.reverse()
    mesh = bpy.data.meshes.new("made")
    mesh.from_pydata(verts.tolist(), [], faces)
    work = bmesh.new()
    work.from_mesh(mesh)
    if not outward:
        bmesh.ops.recalc_face_normals(work, faces=work.faces)
        if work.calc_volume(signed=True) < 0.0:
            bmesh.ops.reverse_faces(work, faces=work.faces)
    bmesh.ops.triangulate(work, faces=work.faces)
    work.to_mesh(mesh)
    work.free()
    obj = bpy.data.objects.new("made", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def swept(path, side, across):
    """A strip along points: a rectangle `side` wide (a vector) and `across` thick (a vector), closed at both ends."""
    import numpy as np
    s, a = np.asarray(side, float) / 2, np.asarray(across, float) / 2
    verts = [np.asarray(p, float) + d for p in path for d in (s + a, -s + a, -s - a, s - a)]
    faces = [[i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k] for i in range(len(path) - 1) for k in range(4)]
    n = (len(path) - 1) * 4
    return mesh_of(verts, faces + [[0, 1, 2, 3], [n, n + 1, n + 2, n + 3]])


def prism(poly, at, u, v, w, thick, bevel=0.0):
    """An outline (a, b) laid in the plane of u and v at `at`, standing `thick` along w, its front edge bevelled."""
    import numpy as np
    at, u, v, w = (np.asarray(x, float) for x in (at, u, v, w))
    poly = np.asarray(poly, float)
    mid = poly.mean(axis=0)
    n = len(poly)
    reach = np.linalg.norm(poly - mid, axis=1)
    inner = mid + (poly - mid) * np.clip(1 - bevel / np.maximum(reach, 1e-6), 0.2, 1)[:, None]
    rings = [(poly, 0.0), (poly, thick - bevel), (inner, thick)]
    verts = [at + u * a + v * b + w * h for ring, h in rings for a, b in ring]
    faces = [[r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i] for r in range(2) for i in range(n)]
    faces += [list(range(n)), [2 * n + i for i in range(n)]]
    return mesh_of(verts, faces)


def regular(r, sides, turn=0.0, tall=1.0):
    import math
    return [(r * math.cos(turn + math.tau * i / sides), tall * r * math.sin(turn + math.tau * i / sides)) for i in range(sides)]


def sheet_of(it, plain=None):
    """A blank picture to compose paint on, in place of the icon; returns (the icon's own, the blank)."""
    import copy

    import numpy as np
    own = it.look()
    new = copy.copy(own)
    new.rgba = np.zeros_like(own.rgba)
    new.solid = np.zeros_like(own.solid)
    new.painted = None
    it.icon = new
    return own, new


def put(dst, where, colours, sx, sy):
    """Colours of a picture at (sx, sy), laid on the pixels `where` of the composed one."""
    import paint as K
    import numpy as np
    at = np.stack([sx[where], sy[where]], 1)
    dst.rgba[where, :3] = K.sample(colours, at)
    dst.rgba[where, 3] = 1.0
    dst.solid |= where
    dst.painted = None


def flat(icon, k, rgb):
    """A plain patch of one colour in the top left corner of the picture (empty there), for the swatch of a part."""
    x = 2 + 22 * k
    icon.rgba[2:20, x:x + 18] = (rgb[0] / 255.0, rgb[1] / 255.0, rgb[2] / 255.0, 1.0)
    icon.solid[2:20, x:x + 18] = True
    icon.painted = None
    return (x + 9, 11), 3


def homography(src, dst):
    """The map that takes the four points of dst to those of src."""
    import numpy as np
    rows, out = [], []
    for (x, y), (u, v) in zip(dst, src):
        rows += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        out += [u, v]
    h = np.append(np.linalg.solve(np.array(rows, float), np.array(out, float)), 1).reshape(3, 3)

    def go(x, y):
        q = np.stack([x, y, np.ones_like(x)], -1) @ h.T
        return q[..., 0] / q[..., 2], q[..., 1] / q[..., 2]
    return go


def fit_face(points, guess, prior):
    """Finds how a turned picture sees a mask that is the same left and right: the turn and the places of its features at
    once. points(p) -> [(model point, (px, py))]; guess: {name: value}; prior: {name: how far it may stray}. Names of the
    view: yaw, roll, dx, dy (pitch too)."""
    import numpy as np

    import paint as K
    names = list(guess)
    base = np.array([guess[n] for n in names], float)

    def view_of(p):
        return K.View(p.get("yaw", 0), p.get("pitch", 0), p.get("roll", 0), 1.0, p.get("dx", 0), p.get("dy", 0))

    def miss(x):
        p = dict(zip(names, x))
        view = view_of(p)
        out = []
        for model, seen in points(p):
            out += list(view(np.array([model], float))[0][:2] - np.array(seen, float))
        out += [(x[i] - base[i]) * 6.0 / prior[n] for i, n in enumerate(names) if n in prior]
        return np.array(out)
    x = base.copy()
    for _ in range(30):
        r = miss(x)
        J = np.stack([(miss(x + e * 0.1) - r) / 0.1 for e in np.eye(len(x))], 1)
        x -= np.linalg.solve(J.T @ J + 0.05 * np.eye(len(x)), J.T @ r)
    p = dict(zip(names, x))
    off = miss(x)[: 2 * len(points(p))].reshape(-1, 2)
    print("[face] " + " ".join("%s %.0f" % (n, v) for n, v in p.items()) + " | off " + " ".join("%.0f" % np.linalg.norm(o) for o in off))
    return p, view_of(p)


# --- Crown and circlet --------------------------------------------------------

def beggars_crown(it):
    import numpy as np

    import paint as K
    own, pic = sheet_of(it)
    it.scale = 0.0012
    it.at = (0.0, 0.0, -50.0)  # its lower edge at the origin
    R, T, K_UP = 118.0, 7.0, 0.75  # inner radius, wall; how much lower than the picture draws it
    colours = own.paint()
    y, x = np.mgrid[0:256, 0:256] + 0.5
    sx = 128 + (x - 128) * 118.0 / 125.0
    base = 163 + 50 * np.sqrt(np.clip(1 - ((sx - 128) / 122.0) ** 2, 0, 1))
    put(pic, (y > 55) & (y < 184), colours, sx, base - (178 - y) / K_UP)
    coin = (x - 128) ** 2 + (y - 140) ** 2 < 27 ** 2  # the coin as round as it is
    put(pic, coin, colours, x, 162 + (y - 140))

    # The points: one quarter, repeated; height above the lower edge.
    quarter = [(0, 108), (6, 90), (10, 90), (12, 80), (22, 46), (35, 60), (45, 80), (55, 60), (68, 46), (78, 80), (80, 90), (84, 90), (90, 108)]
    ang, tops = [], []
    for q in range(4):
        for a, h in quarter[:-1]:
            ang.append(a + 90 * q)
            tops.append(h)
    ang = [a - 360 if a > 180 else a for a in ang]
    order = np.argsort(ang)
    ang, tops = np.array(ang, float)[order], np.array(tops, float)[order]
    a_full = np.concatenate([ang, [ang[0] + 360]])
    h_full = np.concatenate([tops, [tops[0]]])
    # More points round, so the wall is round.
    fine = []
    for i in range(len(ang)):
        n = max(1, int(round((a_full[i + 1] - a_full[i]) / 6.0)))
        fine += [(a_full[i] + (a_full[i + 1] - a_full[i]) * k / n, h_full[i] + (h_full[i + 1] - h_full[i]) * k / n) for k in range(n)]
    n = len(fine)

    def pt(a, h, r):
        r = r + 0.09 * h
        a = np.radians(a)
        return (r * np.sin(a), r * np.cos(a), -50.0 + h)
    radial = lambda c: np.array((c[0], c[1], 0.0))  # noqa: E731
    outer_rows = [lambda t: (0, R + T + 4), lambda t: (15, R + T + 4), lambda t: (17, R + T), lambda t: (t, R + T)]

    def wall(rows, sign):
        verts = [pt(a, *rows[r](t)) for r in range(len(rows)) for a, t in fine]
        faces = [[r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i] for r in range(len(rows) - 1) for i in range(n)]
        return mesh_of(verts, faces, (lambda c: radial(c) * sign))
    it.part("", wall(outer_rows, 1), 0)
    it.part("", wall([lambda t: (0, R), lambda t: (t, R)], -1), 0, swatch=((70, 100), 3, "beggars_crown"))
    for rows, out in (([lambda t: (t, R), lambda t: (t, R + T)], (0, 0, 1)), ([lambda t: (0, R), lambda t: (0, R + T + 4)], (0, 0, -1))):
        verts = [pt(a, *rows[r](t)) for r in range(2) for a, t in fine]
        faces = [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)]
        it.part("", mesh_of(verts, faces, lambda c, o=out: np.array(o, float)), 0, swatch=((150, 205), 5, "beggars_crown"))
    # The coin, and the wire that holds it together.
    front = R + T + 0.09 * 38
    it.part("", prism(regular(23, 14), (0, front - 3, -12), (1, 0, 0), (0, 0, 1), (0, 1, 0), 9, 2.5), 0)

    def wire(a0, h0, a1, h1):
        path = [pt(a0 + (a1 - a0) * t, h0 + (h1 - h0) * t, R + T + 1.5 + 2.0 * np.sin(np.pi * t)) for t in (0, 0.3, 0.7, 1)]
        d = np.array(path[-1]) - np.array(path[0])
        o = radial(path[1]) / np.linalg.norm(radial(path[1]))
        side = np.cross(d, o)
        it.part("", swept(path, side / np.linalg.norm(side) * 5.0, o * 4.0), 0, swatch=((72, 164), 1, "beggars_crown"))
    for q in (0, 90, 180, 270):
        wire(q - 40, 30, q - 25, 27)
        wire(q - 40, 18, q - 25, 14)
        wire(q + 25, 13, q + 40, 32)
        wire(q + 25, 32, q + 40, 13)

    keep = lambda q: ~((q[:, 0] ** 2 + (q[:, 2] + 12) ** 2 < 30 ** 2) & (q[:, 1] > 0))  # noqa: E731
    it.mirrors = [K.same] + [K.where(K.spun_round((0, 0, 0), (0, 0, 1), d), keep) for d in (90, -90, 180, 45, -45, 135, -135)]
    it.relief = 0.0


def clear_head(it):
    import numpy as np

    import paint as K
    own, pic = sheet_of(it)
    it.scale = 0.0012
    R, T, H = 117.0, 7.0, 15.0  # inner radius, wall, half the height of the band
    colours = own.paint()
    y, x = np.mgrid[0:256, 0:256] + 0.5
    # The band: the stretch right of the plate, mirrored over and over.
    w = np.abs((x / 64.0) % 2 - 1)
    sx = 114 + 58 * w
    top = 99 + 0.0 * sx
    put(pic, (np.abs(y - 128) < H + 6), colours, sx, top + (y - (128 - H)) * 28.0 / (2 * H))
    # The plate, straightened.
    plate_dst = [(-34, 30), (34, 30), (22, -34), (-22, -34)]
    go = homography([(44, 78), (108, 92), (88, 146), (44, 130)], [(128 + a, 128 - b) for a, b in plate_dst])
    px, py = go(x, y)
    put(pic, (np.abs(x - 128) < 37) & (np.abs(y - 128) < 39), colours, px, py)

    n = 56
    a = np.arange(n) * (2 * np.pi) / n
    radial = lambda c: np.array((c[0], c[1], 0.0))  # noqa: E731

    def ring(rows, outward, **kw):
        verts = [(r * np.sin(t), r * np.cos(t), h) for r, h in rows for t in a]
        faces = [[k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i] for k in range(len(rows) - 1) for i in range(n)]
        it.part("", mesh_of(verts, faces, outward), 0, **kw)
    ring([(R + T - 2, -H), (R + T + 1, -H + 4), (R + T + 1, H - 4), (R + T - 2, H)], radial)
    dark = ((175, 37), 2, "clear_head")
    ring([(R, -H), (R, H)], lambda c: -radial(c), swatch=((175, 37), 2, "clear_head"))
    ring([(R, H), (R + T - 2, H)], lambda c: np.array((0.0, 0.0, 1.0)), swatch=((175, 37), 3, "clear_head"))
    ring([(R, -H), (R + T - 2, -H)], lambda c: np.array((0.0, 0.0, -1.0)), swatch=dark)

    steel = flat(pic, 0, (84, 98, 120))
    front = R + T - 2
    shield = [(-28, 30), (28, 30), (36, 12), (23, -22), (9, -35), (-9, -35), (-23, -22), (-36, 12)]
    it.part("", prism(shield, (0, front, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0), 13, 5), 0)
    hexa = [(0, 18), (12, 9), (12, -10), (0, -19), (-12, -10), (-12, 9)]
    it.part("", prism(hexa, (0, front + 12, -1), (1, 0, 0), (0, 0, 1), (0, 1, 0), 7, 5), 0, swatch=((65, 113), 5, "clear_head"))
    for s in (-1, 1):
        # The clasp, its bolt and the blade that hangs from it along the temple.
        base = (s * (R + T - 3), 0, 0)
        it.part("", prism([(-17, -21), (17, -21), (17, 21), (-17, 21)], base, (0, 1, 0), (0, 0, 1), (s, 0, 0), 10, 3), 0,
                swatch=((190, 108), 7, "clear_head"))
        it.part("", prism(regular(8, 8), (s * (R + T + 6), 0, 0), (0, 1, 0), (0, 0, 1), (s, 0, 0), 6, 3), 0,
                swatch=((209, 108), 3, "clear_head"))
        blade = [(-14, -16), (14, -16), (16, -34), (47, -55), (50, -66), (28, -78), (19, -66), (-11, -40)]
        it.part("", prism(blade, (s * (R + T - 1), 0, 0), (0, 1, 0), (0, 0, 1), (s, 0, 0), 8, 3), 0, swatch=steel)
    it.glow = [([(128 + a * 1.1, 129 - b * 1.1) for a, b in hexa], 1.0, 0.2)]
    # The gem is painted from where it is, not with a patch, so that it glows.
    it.parts[5] = it.parts[5][:3] + (None,)
    gem = (x - 128) ** 2 / 13.0 ** 2 + (y - 129) ** 2 / 20.0 ** 2 < 1
    put(pic, gem, colours, 65 + (x - 128) * 0.75, 115 + (y - 129) * 0.85)
    turns = [K.spun_round((0, 0, 0), (0, 0, 1), d) for d in (90, -90, 180, 45, -45, 135, -135)]
    off_plate = lambda q: ~((np.abs(q[:, 0]) < 40) & (q[:, 1] > R))  # noqa: E731
    it.mirrors = [K.same] + [K.where(t, off_plate) for t in turns]
    it.relief = 0.0


# --- Masks --------------------------------------------------------------------

def borrowed_face(it):
    import paint as K
    it.look()
    it.scale = 0.00095
    b = shell()
    at = lambda px, py, out=0.0: on(b, px, py, out)  # noqa: E731
    outline = [(34, 26), (100, 8), (128, 30), (140, 8), (228, 30), (228, 100), (214, 180), (170, 236), (128, 250), (86, 236), (44, 180), (30, 100)]
    c = it.clay((-100, -70, -126), (100, 80, 128), 1.7)
    c.melt(plate(it.icon.mask(outline), -5, 5, 3.0, b))
    for s in (-1, 1):
        m = lambda dx, py, out=0.0: at(128 + s * dx, py, out)  # noqa: E731, B023
        c.melt(tube([m(8, 92, 4), m(24, 78, 8), m(48, 70, 6), m(68, 82, 1)], [4, 6, 6, 2]), 5)  # the brow, up in the middle
        c.cut(ball(m(45, 105, 12), (21, 11, 10)), 3)  # the empty eye
        c.melt(tube([m(24, 107, 3), m(42, 94, 7), m(62, 99, 3)], 2.6), 2)
        c.melt(tube([m(25, 110, 3), m(44, 118, 6), m(63, 103, 3)], 2.4), 2)
        c.melt(ball(m(44, 145, -4), (21, 13, 22)), 9)  # the cheek
        c.melt(ball(m(12, 151, 6), (8, 8, 7)), 4)  # the nostril
    c.melt(tube([at(128, 82, 3), at(128, 115, 12), at(128, 143, 21)], [6, 7, 9]), 6)
    c.melt(ball(at(128, 148, 16), (10, 10, 9)), 4)
    lip = [at(*p, 5) for p in ((95, 204), (101, 189), (114, 179), (128, 177), (142, 179), (156, 188), (164, 203))]
    c.melt(tube(lip, [2.5, 4, 4.5, 4.5, 4.5, 4, 2.5]), 3)
    c.cut(plate([(96, 203), (103, 190), (115, 182), (128, 181), (141, 182), (154, 190), (162, 202), (146, 196), (128, 193), (111, 196)],
                -1, 30, 1.5, b), 2)
    c.melt(tube([at(108, 206, 2), at(128, 201, 5), at(150, 206, 2)], [2.5, 4, 2.5]), 3)
    c.melt(ball(at(128, 228, 0), (20, 9, 11)), 8)
    c.cut(tube([at(128, 22, 6), at(128, 90, 8), at(128, 130, 20), at(129, 175, 10), at(128, 245, 4)], 1.7), 1)  # the seam
    c.cut(tube([at(55, 25, 5), at(52, 50, 5), at(62, 68, 6), at(54, 88, 5)], 1.8), 1)
    c.cut(tube([at(60, 118, 6), at(46, 140, 4), at(52, 158, 5), at(44, 188, 5)], 1.8), 1)
    it.part("", c, 1900)
    for px, py, tilt in ((129, 34, 5), (128, 49, -5), (127, 77, 4), (127, 98, 4), (129, 221, 3)):
        o = 10 if py > 60 and py < 120 else 7
        w = it.clay((px - 144, 20, 112 - py), (px - 112, 66, 144 - py), 1.0)
        w.melt(tube([at(px - 11, py + tilt, o - 3), at(px, py, o), at(px + 11, py - tilt, o - 3)], 2.6))
        it.part("", w, 60, swatch=((125, 80), 2))
    it.glow = [([(30, 10), (126, 10), (126, 235), (60, 215), (28, 110)], 1.0, 0.82)]


def turned_face(it, b, look_at, guess, prior):
    """Fits a turned picture to the mask b bends: look_at(p) -> [(x, up, out over the shell), (px, py)]."""
    import numpy as np

    def points(p):
        return [((x, float(b(np.float64(x), np.float64(up))) + o, up), seen) for (x, up, o), seen in look_at(p)]
    p, it.view = fit_face(points, guess, prior)
    return p


def vow_ecstasy(it):
    import paint as K
    it.look()
    it.scale = 0.00097
    b = shell()

    def features(p):
        e, eu, m, mu, nu, bu, cu = (p[k] for k in ("ex", "eu", "mx", "mu", "nu", "bu", "cu"))
        return [((-e, eu, -2), (80, 94)), ((e, eu, -2), (155, 106)), ((0, nu, 26), (99, 136)), ((-m, mu, 2), (68, 153)),
                ((m, mu, 2), (148, 165)), ((0, bu, 6), (105, 193)), ((0, cu, 0), (103, 233))]
    p = turned_face(it, b, features, dict(yaw=-18, roll=7, dx=0, dy=0, ex=40, eu=22, mx=44, mu=-26, nu=-14, bu=-60, cu=-105),
                    dict(yaw=12, roll=8, dx=14, dy=8, ex=12, eu=8, mx=15, mu=10, nu=10, bu=12, cu=12))
    ex, eu, mx, mu, nu, bu, cu = (p[k] for k in ("ex", "eu", "mx", "mu", "nu", "bu", "cu"))
    at = lambda x, up, out=0.0: on(b, 128 + x, 128 - up, out)  # noqa: E731
    half = [(0, 116), (30, 110), (60, 112), (84, 108), (88, 70), (86, 30), (80, -20), (66, -60), (46, -86), (24, -104), (0, -112)]
    outline = [(128 + x, 128 - z) for x, z in half] + [(128 - x, 128 - z) for x, z in half[-2:0:-1]]
    c = it.clay((-94, -66, -122), (94, 84, 124), 1.7)
    c.melt(plate(outline, -5, 5, 3.0, b))
    top = cu + 8
    for s in (-1, 1):
        slit = [(-21, -4), (-11, 5), (0, 8), (12, 6), (21, -1), (10, -6), (-4, -8), (-15, -7)]  # the glowing eye, set in
        c.cut(plate([(128 + s * ex + dx, 128 - eu - du) for dx, du in slit], 0.5, 30, 1.0, b), 1)
        c.melt(tube([at(s * (ex - 20), eu - 3, 2), at(s * ex, eu + 10, 7), at(s * (ex + 22), eu + 1, 2)], 3.2), 2)
        c.melt(tube([at(s * (ex - 22), eu - 6, 2), at(s * ex, eu - 9, 4), at(s * (ex + 20), eu - 4, 2)], 2.2), 2)
        c.melt(tube([at(s * 10, eu + 14, 4), at(s * ex, eu + 27, 7), at(s * (ex + 28), eu + 15, 1)], [4, 5.5, 2]), 5)
        c.melt(ball(at(s * (mx + 6), (mu + eu) / 2 - 8, -3), (19, 14, 17)), 7)  # the round cheek of a grin
        c.melt(ball(at(s * 11, nu - 2, 6), (7, 7, 6)), 4)
    c.melt(tube([at(0, eu + 6, 3), at(0, (eu + nu) / 2, 12), at(0, nu + 3, 22)], [5.5, 6.5, 8]), 6)
    c.melt(ball(at(0, nu, 18), (10, 9, 8)), 3)
    grin = [(-mx, mu), (-mx * 0.55, mu - 6), (0, mu - 8), (mx * 0.55, mu - 5), (mx, mu), (mx * 0.62, (mu + bu) / 2 - 8), (0, bu),
            (-mx * 0.62, (mu + bu) / 2 - 8)]
    c.cut(plate([(128 + x, 128 - z) for x, z in grin], -1, 30, 1.5, b), 2)
    c.melt(tube([at(x, z, 4) for x, z in grin + grin[:1]], 2.8), 2)  # the lips
    c.melt(ball(at(0, top + 4, 1), (17, 9, 9)), 8)
    it.part("", c, 1900)
    for s in (-1, 1):
        # A ribbon from each slit, back along the head.
        path = [at(s * 82, 22, -1), (s * 92, -20, 16), (s * 94, -40, 8), (s * 90, -56, -4)]
        it.part("", swept(path, (0, 0, 17), (s * 3.5, 0, 0)), 0, swatch=((222, 116), 4))
    it.glow = [([(58, 76), (100, 80), (102, 110), (58, 100)], 0.45, 0.7), ([(128, 92), (182, 92), (182, 118), (128, 116)], 0.45, 0.7),
               ([(64, 142), (152, 156), (146, 182), (120, 198), (92, 192), (72, 170)], 0.45, 0.7)]
    it.mirrors = [K.same, K.mirrored(0), K.mirrored(1)]
    it.tile = 320


def vow_silence(it):
    import numpy as np

    import paint as K
    it.look()
    it.scale = 0.00068
    b = shell(118.0, 55.0, 122.0, 90.0)

    def features(p):
        m, mu, w, wu, nu, cu = (p[k] for k in ("mx", "mu", "wx", "wu", "nu", "cu"))
        return [((-m, mu, 4), (41, 139)), ((m, mu, 4), (172, 151)), ((0, mu, 12), (103, 151)), ((0, nu, 40), (88, 90)),
                ((0, cu, 2), (100, 219)), ((-w, wu, -4), (25, 31)), ((w, wu, -4), (236, 44))]
    p = turned_face(it, b, features, dict(yaw=-25, roll=3, dx=0, dy=0, mx=72, mu=-20, wx=108, wu=92, nu=28, cu=-90),
                    dict(yaw=10, roll=5, dx=25, dy=12, mx=18, mu=12, wx=14, wu=12, nu=12, cu=12))
    mx, mu, wx, wu, nu, cu = (p[k] for k in ("mx", "mu", "wx", "wu", "nu", "cu"))
    at = lambda x, up, out=0.0: on(b, 128 + x, 128 - up, out)  # noqa: E731
    it.at = (0.0, 0.0, cu + 0.107 / it.scale)  # its chin where the chin of death_mask is
    half = [(0, nu + 46), (14, nu + 47), (30, nu + 20), (56, nu + 10), (86, wu - 16), (wx - 5, wu + 10), (wx + 4, wu - 2),
            (wx, wu - 46), (wx - 10, mu - 14), (80, cu + 36), (46, cu + 4), (0, cu - 4)]
    outline = [(128 + x, 128 - z) for x, z in half] + [(128 - x, 128 - z) for x, z in half[-2:0:-1]]
    c = it.clay((-wx - 16, -88, cu - 16), (wx + 16, 112, max(wu, nu + 50) + 18), 2.0)
    c.melt(plate(outline, -6.5, 6.5, 4.0, b))
    c.melt(tube([at(0, nu + 44, 2), at(0, nu + 30, 16), at(0, nu + 4, 36)], [8, 10, 13]), 8)  # the nose
    c.melt(ball(at(0, nu - 2, 30), (16, 16, 13)), 5)
    for s in (-1, 1):
        c.melt(ball(at(s * 19, nu - 5, 16), (13, 13, 10)), 4)
        c.cut(ball(at(s * 14, nu - 14, 30), (7, 8, 4)), 2)  # nostril
        c.melt(ball(at(s * 58, mu + 26, -6), (26, 16, 22)), 12)  # the cheek
        c.melt(tube([at(s * 20, nu + 18, 5), at(s * 50, nu + 6, 8), at(s * (wx - 12), wu - 30, 3)], [3, 5, 3]), 4)
        c.cut(tube([at(s * 62, nu + 14, 9), at(s * 76, nu - 12, 9), at(s * 74, mu + 10, 8)], 2.2), 1)
    lips = [(-mx, mu), (-mx * 0.5, mu + 2), (0, mu), (mx * 0.5, mu + 2), (mx, mu)]
    for up in (9, -10):
        c.melt(tube([at(x, z + up * (1 - (x / mx) ** 2), 5) for x, z in lips], [2, 6, 7, 6, 2]), 3)
    c.cut(tube([at(x, z, 9) for x, z in lips], 2.2), 1)
    c.melt(ball(at(0, cu + 18, -2), (30, 14, 18)), 10)  # the chin
    it.part("", c, 1450)
    step = mx / 4.0
    for i, k in enumerate((-3.4, -2.3, -1.2, 0.0, 1.2, 2.3, 3.4)):
        x = k * step
        leans = (0.55,) if abs(k) > 2.5 else (0.6, -0.6)
        for lean in leans:
            x0, x1 = x - lean * step * 0.6, x + lean * step * 0.6
            path = [at(x0, mu - 16, 6), at(x, mu, 14), at(x1, mu + 16, 6)]
            w = it.clay((x - 22, 0, mu - 26), (x + 22, 110, mu + 26), 1.1)
            w.melt(tube(path, 3.1))
            it.part("", w, 36, swatch=((62, 141), 1))
    for s in (-1, 1):
        # The ring its strap goes through, and the strap.
        mid = np.array(at(s * (wx - 1), wu - 34, 3))
        r = it.clay(mid - 15, mid + 15, 1.0)
        r.melt(hoop(mid, (s * 0.3, 1, 0), 9, 3.2))
        it.part("", r, 70, swatch=((238, 78), 3))
        path = [at(s * (wx - 3), wu - 34, -2), (s * (wx + 1), -40, wu - 38), (s * (wx - 8), -86, wu - 44)]
        it.part("", swept(path, (0, 0, 16), (s * 4, 0, 0)), 0, swatch=((232, 60), 3))
    it.mirrors = [K.same, K.mirrored(0), K.mirrored(1)]
    it.tile = 320


def last_breath(it):
    import numpy as np

    import paint as K
    it.look(drop=[[(0, 60), (50, 60), (50, 100), (28, 140), (24, 150), (0, 150)], [(200, 115), (256, 115), (256, 168), (226, 150), (208, 146)]])
    it.scale = 0.00095
    leather = flat(it.icon, 0, (92, 68, 56))
    b = shell(92.0, 36.0, 80.0, 70.0)

    def features(p):
        e, eu, vu, cx, cu, co, du = (p[k] for k in ("ex", "eu", "vu", "cx", "cu", "co", "du"))
        return [((-e, eu, 3), (73, 100)), ((e, eu, 3), (146, 104)), ((0, vu, 44), (87, 209)), ((cx, cu, co), (182, 203)),
                ((0, du, -26), (124, 18))]
    p = turned_face(it, b, features, dict(yaw=-22, roll=0, pitch=4, dx=0, dy=0, ex=38, eu=30, vu=-62, cx=68, cu=-62, co=20, du=104),
                    dict(yaw=8, roll=4, pitch=6, dx=12, dy=10, ex=8, eu=8, vu=10, cx=10, cu=10, co=14, du=8))
    ex, eu, vu, cx, cu, co = (p[k] for k in ("ex", "eu", "vu", "cx", "cu", "co"))
    at = lambda x, up, out=0.0: on(b, 128 + x, 128 - up, out)  # noqa: E731
    half = [(0, 110), (32, 106), (58, 90), (74, 62), (78, 28), (74, -4), (60, -34), (52, -62), (36, -82), (0, -92)]
    outline = [(128 + x, 128 - z) for x, z in half] + [(128 - x, 128 - z) for x, z in half[-2:0:-1]]
    c = it.clay((-112, -76, -116), (112, 112, 124), 1.8)
    c.melt(plate(outline, -7, 7, 5.0, b))
    c.melt(ball((0, -6, 58), (68, 46, 52)), 14)  # the dome of the head
    c.cut(box((0, -84, 30), (110, 50, 130), None, 2), 4)
    goggle = [(-25, 6), (-17, 21), (10, 23), (26, 12), (20, -12), (4, -23), (-14, -18)]
    for s in (-1, 1):
        ring = [at(s * (ex + dx), eu + du, 9) for dx, du in goggle]
        c.cut(ball(at(s * ex, eu, 14), (21, 11, 18)), 3)
        c.melt(tube(ring + ring[:2], 6.5, 3), 2)
        c.melt(ball(at(s * ex, eu, -1), (18, 7, 15)), 1)  # the glass
        c.melt(ball(at(s * 36, -22, -4), (16, 11, 22)), 8)
    c.melt(tube([at(0, eu + 12, 6), at(0, eu - 20, 18), at(0, vu + 24, 30)], [7, 10, 18]), 8)  # the snout
    v0, v1 = np.array(at(0, vu + 6, 0)), np.array(at(0, vu, 46))
    c.melt(spun(v0, v1, [(0, 30), (0.45, 27), (0.5, 33), (0.95, 32), (1, 27)], hint=(0, 0, 1)), 4)
    way = (v1 - v0) / np.linalg.norm(v1 - v0)
    c.cut(spun(v1 - way * 6, v1 + way * 8, [(0, 23), (1, 23)], hint=(0, 0, 1)), 1)
    c.melt(spun(v1 - way * 10, v1 - way * 1, [(0, 9), (1, 8)], hint=(0, 0, 1)), 1)
    for k in range(8):
        q = k * np.pi / 4
        side = np.array((np.cos(q), 0, np.sin(q)))
        c.melt(tube([tuple(v1 - way * 5 + side * 6), tuple(v1 - way * 5 + side * 24)], 2.6), 0.5)
    for s in (-1, 1):
        end = np.array(at(s * cx, cu, co))
        ax = np.array((s * 0.5, 0.84, -0.12))
        ax /= np.linalg.norm(ax)
        foot = end - ax * 44
        c.melt(tube([at(s * 34, cu + 12, -4), tuple(foot + ax * 6)], [16, 18]), 6)
        c.melt(spun(foot, end, [(0, 26), (0.2, 27), (0.3, 34), (0.55, 33), (0.6, 30), (0.68, 33), (0.94, 33), (1, 28)], hint=(0, 0, 1)), 3)
        c.cut(spun(end - ax * 4, end + ax * 8, [(0, 24), (1, 24)], hint=(0, 0, 1)), 1)
        side = np.cross(ax, (0, 0, 1))
        side /= np.linalg.norm(side)
        up = np.cross(side, ax)
        for k in range(8):
            q = k * np.pi / 4
            hole = end - ax * 4 + (side * np.cos(q) + up * np.sin(q)) * 15
            c.cut(ball(tuple(hole), 4.2), 0.5)
        c.melt(ball(tuple(end - ax * 4), 6), 1)
    for crack in ([(-20, 106), (-14, 86), (-30, 70), (-26, 54)], [(30, 100), (22, 80), (38, 70), (30, 50), (52, 46)]):
        c.cut(tube([at(x, up, 12 if up < 70 else 4) for x, up in crack], 1.8), 1)
    it.part("", c, 2000)
    for s in (-1, 1):
        path = [at(s * 66, eu - 4, 3), (s * 84, -14, eu + 4), (s * 80, -54, eu + 6), (s * 62, -76, eu + 8)]
        it.part("", swept(path, (0, 0, 19), (s * 4.5, 0, 0)), 0, swatch=leather)
    it.mirrors = [K.same, K.mirrored(0), K.mirrored(1)]
    it.tile = 320


# --- On the hair and the temple ----------------------------------------------

def mourning_veil(it):
    import numpy as np

    import paint as K
    own, pic = sheet_of(it)
    it.scale = 0.00165
    ax, au = -51.0, 90.0  # the origin: the cloth fills the left of the composed picture, the comb's paint the right
    it.at = (ax, 0.0, au)
    colours = own.paint()
    y, x = np.mgrid[0:256, 0:256] + 0.5
    # The comb, stood straight.
    go = homography([(82, 4), (214, 27), (184, 124), (56, 100)], [(142, 8), (256, 8), (256, 90), (142, 90)])
    put(pic, (x > 141) & (y < 94), colours, *go(x, y))
    # The veil, gathered under the comb, with a waved hem.
    go = homography([(66, 98), (190, 116), (236, 232), (32, 222)], [(2, 30), (152, 30), (152, 240), (2, 240)])
    hem = [(152, 214), (146, 232), (132, 224), (116, 238), (99, 227), (78, 240), (60, 228), (42, 237), (24, 224), (8, 232), (2, 216)]
    cloth = [(44, 32), (110, 32), (128, 80), (141, 150)] + hem + [(13, 150), (26, 80)]
    import clay as C
    put(pic, C.inside(cloth) & (x < 153), colours, *go(x, y))
    it.view = K.View(0, 0, 0, 1.0, 122.0, 10.0)
    big = 1.14  # the comb over its drawing below
    at = lambda u, v: (128 + ax + u * big, 128 - (au + 3 + v * big))  # noqa: E731
    bow = lambda x, up: -10.0 * ((x - ax) / 57.0) ** 2  # noqa: E731
    frame_ = [(-49, 6), (-48, 18), (-34, 23), (-16, 21), (-8, 27), (0, 33), (8, 27), (16, 21), (34, 23), (48, 18), (49, 6), (46, -6),
              (24, 0), (0, 2), (-24, 0), (-46, -6)]
    c = it.clay((ax - 64, -26, au - 44), (ax + 64, 16, au + 50), 1.15)
    c.melt(plate([at(u, v) for u, v in frame_], -4.5, 4.5, 2.5, bow))
    bowed = lambda u, v, o=0.0: (ax + u * big, float(bow(ax + u * big, 0.0)) + o, au + 3 + v * big)  # noqa: E731
    c.melt(tube([bowed(u, v, 4) for u, v in ((-47, 4), (-24, 9), (0, 11), (24, 9), (47, 4))], 3.0), 1)  # the rail
    for s in (-1, 1):
        curl = [(8, 16), (18, 19), (26, 14), (22, 10), (18, 13)]
        c.melt(tube([bowed(s * u, v, 4) for u, v in curl], 1.8), 0.8)
        c.melt(tube([bowed(s * u, v, 4) for u, v in ((30, 17), (40, 19), (45, 12), (39, 11))], 1.8), 0.8)
    c.melt(spike(bowed(0, 15, 4), bowed(0, 34, 4), 5.0, 0.8), 1)
    for k in range(11):
        u = -43 + 8.6 * k
        top = 1.0 - (u / 46.0) ** 2 * 6.0
        c.melt(spike(bowed(u, top, 0), bowed(u * 1.03, -36 + 5 * (u / 43.0) ** 2, -3), 3.0, 1.1), 1)
    it.part("", c, 1700)

    def fold(x, up):
        u = x - ax
        fall = np.clip((au + 5 - up) / 205.0, 0, 1)
        return (-9.0 + 10.0 * fall * np.sin(u / 9.0) + 2.0 * np.sin(u / 4.3) * fall + 30.0 * fall ** 1.3
                - 16.0 * (u / 60.0) ** 2 * (0.6 + fall * 0.5))
    it.cloth("_flap", (2, 30, 154, 242), (ax, 5.0, au + 7), 0.0, fold, cloth, cols=12, rows=12)
    it.relief = 0.8


def grave_bloom(it):
    import numpy as np

    import paint as K
    it.look()
    it.scale = 0.00096
    it.at = P(132, 88, -22)
    mid = P(132, 82)
    cup = lambda x, up: 24.0 * np.clip(np.hypot(x - mid[0], up - mid[2]) / 78.0, 0, 1.2) ** 1.6  # noqa: E731
    at = lambda px, py, out=0.0: P(px, py, float(cup(np.float64(px - 128), np.float64(128 - py))) + out)  # noqa: E731
    petals = [
        [(123, 68), (117, 42), (129, 22), (151, 9), (155, 28), (153, 50), (143, 72)],
        [(141, 68), (158, 42), (180, 35), (216, 33), (201, 55), (180, 70), (148, 84)],
        [(146, 76), (186, 73), (215, 82), (195, 106), (177, 119), (157, 108), (138, 92)],
        [(141, 88), (122, 112), (100, 141), (81, 134), (83, 112), (99, 95), (125, 82)],
        [(128, 90), (98, 90), (73, 86), (50, 65), (77, 60), (103, 61), (128, 75)],
        [(127, 82), (102, 72), (82, 50), (77, 25), (103, 30), (120, 43), (136, 70)],
    ]
    c = it.clay((-84, -22, -10), (94, 62, 124), 1.35)
    for k, poly in enumerate(petals):
        lift = 2.5 if k % 2 else 0.0
        c.melt(pillow(poly, 5.0, lift, 8, bend=cup), 1.5)
        tip = max(poly, key=lambda q: (q[0] - 132) ** 2 + (q[1] - 82) ** 2)
        c.cut(tube([at(132 + (tip[0] - 132) * t, 82 + (tip[1] - 82) * t, lift + 7.5) for t in (0.3, 0.6, 0.85)], 2.2), 1.5)
    c.melt(ball(P(132, 82, -2), (18, 8, 18)), 4)
    c.melt(spun(P(132, 84, -16), P(132, 82, 0), [(0, 7), (0.5, 12), (1, 16)]), 3)
    it.part("", c, 1340)
    s = it.clay((-78, -28, -62), (94, 22, 36), 1.3)
    s.melt(tube([P(132, 90, -12), P(136, 109, -9), P(142, 124, -5), P(136, 147, -4), P(133, 166, -5), P(131, 180, -8)],
                [8, 6, 5.5, 5.5, 5, 2.5]), 2)
    for poly, rib in (([(134, 168), (143, 147), (164, 134), (188, 130), (216, 122), (200, 146), (180, 160), (156, 164)],
                       [(136, 166), (160, 148), (188, 136), (212, 126)]),
                      ([(134, 162), (120, 142), (100, 133), (68, 132), (80, 148), (96, 158), (114, 163)],
                       [(132, 162), (110, 147), (92, 140), (72, 134)])):
        bend = lambda x, up: 0.0025 * (x - 4) ** 2 - 8.0  # noqa: E731
        s.melt(pillow(poly, 4.5, 0.0, 9, bend=bend), 2)
        s.cut(tube([P(px, py, float(bend(px - 128, 0)) + 5.5) for px, py in rib], 1.5), 1)
    it.part("", s, 540)
    heart = P(134, 86, 6)
    for px, py in ((113, 51), (133, 46), (146, 62), (107, 69)):
        w = it.clay((min(px - 128, 6) - 8, -2, min(128 - py, 42) - 8), (max(px - 128, 6) + 8, 56, max(128 - py, 42) + 8), 1.0)
        end = P(px, py, 40)
        half = tuple((a + b) / 2 for a, b in zip(heart, end))
        w.melt(tube([heart, (half[0], half[1] + 5, half[2]), end], [3.6, 2.8, 2.4]))
        w.melt(ball(end, (5.5, 5.5, 5.5)), 1)
        it.part("", w, 60)
    it.glow = [([(104, 40), (152, 40), (158, 100), (112, 100)], 0.9, 0.75)]

    def through(deep):
        """The back of a petal is painted as what lies in front of it."""
        def go(p, n):
            return p + np.array((0.0, deep, 0.0)), n * np.array((1.0, -1.0, 1.0))
        return go
    it.mirrors = [K.same, through(5.0), through(9.0), through(13.0)]
    it.tile = 320


def targeting_module(it):
    import numpy as np

    import paint as K
    own, pic = sheet_of(it)
    pic.rgba, pic.solid = own.rgba.copy(), own.solid.copy()
    it.scale = 0.00056
    it.at = (67.0, -18.0, -10.0)
    # The lens looks along the hero's way, the module's side out of the temple.
    it.pose = np.array([[0.0, 1.0, 0.0], [-0.85, 0.0, 0.0], [0.0, 0.0, 1.0]])
    it.view = K.View(-36, 15, 0, 1.0, -20, -11)
    # Flat patches of the picture's own blues in an empty corner: its facets are plain.
    drum, dark, light = (flat(pic, k, rgb) for k, rgb in enumerate(((40, 46, 66), (27, 31, 47), (55, 63, 86))))

    def piece(shapes, faces, swatch=None, cuts=(), low=(-90, -100, -92), high=(90, 92, 80), step=1.6):
        c = it.clay(low, high, step)
        c.melt(shapes, 1)
        for cut in cuts:
            c.cut(cut, 1)
        it.part("", c, faces, swatch=swatch)
    piece(spun((0, -36, 4), (0, 42, 4), [(0, 40), (0.12, 50), (0.88, 50), (1, 44)], hint=(0, 0, 1), flats=8), 260, drum)
    piece(box((0, -54, 36), (34, 38, 24), None, 2), 200, light,
          [box((s * 36, -54, 64), (12, 52, 12), (0, 45, 0), 1) for s in (-1, 1)] + [box((0, -94, 62), (50, 14, 14), (45, 0, 0), 1)])
    hood = dict(hint=(1, 0, 0), flats=6)
    piece(spun((0, 36, 2), (0, 80, 2), [(0, 50), (0.3, 58), (0.8, 57), (1, 52)], **hood), 420, light,
          [spun((0, 52, 2), (0, 90, 2), [(0, 43), (1, 46)], **hood)])
    c = it.clay((-46, 40, -46), (46, 76, 46), 1.2)  # the ring of the lens and the glass
    c.melt(spun((0, 44, 0), (0, 68, 0), [(0, 39), (0.7, 39), (1, 34)]))
    c.cut(spun((0, 60, 0), (0, 82, 0), [(0, 28), (1, 30)]), 1)
    c.melt(ball((0, 58, 0), (28, 11, 28)), 0.5)
    it.part("", c, 420)
    for s in (-1, 1):
        piece(box((s * 48, -16, -6), (11, 36, 25), None, 3), 160, drum,
              [box((s * 62, -16, 22), (10, 42, 10), (0, s * 45, 0), 1), box((s * 62, -16, -34), (10, 42, 10), (0, s * 45, 0), 1),
               box((s * 48, 24, 26), (16, 18, 10), (-32, 0, 0), 1), box((s * 48, -56, -34), (16, 16, 12), (-42, 0, 0), 1)])
    piece([box((0, -6, -46), (20, 26, 16), None, 3)], 80, dark)
    piece([box((0, -4, -68), (40, 38, 10), None, 3)] + [box((s * 30, 24, -72), (13, 26, 9), None, 2) for s in (-1, 1)], 260, drum,
          [box((0, 46, -54), (50, 14, 12), (-38, 0, 0), 1), box((0, -46, -56), (50, 12, 10), (40, 0, 0), 1)])
    # The red slots and the window at the back: their colour is laid on the picture where they are seen.
    red, cyan = own.rgba[139, 176, :3].copy(), np.array((0.36, 0.72, 0.86))
    y, x = np.mgrid[0:256, 0:256] + 0.5
    for part_low, part_high, colour, glow in (((56, -12, -20), (61, 3, 10), red, 0.2), ((31, -86, 38), (35.5, -62, 56), cyan, 0.3)):
        mid = [(a + b) / 2 for a, b in zip(part_low, part_high)]
        half = [(b - a) / 2 for a, b in zip(part_low, part_high)]
        for s in (-1, 1):
            piece(box((s * mid[0], mid[1], mid[2]), half, None, 1), 40, None, low=(-80, -90, -24), high=(80, 8, 62), step=1.2)
        face = np.array([(part_high[0], o, u) for o, u in ((part_low[1], part_low[2]), (part_high[1], part_low[2]),
                                                           (part_high[1], part_high[2]), (part_low[1], part_high[2]))], float)
        poly = [tuple(q) for q in it.view(face)[:, :2]]
        mask = C_inside(grown(poly, 2.5))
        pic.rgba[mask, :3], pic.rgba[mask, 3], pic.solid[mask] = colour, 1.0, True
        it.glow.append((grown(poly, 3.0), glow, 0.4))
    it.glow.append(([(48, 106), (98, 106), (98, 158), (48, 158)], 0.55, 0.55))
    pic.painted = None
    it.mirrors = [K.same, K.mirrored(0)]
    it.smooth = 25.0
    it.relief = 1.0


def C_inside(poly):
    import clay as C
    return C.inside(poly)


def grown(poly, by):
    """An outline pushed out from its middle."""
    import numpy as np
    p = np.asarray(poly, float)
    d = p - p.mean(axis=0)
    return [tuple(q) for q in p + d / np.maximum(np.linalg.norm(d, axis=1), 1e-6)[:, None] * by]


ITEMS.update({"mourning_veil": mourning_veil, "grave_bloom": grave_bloom, "targeting_module": targeting_module})
ITEMS.update({"beggars_crown": beggars_crown, "clear_head": clear_head, "borrowed_face": borrowed_face,
              "vow_ecstasy": vow_ecstasy, "vow_silence": vow_silence, "last_breath": last_breath})
