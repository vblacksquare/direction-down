"""The mage's animations, named after the states of AnimStates. She floats: no clip has steps in it.

author(skeleton) puts one NLA track per clip on the armature; ruda.py exports them. A pose is a dictionary:

- bone -> degrees round the armature's axes, from the rest pose: +X swings what hangs down to the front and leans the
  torso back, -X leans it forward and bends a knee, -Y takes the right arm away from the body, +Z turns her to her left.
  pair() mirrors a pose of the right side to the left;
- "reach.R", "reach.L": where a wrist is, made by hand(): the arm finds its own way there (reach());
- "root": metres. "lies": how much of a floor there is under her cloak, 0 or 1, and which way it spreads on it: degrees
  from her right (0) to her back (90).

The game does the rest while it plays them: how far she leans into her flight (src/client/flight_lean.gd), what going,
stopping and turning do to her body (src/client/sway_layer.gd, with the poses of drift_poses() below, a clip each), the
cloak's swing (CharacterDef.swings; the clips only say how it hangs and flutters), and `cast`, `call` and `channel` are
laid over whatever the legs are doing (src/client/clip_layer.gd).

She hangs as in water and strikes with all of herself: no pose is the same on both sides, ways between poses are quick
and the poses are held, and nothing starts or stops on the same frame as its neighbour.
"""

import math

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

FPS = 30

# What part of a wave's period passes before it gets from the hips to a part of her: nothing moves all at once.
LAG = {"hips": 0.0, "spine": 0.03, "chest": 0.06, "neck": 0.10, "head": 0.13, "shoulder": 0.08, "upper_arm": 0.10, "forearm": 0.17,
       "hand": 0.24, "fingers": 0.30, "thigh": 0.05, "shin": 0.14, "foot": 0.22}
# Seconds a part is ahead of the hand in a blow: the hips and the torso start it, the fingers end it.
LEAD = {"root": 0.03, "hips": 0.045, "spine": 0.04, "chest": 0.03, "shoulder": 0.02, "upper_arm": 0.012, "thigh": 0.03, "shin": 0.015,
        "neck": 0.01, "fingers": -0.012, "fingertips": -0.02, "thumb": -0.012, "foot": -0.02}

TORSO = ("hips", "spine", "chest")
CHAINS = ("cloak_in", "cloak_out")
JOINTS = {}  # bone -> where its joint is at rest; author() fills it


# ---------------------------------------------------------------- how a pose is put together

def quat(turn):
    return turn if isinstance(turn, Quaternion) else Euler([math.radians(a) for a in turn]).to_quaternion()


def pair(bone, x=0.0, y=0.0, z=0.0):
    return {bone + ".R": (x, y, z), bone + ".L": (x, -y, -z)}


def fingers(side, curl, thumb=0.0):
    """curl: degrees they close; below 0 they are spread back."""
    m = 1 if side == ".R" else -1
    return {"fingers" + side: (0, m * curl, 0), "fingertips" + side: (0, m * curl * 1.2, 0), "thumb" + side: (thumb, 0, 0)}


def twist(turn, bend=0.0, tilt=0.0):
    """The torso turned to her left, bent back and tilted to her right, spread over the spine; the face stays ahead."""
    return {"hips": (0.15 * bend, 0.2 * tilt, 0.15 * turn), "spine": (0.3 * bend, 0.3 * tilt, 0.27 * turn),
            "chest": (0.55 * bend, 0.5 * tilt, 0.58 * turn), "neck": (-0.2 * bend, -0.3 * tilt, -0.28 * turn),
            "head": (-0.45 * bend, -0.5 * tilt, -0.62 * turn)}


def hand(side, wrist, elbow, point, palm, curl=0.0, thumb=0.0, held=False):
    """The wrist is there (metres: to her right, ahead, up), the elbow is out towards `elbow`, the fingers point along
    `point`, the palm faces `palm`. held: all of it is carried by the chest, as given for her standing straight."""
    return {"reach" + side: (Vector(wrist), Vector(elbow), Vector(point), Vector(palm), held), **fingers(side, curl, thumb)}


def both(wrist, elbow, point, palm, curl=0.0, thumb=0.0, held=False):
    out = hand(".R", wrist, elbow, point, palm, curl, thumb, held)
    return {**out, **hand(".L", *((-v[0], v[1], v[2]) for v in (wrist, elbow, point, palm)), curl, thumb, held)}


def chain(shape, bones):
    """Where the joint of the last of `bones` is, a line of them from the hips on, and how those before it turn it."""
    turn, at = Quaternion(), JOINTS[bones[0]].copy()
    for below, bone in zip(bones, bones[1:]):
        turn = turn @ quat(shape.get(below, (0, 0, 0)))
        at = at + turn @ (JOINTS[bone] - JOINTS[below])
    return at, turn


def frame(along, side):
    """Three axes: along, what is left of side across it, and the third."""
    a = along.normalized()
    b = (side - a * side.dot(a)).normalized()
    return Matrix((a, b, a.cross(b))).transposed()


def turn_between(along, side, to_along, to_side):
    return (frame(to_along, to_side) @ frame(along, side).transposed()).to_quaternion()


def reach(shape, side, wrist, elbow, point, palm, held):
    """Bends an arm so that its wrist gets there: turns of the upper arm, the forearm and the hand."""
    m = 1 if side == ".R" else -1
    upper, fore, palmed = "upper_arm" + side, "forearm" + side, "hand" + side
    if held:
        at, below = chain(shape, TORSO)
        turn = below @ quat(shape.get("chest", (0, 0, 0)))
        wrist = at + turn @ (wrist - JOINTS["chest"])
        elbow, point, palm = turn @ elbow, turn @ point, turn @ palm
    start, carried = chain(shape, TORSO + ("shoulder" + side, upper))
    a_rest, b_rest = JOINTS[fore] - JOINTS[upper], JOINTS[palmed] - JOINTS[fore]
    a, b = a_rest.length, b_rest.length
    way = wrist - start
    d = min(max(way.length, abs(a - b) + 0.02), (a + b) * 0.997)
    ahead = way.normalized()
    along = (a * a + d * d - b * b) / (2 * d)
    out = (elbow - ahead * elbow.dot(ahead)).normalized() * math.sqrt(max(a * a - along * along, 0.0))
    first = ahead * along + out
    second = ahead * d - first
    hinge, hinge_rest = first.cross(second), Vector((1, 0, 0))
    whole_upper = turn_between(a_rest, hinge_rest, first, hinge)
    whole_fore = turn_between(b_rest, hinge_rest, second, hinge)
    whole_hand = turn_between(JOINTS["fingers" + side] - JOINTS[palmed], Vector((-m, 0, 0)), point, palm)
    # Most of the hand's turn round the arm is made by the forearm, as in anyone.
    bend, axis = whole_fore.inverted() @ whole_hand, b_rest.normalized()
    if bend.w < 0:
        bend.negate()
    roll = Quaternion((bend.w, *(axis * Vector((bend.x, bend.y, bend.z)).dot(axis)))).normalized()
    share = Quaternion().slerp(roll, 0.7)
    return {upper: carried.inverted() @ whole_upper, fore: whole_upper.inverted() @ whole_fore @ share, palmed: share.inverted() @ bend}


def solved(shape):
    """The pose in turns only: angles as quaternions, arms where they reach."""
    out = dict(shape)
    for side in (".R", ".L"):
        if "reach" + side in out:
            out.update(reach(shape, side, *out.pop("reach" + side)))
    return {k: v if k in ("root", "lies") else quat(v) for k, v in out.items()}


# ---------------------------------------------------------------- the cloak

# How far off the line of the model's own back the top of a half stands, degrees; less than nothing: in towards her.
# Never nought: a bone that rests in a clip loses its track on import, and keeps what the clip before left in it.
TUCK = -1.5


def cloak(t, period, back, flutter=4.0, spread=2.0, beats=1):
    """Each half hangs on two chains, `back` degrees away from her legs; a wave runs down it `beats` times in a period."""
    out = {}
    for side, m in ((".R", 1), (".L", -1)):
        for name, late in zip(CHAINS, (0.0, 0.12)):
            for k in range(4):
                at = 0.17 * k + late + (0.09 if m < 0 else 0.0)
                w = math.sin(2 * math.pi * (beats * t / period - at)) + 0.35 * math.sin(2 * math.pi * (2 * beats * t / period - 1.7 * at))
                # The top of a half is pinned to her back, under her arms: what swings and streams begins below it.
                bend = TUCK if k == 0 else back * (0.75 if k == 1 else 0.13) + flutter * w * (0.25 + 0.3 * k)
                aside = spread * (0.6 if k == 1 else 0.15) + flutter * 0.35 * w if k else 0.0
                out["%s_%d%s" % (name, k, side)] = (-bend, -m * aside, 0)
    return out


# How far over the ground its bones lie, metres: the cloth is folded round them.
FOLDS = 0.07
# How far apart the chains spread on the ground, degrees.
FAN = {"cloak_in.L": 9, "cloak_out.L": 23, "cloak_in.R": -10, "cloak_out.R": -22}


def drape(shape, height):
    """Lets the cloak lie on the ground where it reaches it. height: the root's."""
    chest_at, below = chain(shape, TORSO)
    chest = below @ shape["chest"]
    lies, heading = shape.get("lies", (0.0, 90.0))
    for side in (".R", ".L"):
        for name in CHAINS:
            bones = ["%s_%d%s" % (name, k, side) for k in range(4)]
            if lies <= 0:
                continue
            angle, carried = math.radians(heading + FAN[name + side]), chest
            at = chest_at + chest @ (JOINTS[bones[0]] - JOINTS["chest"])
            z = at.z + height
            for k, bone in enumerate(bones):
                rest = JOINTS[bone + ">"] - JOINTS[bone]
                drop = min(max((z - FOLDS) / rest.length, 0.0), 0.98)
                bent = angle + math.radians((0, 5, -4, 9)[k])
                level = math.sqrt(1 - drop * drop)
                way = Vector((math.cos(bent) * level, -math.sin(bent) * level, -drop))
                whole = turn_between(rest, Vector((0, -1, 0)), way, Vector((0, 0, 1)))
                shape[bone] = shape[bone].slerp(carried.inverted() @ whole, lies)
                carried, z = whole, z - drop * rest.length


