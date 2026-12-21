"""The hero, built on Blender Studio's "Human Base Meshes" stylized male (CC0) instead of from primitives:
a sculpted base gives real anatomy (shoulder girdle, collarbones, hands with fingers) that code alone
cannot. This script pushes our style onto it step by step.

The bundle is not in the repo (50 MB). Get it from https://download.blender.org/demo/asset-bundles/
human-base-meshes/ (human-base-meshes-bundle-v1.4.1.zip) and pass the .blend inside it.

In an open Blender (e.g. through MCP), into its own scene, leaving the rest of the file alone:

    ns = {"__name__": "hero"}
    exec(open("tools/blender/hero.py").read(), ns)
    ns["build"]("/path/to/human_base_meshes_bundle.blend")
"""

import math

import bpy
from mathutils import Matrix, Vector

BASE_OBJECT = "GEO-body_male_stylized"
SCENE = "Hero base"

# Landmarks of the base body after load_base() (metres; front +Y, up +Z, the right side +X).
SHOULDER = Vector((0.235, -0.06, 1.35))
ELBOW = Vector((0.32, -0.07, 1.14))
WRIST = Vector((0.397, -0.045, 0.955))


def _ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def _bump(co, centre, radius):
    return _ss(radius, 0.0, (co - centre).length)


def _segment(co, a, b):
    """(t, distance): where co projects on the segment a-b (0 at a, 1 at b) and how far it is from it."""
    d = b - a
    t = (co - a).dot(d) / d.length_squared
    return t, (co - (a + d * max(0.0, min(1.0, t)))).length


def load_base(bundle_path):
    """Appends the base body into SCENE, centred on the ground, facing +Y. Returns the object."""
    if bpy.context.window:  # a live Blender: a scene of its own, the rest of the file left alone
        scene = bpy.data.scenes.get(SCENE) or bpy.data.scenes.new(SCENE)
    else:  # headless: the file is ours
        scene = bpy.context.scene
    for o in list(scene.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    with bpy.data.libraries.load(bundle_path, link=False) as (src, dst):
        dst.objects = [BASE_OBJECT]
    body = dst.objects[0]
    scene.collection.objects.link(body)
    body.name = "hero_body"
    me = body.data
    me.transform(body.matrix_world)
    body.matrix_world = Matrix.Identity(4)
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    centre = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(v.co.z for v in me.vertices)))
    me.transform(Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Translation(-centre))  # the base faces -Y
    for p in me.polygons:
        p.use_smooth = True
        p.material_index = 0
    while len(me.materials) > 1:
        me.materials.pop()
    me.update()
    if bpy.context.window:
        bpy.context.window.scene = scene
    return body


def _view_layer():
    scene = bpy.context.window.scene if bpy.context.window else bpy.context.scene
    return scene.view_layers[0]


def style_point(co, normal):
    """Where a vertex of the base goes in our style: a wiry brawler read from behind the shoulder, so
    heavy trapezius, deltoids and forearms, a wide back, broad shoulders, a thick neck, big hands, a
    slightly smaller head with smaller ears. Symmetric: computed on the right side and mirrored."""
    s = 1.0 if co.x >= 0 else -1.0
    m = Vector((abs(co.x), co.y, co.z))
    n = Vector((abs(normal.x), normal.y, normal.z)) if co.x >= 0 else Vector((-normal.x, normal.y, normal.z))
    out = Vector(m)

    push = 0.014 * _bump(m, Vector((0.1, -0.035, 1.46)), 0.1)  # trapezius
    push += 0.009 * _bump(m, Vector((0.235, -0.05, 1.33)), 0.09)  # deltoid
    push += 0.008 * _bump(m, Vector((0.085, 0.07, 1.29)), 0.09)  # pectoral
    push += 0.009 * _bump(m, Vector((0.15, -0.07, 1.22)), 0.11)  # latissimus
    t, d = _segment(m, SHOULDER, ELBOW)
    if d < 0.09:  # biceps and triceps
        push += 0.006 * _ss(0.0, 0.4, t) * _ss(1.1, 0.7, t) * _ss(0.09, 0.03, d)
    t, d = _segment(m, ELBOW, WRIST)
    if d < 0.09:  # heavy forearm, thickest just below the elbow, easing in so the elbow has no step
        push += 0.014 * _ss(-0.35, 0.2, t) * _ss(1.0, 0.55, t) * _ss(0.09, 0.03, d)
    out += n * push

    if 1.4 < m.z < 1.56 and m.x < 0.1:  # thicker neck
        k = 0.15 * _ss(1.4, 1.46, m.z) * _ss(1.56, 1.5, m.z)
        out.x += out.x * k
        out.y += out.y * k
    if m.z < 0.4 and m.x > 0.03:  # slim ankles: the lower shin thins toward the foot
        ax = _leg_axis(m.z)
        k = 1 - 0.3 * _ss(0.4, 0.24, m.z) * _ss(0.03, 0.11, m.z)
        out.x = ax.x + (out.x - ax.x) * k
        out.y = ax.y + (out.y - ax.y) * k
    if m.z > 1.44:  # the head a little smaller, ears smaller still
        pivot = Vector((0, 0.0, 1.49))
        out += ((pivot + (out - pivot) * 0.93) - out) * _ss(1.46, 1.52, m.z)
        ear = Vector((0.13, -0.02, 1.62))
        e = _bump(m, ear, 0.05)
        out += ((ear + (out - ear) * 0.7) - out) * e

    # Broad shoulders: the arms move out with the upper chest; the neck and hips stay.
    wz = _ss(1.08, 1.22, m.z)
    w = wz * _ss(0.07, 0.2, m.x) + (1 - wz) * _ss(0.19, 0.23, m.x)
    w *= 1 - _ss(1.47, 1.53, m.z) * _ss(0.2, 0.1, m.x)
    out.x += 0.032 * w
    out.x *= s
    return out


def stylize(body):
    """Moves every vertex of the base to style_point()."""
    me = body.data
    cos = [v.co.copy() for v in me.vertices]
    normals = [v.normal.copy() for v in me.vertices]
    for v, c, n in zip(me.vertices, cos, normals):
        v.co = style_point(c, n)
    me.update()
    return body


def build(bundle_path):
    body = load_base(bundle_path)
    stylize(body)
    return body


# ---------------------------------------------------------------- clothes

import bmesh  # noqa: E402
from mathutils import noise  # noqa: E402


def _region_copy(body, name, cuts, inside, min_faces=40):
    """A new object with the faces of the body that lie inside a region: the mesh is first cut along
    planes (normal, point) so the region's edges come out straight instead of following the quads."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    for normal, point in cuts:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0001, plane_co=Vector(point), plane_no=Vector(normal))
    outside = [f for f in bm.faces if not inside(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=outside, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    _drop_islands(bm, min_faces=min_faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    body.users_collection[0].objects.link(obj)
    return obj


def _drop_islands(bm, min_faces):
    """Deletes the small loose pieces a region test leaves behind (specks of faces whose centres just
    happened to fall inside)."""
    seen = set()
    small = []
    for f in bm.faces:
        if f in seen:
            continue
        island, stack = [], [f]
        seen.add(f)
        while stack:
            g = stack.pop()
            island.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        stack.append(h)
        if len(island) < min_faces:
            small += island
    bmesh.ops.delete(bm, geom=small, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


def _smooth_edges(bm, rounds):
    """Evens out the cut edges of a piece of cloth: each boundary vertex moves halfway to the middle of
    its two neighbours along the edge, which irons out the zigzag left by cutting through quads."""
    border = [v for v in bm.verts if v.is_boundary]
    nbrs = {v: [e.other_vert(v) for e in v.link_edges if e.is_boundary] for v in border}
    for _ in range(rounds):
        new = {v: (v.co + (n[0].co + n[1].co) / 2) / 2 for v, n in nbrs.items() if len(n) == 2}
        for v, co in new.items():
            v.co = co


def _loosen(obj, offset, smooth=4, shape=None):
    """Turns a piece of skin into cloth over it: smooths the anatomy away (edges kept), then moves every
    vertex out along its normal by offset(position). shape(bm), if given, cuts the smoothed cloth first."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    inner = [v for v in bm.verts if not v.is_boundary]
    for _ in range(smooth):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    _smooth_edges(bm, 8)
    if shape:
        shape(bm)
    bm.normal_update()
    moves = [(v, v.normal.copy() * offset(v.co)) for v in bm.verts]
    for v, d in moves:
        v.co += d
    bm.to_mesh(obj.data)
    bm.free()
    for p in obj.data.polygons:
        p.use_smooth = True
    solid = obj.modifiers.new("thickness", "SOLIDIFY")
    solid.thickness = 0.006
    solid.offset = -1.0  # inwards: the outer surface stays where offset() put it
    return obj


JEANS_TOP = (1.0, 1.025)  # height of the waistband at the front and at the back
JEANS_HEM = 0.27  # the left leg's hem: a strip of ankle shows between it and the shoe
GHOST_HEM = 0.3  # the right leg's hem, torn: a strip of the ghost leg shows under it, flames lick up from it
FLAME_TOP = 0.53  # how high the tallest flame reaches
# The flames burnt up into the right leg: (direction round the leg in degrees, 0 = ahead, +90 = out;
# height 0..1; half-width at the base in degrees; how far the tip curls aside, degrees).
FLAMES = ((-160, 0.6, 19, 14), (-118, 0.95, 25, -20), (-75, 0.5, 16, 12), (-35, 0.85, 23, 22),
          (8, 0.45, 15, -10), (50, 1.0, 26, -24), (95, 0.65, 19, 14), (137, 0.9, 23, -18))
SHOE_TOP = 0.172  # the high-tops' collar
# The strips of cloth left between the flames swing on bones of their own (see hero_anim and Models in the
# game): below RAG_TOP the right leg of the jeans lets go of the shin, two bones down each strip.
RAG_TOP, RAG_JOINT, RAG_TIP = 0.53, 0.43, 0.32
RAG_COLLIDERS = (0.5, 0.42, 0.34)  # heights of the spheres in the shin that the strips can't swing into


def _rag_angles():
    """The direction of every strip round the leg: halfway between two neighbouring flames."""
    c = [flame[0] for flame in FLAMES]
    return [(a + b) / 2 for a, b in zip(c, c[1:])] + [(c[-1] + c[0] + 360) / 2]


def _rag_chains(obj):
    """The joints of the strips' bones, on the cloth: three points for each strip."""
    from mathutils.bvhtree import BVHTree
    me = obj.data
    tree = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [list(p.vertices) for p in me.polygons])
    chains = []
    for a in _rag_angles():
        d = Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0.0))
        joints = []
        for z in (RAG_TOP, RAG_JOINT, RAG_TIP):
            axis = _leg_axis(z)
            hit = tree.ray_cast(axis, d, 0.2)[0]
            joints.append(hit if hit else axis + d * 0.085)
        chains.append(joints)
    return chains


def _hang_rags(obj):
    """Hands the torn strips over to their own bones, the lower the more."""
    angles = _rag_angles()
    groups = [[obj.vertex_groups.new(name="rag_%d_%d" % (k, j)) for j in range(2)] for k in range(len(angles))]
    for v in obj.data.vertices:
        if v.co.x <= 0 or v.co.z >= RAG_TOP:
            continue
        free = _ss(RAG_TOP, RAG_TOP - 0.09, v.co.z)
        axis = _leg_axis(v.co.z)
        th = math.degrees(math.atan2(v.co.x - axis.x, v.co.y - axis.y))
        k = max((i for i, a in enumerate(angles) if a <= th), default=len(angles) - 1)
        n = (k + 1) % len(angles)
        t = _ss(0.3, 0.7, ((th - angles[k]) % 360) / ((angles[n] - angles[k]) % 360))
        lower = _ss(RAG_JOINT + 0.04, RAG_JOINT - 0.04, v.co.z)
        for g in v.groups:
            g.weight *= 1.0 - free
        for strip, w in ((k, 1.0 - t), (n, t)):
            for j, u in ((0, 1.0 - lower), (1, lower)):
                if free * w * u > 0.002:
                    groups[strip][j].add([v.index], free * w * u, "REPLACE")


def _hem(x):
    """The lowest point of the jeans' hem on the leg at x (the right leg is +X)."""
    return GHOST_HEM if x > 0 else JEANS_HEM


def _leg_axis(z):
    """The middle of the right lower leg at height z (rest pose)."""
    return ANKLE.lerp(KNEE, (z - ANKLE.z) / (KNEE.z - ANKLE.z))


def _burnt(co):
    """How far co on the right leg is from the jeans' torn edge, in metres, roughly: negative where the
    cloth is burnt away (under the hem and inside the flames), positive where it is left."""
    ax = _leg_axis(co.z)
    th = math.degrees(math.atan2(co.x - ax.x, co.y - ax.y))
    d = co.z - GHOST_HEM
    for c, h, w, curl in FLAMES:
        s = (co.z - GHOST_HEM) / ((FLAME_TOP - GHOST_HEM) * h)
        if s < 0 or s > 1:
            continue
        mid = c + curl * s ** 1.5  # the tongue bends aside as it rises
        width = w * (1 - s) ** 0.8 * (1 + 0.25 * math.sin(math.pi * s))
        off = abs((th - mid + 180) % 360 - 180)
        d = min(d, (off - width) * 0.001)
    return d


def _covered(co, margin):
    """Whether the jeans' leg covers co by margin (metres)."""
    if co.x > 0:  # the strips swing: the leg is kept whole under them
        return _burnt(co) > margin and co.z > RAG_TOP + 0.02
    return co.z > JEANS_HEM + margin
TANK_HEM = 0.96


def _jeans_top(y):
    return JEANS_TOP[0] if y > 0 else JEANS_TOP[1]


def jeans(body):
    """Baggy jeans: loose over the thighs, looser down the shins, bunched over the shoes."""
    cuts = [((0, 0, 1), (0, 0, JEANS_HEM)), ((0, 0, 1), (0, 0, GHOST_HEM)), ((0, 0.25, 1), (0, 0, JEANS_TOP[0]))]

    def inside(co):
        top = JEANS_TOP[0] - 0.25 * co.y  # the waistband dips a little at the front
        return _hem(co.x) < co.z < top and abs(co.x) < 0.24

    obj = _region_copy(body, "jeans", cuts, inside)
    return _loosen(obj, _jeans_offset, smooth=6, shape=_burn_flames)


BURN_BAND = 0.01  # width of the glowing burnt strip along the torn edge


