"""Animates the hunting spider (spider() of build_models.py) and bakes it into a vertex animation texture.

Run through the model builder (from the project root):

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/build_models.py -- --only spider --out mods/core/models

Every part of the model (a rock, a limb, an eye) follows one bone rigidly, so the faceted chunks stay crisp.
Which part is which, and where the joints are, is read from the calls spider() makes, not copied from it.

The clips are posed procedurally: each moment says where the body is and where the feet stand, and the legs
are solved from that with two-bone IK (femur, tibia) plus the tarsus' own angle.

Clips (30 fps):
- idle: breathing abdomen, weight shifts, leg twitches, tapping feelers; loops.
- move: alternating tetrapod gait (L1 R2 L3 R4 against R1 L2 R3 L4), loops; the feet on the ground slide
  backwards at exactly MOVE_SPEED m/s (model units).
- appear: scrabbles out of the soil, legs first, hauls the body up and shakes it off; plays once, and its length
  is how long the spider takes to come into the world (src/shared/enemy_appear.gd).
- attack: rears up, lunges and bites at frame ATTACK_HIT (the "bite" socket), settles back; plays once.

Rig space is build_models.py's: the spider faces +Y, up is +Z, +X is its right (".R" bones).
"""
import math
import os

from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

import vat  # tools/blender/vat.py

HERE = os.path.dirname(os.path.abspath(__file__))
FPS = 30
UP = Vector((0.0, 0.0, 1.0))

# Gait, in frames. A foot is down for STANCE frames of the MOVE_FRAMES long cycle and travels STRIDE.
MOVE_FRAMES = 10
STANCE = 6
STRIDE = 0.52
MOVE_SPEED = STRIDE * FPS / STANCE  # m/s the planted feet slide backwards at
STEP_HEIGHT = 0.13
# Where each pair stands in every clip, from the model's rest foot (x outwards, y forwards): the front and hind
# legs stand wider than modelled, so that they clear the head and the abdomen.
STANCE_SHIFT = {1: (0.13, -0.04), 2: (0.03, 0.02), 3: (0.02, -0.01), 4: (0.15, 0.08)}
# Legs stepping together with L1 (the others are half a cycle behind), and a one-frame ripple along a side.
FIRST_GROUP = {("L", 1), ("R", 2), ("L", 3), ("R", 4)}
RIPPLE = {1: 0, 2: 1, 3: 0, 4: 1}

IDLE_FRAMES = 90
ATTACK_FRAMES = 26
ATTACK_HIT = 13  # the frame the fangs reach furthest
APPEAR_FRAMES = 28
APPEAR_DEPTH = 1.15  # how far under the ground the body starts, model units

BODY_PIVOT = Vector((0.0, 0.1, 0.3))
WAIST = Vector((0.0, -0.13, 0.35))


# ---------------------------------------------------------------- the model's parts

def read_parts():
    """Runs spider() again, noting the call behind every part it adds. Returns the parts and, for every
    vertex of the model, its position and part number."""
    path = os.path.join(HERE, "build_models.py")
    ns = {"__name__": "build_models_parts", "__file__": path}
    with open(path) as f:
        exec(compile(f.read(), path, "exec"), ns)
    model_class = ns["Model"]
    parts, calls, vertices = [], [], []
    tag = model_class._tag

    def new_tag(self, verts, mat):
        tag(self, verts, mat)
        vertices.extend((v.co.copy(), len(parts)) for v in verts)
        parts.append(calls[0] if calls else {"kind": "?", "mat": mat})

    def wrap(name, describe):
        fn = getattr(model_class, name)

        def inner(self, *args, **kwargs):
            calls.append(describe(*args, **kwargs))
            try:
                return fn(self, *args, **kwargs)
            finally:
                calls.pop()
        setattr(model_class, name, inner)

    model_class._tag = new_tag
    wrap("rock_between", lambda p0, p1, radius, mat="stone", **kw:
         {"kind": "rock_between", "p0": Vector(p0), "p1": Vector(p1), "r": radius, "mat": mat})
    wrap("limb", lambda p0, p1, r0, r1, mat="body", **kw:
         {"kind": "limb", "p0": Vector(p0), "p1": Vector(p1), "r0": r0, "r1": r1, "mat": mat})
    wrap("rock", lambda radii, loc, rot=(0, 0, 0), mat="stone", **kw:
         {"kind": "rock", "radii": radii, "loc": None if loc is None else Vector(loc), "mat": mat})
    wrap("blob", lambda radii, loc, rot=(0, 0, 0), mat="body", **kw:
         {"kind": "blob", "radii": radii, "loc": Vector(loc), "mat": mat})
    ns["spider"]().bm.free()
    return parts, vertices