# ---------------------------------------------------------------- the words poses are written in

def body(root=(0, 0, 0), hips=(0, 0, 0), spine=(0, 0, 0), chest=(0, 0, 0), neck=(0, 0, 0), head=(0, 0, 0), shoulders=(0, 0, 0)):
    """The torso from the pelvis to the face, each on the one before."""
    return {"root": root, "hips": hips, "spine": spine, "chest": chest, "neck": neck, "head": head, **pair("shoulder", *shoulders)}


def legs(right, left, splay=(0, 0)):
    """Each leg: thigh forward, knee bent, toes down, degrees. splay: how far each knee goes out."""
    (rt, rk, rf), (lt, lk, lf) = right, left
    return {"thigh.R": (rt, -splay[0], 0), "shin.R": (-rk, 0, 0), "foot.R": (-rf, 0, 0),
            "thigh.L": (lt, splay[1], 0), "shin.L": (-lk, 0, 0), "foot.L": (-lf, 0, 0)}


def arm(side, wrist, elbow, point, palm, curl=0.0, tips=None, thumb=-10.0, held=True):
    """A hand as for hand(), carried by the chest; tips: how far the ends of the fingers close, if not as the rest."""
    out = hand(side, wrist, elbow, point, palm, curl, thumb, held)
    if tips is not None:
        out["fingertips" + side] = (0, (1 if side == ".R" else -1) * tips, 0)
    return out


def aloft(side, wrist, elbow, point, palm, curl=0.0, tips=None, thumb=-10.0):
    """The same, the wrist given in the air round her: where it is does not go with the arch of the chest."""
    return arm(side, wrist, elbow, point, palm, curl, tips, thumb, False)


def mirrored(pose):
    """The same pose made to the other side."""
    def flipped(name):
        return name[:-1] + {"R": "L", "L": "R"}[name[-1]] if name.endswith((".R", ".L")) else name

    out = {}
    for key, value in pose.items():
        if key.startswith("reach"):
            out[flipped(key)] = (*(Vector((-v.x, v.y, v.z)) for v in value[:4]), value[4])
        elif key == "root":
            out[key] = (-value[0], value[1], value[2])
        elif key == "lies":
            out[key] = (value[0], 180 - value[1])
        else:
            out[flipped(key)] = (value[0], -value[1], -value[2])
    return out


def hung(pose, t=0.0, period=1.0, back=9.0, flutter=0.0, **more):
    """A pose with its cloak."""
    return {**pose, **cloak(t, period, back, flutter, **more)}


# ---------------------------------------------------------------- moving holds

# Seconds a part is behind the hips in the slow ways between two poses; the left side is behind the right again, so that
# nothing starts or stops on the same frame as its neighbour.
LOOP_LAG = {"root": 0.0, "hips": 0.0, "spine": 0.07, "chest": 0.14, "shoulder": 0.17, "neck": 0.23, "head": 0.33,
            "upper_arm": 0.27, "forearm": 0.43, "hand": 0.60, "thumb": 0.62, "fingers": 0.79, "fingertips": 0.98,
            "thigh": 0.11, "shin": 0.31, "foot": 0.52}
LEFT_LAG = 0.19


def loop(period, keys, quick=1.0):
    """Poses held, changed and held again for ever: keys = (seconds, pose), the first at 0; after `period` it is the first
    again. A hold is two keys that differ a little, a change two that are close in time. quick: how much of LOOP_LAG."""
    times = [at for at, _ in keys]
    ready = []

    def pose(t):
        if not ready:
            ready.extend(solved(shape) for _, shape in keys)
        out = {}
        for bone in set().union(*ready):
            name = bone.split(".")[0]
            late = quick * (LOOP_LAG.get(name, 0.0) + (LEFT_LAG if bone.endswith(".L") else 0.0))
            at = (t - late) % period
            around = [times[-2] - period, times[-1] - period] + times + [times[0] + period, times[1] + period]
            rows = [ready[-2], ready[-1]] + ready + [ready[0], ready[1]]
            rows = [r.get(bone, Quaternion()) for r in rows]
            if bone in ("root", "lies"):
                out[bone] = tuple(glide_through(around, [r[c] for r in rows], at) for c in range(len(rows[0])))
                continue
            rows = [r.copy() for r in rows]
            for before, row in zip(rows, rows[1:]):
                if before.dot(row) < 0:
                    row.negate()
            out[bone] = Quaternion([glide_through(around, [r[c] for r in rows], at) for c in range(4)]).normalized()
        return out
    return pose


def alive(pose, period, breaths=3, size=1.0, **cloth):
    """Breath and small life over a pose: each part by its own count of swings in the period, so that no two keep step."""
    def out(t):
        now = pose(t)
        for bone, beats, late, turn in (("chest", breaths, 0.0, (1.6, 0.0, 0.0)), ("spine", breaths, 0.08, (0.6, 0.3, 0.0)),
                                        ("neck", breaths, 0.2, (-0.8, 0.0, 0.0)), ("shoulder.R", breaths, 0.1, (0.0, -1.5, 0.0)),
                                        ("shoulder.L", breaths, 0.16, (0.0, 1.5, 0.0)), ("hand.R", breaths + 2, 0.3, (2.5, 2.0, 0.0)),
                                        ("hand.L", breaths + 1, 0.55, (2.0, -2.5, 0.0)), ("foot.R", breaths + 1, 0.2, (2.0, 0.0, 0.0)),
                                        ("foot.L", breaths + 2, 0.7, (2.5, 0.0, 0.0)), ("head", 2, 0.4, (0.7, 0.5, 0.8))):
            wave_now = math.sin(2 * math.pi * (beats * t / period - late))
            now[bone] = now.get(bone, Quaternion()) @ quat([size * k * wave_now for k in turn])
        root = now.get("root", (0.0, 0.0, 0.0))
        now["root"] = (root[0], root[1], root[2] + 0.012 * size * math.sin(2 * math.pi * breaths * t / period))
        if cloth:
            now.update({k: quat(v) for k, v in cloak(t, period / breaths, **cloth).items()})
        return now
    return out


# ---------------------------------------------------------------- hung in water

def water():
    """How she hangs when nothing moves her: the right shoulder high against the left hip, the face turned off the pelvis,
    one knee drawn up and the other leg a long line behind; neither hand where the other is."""
    return {**body((0.03, 0.02, 0.07), (-14, 10, -14), (2, -8, 5), (22, -12, 11), (-8, 3, 8), (-12, 12, 22)),
            **legs((56, 102, 22), (-10, 10, 32), (-2, 4)),
            **arm(".R", (0.42, -0.02, 0.96), (0.6, -1, 0.1), (0.45, 0.45, -0.77), (-0.15, 0.75, 0.65), -14, 30),
            **arm(".L", (-0.40, 0.18, 1.35), (-0.5, -0.5, -0.75), (-0.45, 0.35, 0.82), (0.35, 0.93, -0.1), 6, 46)}


def hover_keys():
    """Eleven seconds: the face goes over to the other side, the fingers of the high hand open one after another, the drawn
    knee changes sides, the hips take the weight anew, and it all comes back."""
    a = water()
    a_on = {**a, "root": (0.04, 0.02, 0.085), "head": (-14, 13, 27),
            **arm(".R", (0.44, -0.04, 0.93), (0.6, -1, 0.1), (0.5, 0.4, -0.77), (-0.15, 0.75, 0.65), -18, 24)}
    # The head turns, the high hand sinks a little and opens: thumb, fingers, their ends.
    looks = {**a, **body((0.02, 0.01, 0.06), (-12, 8, -10), (3, -5, 2), (19, -8, 3), (-6, -4, -12), (-8, -9, -30)),
             **arm(".L", (-0.47, 0.20, 1.27), (-0.5, -0.5, -0.75), (-0.75, 0.5, 0.45), (0.2, 0.55, 0.8), -22, -6, -26),
             **arm(".R", (0.38, 0.03, 0.99), (0.6, -1, 0.1), (0.35, 0.55, -0.77), (-0.3, 0.8, 0.5), 4, 36)}
    looks_on = {**looks, "root": (0.0, 0.01, 0.045), "head": (-5, -11, -34), "neck": (-5, -5, -14),
                **arm(".L", (-0.49, 0.18, 1.24), (-0.5, -0.5, -0.75), (-0.82, 0.45, 0.35), (0.2, 0.45, 0.85), -26, -10, -28)}
    # The other knee comes up, the long leg is the right one now, the arms trade heights.
    turned_over = {**body((-0.02, 0.02, 0.09), (-12, -9, 11), (2, 7, -4), (20, 11, -9), (-8, -2, -7), (-10, -10, -18)),
                   **legs((-12, 14, 34), (50, 94, 24), (2, -4)),
                   **arm(".R", (0.45, 0.14, 1.24), (0.5, -0.5, -0.75), (0.55, 0.35, 0.75), (-0.4, 0.85, 0.3), -8, 40),
                   **arm(".L", (-0.43, 0.02, 1.02), (-0.6, -1, 0.1), (-0.4, 0.35, -0.85), (0.2, 0.8, 0.55), -16, 22)}
    turned_on = {**turned_over, "root": (-0.035, 0.02, 0.075), "head": (-13, -13, -24),
                 **arm(".R", (0.43, 0.16, 1.30), (0.5, -0.5, -0.75), (0.4, 0.3, 0.87), (-0.55, 0.8, 0.2), 10, 52)}
    # The weight goes over: the hips swing out, the head bows.
    weight = {**turned_over, **body((-0.06, 0.0, 0.055), (-9, -16, 6), (3, 10, -2), (17, 14, -4), (-12, -4, -2), (-17, -6, 4)),
              **legs((-8, 30, 40), (40, 80, 28), (4, -2)),
              **arm(".R", (0.52, -0.02, 1.12), (0.5, -1, 0), (0.8, 0.3, -0.5), (0.1, 0.6, 0.8), -20, 12),
              **arm(".L", (-0.36, 0.12, 1.00), (-0.7, -0.8, 0.1), (-0.15, 0.5, -0.85), (0.5, 0.75, 0.4), 8, 40)}
    weight_on = {**weight, "root": (-0.05, 0.0, 0.07), "head": (-14, -4, 9),
                 **arm(".L", (-0.38, 0.15, 1.04), (-0.7, -0.8, 0.1), (-0.25, 0.6, -0.75), (0.45, 0.8, 0.35), -12, 6)}
    return [(0.0, a), (2.0, a_on), (2.7, looks), (4.4, looks_on), (5.2, turned_over), (7.2, turned_on), (8.0, weight),
            (9.9, weight_on)]