def _contour_cut(bm, f):
    """Cuts the mesh along the line where f(co) = 0: splits every edge f changes sign on at the crossing
    and joins the new vertices across each face, so every face ends up wholly on one side."""
    val = {v: f(v.co) for v in bm.verts}
    on = set()
    for e in list(bm.edges):
        a, b = e.verts
        fa, fb = val[a], val[b]
        if (fa < 0) != (fb < 0) and abs(fa) > 1e-7 and abs(fb) > 1e-7:
            t = fa / (fa - fb)
            co = a.co.lerp(b.co, t)
            _e, v = bmesh.utils.edge_split(e, a, t)
            v.co = co
            val[v] = 0.0
            on.add(v)
    for v, x in val.items():
        if abs(x) <= 1e-7:
            on.add(v)
    for face in list(bm.faces):
        vs = [v for v in face.verts if v in on]
        if len(vs) == 2 and not any(set(e.verts) == set(vs) for e in face.edges):
            bmesh.ops.connect_verts(bm, verts=vs)
    return {fc: sum(val.get(v, f(v.co)) for v in fc.verts) / len(fc.verts) for fc in bm.faces}


def _drop_scraps(bm, keep=200):
    """Removes the little islands of faces a cut leaves floating (fewer than keep faces)."""
    seen = set()
    for f in list(bm.faces):
        if f in seen:
            continue
        part, todo = [], [f]
        seen.add(f)
        while todo:
            g = todo.pop()
            part.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        todo.append(h)
        if len(part) < keep:
            bmesh.ops.delete(bm, geom=part, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


def _burn_flames(bm):
    """Tears the right leg's hem into flames: refines the cloth there, cuts it along the flame line and
    removes what is under it; a strip along the torn edge takes the second material (it glows, as if the
    edge were still burning)."""
    near = lambda co: co.x > 0.01 and co.z < FLAME_TOP + 0.03
    edges = [e for e in bm.edges if all(near(v.co) for v in e.verts)]
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=2, use_grid_fill=True)
    line = lambda co: _burnt(co) if co.x > 0.01 else 1.0
    side = _contour_cut(bm, line)
    bmesh.ops.delete(bm, geom=[f for f, x in side.items() if x < 0], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    _drop_scraps(bm)
    side = _contour_cut(bm, lambda co: line(co) - BURN_BAND)
    for f, x in side.items():
        f.material_index = 1 if x < 0 else 0


def _jeans_offset(co):
    """How far the jeans stand off the skin at co: loose over the thighs, looser down the shins."""
    z = co.z
    base = 0.008 + 0.012 * _ss(0.95, 0.75, z) + 0.016 * _ss(0.6, 0.3, z) + 0.012 * _ss(0.3, 0.14, z)
    folds = 0.007 * noise.noise(Vector((co.x * 18, co.y * 18, z * 26))) * _ss(0.4, 0.2, z)
    return base + folds


# Tank top outline on the styled body, (|x|, z): neckline front and back, armhole.
NECK_FRONT = [(0.0, 1.36), (0.045, 1.375), (0.075, 1.42), (0.09, 1.5)]
NECK_BACK = [(0.0, 1.45), (0.065, 1.46), (0.09, 1.5)]
ARMHOLE = [(0.165, 1.56), (0.175, 1.45), (0.2, 1.33), (0.235, 1.2)]


def _polyline_planes(points, front=None):
    """Cut planes through each segment of a (|x|, z) polyline, extended along y, on both sides."""
    planes = []
    for (x0, z0), (x1, z1) in zip(points, points[1:]):
        for s in (-1, 1):
            n = Vector((-(z1 - z0) * s, 0.0, x1 - x0))
            planes.append((n, (s * x0, 0.0, z0)))
    return planes


def _along(points, x):
    for (x0, z0), (x1, z1) in zip(points, points[1:]):
        if x <= x1:
            return z0 + (z1 - z0) * (x - x0) / (x1 - x0)
    return points[-1][1]


def _armhole_x(z):
    pts = sorted(ARMHOLE, key=lambda p: p[1])
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        if z <= z1:
            return x0 + (x1 - x0) * (z - z0) / (z1 - z0)
    return pts[-1][0]


def _on_arm(co):
    """Is a point on the (styled) arm rather than the torso: near the upper arm's axis."""
    m = Vector((abs(co.x), co.y, co.z))
    t, d = _segment(m, SHOULDER + Vector((0.032, 0, 0)), ELBOW + Vector((0.032, 0, 0)))
    return d < 0.075 and t > 0.15


def in_tank(co):
    ax = abs(co.x)
    if _on_arm(co):
        return False
    if co.z < TANK_HEM or co.z > 1.53 or ax > (_armhole_x(co.z) if co.z > ARMHOLE[-1][1] else 0.3):
        return False
    if ax < 0.09:
        return co.z < _along(NECK_FRONT if co.y > 0 else NECK_BACK, ax)
    return True  # the strap over the shoulder, between the neckline and the armhole


def tank(body):
    """Dark tank top: scooped neck, straps, deep armholes; tucked into the jeans."""
    cuts = [((0, 0, 1), (0, 0, TANK_HEM))] + _polyline_planes(NECK_FRONT) + _polyline_planes(NECK_BACK)
    cuts += _polyline_planes(ARMHOLE) + [((1, 0, 0), (-0.09, 0, 0)), ((1, 0, 0), (0.09, 0, 0))]
    obj = _region_copy(body, "tank", cuts, in_tank)
    return _loosen(obj, lambda co: 0.007 + 0.005 * _ss(1.25, 1.0, co.z), smooth=3)


# ---------------------------------------------------------------- skeleton

# Landmarks of the styled body (the right side, +X; the left mirrors it). The arm ones are the base
# landmarks moved out with the broader shoulders.
ARM_OUT = Vector((0.032, 0, 0))
HIP = Vector((0.09, -0.01, 0.9))
KNEE = Vector((0.086, -0.025, 0.49))
ANKLE = Vector((0.098, -0.05, 0.1))
BALL = Vector((0.105, 0.08, 0.025))
TOE = Vector((0.11, 0.15, 0.02))
FINGERS = ("index", "middle", "ring", "pinky")  # front to back along +Y... -Y


# The hands are modelled, not taken from the base mesh (whose hand is oversized and melts into a lump when
# curled): a palm block, a capsule per finger bone, all rigid on their bones. Proportions of a real hand,
# in a frame at the right wrist: (down the hand, across it from the index to the little finger, out of the
# palm), metres.
HAND_DOWN = Vector((0.1, 0.05, -1.0)).normalized()
KNUCKLES = {"index": (0.094, -0.030), "middle": (0.098, -0.0095), "ring": (0.095, 0.0105), "pinky": (0.088, 0.029)}
FINGER_LENGTH = {"index": 0.072, "middle": 0.08, "ring": 0.075, "pinky": 0.06}
FINGER_SPREAD = {"index": -0.06, "middle": -0.01, "ring": 0.04, "pinky": 0.1}  # across per metre down
FINGER_R = {"index": 0.0088, "middle": 0.009, "ring": 0.0084, "pinky": 0.0074}
THUMB = ((0.032, -0.024, 0.012), (0.72, -0.55, 0.42), (0.046, 0.032, 0.027))  # base, direction, lengths


def _hand_frame(s=1):
    """Wrist position and the (down, across, palm) axes of the hand on side s (+1 right, -1 left)."""
    wrist = _mirror(WRIST + ARM_OUT, s)
    down = _mirror(HAND_DOWN, s)
    across = Vector((0, -1, 0))
    across = (across - down * across.dot(down)).normalized()
    palm = down.cross(across) * s  # toward the body: the way the fingers curl
    return wrist, down, across, palm


def hand_joints(body=None, s=1):
    """Finger joints (base, two knuckles, tip) of the modelled hand on side s."""
    wrist, down, across, palm = _hand_frame(s)
    at = lambda d, a, p=0.0: wrist + down * d + across * a + palm * p  # noqa: E731
    joints = {}
    for f in FINGERS:
        d, a = KNUCKLES[f]
        n = FINGER_LENGTH[f]
        joints[f] = [at(d + n * k, a + FINGER_SPREAD[f] * n * k) for k in (0.0, 0.45, 0.75, 1.0)]
    base, direction, lengths = THUMB
    p = at(*base)
    axis = (down * direction[0] + across * direction[1] + palm * direction[2]).normalized()
    joints["thumb"] = [p]
    for i, n in enumerate(lengths):
        axis = (axis + palm * 0.12 * i).normalized()  # each joint turns a little toward the palm
        p = p + axis * n
        joints["thumb"].append(p)
    return joints


def _capsule(a, b, ra, rb, segments=12, cap=4):
    """A tube from a to b, radius ra to rb, closed by round ends."""
    axis = (b - a).normalized()
    pts, radii = [], []
    for k in range(cap, 0, -1):
        phi = math.pi / 2 * k / cap
        pts.append(a - axis * ra * math.sin(phi))
        radii.append(max(ra * math.cos(phi), 0.0006))
    for k in range(5):
        pts.append(a.lerp(b, k / 4))
        radii.append(ra + (rb - ra) * k / 4)
    for k in range(1, cap + 1):
        phi = math.pi / 2 * k / cap
        pts.append(b + axis * rb * math.sin(phi))
        radii.append(max(rb * math.cos(phi), 0.0006))
    hint = axis.orthogonal()
    return _sweep(pts, lambda t: _circle(radii[round(t * (len(pts) - 1))], segments), hint)


def _superellipse(hu, hv, power=3.2, segments=24):
    out = []
    for i in range(segments):
        a = 2 * math.pi * i / segments
        c, s = math.cos(a), math.sin(a)
        out.append((hu * math.copysign(abs(c) ** (2 / power), c), hv * math.copysign(abs(s) ** (2 / power), s)))
    return out


def _weld(name, pieces, collection, material, voxel=0.0022, smooth=4, keep=0.45):
    """One smooth closed surface round a set of overlapping solids, each tied to a bone (verts, faces,
    bone): they are voxel-remeshed into one, smoothed and thinned out; every vertex then takes the bone of
    the nearest piece, blended a little with its neighbours so the joins bend softly."""
    from mathutils import kdtree
    obj = _solid(name, *_merge([(v, f) for v, f, _b in pieces]), collection, [material])
    _apply_modifier(obj, "REMESH", mode="VOXEL", voxel_size=voxel)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for _ in range(smooth):
        bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(obj.data)
    bm.free()
    _apply_modifier(obj, "DECIMATE", ratio=keep)
    labelled = [(Vector(c), bone) for v, _f, bone in pieces for c in v]
    tree = kdtree.KDTree(len(labelled))
    for k, (c, _b) in enumerate(labelled):
        tree.insert(c, k)
    tree.balance()
    me = obj.data
    weights = [{labelled[tree.find(v.co)[1]][1]: 1.0} for v in me.vertices]
    links = [[] for _ in me.vertices]
    for e in me.edges:
        links[e.vertices[0]].append(e.vertices[1])
        links[e.vertices[1]].append(e.vertices[0])
    for _ in range(3):
        new = []
        for i, w in enumerate(weights):
            mix = dict((k, x * 0.5) for k, x in w.items())
            for j in links[i]:
                for k, x in weights[j].items():
                    mix[k] = mix.get(k, 0.0) + 0.5 * x / len(links[i])
            new.append(mix)
        weights = new
    for i, w in enumerate(weights):
        for bone, x in w.items():
            if x > 0.01:
                g = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
                g.add([i], x, "REPLACE")
    for p in me.polygons:
        p.use_smooth = True
    return obj


def _palm_pieces(side, s, joints):
    """The hand without its fingers' tips, as solids tied to bones (verts, faces, bone): the palm, the ball
    of the thumb, sleeves over the first finger joints, the thumb's root."""
    wrist, down, across, palm = _hand_frame(s)
    knuckle_line = sum((joints[f][0] for f in FINGERS), Vector()) / 4
    hand_bone = "hand." + side
    # a rounded block from inside the cuff to the knuckles, wider and flatter toward the fingers
    start = -0.018
    length = (knuckle_line - wrist).dot(down) + 0.002 - start
    n = 14
    pts = [wrist + down * (start + length * k / (n - 1)) + palm * (0.002 * k / (n - 1)) for k in range(n)]

    def section(t):
        w = 0.0265 + 0.0135 * _ss(0.15, 0.8, t)
        h = 0.0215 - 0.005 * _ss(0.05, 0.4, t) - 0.003 * _ss(0.4, 1.0, t)  # the wrist end fills the cuff
        end = math.sqrt(max(0.0, 1 - _ss(0.85, 1.0, t) ** 2)) * 0.6 + 0.4 if t > 0.85 else 1.0
        return _superellipse(w, h * end)
    pieces = [(*_sweep(pts, section, across), hand_bone)]
    pieces.append((*_ellipsoid(wrist + down * 0.04 + across * -0.021 + palm * 0.011, (0.015, 0.022, 0.011), 14, 8),
                   hand_bone))  # the ball of the thumb
    for f in FINGERS:  # sleeves over the first joints
        a, b = joints[f][0], joints[f][1]
        axis = (b - a).normalized()
        pieces.append((*_capsule(a - axis * 0.008, a.lerp(b, 0.45), FINGER_R[f] + 0.0017, FINGER_R[f] + 0.0015),
                       "%s.01.%s" % (f, side)))
    t = joints["thumb"]
    pieces.append((*_capsule(t[0], t[1], 0.0125, 0.0112), "thumb.01." + side))
    return pieces


def hands(body, rig, mats):
    """Both hands, built in the rest pose on the finger bones: bare fingers (a capsule per bone) out of a
    fingerless glove: one smooth piece over the palm, the thumb's root, the first finger joints and the end
    of the forearm, with a glowing band round the top of its cuff."""
    from mathutils.bvhtree import BVHTree
    out = []
    collection = body.users_collection[0]
    skin, glove, neon = mats["skin"], mats["grip"], mats["neon"]
    def past_wrist(co):  # the base mesh's hands, cut square to the forearm inside the cuff
        s = 1 if co.x > 0 else -1
        wrist = _mirror(WRIST + ARM_OUT, s)
        up = (_mirror(ELBOW + ARM_OUT, s) - wrist).normalized()
        return abs(co.x) > 0.3 and (co - wrist).dot(up) < 0.014
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(past_wrist(v.co) for v in f.verts)], context="FACES")
    bm.to_mesh(body.data)
    bm.free()
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    for side, s in (("L", -1), ("R", 1)):
        wrist = _hand_frame(s)[0]
        joints = hand_joints(None, s)
        pieces = _palm_pieces(side, s, joints)
        # cuff: a tube round the end of the forearm, measured off it, in the same piece; a glowing band at its top
        elbow = _mirror(ELBOW + ARM_OUT, s)
        up = (elbow - wrist).normalized()
        u0 = up.orthogonal().normalized()
        v0 = up.cross(u0)
        rings = []
        for k in range(5):
            centre = wrist + up * (0.006 + 0.018 * k / 4)
            ring = []
            for i in range(24):
                a = 2 * math.pi * i / 24
                d = u0 * math.cos(a) + v0 * math.sin(a)
                hit = tree.ray_cast(centre + d * 0.08, -d)[0]
                r = (hit - centre).length if hit else 0.025
                ring.append(centre + d * (r + 0.0045))
            rings.append(ring)
        verts = [c for ring in rings for c in ring]
        faces = [(k * 24 + i, k * 24 + (i + 1) % 24, (k + 1) * 24 + (i + 1) % 24, (k + 1) * 24 + i)
                 for k in range(4) for i in range(24)]
        faces += [tuple(range(24))[::-1], tuple(range(96, 120))]
        pieces.append((verts, faces, "forearm." + side))
        g = _weld("hand_glove." + side, pieces, collection, glove)
        _skin_to(g, rig)
        out.append(g)
        rim = [c + (c - (wrist + up * 0.024)).normalized() * 0.0006 for c in rings[-1]]
        band = _solid("hand_cuff_light." + side, *_sweep(rim, lambda t: _circle(0.0013, 6), up, closed=True),
                      collection, [neon], smooth=True)
        _skin_rigid(band, rig, "forearm." + side)
        out.append(band)
        # bare fingers: a capsule per bone
        for f in FINGERS + ("thumb",):
            pts = joints[f]
            r0 = FINGER_R.get(f, 0.0102)
            radii = [r0, r0 * 0.93, r0 * 0.86, r0 * 0.78]
            parts = [(*_capsule(pts[i], pts[i + 1], radii[i], radii[i + 1]), "%s.%02d.%s" % (f, i + 1, side))
                     for i in (range(1, 3) if f == "thumb" else range(3))]  # the thumb's root is in the glove
            if side == "R":  # one surface per finger: seen through, separate capsules look like beads
                piece = _weld("finger.%s.%s" % (f, side), parts, collection, mats["ghost_arm"], 0.0018, 2, 0.3)
                _skin_to(piece, rig)
                out.append(piece)
                continue
            for i, (verts, faces, bone) in enumerate(parts):
                piece = _solid("finger.%s.%d.%s" % (f, i, side), verts, faces, collection, [skin], smooth=True)
                _skin_rigid(piece, rig, bone)
                out.append(piece)
    return out