def weights_of(obj, parts, vertices, legs):
    """The bone of every vertex of the assembled mesh: the bone of the part it came from."""
    tree = KDTree(len(vertices))
    for i, (co, _part) in enumerate(vertices):
        tree.insert(co, i)
    tree.balance()
    owner = [part_bone(p, legs) for p in parts]
    part_of = []
    for v in obj.data.vertices:
        _co, i, distance = tree.find(v.co)
        assert distance < 1e-4, "vertex %d of the mesh is in no part of spider()" % v.index
        part_of.append(vertices[i][1])
    # A face with vertices on two bones would stretch: parts must not share vertices.
    for poly in obj.data.polygons:
        assert len({part_of[i] for i in poly.vertices}) == 1, "a face spans two parts"
    return [owner[p] for p in part_of]


# ---------------------------------------------------------------- rig

def _side(x):
    return "R" if x > 0 else "L"


def read_legs(parts):
    """(side, number) -> {"hip", "knee", "ankle", "foot", "r_femur", "r_tibia"}, number 1 at the front."""
    between = [p for p in parts if p["kind"] == "rock_between"]
    femurs = [p for p in between if abs(p["r"] - 0.085) < 0.002]
    tibias = [p for p in between if abs(p["r"] - 0.068) < 0.002]
    tarsi = [p for p in parts if p["kind"] == "limb" and abs(p["r0"] - 0.048) < 0.002]
    assert len(femurs) == len(tibias) == len(tarsi) == 8, "spider() changed: check the leg radii"
    legs = {}
    for side in "LR":
        own = sorted((p for p in femurs if _side(p["p1"].x) == side), key=lambda p: -p["p1"].y)
        for n, femur in enumerate(own, 1):
            tibia = min(tibias, key=lambda p: (p["p0"] - femur["p1"]).length)
            tarsus = min(tarsi, key=lambda p: (p["p0"] - tibia["p1"]).length)
            legs[(side, n)] = {"hip": femur["p0"], "knee": femur["p1"], "ankle": tibia["p1"],
                               "foot": tarsus["p1"]}
    return legs


def read_pivots(parts):
    """Bone name -> the point it turns about, for the parts in front of the body; "fang_tip.L" and ".R"
    are the fangs' points."""
    palps = [p for p in parts if p["kind"] == "rock_between" and abs(p["r"] - 0.045) < 0.002]
    tips = [p for p in parts if p["kind"] == "limb" and abs(p["r0"] - 0.035) < 0.002]
    fangs = [p for p in parts if p["kind"] == "limb" and p["mat"] == "fang"]
    pivots = {}
    for side, s in (("L", -1), ("R", 1)):
        fang = next(p for p in fangs if _side(p["p0"].x) == side)
        pivots["chelicera." + side] = Vector((s * 0.07, 0.40, 0.35))
        pivots["fang." + side] = fang["p0"]
        pivots["fang_tip." + side] = fang["p1"]
        pivots["palp." + side] = next(p for p in palps if _side(p["p0"].x) == side)["p0"]
        pivots["palp_tip." + side] = next(p for p in tips if _side(p["p0"].x) == side)["p0"]
    return pivots