def queen():
    """On the ground and at ease: upright, the legs closed to a point, one hand holding court at her breast, the other low."""
    return {**body((0.0, 0.0, 0.08), (-2, 4, -5), (3, -3, 2), (6, -4, 3), (2, 2, 5), (8, 7, 17), (0, -3, -4)),
            **legs((13, 24, 40), (-2, 4, 40), (2, 2)),
            **arm(".R", (0.36, 0.25, 1.33), (0.45, -0.3, -0.85), (-0.05, 0.3, 0.95), (-0.8, 0.55, 0.2), -4, 48),
            **arm(".L", (-0.31, 0.10, 1.02), (-0.7, -0.8, 0), (-0.3, 0.35, -0.88), (0.0, 0.85, 0.5), -18, 8)}


def queen_keys():
    """Nine seconds of calm: the raised hand turns over and closes, the fingers come open one by one, the face goes to the
    other side, the weight from one hip to the other."""
    a = queen()
    a_on = {**a, "head": (9, 8, 20), **arm(".R", (0.37, 0.26, 1.35), (0.45, -0.3, -0.85), (-0.1, 0.25, 0.96), (-0.6, 0.75, 0.2), -10, 40)}
    fist = {**a, "head": (2, 5, 14), **arm(".R", (0.30, 0.30, 1.31), (0.55, -0.3, -0.8), (-0.25, 0.55, 0.8), (-0.3, -0.2, 0.93), 46, 62, 14)}
    open_again = {**fist, **arm(".R", (0.34, 0.30, 1.34), (0.55, -0.3, -0.8), (-0.05, 0.6, 0.8), (-0.2, -0.3, 0.93), -16, -12, -24)}
    away = {**a, **body((-0.01, 0.0, 0.075), (-2, -5, 4), (3, 3, -2), (6, 4, -3), (1, -2, -6), (6, -7, -20), (0, -2, -3)),
            **arm(".R", (0.34, 0.26, 1.27), (0.55, -0.4, -0.75), (0.05, 0.55, 0.83), (-0.5, 0.5, 0.7), 6, 30),
            **arm(".L", (-0.34, 0.16, 1.08), (-0.6, -0.8, -0.2), (-0.4, 0.45, -0.8), (0.0, 0.5, 0.85), -20, -4),
            **legs((4, 10, 40), (10, 20, 40), (2, 2))}
    away_on = {**away, "head": (4, -9, -24), "root": (-0.015, 0.0, 0.09)}
    return [(0.0, a), (1.9, a_on), (2.5, fist), (3.6, {**fist, "head": (0, 4, 10)}), (4.0, open_again), (5.0, away),
            (6.9, away_on), (7.8, {**a, "head": (6, 6, 12)})]


# ---------------------------------------------------------------- what the flight does to her (the game's SwayLayer)

def drift_poses():
    """A pose for each way of going and for each way she is thrown by a change of it: src/client/sway_layer.gd blends
    them over whatever plays, by her speed and by what that loses and gains, each part on its own spring."""
    # The hips stay square to the way she goes, or the trailing legs swing out sideways: the twist is all above them.
    reaching = {**body((0.0, 0.0, 0.03), (-18, 0, 0), (10, 2, -5), (30, -9, 14), (-6, 2, -3), (-18, 6, -10), (0, -4, -10)),
                **legs((-4, 34, 44), (-26, 8, 46), (-3, -3)),
                # Never a pair: one hand is out ahead of her and over the shoulder, the other far back by the hip.
                **aloft(".R", (0.50, 0.38, 1.66), (0.9, -0.2, -0.5), (0.3, 0.95, 0.1), (-0.3, 0.1, -1), -12, 12),
                **aloft(".L", (-0.27, -0.42, 0.92), (-0.9, -0.2, 0.3), (-0.05, -0.5, -0.86), (0.4, -0.3, 0.87), -10, 40)}
    pushed = {**body((0.0, -0.01, 0.04), (7, -6, 8), (-3, 5, -3), (-12, 8, -8), (3, -3, 0), (-4, -6, 10)),
              **legs((42, 62, 30), (14, 24, 36), (-2, 4)),
              **aloft(".R", (0.46, 0.30, 1.24), (0.8, -0.5, -0.3), (0.45, 0.85, -0.25), (-0.1, 0.3, -1), -16, 14),
              **aloft(".L", (-0.34, 0.40, 1.40), (-0.8, -0.3, -0.5), (-0.2, 0.9, 0.35), (0.1, -0.3, 1), -8, 36)}
    aside = {**body((0.05, 0.0, 0.04), (-4, -13, -10), (5, 8, 4), (8, 13, 6), (-3, -6, 0), (-6, -10, -14)),
             **legs((42, 76, 22), (-4, 14, 36), (-10, -18)),
             **aloft(".R", (-0.03, 0.29, 1.03), (0.8, 0.0, -0.6), (-0.75, 0.35, -0.55), (0.1, -0.5, 0.86), -8, 34),
             **aloft(".L", (-0.60, -0.14, 1.40), (-0.3, -0.8, -0.5), (-0.96, -0.2, -0.1), (0.0, 0.1, 1), -14, 22)}
    rising = {**body((0.0, 0.0, 0.05), (-8, 7, -11), (8, -6, 4), (21, -9, 9), (4, 2, 3), (14, 8, 13), (0, 5, -6)),
              **legs((20, 50, 42), (-11, 6, 44), (0, 2)),
              **arm(".R", (0.40, -0.20, 1.00), (0.7, -1, 0.2), (0.45, -0.35, -0.82), (0.1, -1, -0.35), -12, 14),
              **arm(".L", (-0.53, -0.06, 1.13), (-0.5, -1, 0.1), (-0.75, -0.1, -0.65), (0.5, -0.4, -0.75), -16, 6)}
    sinking = {**body((0.0, 0.0, 0.05), (-4, -8, 6), (-3, 6, -3), (0, 10, -8), (-10, -5, 4), (-16, -13, 8), (0, -5, 4)),
               **legs((66, 112, 20), (24, 60, 32), (-8, 8)),
               **aloft(".R", (0.34, 0.12, 1.77), (0.9, -0.2, -0.3), (0.2, 0.55, -0.8), (-0.2, 0.7, 0.68), 10, 44),
               **aloft(".L", (-0.58, 0.04, 1.02), (-0.5, -1, 0.2), (-0.85, 0.3, -0.4), (0.0, 0.2, 1), -14, 20)}
    # She stopped and what she carried did not: the legs through under her and past, the back arched, the arms after all.
    flung_on = {**body((0.0, -0.10, 0.09), (20, 6, -10), (16, -6, 5), (24, -8, 10), (-12, 2, 2), (-16, 8, 8), (0, 0, 8)),
                **legs((82, 6, 38), (52, 48, 42), (-6, 9)),
                **aloft(".R", (0.34, 0.45, 1.56), (0.9, -0.2, -0.4), (0.15, 0.8, 0.55), (-0.1, 0.55, -0.83), -16, 22),
                **aloft(".L", (-0.47, 0.38, 1.14), (-0.9, -0.3, 0.1), (-0.25, 0.85, -0.45), (0.1, -0.3, 0.95), -4, 40)}
    # Drawn forward by the breast while the rest of her stays where it was.
    drawn = {**body((0.0, 0.07, 0.04), (-18, 4, -5), (6, -4, 3), (27, -6, 8), (-6, 2, -2), (-16, 6, -4), (0, -8, -12)),
             **legs((-20, 34, 40), (-38, 56, 46), (2, 4)),
             **aloft(".R", (0.46, -0.32, 1.34), (0.8, -0.3, 0.5), (0.2, -0.85, -0.45), (0.1, -0.4, 0.9), 2, 36),
             **aloft(".L", (-0.32, -0.30, 0.90), (-0.9, -0.3, 0.3), (-0.1, -0.5, -0.86), (0.4, -0.5, 0.76), 8, 44)}
    thrown_right = {**body((0.07, 0.0, 0.05), (-4, -16, -6), (3, 9, 3), (8, 13, 5), (-2, 0, -3), (-6, 9, -12)),
                    **legs((24, 34, 34), (12, 56, 40), (26, -22)),
                    **aloft(".R", (0.62, 0.06, 1.42), (0.4, -0.7, -0.6), (0.9, 0.15, 0.4), (-0.3, 0.2, -0.93), -14, 24),
                    **aloft(".L", (-0.02, 0.34, 1.30), (-0.7, -0.2, -0.7), (0.75, 0.6, 0.25), (0.1, -0.4, -0.9), 2, 36)}
    floats = {**sinking, **body((0.0, 0.0, 0.07), (-8, -4, 4), (2, 4, -2), (8, 6, -4), (-4, -2, 2), (6, -6, 6), (0, -12, 6)),
              **aloft(".R", (0.40, 0.08, 1.74), (0.9, -0.3, -0.2), (0.15, 0.2, 0.97), (-0.3, 0.9, -0.3), -10, 30),
              **aloft(".L", (-0.58, 0.02, 1.50), (-0.5, -0.6, -0.6), (-0.7, 0.1, 0.7), (0.5, 0.6, 0.6), -14, 24)}
    presses = {**body((0.0, 0.0, 0.04), (-8, 4, -5), (10, -3, 2), (20, -5, 4), (0, 1, 2), (10, 3, 6), (0, 8, -8)),
               **legs((8, 18, 46), (-14, 4, 48), (0, 2)),
               **aloft(".R", (0.34, -0.18, 0.90), (0.8, -0.8, 0.2), (0.25, -0.35, -0.9), (-0.2, -1, 0.2), -10, 10),
               **aloft(".L", (-0.45, -0.10, 0.95), (-0.7, -0.9, 0.2), (-0.5, -0.2, -0.84), (0.3, -0.9, -0.3), -14, 6)}
    # Into a turn the shoulders go first and the rest comes after.
    into_right = {**body((0.02, 0.0, 0.03), (-6, -3, 4), (4, -6, -12), (10, -9, -22), (-2, 2, 8), (-6, 3, 14), (0, 0, 0)),
                  **legs((30, 52, 34), (-8, 22, 40), (10, -6)),
                  **aloft(".R", (0.64, -0.18, 1.40), (0.3, -0.9, 0.1), (0.85, -0.5, -0.15), (-0.2, 0.2, -0.95), -16, 20),
                  **aloft(".L", (-0.18, 0.42, 1.36), (-0.9, -0.1, -0.4), (0.6, 0.8, 0.1), (0.2, -0.3, -0.93), 4, 38)}
    # A blow: the right shoulder is torn back, the rest follows late and crooked.
    struck = {**body((-0.03, -0.07, 0.04), (6, 4, -14), (-4, -10, -20), (8, -16, -30), (-6, 6, 14), (-16, 10, 30)),
              "shoulder.R": (0, 16, -24),
              **legs((44, 66, 30), (22, 40, 34), (-4, 6)),
              **aloft(".R", (0.50, -0.26, 1.36), (0.6, -0.8, 0.0), (0.5, -0.8, 0.3), (0.2, 0.3, 0.93), -12, 30),
              **aloft(".L", (-0.54, 0.16, 1.06), (-0.6, -0.8, 0.0), (-0.7, 0.55, -0.45), (0.1, -0.2, 1), -14, 8)}
    return {"ahead": reaching, "back": pushed, "right": aside, "left": mirrored(aside), "up": rising, "down": sinking,
            "swung_ahead": flung_on, "swung_back": drawn, "swung_right": thrown_right, "swung_left": mirrored(thrown_right),
            "swung_up": floats, "swung_down": presses, "turn_right": into_right, "turn_left": mirrored(into_right),
            "struck": struck}


