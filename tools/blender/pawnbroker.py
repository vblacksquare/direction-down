"""The Pawnbroker, the boss of the mod mods_src/pawnbroker: a tall smiling woman in a coat hemmed with other people's promissory notes,
an axe with a percent sign cut through it in her right hand and a bouquet of hydrangeas in her left.

Her body and head are pawnbroker_source.npz: made from her drawings by an image-to-3D generator, then fitted to them,
thinned out (dense where something is painted: eyes, mouth, abacus, keys, seals) and coloured per face corner. The file
is the source, there is nothing to regenerate it from here. This module reads it, cuts the sleeves where they bend, adds
what she holds (pawnbroker_props.py) and gives every vertex its one or two bones; pawnbroker_anim.py poses them.

Blender space: front +Y, up +Z, her right is +X. Everything here is in the size she was drawn at, 7.4 m; SCALE makes her
as tall as she stands in the game.
"""

import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import pawnbroker_props as props

MATERIALS = {
    "pawn_paint": ((1.0, 1.0, 1.0), 0.0),  # everything is in the vertex colours
    "charge_percent": ((1.0, 0.24, 0.06), 1.0),  # the edges of the sign cut through the axe
}

HEIGHT = 7.4
SCALE = 9.8 / HEIGHT
SOURCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "pawnbroker_source.npz")
BONE_LAYER, SECOND_LAYER, SHARE_LAYER = "bone", "bone_second", "bone_share"
SIDES = {"r": 1.0, "l": -1.0}

# --- Joints, on her right; the left mirrors x ---------------------------------------------------------------------------
HIPS = Vector((0.0, 0.0, 3.55))
WAIST = Vector((0.0, 0.0, 4.75))
NECK = Vector((0.0, -0.08, 6.12))
SHOULDER = Vector((0.90, -0.06, 5.50))
ELBOW = Vector((1.45, -0.09, 4.62))
WRIST = Vector((2.05, 0.08, 3.86))
GRIP = Vector((2.150, 0.06, 3.385))  # the middle of what the fist closes round, a bar along Y, the thumb in front
KNUCKLES = Vector((2.34, 0.06, 3.50))
FINGERS = Vector((2.42, 0.06, 3.31))
THUMB = Vector((2.05, 0.22, 3.62))
HIP = Vector((0.62, 0.0, 3.30))
KNEE = Vector((0.72, 0.16, 1.85))
ANKLE = Vector((0.80, -0.08, 0.48))
KEYS = Vector((-0.50, 0.95, 4.12))

# --- The hem: the coat's skirts and the notes under them, hinged round the belt ----------------------------------------
PANELS = 12
PANEL_TOP, PANEL_FULL = 4.18, 3.55  # above the first the belt holds the cloth, below the second the panel does
HEM_TOP, HEM_FULL = 2.75, 1.55
BELT_RADIUS = Vector((0.92, 0.72))


def panel_angle(i):
    return math.tau * i / PANELS


def panel_hinge(i):
    a = panel_angle(i)
    return Vector((math.cos(a) * BELT_RADIUS.x, math.sin(a) * BELT_RADIUS.y, 4.05))


def hem_hinge(i):
    a = panel_angle(i)
    return Vector((math.cos(a) * 1.35, math.sin(a) * 1.02, 2.75))


# --- The face, in pixels of the drawing it was painted from (u to the right, v down) -----------------------------------
PX = 0.001915227
FACE_FRONT = 0.22  # nothing further back than this is face
MOUTH_U, MOUTH_HALF = 498.5, 87.0
EYES = {"r": 403.0, "l": 582.0}
CORNERS = {"r": (412.0, 570.0), "l": (585.0, 568.0)}
BROWS = {"r": (404.0, 341.0), "l": (591.0, 341.0)}


def face_px(x, z):
    return 465.0 - (x - 0.028659) / PX, 30.0 + (7.43 - z) / PX


def face_point(u, v, y=0.55):
    return Vector((0.028659 + (465.0 - u) * PX, y, 7.43 - (v - 30.0) * PX))