def _mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


def skeleton(body):
    """A deform skeleton fitted to the body (Godot-friendly: no control bones), parented with automatic
    weights. Left bones (".L") are on -X: the hero faces +Y."""
    arm_data = bpy.data.armatures.new("hero_rig")
    rig = bpy.data.objects.new("hero_rig", arm_data)
    body.users_collection[0].objects.link(rig)
    view_layer = _view_layer()
    with bpy.context.temp_override(active_object=rig, object=rig, selected_objects=[rig], view_layer=view_layer):
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        eb = arm_data.edit_bones

        def bone(name, head, tail, parent=None, roll_to=None, connect=False):
            b = eb.new(name)
            b.head, b.tail = Vector(head), Vector(tail)
            if roll_to is not None:
                b.align_roll(Vector(roll_to))
            if parent:
                b.parent = eb[parent]
                b.use_connect = connect
            return b

        bone("hips", (0, -0.01, 0.95), (0, -0.01, 1.06), roll_to=(0, 1, 0))
        bone("spine", (0, -0.01, 1.06), (0, -0.02, 1.22), "hips", (0, 1, 0), True)
        bone("chest", (0, -0.02, 1.22), (0, -0.02, 1.44), "spine", (0, 1, 0), True)
        bone("neck", (0, -0.02, 1.44), (0, 0.0, 1.55), "chest", (0, 1, 0), True)
        bone("head", (0, 0.0, 1.55), (0, 0.0, 1.78), "neck", (0, 1, 0), True)
        for s, side in ((-1, "L"), (1, "R")):
            m = lambda v: _mirror(v, s)  # noqa: E731
            sh, el, wr = m(SHOULDER + ARM_OUT), m(ELBOW + ARM_OUT), m(WRIST + ARM_OUT)
            bone("shoulder." + side, m(Vector((0.03, 0.0, 1.43))), sh, "chest", (0, 1, 0))
            bone("upper_arm." + side, sh, el, "shoulder." + side, (0, -1, 0), True)
            bone("forearm." + side, el, wr, "upper_arm." + side, (0, -1, 0), True)
            hand = hand_joints(None, s)
            bone("hand." + side, wr, hand["middle"][0], "forearm." + side, (s, 0, 0), True)
            for f, pts in hand.items():
                parent = "hand." + side
                for i in range(3):
                    name = "%s.%02d.%s" % (f, i + 1, side)
                    bone(name, pts[i], pts[i + 1], parent, (-s, 0, 0), i > 0)
                    parent = name
            bone("thigh." + side, m(HIP), m(KNEE), "hips", (0, 1, 0))
            bone("shin." + side, m(KNEE), m(ANKLE), "thigh." + side, (0, 1, 0), True)
            bone("foot." + side, m(ANKLE), m(BALL), "shin." + side, (0, 0, 1), True)
            bone("toe." + side, m(BALL), m(TOE), "foot." + side, (0, 0, 1), True)
        bpy.ops.object.mode_set(mode="OBJECT")
    for o in view_layer.objects:
        o.select_set(o in (body, rig))
    view_layer.objects.active = rig
    with bpy.context.temp_override(active_object=rig, object=rig, selected_objects=[body, rig],
                                   selected_editable_objects=[body, rig], view_layer=view_layer):
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    return rig


# ---------------------------------------------------------------- pose

STANCE = {
    "drop": 0.12,  # the pelvis sinks: bent knees
    # (lean forward, twist; degrees) per bone: the left shoulder comes forward, the head looks ahead.
    "spine": (9, -10), "chest": (12, -12), "neck": (-6, 8), "head": (-8, 12),
    "ankle.L": (-0.27, 0.2, 0.1), "ankle.R": (0.3, -0.34, 0.1),  # left foot forward, right one back
    "turn.L": 12, "turn.R": 30,  # feet turned out, degrees
    # both hands on the polearm's shaft: the left one forward at the chest, the right one back by the hip
    "wrist.L": (-0.04, 0.3, 1.24),
    "wrist.R": (0.2, 0.0, 0.98),
    # IK pole angles (degrees) that bend each knee and elbow the right way with these bone rolls,
    # measured: front knee over the toes, back knee forward and out, guard elbow down, low elbow back.
    "pole.leg.L": 45, "pole.leg.R": 100, "pole.arm.L": 70, "pole.arm.R": 90,
    "fist": (80, 95, 60),  # finger curl per joint, degrees
    # Thumb over the curled fingers (found by search: its tip lands on their middle joints): the base
    # turns across the palm (Y, Z on the left hand; the right one mirrors them), the joints bend.
    "thumb.01": (-100, 0), "thumb.bend": -50,
}


def _empty(name, location, collection):
    e = bpy.data.objects.get(name) or bpy.data.objects.new(name, None)
    if e.name not in collection.objects:
        collection.objects.link(e)
    e.location = location
    return e


def _ik(rig, bone, target, pole, pole_angle):
    c = rig.pose.bones[bone].constraints.new("IK")
    c.target = target
    c.pole_target = pole
    c.pole_angle = math.radians(pole_angle)
    c.chain_count = 2
    return c


def pose(rig, stance=STANCE):
    """Puts the skeleton in the fighting stance (IK places feet and fists), then bakes it into plain bone
    rotations, so the pose is kept without constraints or helper objects."""
    coll = rig.users_collection[0]
    pb = rig.pose.bones
    for b in pb:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (0, 0, 0)
        b.location = (0, 0, 0)
        for c in list(b.constraints):
            b.constraints.remove(c)
    pb["hips"].location = (0, -stance["drop"], 0)  # the hips bone points up: its -Y is down
    for name in ("spine", "chest", "neck", "head"):
        lean, twist = stance[name]
        pb[name].rotation_euler = (math.radians(lean), math.radians(twist), 0)
    helpers = []
    for side, s in (("L", -1), ("R", 1)):
        foot = _empty("ik_foot." + side, stance["ankle." + side], coll)
        knee = _empty("pole_knee." + side, Vector(stance["ankle." + side]) + Vector((0.05 * s, 0.6, 0.4)), coll)
        hand = _empty("ik_hand." + side, stance["wrist." + side], coll)
        elbow = _empty("pole_elbow." + side, Vector(stance["wrist." + side]) + Vector((0.3 * s, -0.5, -0.2)), coll)
        helpers += [foot, knee, hand, elbow]
        _ik(rig, "shin." + side, foot, knee, stance["pole.leg." + side])
        _ik(rig, "forearm." + side, hand, elbow, stance["pole.arm." + side])
    for side in ("L", "R"):  # fists
        for f in FINGERS:
            for i, a in enumerate(stance["fist"]):
                pb["%s.%02d.%s" % (f, i + 1, side)].rotation_euler = (math.radians(a), 0, 0)
        m = -1 if side == "R" else 1
        y, z = stance["thumb.01"]
        pb["thumb.01." + side].rotation_euler = (0, math.radians(m * y), math.radians(m * z))
        for n in ("thumb.02.", "thumb.03."):
            pb[n + side].rotation_euler = (math.radians(stance["thumb.bend"]), 0, 0)
    bpy.context.view_layer.update()
    _bake_pose(rig)
    for h in helpers:
        bpy.data.objects.remove(h, do_unlink=True)
    for side, s in (("L", -1), ("R", 1)):  # feet flat on the ground, turned out
        foot = pb["foot." + side]
        rest = rig.data.bones["foot." + side].matrix_local.copy()
        turn = Matrix.Rotation(math.radians(-s * stance["turn." + side]), 4, "Z")
        m = turn @ rest
        m.translation = foot.matrix.translation
        foot.matrix = m
        bpy.context.view_layer.update()
    return rig


def _bake_pose(rig):
    """Replaces constraint results by the bones' own rotations (top-down), then removes the constraints."""
    view_layer = _view_layer()
    order = [b.name for b in rig.data.bones]  # parents come first
    mats = {n: rig.pose.bones[n].matrix.copy() for n in order}
    for b in rig.pose.bones:
        for c in list(b.constraints):
            b.constraints.remove(c)
    for n in order:
        rig.pose.bones[n].matrix = mats[n]
        view_layer.update()


# ---------------------------------------------------------------- dressing

def _copy_weights(src, dst, smooth=12):
    """Gives every vertex of dst the bone weights of the nearest vertex of src (clothes over a body), then
    smooths them over dst, so neighbours on a seam (the crotch) never follow different legs."""
    from mathutils import kdtree
    tree = kdtree.KDTree(len(src.data.vertices))
    for v in src.data.vertices:
        tree.insert(v.co, v.index)
    tree.balance()
    names = {g.index: g.name for g in src.vertex_groups}
    for name in names.values():
        if name not in dst.vertex_groups:
            dst.vertex_groups.new(name=name)
    verts = dst.data.vertices
    weights = []
    for v in verts:
        _, i, _ = tree.find(v.co)
        weights.append({names[g.group]: g.weight for g in src.data.vertices[i].groups if g.weight > 0.001})
    links = [[] for _ in verts]
    for e in dst.data.edges:
        a, b = e.vertices
        links[a].append(b)
        links[b].append(a)
    for _ in range(smooth):
        new = []
        for i, w in enumerate(weights):
            avg = {}
            for j in links[i]:
                for k, x in weights[j].items():
                    avg[k] = avg.get(k, 0.0) + x / len(links[i])
            mix = {k: 0.5 * w.get(k, 0.0) + 0.5 * avg.get(k, 0.0) for k in set(w) | set(avg)} if links[i] else w
            new.append(mix)
        weights = new
    for i, w in enumerate(weights):
        total = sum(w.values()) or 1.0
        for k, x in w.items():
            if x / total > 0.005:
                dst.vertex_groups[k].add([i], x / total, "REPLACE")


def _skin_to(obj, rig):
    obj.parent = rig
    mod = obj.modifiers.new("rig", "ARMATURE")
    mod.object = rig
    while obj.modifiers.find("rig") > 0:  # deform first, then thicken
        with bpy.context.temp_override(object=obj):
            bpy.ops.object.modifier_move_up(modifier="rig")


def _hide_covered(body, covered, margin=0.025):
    """Deletes the body's faces that clothes hide everywhere around them (tested `margin` away in each
    direction), so posing cannot push skin through the cloth."""
    offsets = [Vector(o) * margin for o in ((0, 0, 0), (1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1))]
    bm = bmesh.new()
    bm.from_mesh(body.data)
    gone = [f for f in bm.faces if all(covered(f.calc_center_median() + o) for o in offsets)]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(body.data)
    bm.free()


def _under_jeans(co):
    return _covered(co, 0.03) and co.z < JEANS_TOP[0] - 0.25 * co.y - 0.02 and abs(co.x) < 0.22


def dress(body, rig, mats):
    """Jeans, tank top and the gear over them, skinned to the rig; the skin under them removed."""
    clothes = [jeans(body), tank(body)]
    clothes[0].data.materials.append(mats["jeans"])
    clothes[0].data.materials.append(mats["neon"])  # the burning edge of the torn leg
    clothes[1].data.materials.append(mats["tank"])
    clothes += gear(body, mats)
    for c in clothes:
        _copy_weights(body, c, smooth=c.get("weight_smooth", 12))
        _skin_to(c, rig)
    clothes[0]["rag_chains"] = [x for joints in _rag_chains(clothes[0]) for p in joints for x in p]
    _hang_rags(clothes[0])
    _hide_covered(body, lambda co: _under_jeans(co) or (in_tank(co) and co.z < 1.5) or co.z < SHOE_TOP - 0.02)
    ghost_leg(body, mats)
    ghost_arm(body, mats)
    return clothes


def ghost_leg(body, mats):
    """The right leg is a ghost: what shows of it (the ankle, between the hem and the shoe) glows."""
    body.data.materials.append(mats["ghost"])
    index = len(body.data.materials) - 1
    for p in body.data.polygons:
        if p.center.x > 0.02 and p.center.z < FLAME_TOP + 0.05:
            p.material_index = index


def _on_ghost_arm(co):
    """Whether the skin at co is the right arm's, right up to where the tank top begins (and a little under
    its edge, so no sliver of living skin is left between them)."""
    if co.x <= 0:
        return False
    shoulder, elbow, wrist = SHOULDER + ARM_OUT, ELBOW + ARM_OUT, WRIST + ARM_OUT
    if co.x > 0.215 and min(_seg_dist(co, shoulder, elbow), _seg_dist(co, elbow, wrist)) < 0.1:
        return True
    return ARMHOLE[-1][1] < co.z < 1.56 and co.x > _armhole_x(co.z) - 0.015