def held_pose(name):
    """The clip of one of drift_poses(): the same all the way through."""
    return lambda t: hung(drift_poses()[name], back=6.0)


# ---------------------------------------------------------------- loops

HOVER = 11.0
EASE = 9.0
BEAT = 1.0 / 1.5


def going(pose, others, period, size=1.0, **cloth):
    """A way of going held, with life in it: keys between the pose and near variants of it, at uneven times."""
    keys = [(0.0, pose)] + [(at * period, {**pose, **change}) for at, change in others]
    return alive(loop(period, keys, 0.6), period, 3, size, **cloth)


# Seconds of a long flight before it comes round: the legs go through it twice and the arms once, so they keep no time.
FLY = 5.4


def fly_clip(period, back, flutter):
    """Flying on: a lazy scissor of the trailing legs, the long one and the folded one half trading places, while the
    reaching hand drifts and the other sways behind."""
    p = drift_poses()["ahead"]

    def reach(wrist, point, curl, tips):
        return aloft(".R", wrist, (0.9, -0.2, -0.5), point, (-0.3, 0.1, -1), curl, tips)

    def trail(wrist, curl, tips):
        return aloft(".L", wrist, (-0.9, -0.2, 0.3), (-0.1, -0.55, -0.82), (0.4, -0.3, 0.87), curl, tips)

    # One leg straightens while the other folds, far enough to be seen from behind; both stay under her hips. The left
    # folds less: the camera looks over her right shoulder, and a shin that points back at it is seen going out sideways.
    def kick(right, left):
        return legs(right, left, (-3, -3))

    return going(p, [(0.24, {**kick((-34, 8, 46), (2, 24, 46)), **reach((0.47, 0.42, 1.48), (0.4, 0.9, -0.16), -18, 0),
                             **trail((-0.29, -0.43, 0.98), 2, 40), "chest": (31, -2, 15), "head": (-11, 4, -16),
                             "root": (0.0, 0.0, 0.06)}),
                     (0.50, {**kick((-2, 44, 46), (-34, 8, 46)), **reach((0.40, 0.40, 1.82), (0.15, 0.93, 0.33), -4, 34),
                             **trail((-0.23, -0.44, 0.88), 8, 54), "chest": (25, -13, 11), "head": (-19, 8, -8),
                             "root": (0.0, 0.0, 0.015)}),
                     (0.74, {**kick((-32, 12, 46), (-4, 26, 46)), **reach((0.46, 0.38, 1.74), (0.5, 0.85, 0.12), 8, 20),
                             **trail((-0.29, -0.42, 0.91), -14, 28), "chest": (29, -4, 12), "head": (-16, 7, -4),
                             "root": (0.0, 0.0, 0.045)})],
                 period, 0.8, back=back, flutter=flutter, beats=3)


def weak_keys():
    """Bent, sinking and catching herself again, one arm hanging dead."""
    a = {**body((0.0, 0.0, 0.05), (-6, 8, -6), (-14, -6, 4), (-16, -10, 7), (-8, 0, 4), (-10, 12, 8)),
         **legs((34, 70, 34), (6, 30, 40), (-2, 3)),
         **arm(".R", (0.24, 0.20, 0.93), (0.8, -0.6, 0), (-0.2, 0.4, -0.9), (-0.9, 0.2, 0.3), 24, 44),
         **arm(".L", (-0.18, 0.20, 1.16), (-0.8, -0.5, -0.3), (0.7, 0.5, 0.2), (0.3, -0.9, -0.2), 20, 36)}
    sags = {**a, **body((0.02, 0.0, 0.0), (-10, 11, -4), (-19, -8, 5), (-22, -12, 9), (-10, 2, 4), (-18, 16, 2)),
            **legs((48, 92, 36), (16, 48, 42), (-2, 3))}
    up = {**a, "root": (-0.01, 0.0, 0.075), "head": (-2, -6, -10), "chest": (-10, -7, 4)}
    return [(0.0, a), (1.1, sags), (2.0, {**sags, "root": (0.02, 0.0, 0.005)}), (2.5, up)]


def stunned_keys():
    """Hung by the breastbone: the chest is all that is held up and everything falls back from it, the head rolled over to
    one side, the arms behind her of their own weight, and the whole of her swings slowly to and fro under the thread."""
    def swung(side, lift):
        return {**body((0.09 * side, -0.02, 0.10 + lift), (-4 - 2 * side, 18 * side, -6 * side), (14, -2 * side, 0),
                       (32, -18 * side, 10 * side), (8, -14 * side + 8, 6 * side), (14, -30 * side + 20, 18 * side), (0, 14, -10)),
                **legs((14 + 8 * side, 30, 52), (-8 - 8 * side, 12, 56), (-8 + 6 * side, -4 + 6 * side)),
                **aloft(".R", (0.34 + 0.12 * side, -0.30, 0.92), (0.6, -0.8, 0.3), (0.15 + 0.3 * side, -0.35, -0.92), (0.0, 0.9, -0.4), 16, 34),
                **aloft(".L", (-0.30 + 0.12 * side, -0.24, 0.84), (-0.6, -0.8, 0.3), (-0.1 + 0.3 * side, -0.2, -0.97), (0.0, 0.9, -0.3), 24, 44)}
    return [(0.0, swung(1.3, 0.0)), (1.0, swung(0.2, -0.04)), (2.0, swung(-1.3, 0.0)), (3.0, swung(-0.2, -0.04))]


# Blood is driven out of her for as long as she holds it: side on, an archer. One arm is laid out to the palm, the other
# drawn back till the hand is by her hood; what leaves her pushes her back, and her heart shakes it (its two knocks as in
# mods/core/ruda_beam.gdshader).
def knock(t):
    u = (t / BEAT) % 1.0
    return math.exp(-((u - 0.14) / 0.10) ** 2) + 0.5 * math.exp(-((u - 0.42) / 0.12) ** 2)


def archer(k=0.0, drift=0.0):
    """k: a knock of the heart. drift: the slow hair-thin corrections of her aim, -1 to 1."""
    push = 0.035 * k
    return {**body((-0.07, -0.11 - push, 0.06), (9, -11, 18), (7 + 3 * k, -11, 19), (8 + 4 * k, -12, 20 - 1.0 * drift), (-5 - 2 * k, 8, -24),
                   (-6 - 3 * k, 7, -33 + 0.8 * drift)),
            "shoulder.R": (0, -2 * k, 8), "shoulder.L": (0, 4, 14),
            **legs((42, 34, 34), (6, 80, 38), (-4, 8)),
            **aloft(".R", (0.49 + 0.004 * drift, 0.36 - 0.5 * push, 1.43 + 0.005 * drift), (0.5, -0.2, -0.85), (0.2, 0.45, 0.87),
                    (-0.1, 0.9, -0.42), -16 + 12 * k, -18 + 18 * k, -18),
            **aloft(".L", (-0.22 - 0.3 * push, -0.11 - push, 1.585), (-1, -0.45, 0.02), (0.75, 0.6, 0.15), (0.0, -0.25, -1), 26, -46, 4)}