BONES = ["hips", "chest", "head", "lip", "corner_r", "corner_l", "brow_r", "brow_l", "lid_r", "lid_l", "keys", "axe",
         "flowers"]
BONES += [part + "_" + side for side in SIDES
          for part in ("arm", "fore", "hand", "fingers", "tips", "thumb", "shin", "foot")]
BONES += ["panel_%d" % i for i in range(PANELS)] + ["hem_%d" % i for i in range(PANELS)]


def _smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def _blend(a, b, share):
    """share of b, the rest of a; one bone where the other has nothing."""
    if share <= 0.02:
        return (a, a, 0.0)
    if share >= 0.98:
        return (b, b, 0.0)
    return (a, b, share)


# ---------------------------------------------------------------- weights

_ARM_LINE = ([3.0, 3.5, 3.7, 4.0, 4.3, 4.6, 5.2], [1.95, 1.72, 1.48, 1.28, 1.08, 0.98, 0.86])


def _along(p, a, b):
    """How far p lies along the bone from a to b: 0 at a, 1 at b."""
    d = b - a
    return (p - a).dot(d) / d.dot(d)


def _arm(p, side, colour):
    """p on her right side, mirrored if it was not. None when it is no part of the arm."""
    if p.x < np.interp(p.z, *_ARM_LINE) or p.z < 2.95:
        return None
    upper = _along(p, SHOULDER, ELBOW)
    if upper < 0.62:
        # The capes over the shoulder follow the arm only a little.
        return _blend("chest", "arm_" + side, _smooth(-0.1, 0.5, upper))
    fore = _along(p, ELBOW, WRIST)
    if fore < 0.78:
        return _blend("arm_" + side, "fore_" + side, _smooth(-0.22, 0.22, fore))
    skin = colour[0] > 2.2 * colour[2] and p.z < 3.95
    if p.z > 3.50 and not skin:
        return ("fore_" + side, "fore_" + side, 0.0)
    if p.y > 0.10 and p.x < 2.215 and p.z < 3.62:
        return _blend("hand_" + side, "thumb_" + side, _smooth(3.62, 3.52, p.z))
    if p.x > 2.225 and p.z < 3.56:
        if p.z < 3.38:
            return _blend("fingers_" + side, "tips_" + side, _smooth(3.36, 3.27, p.z))
        return _blend("hand_" + side, "fingers_" + side, _smooth(3.55, 3.45, p.z))
    return _blend("fore_" + side, "hand_" + side, _smooth(3.90, 3.76, p.z))


def _hem(p):
    a = math.atan2(p.y / BELT_RADIUS.y, p.x / BELT_RADIUS.x) % math.tau
    at = a / math.tau * PANELS
    near = int(at + 0.5) % PANELS
    if p.z > PANEL_FULL:
        return _blend("hips", "panel_%d" % near, 1.0 - _smooth(PANEL_FULL, PANEL_TOP, p.z))
    if p.z > HEM_TOP:
        i, part = int(at) % PANELS, at - int(at)
        return _blend("panel_%d" % i, "panel_%d" % ((i + 1) % PANELS), part)
    return _blend("panel_%d" % near, "hem_%d" % near, 1.0 - _smooth(HEM_FULL, HEM_TOP, p.z))


def _body(p, colour):
    side = "r" if p.x >= 0.0 else "l"
    q = Vector((abs(p.x), p.y, p.z))
    arm = _arm(q, side, colour)
    if arm:
        return arm
    if p.z < 1.12 or p.z < 1.34 and math.hypot(q.x - 0.79, p.y + 0.08) < 0.52:
        return _blend("shin_" + side, "foot_" + side, _smooth(0.78, 0.48, p.z))
    # The key ring: no blue in it, and nothing but coat behind it.
    if -1.42 < p.x < -0.14 and 2.72 < p.z < 4.2 and p.y > 0.62 and colour[2] < colour[0] * 1.02:
        return _blend("hips", "keys", _smooth(4.18, 4.0, p.z))
    if p.z < PANEL_TOP:
        return _hem(p)
    return _blend("hips", "chest", _smooth(4.78, 5.25, p.z))