def part_bone(p, legs):
    """The bone a part of spider() belongs to."""
    kind, mat = p["kind"], p["mat"]
    if kind == "limb":
        if mat == "fang":
            return "fang." + _side(p["p0"].x)
        if p["r1"] == 0.0:
            return "abdomen"  # bristles
        if abs(p["r0"] - 0.035) < 0.002:
            return "palp_tip." + _side(p["p0"].x)
        side, n = min(legs, key=lambda k: (legs[k]["ankle"] - p["p0"]).length)
        return "tarsus%d.%s" % (n, side)
    if kind == "rock_between":
        if abs(p["r"] - 0.045) < 0.002:
            return "palp." + _side(p["p0"].x)
        side, n = min(legs, key=lambda k: (legs[k]["knee"] - (p["p0"] + p["p1"]) / 2).length
                      if abs(p["r"] - 0.085) > 0.002 else (legs[k]["hip"] - p["p0"]).length)
        return "%s%d.%s" % ("femur" if abs(p["r"] - 0.085) < 0.002 else "tibia", n, side)
    if kind == "blob":
        return "body"  # eyes
    assert kind == "rock", "unknown part %r" % p
    loc = p["loc"]
    if mat == "mark":  # joint knobs: on the segment below the joint
        for joint, bone in (("knee", "tibia"), ("ankle", "tarsus")):
            for (side, n), leg in legs.items():
                if (leg[joint] - loc).length < 0.01:
                    return "%s%d.%s" % (bone, n, side)
    if abs(loc.x) > 0.01 and loc.y > 0.4:
        return "chelicera." + _side(loc.x)
    if loc.y < -0.3:
        return "abdomen"
    return "body"


# ---------------------------------------------------------------- posing

def _rot(axis, angle):
    return Matrix.Rotation(angle, 4, axis)


def _about(pivot, m):
    t = Matrix.Translation(pivot)
    return t @ m @ t.inverted()


def _basis(axis, normal):
    x = axis.normalized()
    z = (normal - x * normal.dot(x)).normalized()
    return Matrix((x, z.cross(x), z)).transposed()


def _segment(a0, b0, n0, a1, b1, n1):
    """The rigid motion taking the segment a0-b0 (lying in the plane with normal n0) to a1-b1."""
    r = (_basis(b1 - a1, n1) @ _basis(b0 - a0, n0).transposed()).to_4x4()
    return Matrix.Translation(a1) @ r @ Matrix.Translation(-a0)


def _flat(v):
    return Vector((v.x, v.y, 0.0)).normalized()


def stance(legs, side, n):
    """Where this leg's foot stands when the spider is at ease."""
    out, forward = STANCE_SHIFT[n]
    return legs[(side, n)]["foot"] + Vector((out if side == "R" else -out, forward, 0.0))


class Pose:
    """One frame. Everything defaults to the model's rest pose, with the feet at their stance.

    body: (offset, pitch, roll, yaw): pitch > 0 lifts the front, roll > 0 lifts the right side,
    yaw > 0 turns the front to the left. Angles in radians.
    feet: (side, n) -> (position, curl): where the tarsus tip is and how far it swings up and outwards.
    abdomen: (pitch, yaw, scale): pitch > 0 lifts its rear.
    chelicera/fang/palp/palp_tip: side -> pitch, > 0 swings forwards and up.
    palp_yaw: side -> yaw, > 0 swings outwards."""

    def __init__(self, legs):
        self.body = (Vector((0, 0, 0)), 0.0, 0.0, 0.0)
        self.feet = {k: (stance(legs, *k), 0.0) for k in legs}
        self.abdomen = (0.0, 0.0, 1.0)
        self.chelicera = {"L": 0.0, "R": 0.0}
        self.fang = {"L": 0.0, "R": 0.0}
        self.palp = {"L": 0.0, "R": 0.0}
        self.palp_tip = {"L": 0.0, "R": 0.0}
        self.palp_yaw = {"L": 0.0, "R": 0.0}