def channel(t):
    k = knock(t)
    drift = math.sin(2 * math.pi * t / (3 * BEAT))
    pose = solved(archer(k, drift))
    for bone, size, beats, late in (("chest", 0.55, 8, 0.0), ("neck", 0.45, 11, 0.3), ("head", 0.8, 7, 0.55),
                                    ("forearm.R", 0.35, 9, 0.2), ("shoulder.L", 0.6, 8, 0.7)):
        w = math.sin(2 * math.pi * (beats * t / (3 * BEAT) - late))
        pose[bone] = pose[bone] @ quat((size * w, 0.7 * size * w, 0))
    pose.update({key: quat(v) for key, v in cloak(t, BEAT, 16.0, 5.0).items()})
    return pose


# ---------------------------------------------------------------- what is done once

# The fire of an item: the whole body winds away from it and then whips it out. It leaves her at RELEASE.
RELEASE = 0.18


def water_base(t):
    return hung(water(), back=9.0)


def cast_keys():
    wound = {**body((-0.02, -0.04, 0.09), (-18, -6, -20), (-10, 5, -14), (-10, 7, -18), (4, 0, 16), (-6, 0, 24)),
             **legs((62, 106, 24), (24, 66, 34), (-4, 4)),
             **aloft(".R", (0.40, -0.24, 1.52), (0.9, -0.5, 0.0), (0.1, -0.5, 0.86), (-0.6, 0.6, 0.4), 30, 46),
             **aloft(".L", (0.00, 0.28, 1.28), (-0.8, 0.0, -0.6), (0.8, 0.5, 0.2), (0.0, -0.6, 0.8), 20, 36)}
    out = {**body((0.02, 0.07, 0.08), (-8, 8, 18), (8, -4, 14), (16, -6, 20), (-4, 0, -18), (-8, 4, -28)),
           "shoulder.R": (0, -4, 12),
           **legs((8, 30, 42), (-32, 30, 46), (-2, 8)),
           **aloft(".R", (0.10, 0.57, 1.47), (0.9, 0.0, -0.45), (-0.05, 0.8, 0.6), (0.0, 0.6, -0.8), -18, -22, -24),
           **aloft(".L", (-0.56, -0.24, 1.18), (-0.3, -0.9, 0.3), (-0.8, -0.55, -0.2), (0.0, 0.3, -1), -16, -8)}
    through = {**out, **body((0.02, 0.08, 0.06), (-10, 9, 24), (2, -5, 18), (8, -7, 26), (-4, 0, -20), (-10, 5, -34)),
               **aloft(".R", (-0.08, 0.50, 1.28), (0.8, 0.2, -0.55), (-0.45, 0.75, 0.25), (0.0, 0.3, -0.95), -6, 10),
               **aloft(".L", (-0.56, -0.26, 1.26), (-0.3, -0.9, 0.3), (-0.75, -0.6, 0.2), (0.0, 0.3, -1), -20, -12)}
    return [(0.0, water()), (0.11, wound), (RELEASE, out), (0.30, through), (0.56, {**through, "root": (0.02, 0.04, 0.05)}),
            (0.90, water())]


def cast_2_keys():
    """The same thrown outward: wound across her own body, then the arm swept away from it, palm up."""
    wound = {**body((0.02, -0.02, 0.09), (-18, 6, 22), (-10, -4, 16), (-10, -6, 20), (4, 0, -18), (-6, 0, -28)),
             **legs((28, 66, 34), (60, 104, 24), (-4, 4)),
             **aloft(".R", (-0.18, 0.20, 1.40), (0.9, 0.2, -0.4), (-0.85, -0.2, 0.5), (0.2, -0.9, 0.3), 30, 46),
             **aloft(".L", (-0.50, -0.14, 1.20), (-0.6, -0.8, 0.0), (-0.75, -0.4, -0.5), (0.3, -0.5, 0.8), 14, 30)}
    out = {**body((-0.02, 0.06, 0.08), (-8, -8, -12), (8, 5, -10), (17, 7, -16), (-4, 0, 14), (-8, -5, 22)),
           **legs((-28, 24, 46), (14, 40, 40), (8, -2)),
           **aloft(".R", (0.20, 0.57, 1.47), (0.7, -0.3, -0.65), (0.2, 0.9, 0.35), (-0.2, -0.1, 0.97), -18, -22, -24),
           **aloft(".L", (-0.34, -0.30, 1.02), (-0.9, -0.3, 0.3), (-0.2, -0.6, -0.77), (0.4, -0.5, 0.75), -8, 12)}
    through = {**out, **body((-0.03, 0.04, 0.09), (-6, -10, -18), (10, 6, -14), (20, 9, -22), (-4, 0, 18), (-8, -6, 28)),
               **aloft(".R", (0.64, 0.10, 1.52), (0.2, -0.8, -0.55), (0.92, 0.1, 0.38), (-0.35, 0.15, 0.92), -22, -18, -26)}
    return [(0.0, water()), (0.11, wound), (RELEASE, out), (0.22, out), (0.36, through), (0.60, {**through, "root": (-0.02, 0.02, 0.07)}),
            (0.90, water())]


# The fire round her: she folds in on it, small, hands to her breast, and at CALL_AT throws it out of herself, the widest
# she ever is: one diagonal line from hand to hand.
CALL_AT = 0.45


def fire():
    return {**body((0.05, 0.05, 0.12), (-4, 14, -8), (17, -12, 3), (27, -20, 6), (-4, 6, 2), (-12, 14, 8), (0, -10, -14)),
            **legs((62, 108, 24), (-30, 24, 36), (-30, 10)),
            **aloft(".R", (0.60, -0.04, 1.26), (0.3, -1, 0.3), (0.88, 0.10, -0.46), (-0.2, 0.8, -0.55), -20, -18, -26),
            **aloft(".L", (-0.36, -0.12, 0.86), (-0.5, -1, 0.3), (-0.45, 0.0, -0.9), (0.3, 0.75, -0.55), -20, -14, -24)}


def folded_in(deep=0.0):
    """All of her drawn in round what she holds at her breast. deep: further still, 0 to 1."""
    return {**body((0.0, -0.02, 0.09 - 0.04 * deep), (-18 - 6 * deep, -4, 0), (-20 - 6 * deep, 3, 0), (-24 - 8 * deep, 4, 0),
                   (-8, 0, 0), (-16 - 6 * deep, -5, 0), (0, 4, 8 + 6 * deep)),
            **legs((76 + 8 * deep, 118 + 8 * deep, 16), (58 + 8 * deep, 112 + 8 * deep, 22), (-2, 4)),
            **aloft(".R", (-0.02, 0.17 - 0.03 * deep, 1.27), (0.9, -0.1, -0.5), (-0.8, 0.0, 0.6), (0.0, -1, 0.0), 40 + 16 * deep, 56, 20),
            **aloft(".L", (0.02, 0.21 - 0.03 * deep, 1.20), (-0.9, -0.1, -0.5), (0.8, 0.0, 0.55), (0.0, -1, 0.0), 40 + 16 * deep, 56, 20)}


def widest(pose, more=1.0):
    """The blow's own overshoot: both hands on past where they come to rest."""
    out = dict(pose)
    for side in (".R", ".L"):
        wrist, elbow, point, palm, held = out["reach" + side]
        out["reach" + side] = (wrist + Vector((0.035 * more * (1 if wrist.x > 0 else -1), -0.02 * more, 0.02 * more)), elbow, point, palm, held)
    return out


def sunk(blow):
    """What is left of a blow as it dies down: the hands still wide, sinking, the chest come back."""
    out = {**water(), "root": (0.0, 0.02, 0.1), **{k: v for k, v in blow.items() if k.startswith(("fingers", "thumb"))}}
    for side in (".R", ".L"):
        wrist, elbow, point, palm, held = blow["reach" + side]
        out["reach" + side] = (Vector((wrist.x * 0.85, wrist.y * 0.5 + 0.05, wrist.z * 0.6 + 0.42)), elbow, point, palm, held)
    return out


def call_keys(blow):
    held = {**blow, "root": (blow["root"][0], blow["root"][1], blow["root"][2] + 0.03)}
    return [(0.0, water()), (0.21, folded_in(0.3)), (0.30, folded_in(1.0)), (CALL_AT, blow), (0.52, widest(blow)),
            (0.72, held), (0.96, sunk(blow)), (1.20, water())]


def fire_2():
    """The second of the two: the diagonal stood on end, one hand thrown over her head."""
    return {**body((-0.05, 0.05, 0.12), (-4, -14, 8), (17, 12, -3), (27, 18, -6), (-4, -6, -2), (-8, -12, -8), (0, -8, -14)),
            "shoulder.L": (0, 22, -8),
            **legs((-28, 26, 38), (60, 106, 24), (10, -30)),
            **aloft(".R", (0.46, -0.10, 0.90), (0.5, -1, 0.3), (0.55, 0.0, -0.84), (-0.3, 0.75, -0.55), -20, -14, -24),
            **aloft(".L", (-0.46, 0.02, 1.84), (-0.9, -0.4, 0.1), (-0.55, 0.05, 0.83), (0.4, 0.85, -0.3), -20, -18, -26)}


# The sea of blood: she drags it up with both arms and rises with it, the head thrown right back, one arm always ahead of
# the other; holds a breath; and drops with all of herself as at BURST_AT the sea opens.
BURST_AT = 0.50