def _face(p):
    """The bones of the face about p: {bone: weight}, without the head's own share."""
    u, v = face_px(p.x, p.z)
    out = {}
    s = 1.0 - ((u - MOUTH_U) / MOUTH_HALF) ** 2
    if s > 0.0:
        upper, lower = 570.0 + 8.0 * s, 570.0 + 30.0 * s
        w = _smooth(upper, lower, v) if v < lower else 1.0 - _smooth(642.0, 706.0, v)
        out["lip"] = w * math.sqrt(s)
    for side, (cu, cv) in CORNERS.items():
        w = 1.0 - _smooth(8.0, 78.0, math.hypot(u - cu, (v - cv) * 1.15))
        if w > 0.0:
            out["corner_" + side] = w
    for side, (bu, bv) in BROWS.items():
        w = (1.0 - _smooth(58.0, 92.0, abs(u - bu))) * (1.0 - _smooth(12.0, 34.0, abs(v - bv)))
        if w > 0.0:
            out["brow_" + side] = w
    for side, eu in EYES.items():
        s = 1.0 - ((u - eu) / 60.0) ** 2
        if s > 0.0:
            lid, under = 402.0 - 20.0 * s, 402.0 + 20.0 * s
            w = _smooth(352.0, lid, v) if v < lid else 1.0 - (v - lid) / (under - lid) if v < under else 0.0
            if w > 0.0:
                out["lid_" + side] = w * min(1.0, s * 2.5)
    return out


def _head(p):
    if p.z < 6.36 and p.y < 0.3:
        return _blend("chest", "head", _smooth(5.92, 6.34, p.z))
    if p.y < FACE_FRONT:
        return ("head", "head", 0.0)
    face = _face(p)
    if not face:
        return ("head", "head", 0.0)
    face["head"] = max(0.0, 1.0 - sum(face.values()))
    (a, wa), (b, wb) = (sorted(face.items(), key=lambda kv: -kv[1]) + [("head", 0.0)])[:2]
    return _blend(a, b, wb / (wa + wb))


# ---------------------------------------------------------------- building

def axe_rest():
    """Takes the axe of pawnbroker_props into the resting right hand: its head forwards, its edge down."""
    # Columns: where the axe's own x, y and z go. Its head lies along -z, its edge towards -x.
    turn = Matrix((Vector((0.0, 0.0, 1.0)), Vector((-1.0, 0.0, 0.0)), Vector((0.0, -1.0, 0.0)))).transposed()
    return Matrix.Translation(GRIP) @ turn.to_4x4()


def flowers_rest():
    """The bouquet in the resting left hand, its flowers forwards."""
    grip = Vector((-GRIP.x, GRIP.y, GRIP.z))
    turn = Matrix((Vector((1.0, 0.0, 0.0)), Vector((0.0, 0.0, -1.0)), Vector((0.0, 1.0, 0.0)))).transposed()
    return Matrix.Translation(grip) @ turn.to_4x4()


def _linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _srgb(c):
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


class _Mesh:
    """What is put together: a bmesh with the colours and the bones of its vertices."""

    def __init__(self, m):
        self.m, self.bm = m, m.bm
        self.colour = self.bm.loops.layers.color.new("Col")  # bytes: what is written here is sRGB
        self.bone = self.bm.verts.layers.int.new(BONE_LAYER)
        self.second = self.bm.verts.layers.int.new(SECOND_LAYER)
        self.share = self.bm.verts.layers.float.new(SHARE_LAYER)

    def mat(self, name):
        if name not in self.m.materials:
            self.m.materials.append(name)
        return self.m.materials.index(name)

    def hold(self, v, weights):
        a, b, share = weights
        v[self.bone], v[self.second], v[self.share] = BONES.index(a) + 1, BONES.index(b) + 1, share

    def take(self, verts, tris, colours, cut=None):
        """Triangles of the source. `cut(bm, faces)` may split them before the vertices get their bones."""
        made = [self.bm.verts.new(v) for v in verts.tolist()]
        faces = []
        for tri, corner in zip(tris.tolist(), colours.tolist()):
            try:
                f = self.bm.faces.new([made[i] for i in tri])
            except ValueError:
                continue
            for loop, c in zip(f.loops, corner):
                loop[self.colour] = (*c, 1.0)
            faces.append(f)
        if cut:
            made = cut(self.bm, faces)
        return [v for v in made if v.is_valid and v.link_faces]

    def prop(self, part, place, bone):
        """Something she holds, all of it on one bone."""
        made = {}
        for v in part.bm.verts:
            made[v] = self.bm.verts.new(place @ v.co)
            self.hold(made[v], (bone, bone, 0.0))
        for f in part.bm.faces:
            new = self.bm.faces.new([made[v] for v in f.verts])
            hot = f in part.sign
            new.material_index = self.mat("charge_percent") if hot else self.mat("pawn_paint")
            for loop, old in zip(new.loops, f.loops):
                loop[self.colour] = (1.0, 1.0, 1.0, 1.0) if hot else (*[_srgb(c) for c in old[part.layer][:3]], 1.0)
        part.bm.free()