def solve(pose, legs, pivots):
    """Bone name -> motion from the rest pose (mesh space), and the worst IK miss in metres."""
    offset, pitch, roll, yaw = pose.body
    body = Matrix.Translation(offset) @ _about(BODY_PIVOT, _rot("Z", yaw) @ _rot("X", pitch) @ _rot("Y", -roll))
    out = {"body": body}

    a_pitch, a_yaw, a_scale = pose.abdomen
    out["abdomen"] = body @ _about(WAIST, _rot("Z", a_yaw) @ _rot("X", -a_pitch) @ Matrix.Scale(a_scale, 4))

    for side, s in (("L", -1), ("R", 1)):
        chel = body @ _about(pivots["chelicera." + side], _rot("X", pose.chelicera[side]))
        out["chelicera." + side] = chel
        out["fang." + side] = chel @ _about(pivots["fang." + side], _rot("X", pose.fang[side]))
        palp = body @ _about(pivots["palp." + side],
                             _rot("Z", -s * pose.palp_yaw[side]) @ _rot("X", pose.palp[side]))
        out["palp." + side] = palp
        out["palp_tip." + side] = palp @ _about(pivots["palp_tip." + side], _rot("X", pose.palp_tip[side]))

    miss = 0.0
    for (side, n), leg in legs.items():
        hip0, knee0, ankle0, foot0 = leg["hip"], leg["knee"], leg["ankle"], leg["foot"]
        len1, len2 = (knee0 - hip0).length, (ankle0 - knee0).length
        d0 = _flat(foot0 - hip0)
        n0 = d0.cross(UP)
        # The tarsus in the leg's plane: (outwards, up) from the ankle to the tip.
        out0, up0 = (foot0 - ankle0).dot(d0), (foot0 - ankle0).z
        length3 = math.hypot(out0, up0)

        hip = body @ hip0
        foot, curl = pose.feet[(side, n)]
        d = _flat(foot - hip)
        normal = d.cross(UP)
        angle = math.atan2(up0, out0) + curl
        ankle = foot - (d * math.cos(angle) + UP * math.sin(angle)) * length3
        # A leg near its full length lays the tarsus flatter, which brings the ankle back towards the hip.
        stretch = (ankle - hip).length / (len1 + len2)
        angle += min(0.55, max(0.0, stretch - 0.88) * 4.0)
        ankle = foot - (d * math.cos(angle) + UP * math.sin(angle)) * length3

        span = ankle - hip
        dist = max(abs(len1 - len2) + 1e-4, min(len1 + len2 - 1e-4, span.length))
        miss = max(miss, abs(dist - span.length))
        u = span.normalized()
        ankle = hip + u * dist
        bend = (UP - u * u.z).normalized()
        a = (len1 * len1 - len2 * len2 + dist * dist) / (2 * dist)
        knee = hip + u * a + bend * math.sqrt(max(0.0, len1 * len1 - a * a))
        tip = ankle + (d * math.cos(angle) + UP * math.sin(angle)) * length3

        out["femur%d.%s" % (n, side)] = _segment(hip0, knee0, n0, hip, knee, normal)
        out["tibia%d.%s" % (n, side)] = _segment(knee0, ankle0, n0, knee, ankle, normal)
        out["tarsus%d.%s" % (n, side)] = _segment(ankle0, foot0, n0, ankle, tip, normal)

    return out, miss


# ---------------------------------------------------------------- clips