def sea_keys():
    dips = {**body((0.0, 0.02, -0.01), (-12, 4, -4), (-16, -3, 2), (-20, -4, 3), (-8, 0, 0), (-14, 3, 6), (0, 4, 6)),
            **legs((62, 108, 18), (34, 82, 26), (-2, 3)),
            **aloft(".R", (0.34, 0.20, 0.96), (0.8, -0.7, 0.0), (0.2, 0.5, -0.84), (0.0, 0.85, 0.5), 8, 36),
            **aloft(".L", (-0.38, 0.06, 0.94), (-0.8, -0.7, 0.0), (-0.3, 0.2, -0.93), (0.0, 0.9, 0.4), 16, 44)}
    drags = {**body((0.0, 0.03, 0.18), (-6, -4, 6), (6, 3, -3), (12, 4, -5), (4, 0, 2), (6, -4, 8), (0, -6, -4)),
             **legs((40, 76, 34), (-4, 30, 40), (-3, 5)),
             **aloft(".R", (0.52, 0.30, 1.46), (0.6, -0.4, -0.7), (0.5, 0.4, 0.75), (-0.3, -0.2, 0.93), 22, 44),
             **aloft(".L", (-0.56, 0.10, 1.14), (-0.6, -0.8, -0.2), (-0.8, 0.2, -0.56), (0.1, -0.2, 1), 30, 50)}
    high = {**body((0.0, 0.0, 0.36), (-2, -5, 8), (18, 4, -4), (30, 6, -6), (22, -2, 2), (38, -6, 8), (0, -16, -8)),
            **legs((48, 90, 30), (-28, 24, 44), (-4, 8)),
            **aloft(".R", (0.40, 0.16, 1.93), (1, -0.2, 0.0), (0.2, 0.25, 0.95), (-0.5, 0.85, 0.1), -12, 26, -22),
            **aloft(".L", (-0.66, -0.14, 1.58), (-0.4, -0.4, -0.82), (-0.85, -0.2, 0.48), (0.45, 0.6, 0.65), -18, 38, -22)}
    held = {**high, "root": (0.0, 0.0, 0.39), "head": (42, -6, 8), "neck": (24, -2, 2)}
    dropped = {**body((0.0, 0.03, -0.02), (-10, 5, -6), (-18, -4, 3), (-22, -5, 4), (-6, 0, 0), (-10, 4, 6), (0, 10, 8)),
               **legs((74, 122, 14), (20, 74, 30), (-24, 22)),
               # One arm is down with her, the other has not followed the fall yet.
               **aloft(".R", (0.64, 0.22, 0.88), (0.5, -1, 0.4), (0.8, 0.4, -0.45), (0.0, 0.2, -1), -18, -12, -24),
               **aloft(".L", (-0.60, -0.02, 1.52), (-0.5, -0.8, -0.3), (-0.6, 0.0, 0.8), (0.3, 0.9, 0.2), -16, -10, -24)}
    over = {**dropped, **body((0.0, 0.02, 0.05), (-8, 4, -5), (-6, -3, 2), (-6, -4, 3), (-4, 0, 0), (-12, 3, 8), (0, 4, 0)),
            **legs((58, 100, 20), (6, 46, 34), (-14, 14)),
            **aloft(".R", (0.56, 0.22, 1.10), (0.6, -0.8, 0.0), (0.75, 0.55, -0.35), (0.0, 0.2, -1), -12, -4, -20),
            **aloft(".L", (-0.56, 0.06, 1.18), (-0.6, -0.8, 0.0), (-0.75, 0.3, -0.2), (0.0, 0.3, -1), -8, 4, -18)}
    return [(0.0, water()), (0.09, dips), (0.24, drags), (0.39, high), (0.46, held), (0.56, dropped), (0.70, {**dropped, "root": (0.0, 0.03, -0.045)}),
            (1.08, over), (1.70, water())]


# A blow: the struck shoulder is torn back and the face after it. The game lays what the torso and the head do in it over
# whatever she is doing; the rest of her follows by the drift layer.
def hurt_keys():
    yanked = {**water(), **body((0.02, -0.08, 0.08), (-4, 16, -30), (6, -20, -20), (30, -38, -36), (-14, 12, 18), (-24, 16, 38)),
              "shoulder.R": (0, 20, -34)}
    whips = {**yanked, "head": (-34, 30, 52), "neck": (-18, 18, 26), "chest": (26, -34, -30)}
    back = {**water(), "chest": (24, -8, 14), "head": (-10, 10, 18)}
    return [(0.0, water()), (0.05, yanked), (0.11, whips), (0.22, back), (0.34, water())]


def upright(t):
    return hung(queen(), back=9.0)


def takeoff_keys():
    coil = {**drift_poses()["up"], **body((0.0, 0.0, -0.02), (-14, 3, -3), (-14, -2, 2), (-18, -3, 2), (-6, 0, 0), (-12, 3, 4)),
            **legs((60, 104, 20), (44, 92, 24), (-2, 3)),
            **aloft(".R", (0.36, 0.22, 1.24), (0.8, -0.6, -0.2), (0.1, 0.7, 0.7), (-0.4, -0.3, -0.87), 20, 40),
            **aloft(".L", (-0.34, 0.24, 1.16), (-0.8, -0.6, -0.2), (-0.1, 0.75, 0.66), (0.4, -0.3, -0.87), 24, 44)}
    return [(0.0, queen()), (0.14, coil), (0.34, drift_poses()["swung_down"]), (0.50, drift_poses()["up"])]


def land_keys():
    soft = {**drift_poses()["down"], **body((0.0, 0.0, 0.01), (-12, 5, -5), (-12, -3, 2), (-14, -4, 3), (-6, 0, 0), (-10, 4, 6)),
            **legs((48, 88, 26), (22, 58, 34), (-2, 3)),
            **aloft(".R", (0.52, 0.16, 1.22), (0.6, -0.8, -0.2), (0.75, 0.55, 0.35), (0.0, -0.2, -1), -16, 4),
            **aloft(".L", (-0.56, 0.08, 1.08), (-0.6, -0.8, -0.2), (-0.8, 0.4, -0.2), (0.0, -0.1, -1), -10, 12)}
    return [(0.0, drift_poses()["down"]), (0.20, soft), (0.48, {**queen(), "root": (0.0, 0.0, 0.12)}), (0.80, queen())]


# ---------------------------------------------------------------- the thread is cut, and tied again

# Her joints give one after another from the top: how much later than the head each begins, seconds.
CUT = {"head": 0.0, "neck": 0.05, "chest": 0.11, "shoulder": 0.16, "upper_arm": 0.19, "forearm": 0.23, "hand": 0.27,
       "thumb": 0.29, "fingers": 0.31, "fingertips": 0.34, "spine": 0.19, "hips": 0.25, "root": 0.25, "lies": 0.25, "thigh": 0.29,
       "shin": 0.33, "foot": 0.38}
# Getting up she is drawn by the breast, and the head comes last.
PULL = {"chest": 0.0, "spine": 0.03, "hips": 0.06, "root": 0.03, "lies": 0.0, "shoulder": 0.07, "thigh": 0.11, "shin": 0.15,
        "foot": 0.19, "upper_arm": 0.14, "forearm": 0.18, "hand": 0.23, "thumb": 0.24, "fingers": 0.26, "fingertips": 0.29,
        "neck": 0.22, "head": 0.30}


def one_after_another(length, delays, keys):
    """Keys as for act(), each part going through them later than the one before it (delays, seconds)."""
    times = [at for at, _ in keys]
    ready = []

    def pose(t):
        if not ready:
            ready.extend(solved(shape) for _, shape in keys)
        out = {}
        for bone in set().union(*ready):
            name = bone.split(".")[0]
            late = delays.get(name, 0.0) + (0.02 if bone.endswith(".L") else 0.0)
            # The delay runs out towards the end, so that all of her is there in time.
            at = t - late * min(max((length - t) / 0.4, 0.0), 1.0)
            rows = [r.get(bone, Quaternion() if bone not in ("root", "lies") else (0.0, 0.0, 0.0) if bone == "root" else (0.0, 90.0))
                    for r in ready]
            if bone in ("root", "lies"):
                out[bone] = tuple(glide_through(times, [r[c] for r in rows], at) for c in range(len(rows[0])))
                continue
            rows = [r.copy() for r in rows]
            for before, row in zip(rows, rows[1:]):
                if before.dot(row) < 0:
                    row.negate()
            out[bone] = Quaternion([glide_through(times, [r[c] for r in rows], at) for c in range(4)]).normalized()
        return out
    return pose


# Hung by the thread, loose.
LOOSE = {"root": (0.0, 0.0, 0.06), "hips": (-6, 4, -4), "spine": (6, -4, 0), "chest": (16, -12, 4), "neck": (-4, -2, 0),
         "head": (-6, -10, 8), "upper_arm.R": (16, -48, 0), "upper_arm.L": (-4, 8, 0), "forearm.R": (26, 0, 0), "forearm.L": (6, 0, 0),
         **pair("hand", -4),
         **fingers(".R", 12), **fingers(".L", 16), "thigh.R": (20, -2, 0), "shin.R": (-44, 0, 0), "thigh.L": (-4, 2, 0),
         "shin.L": (-14, 0, 0), **pair("foot", -36)}
# What held her up is gone: she drops seat first, and whatever is light is left behind over her.
DROPS = {"root": (0, -0.06, -0.42), "hips": (16, 3, 0), "spine": (-6, -3, 0), "chest": (-14, -5, 3), "neck": (-14, 0, 0), "head": (-22, -8, 6),
         "upper_arm.R": (62, -26, 0), "upper_arm.L": (48, 22, 0), "forearm.R": (34, 0, 0), "forearm.L": (26, 0, 0), **pair("hand", 14),
         **fingers(".R", 16), **fingers(".L", 20), "thigh.R": (72, -5, 0), "shin.R": (-58, 0, 0), "thigh.L": (56, 4, 0), "shin.L": (-46, 0, 0),
         **pair("foot", -20)}
# How high the ground is for hands that lie on it: the wrists are given for hips that have not sunk (reach()).
FLOOR = 0.895


def seated(hips, right, left, splay=(4, 4)):
    """On the ground. Each leg: thigh, shin and foot as they lie in the world, degrees from hanging down to straight ahead (90)."""
    (rt, rs, rf), (lt, ls, lf) = right, left
    return {"root": (0, -0.12, -FLOOR), "lies": (1.0, 90.0), "hips": hips,
            "thigh.R": (rt - hips[0], -splay[0], 0), "shin.R": (rs - rt, 0, 0), "foot.R": (rf - rs, 0, 0),
            "thigh.L": (lt - hips[0], splay[1], 0), "shin.L": (ls - lt, 0, 0), "foot.L": (lf - ls, 0, 0)}