def ghost_arm(body, mats):
    """The right arm is a ghost, as the right leg is: all its bare skin glows, from the tank top down."""
    me = body.data
    me.materials.append(mats["ghost_arm"])
    ghost = len(me.materials) - 1
    for p in me.polygons:
        if _on_ghost_arm(p.center):
            p.material_index = ghost


# ---------------------------------------------------------------- head

HEAD_C = Vector((0.0, -0.02, 1.64))  # the middle of the skull, for casting the hair from
EYE = Vector((0.042, 0.055, 1.62))  # eyeball centre (right eye)
EYE_R = 0.021


HAIR_SHELL = (Vector((0.0, -0.03, 1.59)), Vector((0.13, 0.14, 0.19)))  # the hair as one smooth blob
FACE_SHELL = (Vector((0.0, -0.025, 1.6)), Vector((0.085, 0.1, 0.12)))  # the head as one smooth blob


def _proxy_normals(obj, weight, shell, strength):
    """Anime-style shading: bends the normals towards those of an ellipsoid (shell = centre, radii), so the
    cel bands run as one clean shape across many small forms (locks, nose, brows) instead of breaking up.
    weight(co) in 0..1 says where, strength how far."""
    me = obj.data
    c, r = shell
    normals = []
    for v in me.vertices:
        d = v.co - c
        blob = Vector((d.x / r.x ** 2, d.y / r.y ** 2, d.z / r.z ** 2)).normalized()
        k = strength * weight(v.co)
        normals.append((v.normal * (1 - k) + blob * k).normalized())
    me.normals_split_custom_set_from_vertices(normals)


def _skin_rigid(obj, rig, bone):
    """Binds a rest-space object wholly to one bone through the armature modifier (follows the pose like the
    body does, and exports as part of the skinned mesh)."""
    g = obj.vertex_groups.new(name=bone)
    g.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    _skin_to(obj, rig)


def _scalp(tree, a, el, extra):
    """A point over the scalp: azimuth a (0 = ahead), elevation el (radians) from HEAD_C, raised by extra.
    Low on the sides it follows the skull, not the ears."""
    d = Vector((math.sin(a) * math.cos(el), math.cos(a) * math.cos(el), math.sin(el)))
    hit = tree.ray_cast(HEAD_C, d)
    dist = hit[3] if hit[0] else 0.1
    if el < math.radians(40):
        skull = 1 / math.sqrt((d.x / 0.098) ** 2 + (d.y / (0.115 if d.y > 0 else 0.13)) ** 2 + (d.z / 0.14) ** 2)
        dist = min(dist, skull)
    return HEAD_C + d * (dist + extra)


def _lock_frames(pts):
    """For each point of a lock: its direction along the lock and the way its flat side faces (out from the
    head). The facing is carried on from the point before and only drawn toward "out from the head" where
    that is well defined, so the section never flips where a lock hangs straight under the skull's middle
    (which crumpled such locks into folds)."""
    n = len(pts) - 1
    out, prev = [], None
    for k, c in enumerate(pts):
        tan = (pts[min(k + 1, n)] - pts[max(k - 1, 0)]).normalized()
        radial = c - HEAD_C
        radial = radial - tan * radial.dot(tan)
        if prev is None:
            nrm = radial.normalized() if radial.length > 1e-5 else tan.orthogonal().normalized()
        else:
            nrm = prev - tan * prev.dot(tan)
            nrm = nrm.normalized() if nrm.length > 1e-5 else tan.orthogonal().normalized()
            if radial.length > 1e-5:
                pull = max(0.0, nrm.dot(radial.normalized())) * min(1.0, radial.length / 0.05) * 0.35
                nrm = (nrm * (1.0 - pull) + radial.normalized() * pull).normalized()
        out.append((tan, nrm))
        prev = nrm
    return out


def _lock(pts, width, height, around=8):
    """A loft along pts: a flat-bottomed, rounded section, widest a third of the way, pointed at the end."""
    verts, faces = [], []
    n = len(pts) - 1
    for k, (c, (tan, nrm)) in enumerate(zip(pts, _lock_frames(pts))):
        t = k / n
        side = tan.cross(nrm).normalized()
        shape = math.sin(math.pi / 2 * min(1.0, t / 0.3 + 0.35)) * (1 - t) ** 0.75
        w, h = width * shape + 0.001, height * shape + 0.0008
        for i in range(around):
            ph = 2 * math.pi * i / around
            up = math.sin(ph)
            verts.append(c + side * (w * math.cos(ph)) + nrm * (h * (up if up > 0 else 0.3 * up)))
    for k in range(n):
        for i in range(around):
            j = (i + 1) % around
            faces.append((k * around + i, k * around + j, (k + 1) * around + j, (k + 1) * around + i))
    faces.append(tuple(range(around))[::-1])
    return verts, faces


HAIRLINE = ((0, 34), (30, 30), (55, 22), (80, 8), (105, -10), (130, -26), (160, -38), (180, -42))
HAIR_CHAIN_AZIMUTHS = (35, 70, 105, 140, 165, 195, 220, 255, 290, 325)  # degrees, 0 = ahead
HAIR_FREE_Z = 1.62  # below this the hair hangs free of the skull and swings


def _hairline(a):
    """Elevation (radians) of the hairline at azimuth a (radians): high on the forehead, behind the ears."""
    d = abs(math.degrees(math.atan2(math.sin(a), math.cos(a))))
    for (a0, e0), (a1, e1) in zip(HAIRLINE, HAIRLINE[1:]):
        if d <= a1:
            return math.radians(e0 + (e1 - e0) * (d - a0) / (a1 - a0))
    return math.radians(HAIRLINE[-1][1])


def _strand(tree, root, comb, layer, z_end, seed, mess, step=0.011):
    """The centre line of one lock, grown from root: combed along comb over the scalp, bent down by its
    weight, kept `layer` above the head and shoulders, wavy by `mess`. Ends at the height z_end."""
    out = (root - HEAD_C).normalized()
    d = (comb - out * comb.dot(out)).normalized()
    p = root + out * layer
    pts = [p.copy()]
    down = Vector((0.0, 0.0, -1.0))
    for i in range(70):
        wave = noise.noise_vector(p * 14.0 + Vector((seed, seed * 1.7, seed * 0.3)))
        d = (d + down * 0.13 + wave * mess).normalized()
        p = p + d * step
        loc, nrm, _i, _dist = tree.find_nearest(p)
        gap = (p - loc).dot(nrm)
        if gap < layer:  # resting on the head: slide over it
            p += nrm * (layer - gap)
            d = (d - nrm * min(0.0, d.dot(nrm))).normalized()
        pts.append(p.copy())
        if p.z < z_end:
            break
    return pts


def _resample(pts, n):
    """n + 1 points evenly along a polyline."""
    lengths = [0.0]
    for a, b in zip(pts, pts[1:]):
        lengths.append(lengths[-1] + (b - a).length)
    total = lengths[-1] or 1.0
    out, j = [], 0
    for k in range(n + 1):
        s = total * k / n
        while j < len(pts) - 2 and lengths[j + 1] < s:
            j += 1
        seg = (lengths[j + 1] - lengths[j]) or 1.0
        out.append(pts[j].lerp(pts[j + 1], (s - lengths[j]) / seg))
    return out


def _flick(pts, amount):
    """Turns the end of a lock out, away from the head's axis, so the ends splay."""
    n = len(pts) - 1
    out = []
    for k, p in enumerate(pts):
        t = k / n
        away = Vector((p.x - HEAD_C.x, p.y - HEAD_C.y, 0.0))
        away = away.normalized() if away.length > 1e-4 else Vector((0.0, -1.0, 0.0))
        out.append(p + away * amount * _ss(0.6, 1.0, t) ** 2)
    return out


def _hair_chains(tree):
    """The swinging part of the hair as bone chains: for each azimuth a guide strand like the locks', its
    part below HAIR_FREE_Z cut into three bones (four joints)."""
    chains = []
    for deg in HAIR_CHAIN_AZIMUTHS:
        a = math.radians(deg)
        root = _scalp(tree, a, _hairline(a) + math.radians(12), 0.0)
        side = math.copysign(1.0, math.sin(a))
        guide = _strand(tree, root, _comb(root, a, Vector((side * 0.25, -1.0, -0.45))), 0.02, _hair_end(a), deg, 0.0)
        free = [p for p in guide if p.z < HAIR_FREE_Z]
        if len(free) < 4:
            free = guide[-4:]
        chains.append(_resample([guide[max(0, len(guide) - len(free) - 1)]] + free, 3))
    return chains


def _comb(root, a, swept):
    """The way a lock from root at azimuth a is combed: `swept` (back over the head) on the front and top;
    behind the ears straight out and down instead, so the locks at the back fall side by side rather than
    all running back toward the middle of the nape and crossing there."""
    out = Vector((root.x - HEAD_C.x, root.y - HEAD_C.y, 0.0))
    out = out.normalized() if out.length > 1e-4 else Vector((0.0, -1.0, 0.0))
    behind = _ss(math.radians(95), math.radians(140), abs(math.atan2(math.sin(a), math.cos(a))))
    return swept.normalized().lerp((out * 0.35 + Vector((0.0, 0.0, -1.0))).normalized(), behind)


def _hair_end(a):
    """Where the hair ends at azimuth a: on the shoulders at the back, a little higher by the face."""
    back = (1 - math.cos(a)) / 2
    return 1.48 - 0.02 * back + 0.03 * (1 - back) ** 2


def _azimuth(p):
    return math.atan2(p.x - HEAD_C.x, p.y - HEAD_C.y)


def _chain_weights(v, chains, azimuths):
    """Bone weights of a hair vertex: the two chains on either side of its azimuth, and along them the
    bones it hangs from; near the scalp it stays on the root."""
    a = _azimuth(v)
    if a < 0:
        a += 2 * math.pi
    out = {}
    order = sorted(range(len(azimuths)), key=lambda k: azimuths[k])
    angs = [azimuths[k] for k in order]
    j = 0
    while j < len(angs) and angs[j] < a:
        j += 1
    k0, k1 = order[(j - 1) % len(order)], order[j % len(order)]
    a0, a1 = azimuths[k0], azimuths[k1]
    span = (a1 - a0) % (2 * math.pi) or 2 * math.pi
    t = ((a - a0) % (2 * math.pi)) / span
    if span > math.radians(80):  # across the face: no chain there, the nearer side wins
        t = 0.0 if t < 0.5 else 1.0
    free = _ss(chains[k0][0].z + 0.01, chains[k0][0].z - 0.05, v.z)
    out["hair_root"] = 1.0 - free
    for k, wk in ((k0, 1 - t), (k1, t)):
        if wk <= 0:
            continue
        joints = chains[k]
        u = 3.0 * _ss(joints[0].z, joints[-1].z, v.z) if joints[0].z != joints[-1].z else 0.0
        bw = [max(0.0, 1.0 - abs(u - (b + 0.5))) for b in range(3)]
        tot = sum(bw) or 1.0
        for b in range(3):
            if bw[b] > 0:
                name = "hair_%d_%d" % (k, b)
                out[name] = out.get(name, 0.0) + free * wk * bw[b] / tot
    return out


def hair(body, rig, collection, mat):
    """Messy shoulder-length hair, swept back off the forehead: many locks of different widths grown over
    the scalp and let fall, wavy, their ends splayed; a few stray strands; a thin cap under them all.
    Stores the bone chains it swings on (obj["hair_chains"]) and their weights (vertex groups)."""
    import random
    from mathutils.bvhtree import BVHTree
    me = body.data
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
    rng = random.Random(11)
    parts = []
    golden = math.pi * (3 - math.sqrt(5))
    roots = []
    for k in range(420):  # an even spread of directions over the top of the head
        z = 1 - (k + 0.5) / 420 * 1.6
        r = math.sqrt(max(0.0, 1 - z * z))
        a = golden * k
        el = math.asin(z)
        if el > _hairline(a) + math.radians(2):
            roots.append((a, el))
    rng.shuffle(roots)
    roots = roots[:160]
    for k in range(36):  # a row along the hairline, so its edge is hair, not cap
        a = 2 * math.pi * (k + 0.5) / 36
        roots.append((a, _hairline(a) + math.radians(1.5)))
    for k, (a, el) in enumerate(roots):
        a += rng.uniform(-0.05, 0.05)
        root = _scalp(tree, a, el, 0.0)
        side = math.copysign(1.0, root.x) if abs(root.x) > 0.008 else rng.choice((-1.0, 1.0))
        comb = _comb(root, a, Vector((side * rng.uniform(0.05, 0.3), -1.0, -0.45 + rng.uniform(-0.2, 0.2))))
        front = (1 + math.cos(a)) / 2 * _ss(math.radians(85), math.radians(40), el)
        layer = 0.006 + 0.02 * front + rng.uniform(0.0, 0.006)
        end = _hair_end(math.atan2(math.sin(a), math.cos(a))) + rng.uniform(-0.03, 0.025)
        pts = _strand(tree, root, comb, layer, end, k * 3.1, rng.uniform(0.03, 0.08))
        pts = _flick(_resample(pts, 12), rng.uniform(0.0, 0.03))
        parts.append(_lock(pts, rng.uniform(0.016, 0.028), rng.uniform(0.006, 0.009), around=6))
    # strays: thin, longer, messier
    for k in range(14):
        a = rng.uniform(-math.pi, math.pi)
        el = _hairline(a) + rng.uniform(0.15, 0.9)
        root = _scalp(tree, a, min(el, math.radians(80)), 0.0)
        side = math.copysign(1.0, root.x)
        comb = _comb(root, a, Vector((side * rng.uniform(0.1, 0.5), -1.0, rng.uniform(-0.5, 0.0))))
        end = _hair_end(a) + rng.uniform(-0.04, 0.01)
        pts = _strand(tree, root, comb, 0.02 + rng.uniform(0.0, 0.01), end, 50 + k * 1.3, rng.uniform(0.06, 0.11))
        parts.append(_lock(_flick(_resample(pts, 12), 0.03), 0.006, 0.003, around=5))
    # two locks fallen forward by the face
    for side in (-1, 1):
        a = side * math.radians(42)
        root = _scalp(tree, a, _hairline(a) + math.radians(6), 0.0)
        pts = _strand(tree, root, Vector((side * 0.8, 0.0, -1.0)), 0.016, 1.53, 90 + side, 0.05)
        parts.append(_lock(_flick(_resample(pts, 12), 0.015), 0.016, 0.006, around=6))
    # the cap under the locks, down to the hairline
    cap_v, cap_f = [], []
    rings, seg = 10, 72
    for r in range(rings + 1):
        for i in range(seg):
            a = 2 * math.pi * i / seg
            top, low = math.radians(88), _hairline(a) - math.radians(2)
            cap_v.append(_scalp(tree, a, top + (low - top) * r / rings, 0.003))
    for r in range(rings):
        for i in range(seg):
            j = (i + 1) % seg
            cap_f.append((r * seg + i, (r + 1) * seg + i, (r + 1) * seg + j, r * seg + j))
    cap_f.append(tuple(range(seg)))
    parts.append((cap_v, cap_f))
    obj = _mesh("hair", *_merge(parts), collection, [mat])
    _root_gradient(obj, parts)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    for p in obj.data.polygons:
        p.use_smooth = True
    _proxy_normals(obj, lambda co: 1.0, HAIR_SHELL, 0.55)
    # the bones the hair swings on, and every vertex's weights on them
    chains = _hair_chains(tree)
    azimuths = [math.radians(d) for d in HAIR_CHAIN_AZIMUTHS]
    obj["hair_chains"] = [c for chain in chains for p in chain for c in p]
    groups = {}
    for v in obj.data.vertices:
        for name, w in _chain_weights(v.co, chains, azimuths).items():
            if w > 0.002:
                if name not in groups:
                    groups[name] = obj.vertex_groups.new(name=name)
                groups[name].add([v.index], w, "REPLACE")
    _skin_rigid(obj, rig, "head")
    return obj