def _ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def _keys(t, keys):
    """Smoothly eased value at time t of [(time, value), ...]."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if t <= t1:
            return v0 + (v1 - v0) * _ss(t0, t1, t)
    return keys[-1][1]


def _bump(t, start, length, period=None):
    """0 -> 1 -> 0 over [start, start + length], 0 elsewhere."""
    u = (t - start) % period if period else t - start
    return math.sin(math.pi * u / length) ** 2 if 0.0 <= u <= length else 0.0


def move_pose(frame, legs):
    p = Pose(legs)
    cycle = 2 * math.pi * frame / MOVE_FRAMES
    swing_frames = MOVE_FRAMES - STANCE
    for (side, n), leg in legs.items():
        start = (0 if (side, n) in FIRST_GROUP else MOVE_FRAMES // 2) + RIPPLE[n]
        t = (frame - start) % MOVE_FRAMES
        foot = stance(legs, side, n)
        curl = 0.0
        if t <= STANCE:
            foot.y += STRIDE / 2 - STRIDE * t / STANCE
        else:
            u = (t - STANCE) / swing_frames
            # Hermite from the back to the front, leaving and landing with part of the ground's speed.
            m = -STRIDE * swing_frames / STANCE * 0.5
            h00, h10 = 2 * u ** 3 - 3 * u ** 2 + 1, u ** 3 - 2 * u ** 2 + u
            h01, h11 = -2 * u ** 3 + 3 * u ** 2, u ** 3 - u ** 2
            foot.y += h00 * -STRIDE / 2 + h10 * m + h01 * STRIDE / 2 + h11 * m
            lift = math.sin(math.pi * u)
            foot.z += STEP_HEIGHT * lift
            curl = 0.35 * lift
        p.feet[(side, n)] = (foot, curl)
    # The body rises between steps, twice a cycle; it rolls and wags once a cycle.
    p.body = (Vector((0.008 * math.sin(cycle), 0.0, -0.012 + 0.016 * math.cos(2 * cycle - 1.2))),
              math.radians(1.2) * math.sin(2 * cycle - 0.4),
              math.radians(2.0) * math.sin(cycle + 0.3),
              math.radians(2.2) * math.sin(cycle))
    # The abdomen follows late.
    p.abdomen = (math.radians(4.0 + 3.0 * math.sin(2 * cycle - 2.0)), math.radians(-3.0) * math.sin(cycle - 1.1), 1.0)
    for side, s in (("L", -1), ("R", 1)):
        p.palp[side] = 0.22 * math.sin(2 * cycle + (0 if s < 0 else math.pi))
        p.palp_tip[side] = 0.18 * math.sin(2 * cycle + (0 if s < 0 else math.pi) - 1.0)
        p.chelicera[side] = 0.06 * math.sin(2 * cycle - 0.8)
    return p


# Idle twitches: leg, start frame, length, lift, step (x outwards, y forwards).
TWITCHES = (
    (("L", 1), 6, 16, 0.12, 0.02, 0.07),
    (("R", 3), 26, 10, 0.07, 0.04, -0.03),
    (("R", 1), 41, 7, 0.09, 0.00, 0.03),
    (("R", 1), 49, 7, 0.06, 0.00, 0.02),
    (("L", 4), 58, 12, 0.08, -0.03, -0.04),
    (("L", 2), 74, 9, 0.06, 0.03, 0.03),
)


def idle_pose(frame, legs):
    p = Pose(legs)
    w = 2 * math.pi * frame / IDLE_FRAMES
    for leg_id, start, length, lift, out, fwd in TWITCHES:
        b = _bump(frame, start, length, IDLE_FRAMES)
        foot, curl = p.feet[leg_id]
        s = -1 if leg_id[0] == "L" else 1
        p.feet[leg_id] = (foot + Vector((s * out * b, fwd * b, lift * b)), curl + 0.4 * b)
    p.body = (Vector((0.022 * math.sin(w), 0.012 * math.sin(2 * w + 1.0), -0.01 + 0.012 * math.sin(3 * w))),
              math.radians(1.6) * math.sin(2 * w),
              math.radians(2.2) * math.sin(w + 0.6),
              math.radians(2.0) * math.sin(w - 0.9))
    breath = math.sin(3 * w)
    p.abdomen = (math.radians(2.0 + 2.5 * math.sin(3 * w - 0.9)), math.radians(1.5) * math.sin(w - 1.6),
                 1.0 + 0.035 * breath)
    # Feelers tap the ground, taking turns, in quick double knocks.
    for side, taps in (("L", (10, 17, 52, 59, 66)), ("R", (31, 38, 78))):
        down = sum(_bump(frame, t, 7, IDLE_FRAMES) for t in taps)
        lift = sum(_bump(frame, t - 4, 5, IDLE_FRAMES) for t in taps)
        p.palp[side] = -0.55 * down + 0.2 * lift + 0.05 * math.sin(3 * w)
        p.palp_tip[side] = -0.3 * down + 0.35 * lift
        p.palp_yaw[side] = 0.12 * math.sin(2 * w + (0 if side == "L" else 2.0))
        p.chelicera[side] = 0.14 * _bump(frame, 44, 12, IDLE_FRAMES) + 0.03 * math.sin(3 * w)
        p.fang[side] = 0.35 * _bump(frame, 46 if side == "L" else 49, 9, IDLE_FRAMES)
    return p


def attack_pose(frame, legs):
    p = Pose(legs)
    t = float(frame)
    hit = ATTACK_HIT
    end = ATTACK_FRAMES - 1
    # Rear back and up (0..8), hang for a moment (..10), lunge (..13), bite (..16), settle.
    forward = _keys(t, [(0, 0.0), (7, -0.1), (10, -0.12), (hit, 0.27), (16, 0.24), (end, 0.0)])
    height = _keys(t, [(0, 0.0), (7, 0.11), (10, 0.12), (hit, -0.01), (16, -0.02), (end, 0.0)])
    pitch = _keys(t, [(0, 0.0), (8, 29), (10, 31), (hit, -9), (16, -7), (21, 2), (end, 0.0)])
    p.body = (Vector((0.0, forward, height)), math.radians(pitch), 0.0, 0.0)
    p.abdomen = (math.radians(_keys(t, [(0, 0.0), (7, 32), (10, 34), (hit, 2), (17, -1), (22, 4), (end, 0.0)])), 0.0, 1.0)
    for side, s in (("L", -1), ("R", 1)):
        p.chelicera[side] = _keys(t, [(0, 0.0), (8, 0.75), (10, 0.85), (hit, 0.45), (15, 0.1), (20, 0.0)])
        p.fang[side] = _keys(t, [(0, 0.0), (8, 0.95), (11, 1.1), (hit, 0.2), (15, -0.35), (21, 0.0)])
        p.palp[side] = _keys(t, [(0, 0.0), (8, 0.3), (10, 0.35), (hit, 0.1), (18, -0.15), (end, 0.0)])
        p.palp_yaw[side] = _keys(t, [(0, 0.0), (8, 0.1), (hit, 0.0), (end, 0.0)])
        p.palp_tip[side] = _keys(t, [(0, 0.0), (9, 0.3), (hit, -0.1), (end, 0.0)])

        # Front legs: up and wide, then slammed down ahead around the prey; stepped back at the end.
        front = stance(legs, side, 1)
        raised = Vector((s * 0.76, 0.68, 1.1))
        slam = front + Vector((s * -0.02, 0.22, 0.0))
        if t <= 10:
            k = _ss(0, 8, t)
            foot = front.lerp(raised, k) + Vector((s * 0.03, -0.03, 0.05)) * _ss(8, 10, t)
            curl = 1.25 * k
        elif t <= hit:
            k = ((t - 10) / (hit - 10)) ** 1.5
            foot = (raised + Vector((s * 0.03, -0.03, 0.05))).lerp(slam, k)
            curl = 1.25 * (1 - k)
        else:
            k = _ss(17, end, t)
            foot = slam.lerp(front, k)
            foot.z += 0.13 * math.sin(math.pi * k)
            curl = 0.4 * math.sin(math.pi * k)
        p.feet[(side, 1)] = (foot, curl)

        # Second pair: a small step forward to brace, and back.
        second = stance(legs, side, 2)
        go, back = _ss(8, hit, t), _ss(18, end, t)
        foot = second + Vector((0.0, 0.14 * (go - back), 0.0))
        foot.z += 0.1 * (math.sin(math.pi * go) + math.sin(math.pi * back))
        p.feet[(side, 2)] = (foot, 0.0)
    return p


def appear_pose(frame, legs):
    """Out of the soil: the legs break through first, pair after pair, and claw for the ground round the hole; the
    body is hauled up after them, shakes itself and settles into idle's first frame. Below z = 0 is under ground."""
    k = frame / (APPEAR_FRAMES - 1)
    p = idle_pose(0, legs)
    rest = idle_pose(0, legs)
    offset, pitch, roll, yaw = rest.body
    rise = _keys(k, [(0.0, -APPEAR_DEPTH), (0.24, -1.0), (0.42, -0.62), (0.52, -0.66), (0.72, 0.09), (0.84, -0.04), (1.0, 0.0)])
    # Nose first out of the hole, then level.
    nose = math.radians(_keys(k, [(0.0, 8.0), (0.4, 26.0), (0.6, 21.0), (0.75, -7.0), (0.88, 3.0), (1.0, 0.0)]))
    # Shaking the soil off: a fast wag that dies down.
    shake = _ss(0.66, 0.73, k) * (1.0 - _ss(0.82, 0.98, k))
    wag = math.sin(2 * math.pi * frame / 4.2)
    heave = math.sin(2 * math.pi * frame / 7.0) * _ss(0.2, 0.35, k) * (1.0 - _ss(0.6, 0.72, k))
    p.body = (offset + Vector((0.035 * heave, 0.0, rise)), pitch + nose,
              roll + math.radians(11.0 * heave + 15.0 * shake * wag), yaw + math.radians(5.0 * shake * wag))
    a_pitch, a_yaw, a_scale = rest.abdomen
    p.abdomen = (a_pitch + math.radians(_keys(k, [(0.0, -20.0), (0.55, -14.0), (0.75, 24.0), (0.9, -4.0), (1.0, 0.0)])),
                 a_yaw - math.radians(14.0 * shake * math.sin(2 * math.pi * frame / 4.2 - 1.1)), a_scale)

    for (side, n), leg in legs.items():
        s = 1.0 if side == "R" else -1.0
        ground, curl = rest.feet[(side, n)]
        # Front legs first, the hind ones last; the two sides not quite together.
        start = 0.02 + 0.085 * (n - 1) + (0.04 if side == ("L" if n % 2 else "R") else 0.0)
        buried = Vector((ground.x * 0.3, ground.y * 0.3, -1.1))
        reach = Vector((ground.x * 0.62, ground.y * 0.62, 0.62 - 0.05 * n))
        bite = Vector((ground.x * 1.06, ground.y * 1.06, ground.z))
        up = _ss(start, start + 0.14, k)
        down = _ss(start + 0.14, start + 0.27, k)
        foot = buried.lerp(reach, up).lerp(bite, down)
        # A clawing tremble while the body is still in the hole.
        foot.z += 0.07 * abs(math.sin(2 * math.pi * frame / 6.0 + n * 1.7 + s)) * down * (1.0 - _ss(0.5, 0.65, k))
        # The last steps: from where it clawed in, to its stance.
        step = _ss(0.74 + 0.02 * n, 0.9 + 0.02 * n, k)
        foot = foot.lerp(ground, step)
        foot.z += 0.09 * math.sin(math.pi * step)
        p.feet[(side, n)] = (foot, curl + 0.9 * up * (1.0 - down))

    for side, s in (("L", -1), ("R", 1)):
        flex = _ss(0.6, 0.72, k) * (1.0 - _ss(0.82, 1.0, k))
        p.chelicera[side] = rest.chelicera[side] + 0.6 * flex
        p.fang[side] = rest.fang[side] + 0.85 * flex
        p.palp[side] = rest.palp[side] + 0.3 * shake * math.sin(2 * math.pi * frame / 4.2 + s)
    return p