def _cut_joints(bm, faces):
    """Splits the long triangles of the sleeves across the elbow, where they have to bend."""
    for s in (1.0, -1.0):
        elbow, axis = mirror(ELBOW, s), (mirror(WRIST, s) - mirror(SHOULDER, s)).normalized()
        for off in (-0.24, -0.10, 0.02, 0.14, 0.27):
            sleeve = [f for f in faces if f.is_valid and all(
                v.co.x * s > np.interp(v.co.z, *_ARM_LINE) and v.co.z > 3.6 for v in f.verts)]
            geom = sleeve + list({e for f in sleeve for e in f.edges}) + list({v for f in sleeve for v in f.verts})
            cut = bmesh.ops.bisect_plane(bm, geom=geom, dist=0.004, plane_co=elbow + axis * off, plane_no=axis)
            faces = list(set(f for f in faces if f.is_valid) | {g for g in cut["geom"] if isinstance(g, bmesh.types.BMFace)})
    wide = [f for f in faces if f.is_valid and len(f.verts) > 3]
    split = bmesh.ops.triangulate(bm, faces=wide)
    faces = [f for f in faces if f.is_valid] + [f for f in split["faces"] if f.is_valid]
    return list({v for f in faces for v in f.verts})


def _stiffen_seals(out, verts):
    """A wax seal and its ribbon hang from one place of the hem as one piece, however the notes under it bend."""
    def red(v):
        if v.co.z > 3.0 or v.co.z < 1.0:
            return False
        r, g, b = (sum(loop[out.colour][k] for loop in v.link_loops) / len(v.link_loops) for k in range(3))
        return r > 0.38 and g < 0.55 * r and b < 0.6 * r

    left = {v for v in verts if red(v)}
    while left:
        seal, edge = [], [left.pop()]
        while edge:
            v = edge.pop()
            seal.append(v)
            near = {e.other_vert(v) for e in v.link_edges} & left
            left -= near
            edge += near
        middle = sum((v.co for v in seal), Vector()) / len(seal)
        weights = _hem(middle)
        for v in seal:
            out.hold(v, weights)


def mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


def build(m):
    """Fills the Model `m` of build_models.py, at the size she was drawn at."""
    out = _Mesh(m)
    paint = out.mat("pawn_paint")
    data = np.load(SOURCE)
    body = out.take(data["body_verts"], data["body_tris"], data["body_colours"] / 255.0, _cut_joints)
    for v in body:
        shade = [_linear(sum(loop[out.colour][k] for loop in v.link_loops) / len(v.link_loops)) for k in range(3)]
        out.hold(v, _body(v.co, shade))
    _stiffen_seals(out, body)
    head = out.take(data["head_verts"], data["head_tris"], data["head_colours"] / 255.0)
    for v in head:
        out.hold(v, _head(v.co))
    for f in m.bm.faces:
        f.material_index = paint
    out.prop(props.axe(), axe_rest(), "axe")
    out.prop(props.bouquet(), flowers_rest(), "flowers")
    m.sharp_angle = 32.0
    m.oriented = True  # petals and leaves are open: which way they face is not to be guessed