# The blow of the ground goes through her: bent over it, the hands come down beside her a moment later.
STRUCK = {**seated((6, 2, 0), (104, 72, 80), (99, 80, 84), (7, 7)), "spine": (-20, -2, 0), "chest": (-30, -4, 2), "neck": (-20, 0, 0),
          "head": (-26, -6, 4),
          **hand(".R", (0.33, 0.10, FLOOR + 0.08), (0.8, -0.8, 0.2), (0.5, 0.85, -0.1), (0, 0, -1), 14),
          **hand(".L", (-0.31, 0.04, FLOOR + 0.08), (-0.8, -0.8, 0.2), (-0.6, 0.8, -0.1), (0, 0, -1), 18)}
# She sits where she fell, propped on her hands, the head hanging.
SLUMPS = {**STRUCK, **seated((12, 2, 0), (108, 68, 78), (99, 80, 84), (7, 7)), "spine": (-6, -3, 0), "chest": (-12, -5, 2), "neck": (-18, 0, 0),
          "head": (-30, -8, 8)}
# One leg after the other is drawn in, the arms go round them, and she looks up once more.
DRAWS = {**seated((4, 2, 0), (138, 43, 70), (118, 60, 76)), "spine": (-14, -2, 0), "chest": (-20, -3, 2), "neck": (-8, 0, 0), "head": (-4, -4, 6),
         **hand(".R", (0.17, 0.30, FLOOR + 0.22), (1, -0.4, 0.1), (-0.5, 0.75, -0.3), (-0.85, -0.3, 0), 10),
         **hand(".L", (-0.24, 0.20, FLOOR + 0.12), (-1, -0.5, 0.1), (0.1, 0.95, -0.2), (0.6, 0, -0.8), 16)}
CLASPS = {**hand(".R", (0.09, 0.42, FLOOR + 0.30), (1, -0.35, -0.1), (-0.95, 0.15, -0.2), (0.05, -0.8, -0.6), 22),
          **hand(".L", (-0.10, 0.46, FLOOR + 0.235), (-1, -0.35, -0.1), (0.95, 0.15, -0.1), (0.05, -0.8, -0.6), 22)}
LOOKS_UP = {**seated((2, 2, 0), (141, 40, 68), (135, 46, 70), (2, 2)), "spine": (-18, -2, 0), "chest": (-24, -3, 2), "neck": (10, 0, 2),
            "head": (30, 4, -8), **CLASPS}
# The head goes down on the knees, the face turned a little aside.
BOWS = {**LOOKS_UP, **seated((0, 1, 0), (142, 39, 68), (137, 44, 70), (2, 2)), "spine": (-12, -2, 0), "chest": (-22, -2, 3), "neck": (-26, 2, 6),
        "head": (-14, 8, 16)}
SINKS = {**BOWS, "chest": (-24, -2, 4), "neck": (-28, 3, 6), "head": (-18, 9, 18)}
# The last of her: one hand lets go of the shins and lies open on the ground.
SLIPS = {**SINKS, **hand(".R", (0.27, 0.36, FLOOR + 0.10), (1, -0.5, 0.2), (0.1, 0.9, -0.5), (-0.6, 0.1, 0.5), 16)}
SITS = {**SINKS, **hand(".R", (0.32, 0.27, FLOOR + 0.035), (1, -0.6, 0.35), (0.35, 0.93, -0.05), (-0.1, 0.05, 1), 20)}
SITS_ON = {**SITS, "chest": (-25, -2, 4), "head": (-18, 10, 19),
           **hand(".R", (0.325, 0.27, FLOOR + 0.035), (1, -0.6, 0.35), (0.37, 0.92, -0.05), (-0.1, 0.05, 1), 12)}
# Falling from a height: seat first, the limbs and the head trailing over her.
TRAILS = {"root": (0, -0.12, 0.0), "hips": (24, 4, -4), "spine": (-4, -3, 0), "chest": (-6, -6, 4), "neck": (-6, 0, 0), "head": (-10, -10, 8),
          "upper_arm.R": (92, -30, 0), "upper_arm.L": (72, 30, 0), "forearm.R": (40, 0, 0), "forearm.L": (46, 0, 0), **pair("hand", 18),
          **fingers(".R", 10), **fingers(".L", 16), "thigh.R": (84, -6, 0), "shin.R": (-52, 0, 0), "thigh.L": (64, 6, 0), "shin.L": (-34, 0, 0),
          **pair("foot", -16)}
# The thread takes hold of her breast and draws; everything else hangs off it.
PULLED = {"root": (0, -0.05, -0.36), "lies": (1.0, 90.0), "hips": (18, -6, 4), "spine": (14, -5, 0), "chest": (30, -6, 0), "neck": (-18, -8, 0),
          "head": (-30, -16, 10), "upper_arm.R": (-30, -18, 0), "upper_arm.L": (-28, 20, 0), **pair("forearm", 8), **pair("hand", -8),
          **fingers(".R", 30), **fingers(".L", 34), "thigh.R": (28, -3, 0), "shin.R": (-66, 0, 0), "thigh.L": (12, 4, 0), "shin.L": (-58, 0, 0),
          **pair("foot", -44)}
HANGS = {**LOOSE, "root": (0, 0, 0.14), "chest": (30, -6, 3), "spine": (12, -4, 0), "neck": (-16, -4, 0), "head": (-28, -12, 10),
         "upper_arm.R": (-12, -30, 0), "upper_arm.L": (-10, 28, 0)}


# Seconds into her death at which she hits the ground: whoever dies in the air falls first, and goes on from there.
HITS = 0.76
DEATH = 4.6


def cut_keys():
    return [(0.0, {**LOOSE, "chest": (24, -10, 6), "root": (0, 0, 0.10)}), (0.07, {**LOOSE, "head": (-30, -14, 14), "neck": (-18, -6, 0)}),
            (0.26, DROPS), (0.46, STRUCK), (0.80, SLUMPS), (1.10, SLUMPS), (1.55, DRAWS), (2.05, LOOKS_UP), (2.35, LOOKS_UP), (2.95, BOWS),
            (3.35, SINKS), (3.60, SLIPS), (3.80, SITS), (DEATH, SITS_ON)]


def trailing(t):
    """What the air does to her while she falls: each limb by its own count."""
    now = dict(TRAILS)
    for bone, beats, late, size in (("upper_arm.R", 2, 0.0, 7), ("upper_arm.L", 3, 0.3, 6), ("forearm.R", 3, 0.2, 9), ("forearm.L", 2, 0.6, 9),
                                    ("thigh.R", 2, 0.5, 4), ("thigh.L", 1, 0.1, 5), ("shin.R", 3, 0.4, 7), ("shin.L", 2, 0.8, 8),
                                    ("hand.R", 4, 0.1, 10), ("hand.L", 3, 0.7, 10), ("head", 2, 0.35, 5), ("chest", 1, 0.0, 3)):
        x, y, z = now[bone]
        now[bone] = (x + size * math.sin(2 * math.pi * (beats * t / FALLS - late)), y, z)
    return hung(now, t, FALLS, back=90.0, flutter=16.0, spread=14.0, beats=2)


FALLS = 1.6


def drawn_up_keys():
    return [(0.0, SITS_ON), (0.12, SITS_ON), (0.46, PULLED), (0.82, HANGS), (1.12, {**queen(), "root": (0, 0, 0.16), "head": (-14, 0, 0)}),
            (1.55, queen())]


def appear_keys():
    """She comes down folded in on herself, flies open like a flower and settles into her calm."""
    wrapped = {**folded_in(0.6), "root": (0.0, 0.0, 0.55)}
    unfolds = {**fire(), "root": (0.0, 0.0, 0.16)}
    return [(0.0, wrapped), (0.50, {**wrapped, "root": (0.0, 0.0, 0.22)}), (0.82, {**folded_in(1.0), "root": (0.0, 0.0, 0.16)}),
            (0.94, unfolds), (1.04, widest(unfolds)), (1.60, queen())]


def still(t):
    return hung(queen(), back=6.0)


def fallen(t):
    return {**queen(), **cloak(0, 4.0, 6, 0.0, 4), "lies": (0.0, 90.0)}


def clothed(pose, back):
    """The same with the cloak hanging."""
    return lambda t: hung(pose(t), back=back)