# ---------------------------------------------------------------- baking


def clips(obj):
    """Rigs the mesh and returns (the clips to bake, the sockets, the legs)."""
    parts, vertices = read_parts()
    legs = read_legs(parts)
    pivots = read_pivots(parts)
    armature = vat.rig(obj, weights_of(obj, parts, vertices, legs))
    motions = {}

    # reach: false for a clip in which a leg may be out of reach for a moment (under the ground).
    def pose(fn, loop_frames=None, reach=True):
        def at(t):
            frame = t * FPS
            if loop_frames:
                frame %= loop_frames
            solved, miss = solve(fn(frame, legs), legs, pivots)
            assert not reach or miss < 0.004, "%s at %.2f s: a leg cannot reach (%.3f m)" % (fn.__name__, t, miss)
            motions.clear()
            motions.update(solved)
            for name, motion in solved.items():
                vat.set_bone(armature, name, motion)
        return at

    def bite():  # between the fang tips
        tips = [motions["fang." + side] @ pivots["fang_tip." + side] for side in "LR"]
        return (tips[0] + tips[1]) / 2

    return ([
        vat.Clip("idle", IDLE_FRAMES / FPS, pose(idle_pose, IDLE_FRAMES)),
        vat.Clip("move", MOVE_FRAMES / FPS, pose(move_pose, MOVE_FRAMES), speed=round(MOVE_SPEED, 3)),
        vat.Clip("attack", (ATTACK_FRAMES - 1) / FPS, pose(attack_pose), loop=False),
        vat.Clip("appear", (APPEAR_FRAMES - 1) / FPS, pose(appear_pose, reach=False), loop=False),
    ], [vat.Socket("bite", "attack", ATTACK_HIT / FPS, bite)], legs)


def animate(obj, out_dir):
    """obj: the assembled static mesh in its rest pose (see build_models.export)."""
    baked, sockets, _legs = clips(obj)
    vat.bake_vat(obj, baked, out_dir, sockets=sockets)