def _ellipsoid(center, radii, segments=16, rings=10):
    verts, faces = [], []
    for r in range(rings + 1):
        th = math.pi * r / rings
        for i in range(segments):
            ph = 2 * math.pi * i / segments
            verts.append(center + Vector((radii[0] * math.sin(th) * math.cos(ph),
                                          radii[1] * math.sin(th) * math.sin(ph), radii[2] * math.cos(th))))
    for r in range(rings):
        for i in range(segments):
            j = (i + 1) % segments
            faces.append((r * segments + i, r * segments + j, (r + 1) * segments + j, (r + 1) * segments + i))
    return verts, faces


def _merge(parts):
    verts, faces = [], []
    for v, f in parts:
        o = len(verts)
        verts += v
        faces += [tuple(i + o for i in face) for face in f]
    return verts, faces


def _box(center, half, rot=None):
    verts = []
    for dx, dy, dz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)):
        v = Vector((dx * half[0], dy * half[1], dz * half[2]))
        verts.append(center + (rot @ v if rot else v))
    return verts, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]


def face_parts(rig, collection, mats):
    """What sits on the head besides the hair and the face veil: the earpiece; all on the head bone."""
    out = headset(collection, mats)
    for o in out:
        _skin_rigid(o, rig, "head")
    return out


# The hero has no face and his head is ghostly liquid: the skin where the face was is made blank and smooth,
# and a veil of liquid (shaded in the game by face_liquid.gdshader) covers the whole head. Its UV is the
# head's grid of angle x height (0..1 across the front, running on round the head, 0..1 up from FACE_Z0 to
# FACE_Z1); the shader draws its dripping lower edge.
FACE_AXIS_Y = -0.02  # the vertical axis the face is measured round
FACE_Z0, FACE_Z1 = 1.40, 1.75  # the height the veil's grid spans (UV.y 0..1)
FACE_A0 = math.radians(80)  # half the angle it spans (UV.x 0..1)
FACE_FLAT = (1.605, 0.145, math.radians(66))  # the skin made blank: centre height, half height, half angle
FACE_VEIL_OFFSET = 0.005  # how far the veil floats above the blank skin
FACE_VEIL_Z = 1.36  # the veil covers the head's skin above this height


def _face_weight(co):
    """1 where the skin is made blank, falling to 0 round that (a smooth oval on the front of the head)."""
    d = co.y - FACE_AXIS_Y
    if d <= 0.0:
        return 0.0
    zc, hz, ha = FACE_FLAT
    e = math.hypot(math.atan2(co.x, d) / ha, (co.z - zc) / hz)
    return 1.0 - _ss(0.92, 1.12, e)


def _grid_at(grid, a, z, columns, rows):
    """The value of a grid of angle x height (the face's, FACE_A0 / FACE_Z0..FACE_Z1) at a and z, bilinear."""
    x = (a + FACE_A0) / (2 * FACE_A0) * columns
    y = (z - FACE_Z0) / (FACE_Z1 - FACE_Z0) * rows
    i0, j0 = max(0, min(columns - 1, int(x))), max(0, min(rows - 1, int(y)))
    fx, fy = max(0.0, min(1.0, x - i0)), max(0.0, min(1.0, y - j0))
    top = grid[j0][i0] * (1 - fx) + grid[j0][i0 + 1] * fx
    bottom = grid[j0 + 1][i0] * (1 - fx) + grid[j0 + 1][i0 + 1] * fx
    return top * (1 - fy) + bottom * fy


def face_liquid(body, rig, mats, columns=72, rows=56):
    """Takes the face away: its relief (rays from the head's axis on a grid of angle x height) is blurred
    away and the skin inside FACE_FLAT is moved onto that blank surface; then the head's skin is copied
    FACE_VEIL_OFFSET higher as the liquid veil (skinned like the body). Returns the veil."""
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons([v.co for v in body.data.vertices], [p.vertices for p in body.data.polygons])
    heights = [FACE_Z0 + (FACE_Z1 - FACE_Z0) * j / rows for j in range(rows + 1)]
    angles = [-FACE_A0 + 2 * FACE_A0 * i / columns for i in range(columns + 1)]
    grid = []
    for z in heights:
        row = []
        for a in angles:
            d = Vector((math.sin(a), math.cos(a), 0.0))
            centre = Vector((0.0, FACE_AXIS_Y, z))
            hit = tree.ray_cast(centre + d * 0.3, -d)
            row.append((centre - hit[0]).length if hit[0] else None)
        grid.append(row)
    for _ in range(50):  # fill misses from neighbours
        for j in range(rows + 1):
            for i in range(columns + 1):
                if grid[j][i] is None:
                    near = [grid[jj][ii] for jj, ii in ((j - 1, i), (j + 1, i), (j, i - 1), (j, i + 1))
                            if 0 <= jj <= rows and 0 <= ii <= columns and grid[jj][ii] is not None]
                    if near:
                        grid[j][i] = sum(near) / len(near)
    for _ in range(40):  # blur the nose, lips, brows and sockets into one smooth swell
        grid = [[sum(grid[min(max(j + dj, 0), rows)][min(max(i + di, 0), columns)]
                     for dj, di in ((0, 0), (-1, 0), (1, 0), (0, -1), (0, 1))) / 5
                 for i in range(columns + 1)] for j in range(rows + 1)]

    def radius(a, z):
        return _grid_at(grid, a, z, columns, rows)

    for v in body.data.vertices:  # the skin inside the oval onto the blank surface
        w = _face_weight(v.co)
        a = math.atan2(v.co.x, v.co.y - FACE_AXIS_Y)
        if w > 0.0 and abs(a) < FACE_A0 and FACE_Z0 <= v.co.z <= FACE_Z1:
            d = Vector((math.sin(a), math.cos(a), 0.0))
            target = Vector((0.0, FACE_AXIS_Y, v.co.z)) + d * radius(a, v.co.z)
            v.co = v.co.lerp(target, w)
    body.data.update()
    # The whole head is liquid: a copy of the head's skin floats over it, from the crown down to the neck (the
    # shader gives it a ragged, dripping lower edge). The face area is lifted along the radial direction, not
    # along the normals the flattening left.
    obj = _region_copy(body, "face_veil", [], lambda c: c.z > FACE_VEIL_Z, min_faces=200)
    obj.data.materials.clear()
    obj.data.materials.append(mats["face_liquid"])
    bm = bmesh.new()
    bm.from_mesh(obj.data)

    def radial(co):
        r = Vector((co.x, co.y - FACE_AXIS_Y, 0.0))
        return r.normalized() if r.length > 1e-5 else Vector((0.0, 1.0, 0.0))

    # The face's own faces (flattened, but still with the folds of lids and lips folded onto them as second
    # layers) are left out: a clean patch of the blurred surface takes their place.
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if _face_weight(f.calc_center_median()) > 0.6], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        w = _face_weight(v.co)
        v.co += (v.normal * (1 - w) + radial(v.co) * w).normalized() * FACE_VEIL_OFFSET
    corner = {}
    for j in range(rows + 1):
        for i in range(columns + 1):
            a = angles[i]
            d = Vector((math.sin(a), math.cos(a), 0.0))
            corner[(i, j)] = Vector((0.0, FACE_AXIS_Y, heights[j])) + d * (grid[j][i] + FACE_VEIL_OFFSET)
    made = {}
    patch = []
    for j in range(rows):
        for i in range(columns):
            ring = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            centre = sum((corner[k] for k in ring), Vector()) / 4
            if _face_weight(centre) > 0.3:
                for k in ring:
                    if k not in made:
                        made[k] = bm.verts.new(corner[k])
                patch.append(bm.faces.new([made[k] for k in ring]))
    for f in patch:
        f.normal_update()
    bmesh.ops.reverse_faces(bm, faces=[f for f in patch if f.normal.dot(radial(f.calc_center_median())) < 0])
    for layer in list(bm.loops.layers.uv):  # the skin's own UVs (the copy has them) are not wanted
        bm.loops.layers.uv.remove(layer)
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        mid = math.atan2(f.calc_center_median().x, f.calc_center_median().y - FACE_AXIS_Y)
        for loop in f.loops:
            a = math.atan2(loop.vert.co.x, loop.vert.co.y - FACE_AXIS_Y)
            a += 2 * math.pi * round((mid - a) / (2 * math.pi))  # one side of the seam behind the head
            loop[uv].uv = ((a + FACE_A0) / (2 * FACE_A0), (loop.vert.co.z - FACE_Z0) / (FACE_Z1 - FACE_Z0))
    bm.to_mesh(obj.data)
    bm.free()
    for p in obj.data.polygons:
        p.material_index = 0
        p.use_smooth = True
    _proxy_normals(obj, lambda co: _ss(1.43, 1.53, co.z), FACE_SHELL, 1.0)  # one smooth egg: no trace of the old face's shading
    _copy_weights(body, obj, smooth=4)
    _skin_to(obj, rig)
    return obj