def clips():
    """name -> (seconds, pose at t); the looping ones end where they begin. Made anew for every skeleton."""
    hovering = alive(loop(HOVER, hover_keys()), HOVER, 3, 1.0, back=10.0, flutter=5.0, beats=1)
    easing = alive(loop(EASE, queen_keys()), EASE, 3, 0.8, back=9.0, flutter=4.0, beats=1)
    up, down = drift_poses()["up"], drift_poses()["down"]
    ready_keys = [(at, {**shape, **({} if "reach.R" not in shape else aloft(
        ".R", tuple(shape["reach.R"][0] + Vector((0.02, 0.01, 0.04))), tuple(shape["reach.R"][1]), tuple(shape["reach.R"][2]),
        tuple(shape["reach.R"][3]), 6, 28))}) for at, shape in queen_keys()]
    ready = alive(loop(EASE, ready_keys), EASE, 3, 1.0, back=10.0, flutter=5.0, beats=1)
    dying = clothed(one_after_another(DEATH, CUT, cut_keys()), 4.0)
    out = {
        "idle": (EASE, easing), "ready": (EASE, ready), "hover": (HOVER, hovering),
        "weak_idle": (4.0, alive(loop(4.0, weak_keys(), 0.5), 4.0, 2, 0.7, back=5.0, flutter=3.0)),
        "stunned": (4.0, alive(loop(4.0, stunned_keys()), 4.0, 2, 0.6, back=6.0, flutter=3.0)),
        "walk": (4.8, going(water(), [(0.3, {"head": (-8, 4, -6)}), (0.6, {"head": (-12, 12, 20)})], 4.8, 0.8, back=12.0, flutter=6.0, beats=2)),
        "run": (FLY, fly_clip(FLY, 12.0, 16.0)), "fly": (FLY, fly_clip(FLY, 14.0, 22.0)),
        "fly_up": (4.0, going(up, [(0.4, {"head": (18, 4, 6), "root": (0.0, 0.0, 0.07)})], 4.0, 1.0, back=4.0, flutter=12.0, beats=4)),
        "fly_down": (4.0, going(down, [(0.45, {"head": (-12, -10, -6), "root": (0.0, 0.0, 0.065)})], 4.0, 1.0, back=36.0, flutter=12.0,
                               spread=10.0, beats=4)),
        "takeoff": (0.50, act(still, *takeoff_keys(), lead=0.7)), "land": (0.80, act(still, *land_keys(), lead=0.7)),
        "hurt": (0.34, act(water_base, *hurt_keys(), lead=0.3)),
        "death": (DEATH, dying), "death_fall": (FALLS, trailing), "death_land": (DEATH - HITS, lambda t: dying(t + HITS)),
        "revive": (1.55, clothed(one_after_another(1.55, PULL, drawn_up_keys()), 4.0)),
        "appear": (1.60, act(still, *appear_keys(), lead=0.8)),
        "cast": (0.90, act(water_base, *cast_keys(), lead=0.8)), "cast_2": (0.90, act(water_base, *cast_2_keys(), lead=0.8)),
        "channel": (3 * BEAT, channel),
        "call": (1.20, shaken(act(water_base, *call_keys(fire()), lead=0.6), 0.47, 0.35, 0.8, 9.0)),
        "call_2": (1.20, shaken(act(water_base, *call_keys(fire_2()), lead=0.6), 0.47, 0.35, 0.8, 9.0)),
        "burst": (1.70, shaken(act(water_base, *sea_keys(), lead=0.5), 0.56, 0.45, 1.2, 10.0)),
    }
    for name in drift_poses():
        out["sway_" + name] = (0.1, held_pose(name))
    # Forward is where she is most of the time, so that one is not held: the game plays it round while she flies on.
    out["sway_ahead"] = out["fly"]
    return out


def glide_through(times, values, t):
    """A smooth curve through the keys: it stops where they turn back and runs on through the ones between."""
    if t <= times[0]:
        return values[0]
    if t >= times[-1]:
        return values[-1]
    steps = [(b - a) / (q - p) for p, q, a, b in zip(times, times[1:], values, values[1:])]
    slopes = [0.0]
    for (d0, d1), (p, q, r) in zip(zip(steps, steps[1:]), zip(times, times[1:], times[2:])):
        w0, w1 = 2 * (r - q) + (q - p), (r - q) + 2 * (q - p)
        slopes.append(0.0 if d0 * d1 <= 0 else (w0 + w1) / (w0 / d0 + w1 / d1))
    slopes.append(0.0)
    i = next(k for k in range(len(times) - 1) if t <= times[k + 1])
    h = times[i + 1] - times[i]
    u = (t - times[i]) / h
    return (values[i] * (1 + 2 * u) * (1 - u) ** 2 + slopes[i] * h * u * (1 - u) ** 2
            + values[i + 1] * u * u * (3 - 2 * u) + slopes[i + 1] * h * u * u * (u - 1))


def act(base, *keys, lead=1.0):
    """A move laid over a floating pose: keys = (seconds, pose); {} is the base, and so is a bone a pose leaves out. The
    torso is ahead of the hand by LEAD."""
    times = [at for at, _ in keys]
    ready = []

    def pose(t):
        if not ready:  # not before the joints are known
            for at, shape in keys:
                # An arm the key turns by itself is not where the base would have its wrist.
                under = {k: v for k, v in base(at).items() if not (k.startswith("reach") and "upper_arm" + k[-2:] in shape)}
                whole = solved({**under, **shape})
                own = {part + side for side in (".R", ".L") if "reach" + side in shape for part in ("upper_arm", "forearm", "hand")}
                ready.append({bone: whole[bone] for bone in own | set(shape) - {"reach.R", "reach.L"}})
        now = solved(base(t))
        for bone in sorted(set().union(*ready)):
            ahead = lead * LEAD.get(bone.split(".")[0], 0.0) * min(t / times[1], 1.0)  # but they all start at once
            at = min(max(t + ahead, 0.0), times[-1])
            rest = now.get(bone, (0.0, 0.0, 0.0) if bone == "root" else (0.0, 90.0) if bone == "lies" else Quaternion())
            rows = [r.get(bone, rest) for r in ready]
            if bone in ("root", "lies"):
                now[bone] = tuple(glide_through(times, [r[c] for r in rows], at) for c in range(len(rows[0])))
                continue
            rows = [r.copy() for r in rows]
            for before, row in zip(rows, rows[1:]):
                if before.dot(row) < 0:
                    row.negate()
            now[bone] = Quaternion([glide_through(times, [r[c] for r in rows], at) for c in range(4)]).normalized()
        return now
    return pose


def shaken(pose, start, seconds, size, times_a_second=11.0):
    """The same with a tremor in it that dies away."""
    def out(t):
        now = pose(t)
        if start < t < start + seconds:
            u = (t - start) / seconds
            k = size * (1 - u) ** 2 * min(u * 8, 1)
            for i, bone in enumerate(("chest", "head", "upper_arm.R", "upper_arm.L", "forearm.R", "forearm.L")):
                w = math.sin(2 * math.pi * times_a_second * t + 1.9 * i)
                now[bone] = now[bone] @ quat((k * w, 0.6 * k * w, 0))
        return now
    return out




CLIPS = clips()


# When she is on the ground, 0 to 1 at the seconds between: her lowest point is laid on it.
DOWN = {"death": ((0.40, 0.0), (HITS + 0.08, 1.0), (DEATH, 1.0)), "death_land": ((0.0, 0.8), (0.08, 1.0), (DEATH, 1.0)), "revive": ((0.0, 1.0), (0.14, 1.0), (0.45, 0.0))}
# How thick she is where a bone begins: what touches the ground.
THICK = {"hips": 0.105, "spine": 0.085, "chest": 0.10, "head": 0.09, "upper_arm": 0.035, "forearm": 0.035, "hand": 0.03, "fingers": 0.02,
         "fingertips": 0.015, "shin": 0.085, "foot": 0.04, "shoulder": 0.05}

# The bone of a foot goes on past the spike she stands on: how far along it the point is.
SPIKE = 0.43

# Bones that turn a part of the way with the limb they sit on: the joints of metal and the shawl on her shoulders.
PARTLY = {"elbow": ("forearm", 0.5), "wrist": ("hand", 0.5), "knee": ("shin", 0.5), "ankle": ("foot", 0.5), "drape": ("upper_arm", 0.75)}


def turned(shape, name):
    """The turn of a bone, round the armature's axes."""
    limb, share = PARTLY.get(name[:-2], (name[:-2], 1.0))
    turn = shape.get(limb + name[-2:] if name[-2:] in (".R", ".L") else name, Quaternion())
    return Quaternion().slerp(turn, share) if share < 1 else turn


def lowest(skeleton):
    """Her lowest point as she is posed now, metres over the ground."""
    bpy.context.view_layer.update()
    heights = [b.head.z - THICK[b.name.split(".")[0]] for b in skeleton.pose.bones if b.name.split(".")[0] in THICK]
    spikes = [b.head.z + (b.tail.z - b.head.z) * SPIKE for b in skeleton.pose.bones if b.name.startswith("foot")]
    return min(heights + spikes + [b.tail.z for b in skeleton.pose.bones if b.name.split(".")[0] in ("fingertips", "head")])


def author(skeleton):
    bpy.context.scene.render.fps = FPS
    bones = skeleton.pose.bones
    for b in bones:
        b.rotation_mode = "QUATERNION"
        JOINTS[b.name], JOINTS[b.name + ">"] = b.bone.head_local.copy(), b.bone.tail_local.copy()
    rests = {b.name: b.bone.matrix_local.to_quaternion() for b in bones}
    data = skeleton.animation_data_create()

    def put(shape, names):
        for name in names:
            bones[name].rotation_quaternion = rests[name].inverted() @ turned(shape, name) @ rests[name]

    body = [b.name for b in bones if b.name != "root" and not b.name.startswith("cloak")]
    hem = [b.name for b in bones if b.name.startswith("cloak")]
    for name, (length, pose) in CLIPS.items():
        action = bpy.data.actions.new(name)
        data.action = action
        last = {}
        for step in range(round(length * FPS) + 1):
            t = min(step / FPS, length)
            shape = solved(pose(t))
            at = Vector(shape.get("root", (0, 0, 0)))
            put(shape, body)
            bones["root"].location = rests["root"].inverted() @ at
            if name in DOWN:
                low = lowest(skeleton)  # never under the ground, and on it while she is down
                at.z -= low * (glide_through([s for s, _ in DOWN[name]], [k for _, k in DOWN[name]], t) if low > 0 else 1.0)
                bones["root"].location = rests["root"].inverted() @ at
            drape(shape, at.z)
            put(shape, hem)
            bones["root"].keyframe_insert("location", frame=step)
            for bone in body + hem:
                b = bones[bone]
                if bone in last and last[bone].dot(b.rotation_quaternion) < 0:
                    b.rotation_quaternion = -b.rotation_quaternion
                last[bone] = b.rotation_quaternion.copy()
                b.keyframe_insert("rotation_quaternion", frame=step)
        data.action = None
        track = data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, action)
        strip.name = name
        track.mute = True
    for b in bones:
        b.rotation_quaternion = (1, 0, 0, 0)
        b.location = (0, 0, 0)
    for track in data.nla_tracks:
        track.mute = False