def _root_gradient(obj, parts):
    """UV.x of every hair vertex says how far down its lock it is, 0 at the scalp to 1 at the tip (the cap
    under the locks stays near the scalp): the game's hair shader turns the roots ghostly with it. parts are
    what hair() merged, each a lock (rings of `around` vertices) or the cap."""
    ts = []
    for verts, faces in parts:
        ring = len(verts) - len(faces) + 1  # a loft of n + 1 rings has n * ring side faces and one end cap
        if ring >= 3 and len(verts) % ring == 0:
            n = max(len(verts) // ring - 1, 1)
            k = 0.3 if ring > 16 else 1.0
            ts += [k * (i // ring) / n for i in range(len(verts))]
        else:
            ts += [0.6] * len(verts)
    if len(ts) != len(obj.data.vertices):
        print("[hero] hair root gradient skipped: %d vertices for %d values" % (len(obj.data.vertices), len(ts)))
        return
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for loop in f.loops:
            loop[uv].uv = (ts[loop.vert.index], 0.0)
    bm.to_mesh(obj.data)
    bm.free()


def headset(collection, mats):
    """A tactical earpiece on the left ear: a round cup with a glowing light."""
    c = Vector((-0.128, -0.022, 1.615))
    cup = _sweep([c + Vector((0.016, 0, 0)), c - Vector((0.004, 0, 0))],
                 lambda t: _circle(0.024 - 0.004 * t, 16), (0, 0, 1))
    cap = _sweep([c - Vector((0.004, 0, 0)), c - Vector((0.009, 0, 0))], lambda t: _circle(0.017 - 0.004 * t, 16), (0, 0, 1))
    out = [_solid("headset", *_merge([cup, cap]), collection, [mats["grip"]], smooth=True)]
    led = _box(c + Vector((-0.0095, 0.0, 0.0)), (0.0012, 0.009, 0.0022))
    out.append(_solid("headset_light", *led, collection, [mats["neon"]]))
    return out


# ---------------------------------------------------------------- gear

def plate(body, name, inside, offset, mats, trim=None, cuts=(), smooth=2, thickness=0.006):
    """A shell over a patch of the body (armour, shoes, straps): the faces inside(), moved out by
    offset(co); faces where trim(co) holds take the second material (the glowing edge)."""
    obj = _region_copy(body, name, list(cuts), inside)
    edge = [bool(trim and trim(p.center)) for p in obj.data.polygons]  # decided on the body, before the offset
    _loosen(obj, offset, smooth=smooth)
    obj.modifiers["thickness"].thickness = thickness
    for m in mats:
        obj.data.materials.append(m)
    for p, e in zip(obj.data.polygons, edge):
        p.material_index = 1 if e else 0
    return obj


def _seg_t(co, a, b):
    ab = b - a
    return max(0.0, min(1.0, (co - a).dot(ab) / ab.length_squared))


def _seg_dist(co, a, b):
    return (co - (a + (b - a) * _seg_t(co, a, b))).length


def _loft(name, profile, sx, collection, mat, sections=16, around=18, ex=(0.55, 0.45)):
    """A closed tube along +Y through rounded sections: profile(t) -> (cx, y, half_width, bottom, top), or
    with a sixth value, the half-width at the top (the section narrows upward to it)."""
    verts, faces = [], []
    for k in range(sections + 1):
        cx, y, w, bottom, top, *narrow = profile(k / sections)
        h = max(top - bottom, 1e-4)
        for i in range(around):
            a = 2 * math.pi * i / around
            c, s_ = math.cos(a), math.sin(a)
            wi = w + (narrow[0] - w) * _ss(-0.2, 1.0, s_) if narrow else w
            verts.append(Vector((cx + wi * math.copysign(abs(c) ** ex[0], c), y,
                                 bottom + h / 2 + h / 2 * math.copysign(abs(s_) ** ex[1], s_))))
    for k in range(sections):
        for i in range(around):
            j = (i + 1) % around
            a, b = k * around + i, k * around + j
            faces.append((a, b, b + around, a + around))
    faces.append(tuple(range(around))[::-1])
    last = sections * around
    faces.append(tuple(range(last, last + around)))
    obj = _mesh(name, verts, faces, collection, [mat])
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def _spring(t):
    """The toe of the sole lifts off the ground a little (t: 0 at the heel, 1 at the toe)."""
    return 0.014 * _ss(0.8, 1.0, t)


SOLE_TOP = 0.019  # the sole's top edge; the foot sits sunk in the sole up to here


def _hull(points):
    """Convex hull of 2D points (x, y), counter-clockwise."""
    pts = sorted(set(points))
    if len(pts) < 3:
        return pts

    def half(seq):
        out = []
        for p in seq:
            while len(out) > 1 and ((out[-1][0] - out[-2][0]) * (p[1] - out[-2][1]) -
                                    (out[-1][1] - out[-2][1]) * (p[0] - out[-2][0])) <= 0:
                out.pop()
            out.append(p)
        return out
    lower, upper = half(pts), half(reversed(pts))
    return lower[:-1] + upper[:-1]


def _resample_loop(loop, n):
    """n points evenly spaced along a closed 2D polyline."""
    segs = [(loop[i], loop[(i + 1) % len(loop)]) for i in range(len(loop))]
    lens = [math.dist(a, b) for a, b in segs]
    total, out, k, run = sum(lens), [], 0, 0.0
    for i in range(n):
        d = total * i / n
        while run + lens[k] < d:
            run += lens[k]
            k += 1
        f = (d - run) / lens[k] if lens[k] else 0.0
        (ax, ay), (bx, by) = segs[k]
        out.append((ax + (bx - ax) * f, ay + (by - ay) * f))
    return out


def _boundary_loop(obj):
    """The vertices of the mesh's open edge, in order round it (world = object space here)."""
    me = obj.data
    count = {}
    for p in me.polygons:
        for e in p.edge_keys:
            count[e] = count.get(e, 0) + 1
    nbrs = {}
    for (a, b), c in count.items():
        if c == 1:
            nbrs.setdefault(a, []).append(b)
            nbrs.setdefault(b, []).append(a)
    start = next(iter(nbrs))
    loop, prev, cur = [start], None, start
    while True:
        nxt = [v for v in nbrs[cur] if v != prev]
        if not nxt or nxt[0] == start:
            break
        prev, cur = cur, nxt[0]
        loop.append(cur)
    return [me.vertices[i].co.copy() for i in loop]


def _apply_modifier(obj, kind, **settings):
    """Puts a modifier of that kind on obj and bakes its result into obj's mesh."""
    mod = obj.modifiers.new(kind.lower(), kind)
    for k, v in settings.items():
        setattr(mod, k, v)
    me = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    obj.modifiers.remove(mod)
    old = obj.data
    obj.data = me
    bpy.data.meshes.remove(old)


def _shell(src, name, keep, offset, collection, mat):
    """The part of src's surface where keep(co) > 0, cut cleanly along keep(co) = 0 and moved out along the
    normals by offset: a piece laid over the surface (the rubber toe cap)."""
    bm = bmesh.new()
    bm.from_mesh(src.data)
    side = _contour_cut(bm, keep)
    bmesh.ops.delete(bm, geom=[f for f, x in side.items() if x <= 0], context="FACES")
    bm.normal_update()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    for v, n in [(v, v.normal.copy()) for v in bm.verts]:
        v.co += n * offset
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    me.materials.append(mat)
    obj = bpy.data.objects.new(name, me)
    collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True
    return obj


SHOE_WIDTH = 0.043  # the most the upper may stand out from the foot's middle line, sideways
SHOE_LENGTH = 0.27


def _slim_shoe(bm):
    """The base mesh's feet are broad: the shoe is squeezed toward the foot's middle line to a sneaker's
    width (and length), fully at the sole and less up the ankle, which is slim already."""
    low = [v.co for v in bm.verts if v.co.z < 0.06]
    c = sum(low, Vector()) / len(low)
    xx = sum((p.x - c.x) ** 2 for p in low)
    yy = sum((p.y - c.y) ** 2 for p in low)
    xy = sum((p.x - c.x) * (p.y - c.y) for p in low)
    a = 0.5 * math.atan2(2 * xy, xx - yy)  # the foot's long axis
    d = Vector((math.cos(a), math.sin(a), 0.0))
    if abs(d.y) < abs(d.x):
        d = Vector((-d.y, d.x, 0.0))
    e = Vector((-d.y, d.x, 0.0))
    along = [(p - c).dot(d) for p in low]
    across = [abs((p - c).dot(e)) for p in low]
    ls = min(1.0, SHOE_LENGTH / (max(along) - min(along)))
    ws = min(1.0, SHOE_WIDTH / max(across))
    for v in bm.verts:
        k = _ss(0.14, 0.06, v.co.z)
        r = v.co - c
        u, w = r.dot(d), r.dot(e)
        v.co += d * (u * (ls - 1) * k) + e * (w * (ws - 1) * k)


def sneaker(body, side, sx, mats):
    """A canvas high-top made over the foot itself: the skin of the foot and ankle, smoothed of its toes and
    blown out a little, becomes the upper (roomy at the toe, snug at the collar, with a padded rim); under
    it a thick white rubber sole following the foot's outline, a dark line round it, a rubber toe cap and
    laces up the front. Skinned like the foot under them."""
    from mathutils.bvhtree import BVHTree
    coll = body.users_collection[0]
    on_side = lambda co: sx * co.x > 0.02
    up = _region_copy(body, "sneaker." + side, [((0, 0, 1), (0, 0, SHOE_TOP))],
                      lambda co: co.z < SHOE_TOP and on_side(co), min_faces=8)
    # one closed, blown-up shape of the foot, remeshed so the toes run together into one toe box; then
    # opened again at the collar
    bm = bmesh.new()
    bm.from_mesh(up.data)
    feet = [v.co.copy() for v in bm.verts if v.co.z < 0.04]
    y0, y1 = min(c.y for c in feet), max(c.y for c in feet)
    t_of = lambda y: max(0.0, min(1.0, (y - y0) / (y1 - y0)))
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    for v, n in [(v, v.normal.copy()) for v in bm.verts]:
        v.co += n * 0.005
    bm.to_mesh(up.data)
    bm.free()
    _apply_modifier(up, "REMESH", mode="VOXEL", voxel_size=0.005)
    for g in list(up.vertex_groups):
        up.vertex_groups.remove(g)
    up.data.materials.clear()
    up.data.materials.append(mats["shoe"])
    bm = bmesh.new()
    bm.from_mesh(up.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-6,
                           plane_co=(0, 0, SHOE_TOP), plane_no=(0, 0, 1), clear_outer=True)
    inner = [v for v in bm.verts if not v.is_boundary]
    for _ in range(6):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    toes = [v for v in inner if t_of(v.co.y) > 0.6]
    for _ in range(25):  # a rounded toe box
        bmesh.ops.smooth_vert(bm, verts=toes, factor=0.6, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    _smooth_edges(bm, 6)
    bm.normal_update()
    moves = []
    for v in bm.verts:
        z, t = v.co.z, t_of(v.co.y)
        room = 0.002 + 0.004 * _ss(0.55, 0.9, t) * _ss(0.12, 0.06, z)
        room *= 1 - 0.45 * _ss(0.11, SHOE_TOP, z)  # snug round the ankle
        lift = (0.011 + _spring(t)) * _ss(0.1, 0.03, z)  # the foot stands in the sole
        moves.append((v, v.normal * room + Vector((0, 0, lift))))
    for v, d in moves:
        v.co += d
    _slim_shoe(bm)
    bm.to_mesh(up.data)
    bm.free()
    _apply_modifier(up, "DECIMATE", ratio=0.35)
    feet = [v.co for v in up.data.vertices if v.co.z < 0.05]
    y0, y1 = min(c.y for c in feet), max(c.y for c in feet)
    for p in up.data.polygons:
        p.use_smooth = True
    # the padded rim round the collar
    rim = _boundary_loop(up)
    rim = [rim[i] for i in range(0, len(rim), max(1, len(rim) // 40))]
    collar = _sweep(rim, lambda t: _circle(0.0045, 8), (0, 0, 1), closed=True)
    # the sole: the outline of the foot, a little wider, from the ground to SOLE_TOP; rounded edges
    base = [(v.co.x, v.co.y) for v in up.data.vertices if v.co.z < SOLE_TOP + 0.01]
    outline = _resample_loop(_hull(base), 72)
    cx = sum(p[0] for p in outline) / len(outline)
    cy = sum(p[1] for p in outline) / len(outline)
    rings = []
    for grow, z in ((0.0005, 0.0), (0.003, 0.003), (0.003, SOLE_TOP - 0.003), (0.001, SOLE_TOP)):
        ring = []
        for i, (x, y) in enumerate(outline):
            (ax, ay), (bx, by) = outline[i - 1], outline[(i + 1) % len(outline)]
            nx, ny = by - ay, -(bx - ax)
            ln = math.hypot(nx, ny) or 1.0
            if nx * (x - cx) + ny * (y - cy) < 0:
                nx, ny = -nx, -ny
            ring.append(Vector((x + nx / ln * grow, y + ny / ln * grow, z + _spring(t_of(y)))))
        rings.append(ring)
    n = len(outline)
    sverts = [v for ring in rings for v in ring]
    sfaces = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i)
              for k in range(len(rings) - 1) for i in range(n)]
    sfaces += [tuple(range(n))[::-1], tuple(range(len(sverts) - n, len(sverts)))]
    so = _solid("sole." + side, sverts, sfaces, coll, [mats["sole"]], smooth=True)
    line = _sweep([Vector((v.x, v.y, 0.008 + _spring(t_of(v.y)))) + (v - Vector((cx, cy, v.z))).normalized() * 0.0012
                   for v in rings[1]], lambda t: _rect(0.0012, 0.0025), (0, 0, 1), closed=True)
    # the rubber toe cap over the front of the upper
    cap = _shell(up, "toe_cap." + side, lambda c: c.y - (y1 - 0.055) - 0.8 * max(0.0, c.z - 0.07), 0.0018,
                 coll, mats["sole"])
    # laces criss-crossing up the front, seated on the upper; steel eyelets either side
    tree = BVHTree.FromPolygons([v.co.copy() for v in up.data.vertices], [tuple(p.vertices) for p in up.data.polygons])

    def middle_x(y):  # the middle of the shoe across, at y
        xs = [v.co.x for v in up.data.vertices if abs(v.co.y - y) < 0.012 and 0.05 < v.co.z < 0.12]
        return (min(xs) + max(xs)) / 2 if xs else sx * 0.1

    line_pts = []  # the middle of the front, from the toe cap up to the collar
    z = 0.066
    while z < SHOE_TOP - 0.008:
        x = sx * 0.1
        hit = None
        for _ in range(3):
            hit, _n, _i, _d = tree.ray_cast(Vector((x, y1 + 0.2, z)), Vector((0, -1, 0)))
            if hit is None:
                break
            x = middle_x(hit.y)
        if hit is not None and hit.y < y1 - 0.05:
            line_pts.append(hit)
        z += 0.002
    run = [0.0]
    for a_, b_ in zip(line_pts, line_pts[1:]):
        run.append(run[-1] + (b_ - a_).length)
    rows = 8
    laces, eyelets = [], []
    for k in range(rows if len(line_pts) > 2 else 0):
        d = run[-1] * k / (rows - 1)
        i = max(1, next((j for j, r in enumerate(run) if r >= d), len(run) - 1))
        f = (d - run[i - 1]) / max(1e-9, run[i] - run[i - 1])
        hit = line_pts[i - 1].lerp(line_pts[i], f)
        p, n, _i, _d = tree.find_nearest(hit)
        n = n.normalized()
        if n.y + n.z < 0:
            n = -n
        across = Vector((1, 0, 0)) - n * n.x
        across.normalize()
        frame = Matrix((across, n.cross(across), n)).transposed()
        span = 0.016 - 0.004 * k / (rows - 1)
        for turn in (-22, 22):
            laces.append(_box(p + n * 0.0025, (span, 0.0028, 0.0018),
                              frame @ Matrix.Rotation(math.radians(turn), 3, "Z")))
        for e in (-1, 1):
            q, m, _i, _d = tree.find_nearest(p + across * e * span * 1.05 + n * 0.01)
            eyelets.append(_box(q + m * 0.0008, (0.003, 0.003, 0.0012), frame))
    return [up, so, cap,
            _solid("collar." + side, *collar, coll, [mats["shoe"]], smooth=True),
            _solid("sole_line." + side, *line, coll, [mats["grip"]]),
            _solid("laces." + side, *_merge(laces), coll, [mats["sole"]], bevel=0.001),
            _solid("eyelets." + side, *_merge(eyelets), coll, [mats["steel"]])]


# ---------------------------------------------------------------- details

def _solid(name, verts, faces, collection, materials, bevel=0.0, smooth=False):
    """A closed mesh with its normals made consistent; bevel rounds its sharp edges (applied at export)."""
    obj = _mesh(name, verts, faces, collection, materials)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    for p in obj.data.polygons:
        p.use_smooth = smooth
    if bevel:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    return obj


def _sweep(pts, section, hint, closed=False):
    """A tube along pts. section(t) gives the ring at t (0..1 along the path) as 2D points (u, v): u along
    hint (made square to the path), v across both."""
    n = len(pts)
    verts, faces = [], []
    ring = 0
    for k, c in enumerate(pts):
        if closed:
            tan = pts[(k + 1) % n] - pts[k - 1]
        else:
            tan = pts[min(k + 1, n - 1)] - pts[max(k - 1, 0)]
        tan.normalize()
        h = Vector(hint(c) if callable(hint) else hint)
        u = (h - tan * h.dot(tan)).normalized()
        v = tan.cross(u)
        sec = section(k / (n - 1))
        ring = len(sec)
        verts += [c + u * a + v * b for a, b in sec]
    for k in range(n if closed else n - 1):
        k2 = (k + 1) % n
        for i in range(ring):
            j = (i + 1) % ring
            faces.append((k * ring + i, k * ring + j, k2 * ring + j, k2 * ring + i))
    if not closed:
        faces.append(tuple(range(ring))[::-1])
        faces.append(tuple(range((n - 1) * ring, n * ring)))
    return verts, faces


def _circle(r, segments=8):
    return [(r * math.cos(2 * math.pi * i / segments), r * math.sin(2 * math.pi * i / segments)) for i in range(segments)]


def _rect(hu, hv):
    return [(-hu, -hv), (hu, -hv), (hu, hv), (-hu, hv)]


def _frame(out, up=Vector((0.0, 0.0, 1.0))):
    """Rotation whose x runs along the surface, y points out of it, z up."""
    out = (out - up * out.dot(up)).normalized()
    return Matrix((out.cross(up), out, up)).transposed()


def _body_tree(body):
    from mathutils.bvhtree import BVHTree
    me = body.data
    return BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])


def _from_inside(tree, centre, direction):
    """The body surface met going out from centre (inside the body) along direction."""
    d = Vector(direction).normalized()
    hit = tree.ray_cast(Vector(centre), d)
    return hit[0] if hit[0] else Vector(centre) + d * 0.1


BELT = (JEANS_TOP[0] - 0.045, JEANS_TOP[0] - 0.004)  # the belt band, on the tilted waistband plane


def _waist_ring(tree, n=64):
    """The belt's centre line: points round the waist on the tilted waistband plane, standing off the jeans,
    with the dips (the spine, the small of the back) bridged the way a stiff belt does. Returns the points
    and the way out at each."""
    mid = (BELT[0] + BELT[1]) / 2
    raw = []
    for k in range(n):
        a = 2 * math.pi * k / n
        d = Vector((math.sin(a), math.cos(a), 0.0))
        c = Vector((0.0, 0.0, mid - 0.25 * 0.09 * math.cos(a)))
        p = _from_inside(tree, c, d)
        raw.append((c, d, (p - c).length + _jeans_offset(p)))
    r = [x[2] for x in raw]
    bridged = [max(r[(k + j) % n] for j in range(-3, 4)) for k in range(n)]
    for _ in range(4):
        bridged = [(bridged[k - 1] + 2 * bridged[k] + bridged[(k + 1) % n]) / 4 for k in range(n)]
    return [c + d * (rr + 0.007) for (c, d, _), rr in zip(raw, bridged)], [x[1] for x in raw]


def belt(body, mats, tree):
    """A leather belt over the jeans' waistband: steel buckle, belt loops, two pouches at the back."""
    coll = body.users_collection[0]
    ring, outs = _waist_ring(tree)
    n = len(ring)
    up = Vector((0.0, -0.25, 1.0)).normalized()  # square to the waistband plane, tipped back
    band = _sweep(ring, lambda t: _rect(0.0205, 0.0035), up, closed=True)
    out = [_solid("belt", *band, coll, [mats["belt"]], smooth=True)]

    def at(a):
        k = round(a / (2 * math.pi) * n) % n
        return ring[k], outs[k]
    # buckle: an open steel frame with a prong
    p, d = at(0.0)
    c = p + d * 0.005
    r = _frame(d)
    w, h, t, bar = 0.027, 0.021, 0.0028, 0.0045
    parts = [_box(c + r @ Vector(o), hs, r) for o, hs in (
        ((0, 0, h - bar), (w, t, bar)), ((0, 0, -h + bar), (w, t, bar)),
        ((-w + bar, 0, 0), (bar, t, h)), ((w - bar, 0, 0), (bar, t, h)), ((-0.006, 0.001, 0), (0.012, t, 0.0018)))]
    out.append(_solid("buckle", *_merge(parts), coll, [mats["steel"]], bevel=0.0012))
    # belt loops
    loops = []
    for a in (0.55, -0.55, 1.5, -1.5, math.pi):
        p, d = at(a % (2 * math.pi))
        loops.append(_box(p + d * 0.0045, (0.0055, 0.0018, 0.024), _frame(d)))
    out.append(_solid("belt_loops", *_merge(loops), coll, [mats["jeans"]], bevel=0.0012))
    # pouches hanging from the belt at the back, a flap over the top of each
    for k, (a, size) in enumerate(((-2.1, (0.036, 0.02, 0.042)), (2.4, (0.03, 0.022, 0.036)))):
        p, d = at(a % (2 * math.pi))
        r = _frame(d)
        c = p + d * (0.004 + size[1]) + Vector((0, 0, -0.018))
        pouch = _box(c, size, r)
        flap = _box(c + r @ Vector((0, size[1] + 0.0015, size[2] * 0.42)), (size[0] + 0.0015, 0.003, size[2] * 0.6), r)
        out.append(_solid("pouch.%d" % k, *_merge([pouch, flap]), coll, [mats["shoe"]], bevel=0.005))
        snap = _box(c + r @ Vector((0, size[1] + 0.0055, -size[2] * 0.06)), (0.0055, 0.0015, 0.0045), r)
        out.append(_solid("pouch_snap.%d" % k, *snap, coll, [mats["steel"]], bevel=0.001))
    return out


def thigh_sheath(body, mats):
    """A sheath strapped to the outside of the right thigh, the grip of a spare knife sticking out."""
    coll = body.users_collection[0]
    out = []
    for z0 in (0.755, 0.625):
        lo, hi = z0, z0 + 0.026
        strap = _region_copy(body, "thigh_strap", [((0, 0, 1), (0, 0, lo)), ((0, 0, 1), (0, 0, hi))],
                             lambda co, lo=lo, hi=hi: 0.01 < co.x < 0.25 and lo < co.z < hi, min_faces=8)
        _loosen(strap, lambda co: _jeans_offset(co) + 0.007, smooth=1)
        strap.modifiers["thickness"].thickness = 0.005
        strap.data.materials.append(mats["belt"])
        out.append(strap)
    top, tip = Vector((0.197, -0.014, 0.81)), Vector((0.19, 0.022, 0.565))
    pts = [top + (tip - top) * (k / 12) for k in range(13)]
    sheath = _sweep(pts, lambda t: [(0.009 * (1 - 0.4 * t) * math.cos(a), (0.027 * (1 - t) ** 0.5 + 0.005) * math.sin(a))
                                    for a in (2 * math.pi * i / 12 for i in range(12))], (1, 0, 0))
    out.append(_solid("sheath", *sheath, coll, [mats["belt"]], smooth=True))
    axis = (top - tip).normalized()
    throat = _sweep([top - axis * 0.012, top + axis * 0.004],
                    lambda t: [(0.012 * math.cos(a), 0.031 * math.sin(a)) for a in (2 * math.pi * i / 12 for i in range(12))],
                    (1, 0, 0))
    out.append(_solid("sheath_throat", *throat, coll, [mats["steel"]], smooth=True))
    grip = _sweep([top + axis * 0.004, top + axis * 0.085], lambda t: _circle(0.0115, 10), (1, 0, 0))
    pommel = _sweep([top + axis * 0.085, top + axis * 0.097], lambda t: _circle(0.014 * (1 - 0.4 * t), 10), (1, 0, 0))
    out.append(_solid("spare_grip", *grip, coll, [mats["grip"]], smooth=True))
    out.append(_solid("spare_pommel", *pommel, coll, [mats["steel"]], smooth=True))
    # a glowing line down the front edge of the sheath
    edge = [p + _sheath_edge(p, top, tip) for p in pts[1:-2]]
    out.append(_solid("sheath_neon", *_sweep(edge, lambda t: _rect(0.0035, 0.0015), (1, 0, 0)), coll, [mats["neon"]]))
    return out


def _sheath_edge(p, top, tip):
    """From a point on the sheath's axis to its front edge (the sheath is widest across, along Y)."""
    t = (p - top).length / (tip - top).length
    axis = (tip - top).normalized()
    across = Vector((1, 0, 0)).cross(axis).normalized()
    if across.y < 0:
        across = -across
    return across * ((0.027 * (1 - t) ** 0.5 + 0.005) + 0.0005)


def jeans_cuffs(body, mats):
    """The left leg of the jeans rolled up once at the hem (the right one is torn)."""
    cuts = [((0, 0, 1), (0, 0, JEANS_HEM)), ((0, 0, 1), (0, 0, JEANS_HEM + 0.04))]
    cuff = _region_copy(body, "jeans_cuffs", cuts,
                        lambda co: JEANS_HEM < co.z < JEANS_HEM + 0.04 and -0.24 < co.x < 0, min_faces=8)
    _loosen(cuff, lambda co: _jeans_offset(co) + 0.009, smooth=1)
    cuff.modifiers["thickness"].thickness = 0.009
    cuff.data.materials.append(mats["jeans"])
    return [cuff]


def dog_tags(body, mats, tree):
    """A ball chain round the neck with two steel tags on the chest."""
    coll = body.users_collection[0]
    pts = []
    n = 40
    for k in range(n):
        a = math.pi * (2 * k / n - 1)
        z = 1.335 + 0.135 * (abs(a) / math.pi) ** 0.6
        p = Vector((0.085 * math.sin(a), -0.012 + 0.085 * math.cos(a), z))
        for _ in range(3):  # settle on the skin, or on the tank where it covers the skin
            loc, nrm, _i, _d = tree.find_nearest(p)
            p = loc + nrm * (0.014 if in_tank(loc) else 0.003)
        pts.append(p)
    for _ in range(3):  # a chain hangs smooth
        pts = [(pts[k - 1] + 2 * pts[k] + pts[(k + 1) % n]) / 4 for k in range(n)]
    out = [_solid("chain", *_sweep(pts, lambda t: _circle(0.0016, 5), (0, 0, 1), closed=True), coll, [mats["steel"]],
                  smooth=True)]
    tags = []
    for k, (dx, dz, turn) in enumerate(((-0.004, 0.0, -8), (0.005, -0.006, 10))):
        c = _from_inside(tree, (0, -0.015, 1.322 + dz), (0, 1, 0)) + Vector((dx, 0.016 + 0.002 * k, 0))
        r = Matrix.Rotation(math.radians(-20), 3, "X") @ Matrix.Rotation(math.radians(turn), 3, "Y")
        tags.append(_box(c, (0.011, 0.0012, 0.017), r))
    out.append(_solid("tags", *_merge(tags), coll, [mats["steel"]], bevel=0.003))
    return out


def sling(body, mats, tree):
    """A strap across the chest from the left shoulder to the right hip and round the back, with a steel
    slider on the chest. Settled on the tank like the chain."""
    coll = body.users_collection[0]
    shoulder, hip = Vector((-0.145, -0.015, 1.47)), Vector((0.16, 0.0, 0.99))
    c = (shoulder + hip) / 2
    u, v = (shoulder - hip) / 2, Vector((0.0, 0.16, 0.0))
    n = 48
    pts = []
    for k in range(n):
        th = 2 * math.pi * k / n
        p = c + u * math.cos(th) + v * math.sin(th)
        for _ in range(4):
            loc, nrm, _i, _d = tree.find_nearest(p)
            p = loc + nrm * (0.018 if in_tank(loc) or _under_jeans(loc) else 0.006)
        pts.append(p)
    for _ in range(4):
        pts = [(pts[k - 1] + 2 * pts[k] + pts[(k + 1) % n]) / 4 for k in range(n)]
    normal = lambda co: tree.find_nearest(co)[1]
    out = [_solid("sling", *_sweep(pts, lambda t: _rect(0.0025, 0.022), normal, closed=True), coll, [mats["belt"]],
                  smooth=True)]
    # the slider: a steel bar across the strap high on the chest
    k = max(range(n), key=lambda i: pts[i].y + (0.5 if 1.25 < pts[i].z < 1.35 else -1.0))
    p = pts[k]
    tan = (pts[(k + 1) % n] - pts[k - 1]).normalized()
    nrm = normal(p)
    across = tan.cross(nrm).normalized()
    r = Matrix((across, nrm, tan)).transposed()
    out.append(_solid("sling_slider", *_merge([_box(p + nrm * 0.003 + tan * d, (0.026, 0.003, 0.004), r) for d in (-0.009, 0.009)]),
                      coll, [mats["steel"]], bevel=0.0012))
    return out


def gear(body, mats):
    """Sneakers, belt and pouches, the thigh sheath, rolled cuffs, dog tags."""
    tree = _body_tree(body)
    out = []
    for side, sx in (("L", -1), ("R", 1)):
        out += sneaker(body, side, sx, mats)
    out += belt(body, mats, tree)
    out += thigh_sheath(body, mats)
    out += jeans_cuffs(body, mats)
    out += dog_tags(body, mats, tree)
    out += sling(body, mats, tree)
    return out


def armour(body, mats):
    """Scavenged armour (not worn for now): pauldron, bracer, knee pads, chest strap."""
    out = []
    # pauldron: three overlapping bands over the left deltoid, each edged with neon
    sh = _mirror(SHOULDER + ARM_OUT, -1)
    for k, z0 in enumerate((1.235, 1.285, 1.335)):  # nested: the higher a plate, the further out
        y0, y1 = sh.y - 0.1 + 0.012 * k, sh.y + 0.1 - 0.012 * k

        def inside(co, z0=z0, y0=y0, y1=y1):
            return co.x < -0.17 and z0 < co.z and y0 < co.y < y1

        band = plate(body, "pauldron.%d" % k, inside,
                     lambda co, k=k, z0=z0: 0.02 + 0.009 * k + 0.008 * _ss(z0 + 0.04, z0, co.z),
                     [mats["body"], mats["neon"]], trim=lambda co, z0=z0: co.z < z0 + 0.012,
                     cuts=[((0, 0, 1), (0, 0, z0)), ((0, 0, 1), (0, 0, z0 + 0.012)), ((1, 0, 0), (-0.17, 0, 0)),
                           ((0, 1, 0), (0, y0, 0)), ((0, 1, 0), (0, y1, 0))], thickness=0.007)
        out.append(band)
    # bracer: the left forearm from just below the elbow to the wrist
    el, wr = _mirror(ELBOW + ARM_OUT, -1), _mirror(WRIST + ARM_OUT, -1)
    out.append(plate(body, "bracer", lambda co: 0.3 < _seg_t(co, el, wr) < 0.92 and _seg_dist(co, el, wr) < 0.07,
                     lambda co: 0.012, [mats["body"], mats["neon"]],
                     trim=lambda co: abs(_seg_t(co, el, wr) - 0.33) < 0.035 or abs(_seg_t(co, el, wr) - 0.89) < 0.035,
                     thickness=0.007))
    # knee pads over the jeans
    for s in (-1, 1):
        kn = _mirror(KNEE, s) + Vector((0, 0.05, 0.0))
        out.append(plate(body, "kneepad.%s" % ("L" if s < 0 else "R"),
                         lambda co, kn=kn: (co - kn).length < 0.075 and co.y > kn.y - 0.06,
                         lambda co: 0.04, [mats["body"], mats["neon"]],
                         trim=lambda co, kn=kn: abs(co.z - kn.z) < 0.006, thickness=0.01))
    # strap: from the left shoulder across the chest to the right hip, over the tank
    a, b = Vector((-0.14, 0.0, 1.48)), Vector((0.17, 0.0, 1.0))

    def on_strap(co):
        d = b - a
        n = Vector((d.z, 0, -d.x)).normalized()  # across the strap, in the XZ plane
        return abs((co - a).dot(n)) < 0.022 and 0.96 < co.z < 1.5 and abs(co.x) < 0.2
    out.append(plate(body, "strap", on_strap, lambda co: 0.018, [mats["belt"]], smooth=1, thickness=0.004))
    return out


def _parent_to_bone(obj, rig, bone):
    """Parents obj to a bone keeping where it is now (in the posed skeleton)."""
    world = obj.matrix_world.copy()
    obj.parent = rig
    obj.parent_type = "BONE"
    obj.parent_bone = bone
    bpy.context.view_layer.update()
    obj.matrix_world = world


def _mesh(name, verts, faces, collection, materials=()):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    for m in materials:
        me.materials.append(m)
    obj = bpy.data.objects.new(name, me)
    collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = False
    return obj


def _fist_frame(rig, side):
    """Where a shaft sits in a posed fist: the channel between the knuckles and the curled fingertips,
    running across the hand from the index finger to the little finger."""
    pb = rig.pose.bones
    m = rig.matrix_world
    knuckles = [m @ pb["%s.01.%s" % (f, side)].head for f in FINGERS]
    tips = [m @ pb["%s.03.%s" % (f, side)].tail for f in FINGERS]
    mids = [(a + b) / 2 for a, b in zip(knuckles, tips)]
    across = (mids[3] - mids[0]).normalized()  # index -> little finger
    return sum(mids, Vector()) / 4, across


def grip_shaft(rig, rounds=6):
    """Turns both hands at the wrist until their fists line up on one straight shaft, thumbs toward its
    head (the left, front hand's side). Returns the two grip points (left, right)."""
    view_layer = _view_layer()
    for _ in range(rounds):
        (cl, _al), (cr, _ar) = _fist_frame(rig, "L"), _fist_frame(rig, "R")
        to_butt = (cr - cl).normalized()
        for side in ("L", "R"):
            _c, across = _fist_frame(rig, side)
            pb = rig.pose.bones["hand." + side]
            world = rig.matrix_world @ pb.matrix
            turn = across.rotation_difference(to_butt).to_matrix().to_4x4()
            head = world.translation.copy()
            world = Matrix.Translation(head) @ turn @ Matrix.Translation(-head) @ world
            pb.matrix = rig.matrix_world.inverted() @ world
            view_layer.update()
    return _fist_frame(rig, "L")[0], _fist_frame(rig, "R")[0]


SHAFT = 1.5  # length of the polearm's shaft, metres
BUTT = 0.36  # shaft behind the rear hand
BLADE_LEN = 0.84  # the katana-like blade on top of the shaft
BLADE_SORI = 0.075  # how far the blade's curve bends its point back
KISSAKI = 0.85  # where (0..1 along the blade) the edge starts to sweep up into the point


def _chamfered(hu, hv, c=0.3):
    """An octagon: a rectangle (half sizes hu, hv) with its corners cut by c of the smaller half size."""
    k = min(hu, hv) * c
    return [(hu, -hv + k), (hu, hv - k), (hu - k, hv), (-hu + k, hv), (-hu, hv - k), (-hu, -hv + k),
            (-hu + k, -hv), (hu - k, -hv)]


def _katana_blade(at, collection, material, stations=48):
    """A long, curved, single-edged blade like a katana's: a flat back (mune), a ridge line (shinogi), a thin
    edge, and a point (kissaki) that the edge sweeps up into. UVs: u along the blade, v from the back (0) to
    the edge (1) - the blade shader paints with them."""
    verts, uvs, faces = [], [], []
    for k in range(stations):
        t = k / stations
        back = -0.012 - BLADE_SORI * t * t  # the curve bends the point toward the back
        width = (0.07 + 0.016 * _ss(0.0, 0.8, t)) * math.sqrt(max(0.0, 1 - (max(0.0, t - KISSAKI) / (1 - KISSAKI)) ** 2))
        thick = 0.0058 - 0.0026 * t
        s = SHAFT + BLADE_LEN * t
        ring = ((back, thick, 0.0), (back + 0.32 * width, thick * 1.15, 0.32), (back + width, 0.0, 1.0),
                (back + 0.32 * width, -thick * 1.15, 0.32), (back, -thick, 0.0))
        for w, f, v in ring:
            verts.append(at(s, w, f))
            uvs.append((t, v))
    tip = len(verts)
    verts.append(at(SHAFT + BLADE_LEN, -0.012 - BLADE_SORI))
    uvs.append((1.0, 0.0))
    for k in range(stations - 1):
        for j in range(5):
            a, b = 5 * k + j, 5 * k + (j + 1) % 5
            faces.append((a, b, b + 5, a + 5))
    for j in range(5):
        faces.append((5 * (stations - 1) + j, 5 * (stations - 1) + (j + 1) % 5, tip))
    faces.append((4, 3, 2, 1, 0))
    obj = _mesh("pole_blade", verts, faces, collection, [material])
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        for loop in face.loops:
            loop[uv].uv = uvs[loop.vert.index]
    bm.to_mesh(obj.data)
    bm.free()
    for p in obj.data.polygons:
        p.use_smooth = False
    return obj


def lochaber(rig, collection, mats):
    """The hero's polearm: a Lochaber-length shaft (carbon, steel sleeves, glowing lines, a steel spike at the
    butt) carrying a long curved katana-like blade of glowing energy metal, set in a gold collar (habaki)
    over an octagonal steel guard."""
    left, right = grip_shaft(rig)
    d = (left - right).normalized()  # up the shaft, toward the head
    butt = right - d * BUTT
    up = Vector((0, 0, 1))
    back = (up - d * up.dot(d)).normalized()  # square to the shaft, upward
    edge_side = -back  # the blade's edge faces forward and down, toward the enemy
    flat = d.cross(edge_side).normalized()
    at = lambda s, w=0.0, f=0.0: butt + d * s + edge_side * w + flat * f  # noqa: E731
    out = []

    def bar(s0, s1, w, hw, hf, f=0.0):  # a box along the shaft: half sizes across (hw) and through (hf)
        return _sweep([at(s0, w, f), at(s1, w, f)], lambda t: _rect(hw, hf), edge_side)

    # shaft: carbon, with leather wraps under the hands
    shaft = [at(SHAFT * k / 10) for k in range(11)]
    out.append(_solid("pole_shaft", *_sweep(shaft, lambda t: _circle(0.0155, 12), back), collection,
                      [mats["grip"]], smooth=True))
    wraps = [_sweep([at(c - 0.075), at(c + 0.075)], lambda t: _circle(0.0172, 12), back)
             for c in (BUTT, BUTT + (left - right).length)]
    out.append(_solid("pole_wraps", *_merge(wraps), collection, [mats["belt"]], smooth=True))
    # steel: sleeves along the shaft, the butt spike, the socket and guard under the blade
    sleeves = (0.13, 0.62, 1.22)
    steel = [_sweep([at(c - 0.02), at(c + 0.02)], lambda t: _chamfered(0.02, 0.02), back) for c in sleeves]
    steel.append(_sweep([at(-0.11), at(-0.07), at(0.0), at(0.07)],
                        lambda t: _chamfered(*(((0.004, 0.004), (0.02, 0.02), (0.024, 0.024), (0.018, 0.018))[round(t * 3)])),
                        edge_side))
    steel.append(_sweep([at(SHAFT - 0.17), at(SHAFT - 0.05)], lambda t: _chamfered(
        0.019 + 0.004 * t, 0.019 + 0.002 * t), edge_side))
    steel.append(_sweep([at(SHAFT - 0.05, 0.018), at(SHAFT - 0.032, 0.018)], lambda t: _chamfered(0.062, 0.032, 0.45),
                        edge_side))
    out.append(_solid("pole_steel", *_merge(steel), collection, [mats["steel"]], smooth=False))
    # gold collar gripping the blade's base
    gold = [_sweep([at(SHAFT - 0.032, 0.022), at(SHAFT + 0.045, 0.022)], lambda t: _chamfered(
        0.046 - 0.004 * t, 0.0125 - 0.002 * t), edge_side)]
    out.append(_solid("pole_gold", *_merge(gold), collection, [mats["gold"]]))
    out.append(_katana_blade(at, collection, mats["blade"]))
    # glowing: rings at the sleeves and socket, lines down the upper shaft
    glow = [_sweep([at(c + 0.021), at(c + 0.026)], lambda t: _circle(0.0185, 12), back) for c in sleeves[1:]]
    glow.append(_sweep([at(0.075), at(0.08)], lambda t: _circle(0.019, 12), back))
    glow.append(_sweep([at(SHAFT - 0.12), at(SHAFT - 0.11)], lambda t: _chamfered(0.0225, 0.0215), edge_side))
    for f in (0.0157, -0.0157):
        glow.append(bar(sleeves[2] + 0.03, SHAFT - 0.18, 0.0, 0.0022, 0.0012, f))
    out.append(_solid("pole_glow", *_merge(glow), collection, [mats["neon"]]))
    for o in out:
        _parent_to_bone(o, rig, "hand.L")
    return out


def ghost_hand(rig, collection, mats):
    """The ghost hand of the third blow: the right hand without its glove, closed round the shaft as in the
    stance, its wrist torn into tongues of ghost fire streaming back along the forearm. It is one more
    piece of the polearm (it rides its bone) and the game shows it only while the hand is out."""
    s = 1
    joints = hand_joints(None, s)
    pieces = _palm_pieces("R", s, joints)
    for f in FINGERS + ("thumb",):
        pts = joints[f]
        r0 = FINGER_R.get(f, 0.0102)
        radii = [r0, r0 * 0.93, r0 * 0.86, r0 * 0.78]
        pieces += [(*_capsule(pts[i], pts[i + 1], radii[i], radii[i + 1]), "%s.%02d.R" % (f, i + 1))
                   for i in (range(1, 3) if f == "thumb" else range(3))]
    parts = []
    for verts, faces, bone in pieces:  # the stance's fist: every solid carried to where its bone is posed
        m = _bone_deform(rig, bone)
        parts.append(([m @ v for v in verts], faces))
    wrist = _hand_frame(s)[0]
    up = (_mirror(ELBOW + ARM_OUT, s) - wrist).normalized()
    root = _bone_deform(rig, "hand.R") @ wrist
    along = (_bone_deform(rig, "forearm.R").to_3x3() @ up).normalized()  # up the forearm, as posed
    u0 = along.orthogonal().normalized()
    v0 = along.cross(u0)
    lengths = (0.30, 0.17, 0.25, 0.13, 0.33, 0.2, 0.23, 0.15, 0.28)
    for i, length in enumerate(lengths):  # the torn end: tongues of different heights, curling as they rise
        a = 2 * math.pi * (i + 0.3 * math.sin(i * 2.1)) / len(lengths)
        radial = u0 * math.cos(a) + v0 * math.sin(a)
        swirl = along.cross(radial)
        pts = []
        for k in range(9):
            t = k / 8
            pts.append(root + radial * (0.019 + 0.03 * t * (1 - 0.35 * t)) + along * (-0.008 + length * t)
                       + swirl * (0.045 * math.sin(2.4 * t + i) * t))
        parts.append(_sweep(pts, lambda t: _circle(0.0105 * (1 - t) ** 0.85 + 0.0007, 6), along.orthogonal()))
    obj = _solid("pole_ghost_hand", *_merge(parts), collection, [mats["ghost_hand"]], smooth=True)
    _parent_to_bone(obj, rig, "hand.L")
    return [obj]


def make(bundle_path, mats):
    """The whole hero, step by step: base, style, skeleton, clothes and gear, head, stance, polearm.
    mats maps the part names (skin, jeans, tank, hair, eye, frame, lens, shoe, sole, belt, steel, grip,
    body, neon) to materials."""
    body = build(bundle_path)
    body.data.materials.clear()
    body.data.materials.append(mats["skin"])
    rig = skeleton(body)
    coll = body.users_collection[0]
    parts = dress(body, rig, mats)
    veil = face_liquid(body, rig, mats)
    _proxy_normals(body, lambda co: max(0.6 * _ss(1.5, 1.57, co.z), 0.95 * _face_weight(co)), FACE_SHELL, 1.0)
    parts.append(hair(body, rig, coll, mats["hair"]))
    parts += face_parts(rig, coll, mats)
    parts.append(veil)
    parts += hands(body, rig, mats)
    pose(rig)
    parts += lochaber(rig, coll, mats)
    parts += ghost_hand(rig, coll, mats)
    return body, rig, parts


# ---------------------------------------------------------------- export

PARTS = ("skin", "ghost", "ghost_arm", "ghost_hand", "face_liquid", "blade", "gold", "jeans", "tank", "hair", "eye", "frame", "lens", "shoe", "sole", "belt", "steel", "grip",
         "body", "neon")


def _bone_deform(rig, bone):
    """What the pose does to a point wholly on one bone: rest space -> posed world space."""
    pb = rig.pose.bones[bone]
    return rig.matrix_world @ pb.matrix @ pb.bone.matrix_local.inverted()


# Collision spheres for the swinging hair, (name, bone it rides on, rest-space centre); radii are set in
# the game (models.gd).
HAIR_COLLIDERS = (("hair_col_head", "head", HEAD_C), ("hair_col_neck", "neck", Vector((0.0, -0.045, 1.46))),
                  ("hair_col_shoulder_l", "shoulder.L", Vector((-0.15, -0.03, 1.42))),
                  ("hair_col_shoulder_r", "shoulder.R", Vector((0.15, -0.03, 1.42))))


def main():
    """Headless build of mods/core/models/player.glb: the hero skinned to its skeleton (the hair on chains
    the game swings) with its animations (see hero_anim.py):
    Blender -b -P tools/blender/hero.py -- --base <human_base_meshes_bundle.blend> [--out <file.glb>]"""
    import os
    import sys
    import types
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import build_models as models
    import hero_anim

    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    base = argv[argv.index("--base") + 1]
    out = argv[argv.index("--out") + 1] if "--out" in argv else "mods/core/models/player.glb"
    models._clear_scene()
    mats = {k: models._get_material(k) for k in PARTS}
    _body, rig, _parts = make(base, mats)
    hero = types.SimpleNamespace(**globals())
    obj = hero_anim.skinned(rig, hero)
    # Dust settles on the lower legs and shoes; creases get ambient occlusion (baked in the stance).
    models._paint(obj, lambda co: (1.0 - 0.22 * _ss(0.3, 0.02, co.z),) * 3)
    models._bake_ao(obj, 0.55, hard=True)
    hero_anim.author(rig, hero)
    for o in bpy.context.scene.objects:
        o.select_set(o in (obj, rig))
    # UVs are exported for the blade's shader; the other parts don't use them.
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=False,
                              export_normals=True, export_texcoords=True, export_skins=True,
                              export_animations=True, export_animation_mode="NLA_TRACKS",
                              **models._vertex_color_args())
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print("[hero] %d triangles, %d materials, %d bones -> %s" % (tris, len(obj.data.materials), len(rig.data.bones), out))


if __name__ == "__main__":
    main()
