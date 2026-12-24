"""The mage's animations, named after the states of AnimStates. She floats: no clip has steps in it.

author(skeleton) puts one NLA track per clip on the armature; mage.py exports them. A pose is a dictionary:

- bone -> degrees round the armature's axes, from the rest pose: +X swings what hangs down to the front and leans the
  torso back, -X leans it forward and bends a knee, -Y takes the right arm away from the body, +Z turns her to her left.
  pair() mirrors a pose of the right side to the left;
- "reach.R", "reach.L": where a wrist is, made by hand(): the arm finds its own way there (reach());
- "root": metres. "lies": how much of a floor there is under her cloak, 0 or 1, and which way it spreads on it: degrees
  from her right (0) to her back (90).

The game does the rest while it plays them, so none of it is in the clips: how far she leans into her flight
(src/client/flight_lean.gd), the cloak's swing (CharacterDef.swings; the clips only say how it hangs and flutters), and
`cast`, `call` and `channel` are laid over whatever the legs are doing (src/client/clip_layer.gd).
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

def cloak(t, period, back, flutter=4.0, spread=2.0, beats=1):
    """Each half hangs on two chains, `back` degrees away from her legs; a wave runs down it `beats` times in a period."""
    out = {}
    for side, m in ((".R", 1), (".L", -1)):
        for name, late in zip(CHAINS, (0.0, 0.12)):
            for k in range(4):
                at = 0.17 * k + late + (0.09 if m < 0 else 0.0)
                w = math.sin(2 * math.pi * (beats * t / period - at)) + 0.35 * math.sin(2 * math.pi * (2 * beats * t / period - 1.7 * at))
                bend = back * (0.62 if k == 0 else 0.13) + flutter * w * (0.25 + 0.3 * k)
                out["%s_%d%s" % (name, k, side)] = (-bend, -m * (spread * (0.6 if k == 0 else 0.15) + flutter * 0.35 * w), 0)
    return out


# It turns with her shoulders, but of their leaning it takes only what is left of this.
FREE = 0.85
# How far over the ground its bones lie, metres: the cloth is folded round them.
FOLDS = 0.07
# How far apart the chains spread on the ground, degrees.
FAN = {"cloak_in.L": 9, "cloak_out.L": 23, "cloak_in.R": -10, "cloak_out.R": -22}


def drape(shape, height):
    """Lets the cloak hang from her shoulders straight down, and lie on the ground where it reaches it. height: the root's."""
    chest_at, below = chain(shape, TORSO)
    chest = below @ shape["chest"]
    yaw = Quaternion((chest.w, 0, 0, chest.z)).normalized()
    hanging = yaw @ Quaternion().slerp(yaw.inverted() @ chest, 1 - FREE)
    lies, heading = shape.get("lies", (0.0, 90.0))
    for side in (".R", ".L"):
        for name in CHAINS:
            bones = ["%s_%d%s" % (name, k, side) for k in range(4)]
            shape[bones[0]] = chest.inverted() @ hanging @ shape[bones[0]]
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


# ---------------------------------------------------------------- hanging in the air

def wave(t, period, part="hips", ahead=0.0):
    return math.sin(2 * math.pi * (t / period - LAG[part] + ahead))


def hang(t, period, breaths=2, lift=0.05, knee=1.0, sway=1.0):
    """She breathes `breaths` times in a period and sways once; both run from the hips out to the fingers. Her weight is
    off one hip, as if she stood on something."""
    def b(part):
        return wave(t, period / breaths, part)

    def s(part, ahead=0.0):
        return sway * wave(t, period, part, ahead)

    return {
        "root": (0.012 * s("hips"), 0.008 * s("hips", 0.25), lift + 0.017 * b("hips")),
        "hips": (-2 + 1.0 * b("hips"), 3.5 + 1.3 * s("hips"), -4 + 2.6 * s("hips")),
        "spine": (1.2 * b("spine"), -3 - 0.9 * s("spine"), 2 - 1.0 * s("spine")),
        "chest": (2 + 1.7 * b("chest"), -2.5 - 0.7 * s("chest"), 3 - 1.6 * s("chest")),
        "neck": (-2 - 0.6 * b("neck"), 0.5, -0.5 * s("neck")), "head": (2 - 1.3 * b("head"), 1.5 + 0.9 * s("head"), -1 - 0.8 * s("head")),
        **pair("shoulder", 0, -1.6 * b("shoulder"), 0),
        "thigh.R": (17 * knee + 2.6 * s("thigh"), 1, 0), "shin.R": (-38 * knee - 4.5 * s("shin"), 0, 0), "foot.R": (-14 - 4 * s("foot"), 0, 0),
        "thigh.L": (3 * knee - 2.2 * s("thigh", 0.1), 3, 0), "shin.L": (-11 * knee + 3.5 * s("shin", 0.1), 0, 0),
        "foot.L": (-11 + 4 * s("foot", 0.1), 0, 0),
        "upper_arm.R": (-8 + 1.8 * b("upper_arm"), -8 - 2.2 * b("upper_arm"), 0), "forearm.R": (18 + 3.5 * b("forearm"), 0, 0),
        "hand.R": (4 + 4 * b("hand"), 5 + 2 * s("hand"), 0), **fingers(".R", 13 + 5 * b("fingers")),
        "upper_arm.L": (-5 + 1.8 * b("upper_arm"), 9 + 2.2 * b("upper_arm"), 0), "forearm.L": (20 + 3.5 * b("forearm"), 0, 0),
        "hand.L": (6 + 4 * b("hand"), -5 + 2 * s("hand"), 0), **fingers(".L", 15 - 5 * b("fingers")),
        **cloak(t, period / breaths, 9, 5.0),
    }


def idle(t):
    """The left hand is held up beside her; its fingers play as if round an ember."""
    def f(ahead=0.0):
        return wave(t, 2.0, "fingers", ahead)

    b, s = wave(t, 4.0, "hand"), wave(t, 8.0, "hand")
    out = {**hang(t, 8.0), **hand(".L", (-0.435 + 0.012 * s, 0.135 + 0.01 * b, 1.285 + 0.014 * b), (-0.2, -0.5, -1),
                                  (-0.35, 0.5, 0.75 + 0.08 * s), (0.4 + 0.1 * s, 0.05, 0.85), 18 + 7 * f())}
    out["fingertips.L"] = (0, -(26 + 11 * f(-0.12)), 0)
    out["thumb.L"] = (6 * f(0.2), 0, 0)
    return out


def weak_idle(t):
    """Bent over the hand she holds to her side, sinking and catching herself again."""
    b, sag = wave(t, 2.0, "chest"), wave(t, 4.0)
    return {**hang(t, 4.0, 2, 0.015, 1.4, 1.6), **twist(-10 + 2 * sag, -34 + 5 * b, 7), "neck": (-8, 0, 0), "head": (-10 - 2 * b, 5 * sag, 4),
            "upper_arm.R": (22 + 3 * sag, -5, 0), "forearm.R": (12, 0, 0),
            **hand(".L", (0.035, 0.125, 1.165), (-0.7, 0.35, -0.7), (1, 0.12, -0.12), (0, -1, 0), 24, held=True), **cloak(t, 4.0, 5, 3.0)}


def hover(t):
    """High up: one foot drawn up behind the other knee, the left hand held up beside her as if it carried an ember, the
    right one trailing. Never the same on both sides: she is seen from behind most of the time."""
    def b(part):
        return wave(t, 3.0, part)

    s = wave(t, 6.0, "hand")
    return {**hang(t, 6.0, 2, 0.0, 1.4, 1.5),
            "thigh.R": (31 + 3 * b("thigh"), 3, -13), "shin.R": (-78 - 5 * b("shin"), 0, 0), "foot.R": (-26 - 4 * b("foot"), 0, 0),
            "thigh.L": (-4 - 2 * b("thigh"), 2, 4), "shin.L": (-9 + 3 * b("shin"), 0, 0), "foot.L": (-22 + 4 * b("foot"), 0, 0),
            **hand(".R", (0.33 + 0.012 * s, -0.10 + 0.015 * b("hand"), 0.955 + 0.016 * b("forearm")), (0.5, -1, 0), (0.45, -0.35, -0.85 + 0.12 * b("hand")),
                   (-0.35, 0.15, -1), 15 + 6 * b("fingers"), 4),
            **hand(".L", (-0.445 + 0.014 * s, 0.10 + 0.012 * b("hand"), 1.245 + 0.022 * b("forearm")), (-0.35, -0.6, -1), (-0.55, 0.35, 0.65 + 0.1 * s),
                   (0.35 + 0.1 * s, 0.05, 0.9), 16 + 8 * b("fingers"), 4),
            **cloak(t, 3.0, 12, 8.0, 6)}


def along(t, period, sweep):
    """Going somewhere: the limbs stream behind, a slow wave runs down her. sweep: how far, 1 in full flight."""
    def w(part, ahead=0.0):
        return wave(t, period, part, ahead)

    return {
        "root": (0.008 * wave(t, period, "hips", 0.25), 0, 0.012 * w("hips")),
        "hips": (1.6 * w("hips"), 2 + 1.5 * w("hips", 0.25), -3 + 1.8 * w("hips")), "spine": (2 + 1.2 * w("spine"), -1.5, 1 - 1.2 * w("spine")),
        "chest": (4 + 1.8 * w("chest"), -1, 2 - 2.0 * w("chest")), "neck": (1 - w("neck"), 0, 0), "head": (2 - 1.5 * w("head"), 0, 0.8 * w("head")),
        "thigh.R": (24 * sweep + 3 * w("thigh"), 1.5, -6 * sweep), "shin.R": (-62 * sweep - 5 * w("shin"), 0, 0), "foot.R": (-26 - 4 * w("foot"), 0, 0),
        "thigh.L": (-7 * sweep - 3 * w("thigh", 0.15), 1.5, 0), "shin.L": (-7 * sweep + 4 * w("shin", 0.15), 0, 0), "foot.L": (-30 + 4 * w("foot"), 0, 0),
        # The arms are swept back, the hands lie on the air; the left one is a little behind the right one in all it does.
        **hand(".R", (0.31 + 0.04 * sweep + 0.012 * w("hand"), 0.02 - 0.30 * sweep, 0.99 + 0.02 * w("forearm")), (0.6, -1, 0.1),
               (0.55, -0.55 * sweep + 0.1, -0.35 + 0.22 * w("hand")), (0.1, 0.15, -1), 9 + 6 * w("fingers"), 5, held=True),
        **hand(".L", (-0.36 - 0.03 * sweep - 0.012 * w("hand", 0.12), 0.08 - 0.26 * sweep, 1.05 + 0.02 * w("forearm", 0.12)), (-0.6, -1, 0.1),
               (-0.6, -0.4 * sweep + 0.1, -0.15 + 0.22 * w("hand", 0.12)), (-0.1, 0.15, -1), 11 + 6 * w("fingers", 0.12), 5, held=True),
        **cloak(t, period, 14 * sweep, 4 + 13 * sweep, 4, round((0.9 + 1.1 * sweep) * period)),  # the wind: the springs take half of it
    }


def fly_up(t):
    w = wave(t, 1.6)
    return {**along(t, 1.6, 0.5), "root": (0, 0, 0.0), "chest": (9 + 1.5 * w, 0, 0), "neck": (3, 0, 0), "head": (8, 0, 0),
            "thigh.R": (5 + 2 * w, -1, 0), "shin.R": (-13 - 3 * w, 0, 0), "thigh.L": (-3, 1.5, 0), "shin.L": (-5, 0, 0), **pair("foot", -30),
            **hand(".R", (0.27 + 0.01 * w, -0.13, 0.95), (0.5, -1, 0), (0.35, 0.25, -0.9), (0, -0.25, -1), -4, held=True),
            **hand(".L", (-0.29 - 0.01 * w, -0.10, 0.96), (-0.5, -1, 0), (-0.35, 0.25, -0.9), (0, -0.25, -1), -4, held=True), **cloak(t, 1.6, 4, 13.0, 0, 3)}


def fly_down(t):
    """The arms brake like wings, the cloak flares."""
    w, late = wave(t, 1.2), wave(t, 1.2, "hand")
    return {**hang(t, 2.4, 2, 0.0, 1.8), "chest": (-7 + 1.5 * w, 0, 0), "neck": (-4, 0, 0), "head": (-7, 0, 0),
            "upper_arm.R": (-6 + 3 * w, -58 - 5 * w, 0), "upper_arm.L": (-8 + 3 * w, 55 + 5 * w, 0),
            "forearm.R": (24, -14 - 5 * late, 0), "forearm.L": (26, 14 + 5 * late, 0), "hand.R": (0, -16 - 9 * late, 0), "hand.L": (0, 16 + 9 * late, 0),
            **fingers(".R", -6 + 6 * late), **fingers(".L", -6 + 6 * late), **cloak(t, 1.2, 40, 14.0, 14, 3)}


def stunned(t):
    """She hangs from what holds her up like a puppet with loose strings."""
    a, b = wave(t, 4.0), wave(t, 4.0, "hips", 0.25)
    return {**hang(t, 4.0, 2, 0.0, 1.1, 2.0), "hips": (-4 + 2 * a, 3 * b, 3 * a), "spine": (-8 + 2 * b, 2 * a, 0), "chest": (-16 + 3 * a, 5 * b, 0),
            "neck": (-14, 5 * wave(t, 4.0, "neck"), 0), "head": (-18 + 4 * wave(t, 2.0, "head"), 9 * wave(t, 4.0, "head"), 6 * b),
            "upper_arm.R": (24 + 4 * wave(t, 4.0, "upper_arm"), -4, 0), "upper_arm.L": (22 + 5 * wave(t, 4.0, "upper_arm", 0.2), 4, 0),
            "forearm.R": (6 + 5 * wave(t, 4.0, "forearm"), 0, 0), "forearm.L": (8 + 5 * wave(t, 4.0, "forearm", 0.2), 0, 0),
            **pair("hand", -4), **fingers(".R", 20), **fingers(".L", 22), **cloak(t, 4.0, 6, 3.0)}


# ---------------------------------------------------------------- things done once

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
                whole = solved({**base(at), **shape})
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


# The hand comes back to the shoulder and pushes the fire straight ahead: it leaves the palm at RELEASE.
RELEASE = 0.18
PUSH_BACK = {**twist(-42, -4), "shoulder.R": (0, 4, -8), **hand(".R", (0.30, -0.10, 1.30), (0.5, -1, -0.3), (-0.1, 0.45, 1), (0, 1, -0.4), 36, 10),
             **hand(".L", (-0.10, 0.50, 1.37), (-1, 0, -0.6), (0.15, 1, 0.15), (0.1, 0.1, -1), -4)}
PUSH = {**twist(36, -8), "shoulder.R": (0, 0, 8), **hand(".R", (0.09, 0.58, 1.44), (0.6, 0, -1), (0.05, 0.55, 0.85), (0, 0.85, -0.55), -14, -8),
        **hand(".L", (-0.36, -0.26, 1.16), (-0.4, -1, 0.1), (-0.2, -0.25, -1), (0.8, 0.3, -0.2), 22)}
PUSH_ON = {**PUSH, **twist(42, -10), **hand(".R", (0.09, 0.61, 1.42), (0.6, 0, -1), (0.05, 0.6, 0.8), (0, 0.8, -0.6), -16, -8)}
PUSH_KICKS = {**PUSH, **twist(24, 3), **hand(".R", (0.16, 0.46, 1.57), (0.7, 0, -1), (0.1, 0.2, 1), (0, 1, 0.1), 8)}
cast = act(hover, (0.0, {}), (0.09, PUSH_BACK), (RELEASE, PUSH), (0.24, PUSH_ON), (0.35, PUSH_KICKS), (0.66, {}))

# The same fire, thrown backhanded out of a turn: the arm comes across her and whips open.
SWEEP_BACK = {**twist(40, -10), "shoulder.R": (0, 0, 12), **hand(".R", (-0.15, 0.27, 1.40), (0.4, 0.6, -0.7), (-1, 0, 0.3), (0, -1, 0.1), 38, 10),
              **hand(".L", (-0.36, -0.20, 1.14), (-0.5, -1, 0), (-0.3, -0.2, -1), (0.9, 0.2, 0), 18)}
SWEEP = {**twist(-8, -3), **hand(".R", (0.17, 0.46, 1.47), (0.8, 0, -0.7), (0.12, 1, 0.12), (-0.6, 0, 0.8), -12, -8),
         **hand(".L", (-0.26, 0.10, 1.08), (-0.8, -0.8, 0), (0.1, 0.6, -0.6), (0.9, 0, -0.1), 20)}
SWEPT = {**twist(-34, 4), **hand(".R", (0.53, 0.20, 1.52), (0.3, -0.7, -0.7), (0.85, 0.45, 0.25), (-0.1, 0.5, 0.85), 2),
         **hand(".L", (-0.20, 0.26, 1.14), (-1, -0.4, -0.2), (0.4, 0.8, -0.2), (0.5, -0.1, -0.8), 16)}
cast_2 = act(hover, (0.0, {}), (0.09, SWEEP_BACK), (RELEASE, SWEEP), (0.28, SWEPT), (0.66, {}))

# Blood is driven out of her for as long as she holds it: the right palm is thrust ahead, the left hand is drawn back like an
# archer's. Each beat of the heart throws her back and closes that hand (its two knocks as in mods/core/mage_beam.gdshader).
BEAT = 1.0 / 1.5


def knock(t):
    u = (t / BEAT) % 1.0
    return math.exp(-((u - 0.14) / 0.09) ** 2) + 0.5 * math.exp(-((u - 0.42) / 0.11) ** 2)


def channel(t):
    k, s, f = knock(t), wave(t, 3 * BEAT), wave(t, 1.5 * BEAT, "fingers")
    back = 0.055 * k
    return {**hover(0.0), **twist(43 - 9 * k + 1.5 * s, -12 + 10 * k, 2 * s), "root": (0, -0.02 * k, 0.03 + 0.012 * s),
            "shoulder.R": (0, -5 * k, 9 - 4 * k), "shoulder.L": (0, 4, -8 + 3 * k),
            **hand(".R", (0.13 + 0.006 * s, 0.585 - back, 1.45 + 0.35 * back), (0.7, 0, -1), (0.05, 0.42 - 0.16 * k, 0.9), (0, 0.9, -0.4), -12 - 8 * k + 3 * f, -10),
            **hand(".L", (-0.50 - 0.02 * k, -0.20 - 0.05 * k + 0.01 * s, 1.52 + 0.03 * k), (-0.3, -0.5, -1), (-0.5, -0.1, 0.85), (0.55, 0.75, 0.1), 26 + 24 * k + 4 * f, 6),
            # Braced in the air: one leg ahead, the other thrown back.
            "thigh.L": (34 - 3 * k, 2, 0), "shin.L": (-62 + 4 * k, 0, 0), "foot.L": (-20, 0, 0),
            "thigh.R": (-17 - 4 * k, 4, 0), "shin.R": (-20 - 6 * k, 0, 0), "foot.R": (-32, 0, 0)}


# She plunges a hand to the ground beside her, takes hold of the fire under it and tears it up in a wide arc; at CALL_AT the
# hand is on high, runes round it, and she is bent back by it.
CALL_AT = 0.45
WING = hand(".L", (-0.50, -0.26, 1.50), (-0.3, -0.7, -0.8), (-0.8, -0.35, 0.35), (0.1, 0.4, -0.9), -2)
PLUNGE = {**twist(-20, -36, 20), "root": (0.02, 0, -0.10), "shoulder.R": (0, 8, 6), **WING,
          **hand(".R", (0.40, 0.24, 0.80), (0.9, -0.6, 0.3), (0.2, 0.45, -0.85), (-0.1, -0.7, -0.5), -8, -10),
          "thigh.R": (62, 0, -6), "shin.R": (-108, 0, 0), "thigh.L": (14, 3, 0), "shin.L": (-58, 0, 0), **pair("foot", -28)}
GRIP = {**PLUNGE, **twist(-25, -41, 23), "root": (0.03, 0, -0.14), **hand(".R", (0.41, 0.20, 0.78), (0.9, -0.6, 0.3), (0.2, 0.3, -0.95), (-0.1, -0.85, -0.3), 64, 18)}
RAISE = {**twist(17, 27, -9), "root": (0, 0, 0.13), "shoulder.R": (0, -14, 0), **hand(".R", (0.33, 0.10, 1.83), (0.6, -0.5, -0.5), (0.2, -0.05, 1), (-0.7, 0.6, 0.2), -10, -12),
         **hand(".L", (-0.42, -0.24, 1.02), (-0.5, -1, 0), (-0.55, -0.3, -0.7), (0.3, 0.2, -1), -6),
         "thigh.R": (-6, 2, 0), "shin.R": (-16, 0, 0), "thigh.L": (-14, -1, 0), "shin.L": (-30, 0, 0), **pair("foot", -34)}
RAISE_ON = {**RAISE, **twist(22, 34, -11), "root": (0, 0, 0.18), **hand(".R", (0.32, 0.03, 1.86), (0.6, -0.5, -0.5), (0.15, -0.2, 1), (-0.6, 0.75, 0.2), -14, -14)}
HELD = {**RAISE, **twist(6, 11, -3), "root": (0, 0, 0.08), **hand(".R", (0.41, 0.17, 1.60), (0.5, -0.3, -1), (0.3, 0.2, 0.9), (-0.7, 0.3, 0.6), 30, 4),
        "thigh.R": (12, 2, -6), "shin.R": (-46, 0, 0), "thigh.L": (-6, 1, 0), "shin.L": (-16, 0, 0)}
call = shaken(act(hover, (0.0, {}), (0.19, PLUNGE), (0.30, GRIP), (CALL_AT, RAISE), (0.54, RAISE_ON), (0.80, HELD), (1.20, {}), lead=1.4), 0.46, 0.34, 2.2, 13.0)

# The same fire driven out by a blow: both fists go up over her head and come down on the ground.
LOFT = {**twist(0, 27), "root": (0, 0, 0.12), "neck": (4, 0, 0), "head": (4, 0, 0), **pair("shoulder", 0, -14, 0),
        **both((0.15, -0.04, 1.84), (1, 0.1, -0.2), (-0.15, -0.3, 1), (-0.8, 0.5, 0), 30, 8),
        "thigh.R": (6, 2, 0), "shin.R": (-58, 0, 0), "thigh.L": (-4, 2, 0), "shin.L": (-44, 0, 0), **pair("foot", -34)}
LOFT_ON = {**LOFT, **twist(0, 37), "root": (0, 0, 0.17), **both((0.14, -0.13, 1.81), (1, 0.1, -0.1), (-0.15, -0.6, 0.8), (-0.8, 0.3, 0.3), 52, 14),
           "shin.R": (-78, 0, 0), "shin.L": (-66, 0, 0)}
SLAM = {**twist(0, -44), "root": (0, 0, -0.10), "neck": (6, 0, 0), "head": (4, 0, 0), **pair("shoulder", 0, 6, 6),
        **both((0.27, 0.40, 0.84), (1, -0.5, 0.4), (0.3, 0.75, -0.5), (0.05, 0.25, -1), -12, -10),
        "thigh.R": (58, 2, -5), "shin.R": (-96, 0, 0), "thigh.L": (34, -2, 0), "shin.L": (-88, 0, 0), **pair("foot", -26)}
SLAM_ON = {**SLAM, **twist(0, -53), "root": (0, 0, -0.16), **both((0.36, 0.34, 0.79), (1, -0.5, 0.4), (0.55, 0.6, -0.45), (0.1, 0.2, -1), -16, -12)}
LIFTS = {**twist(0, -8), "root": (0, 0, 0.04), **both((0.44, 0.20, 1.12), (0.6, -1, 0), (0.6, 0.6, 0.1), (0, 0.3, -1), 4),
         "thigh.R": (26, 2, -8), "shin.R": (-66, 0, 0), "thigh.L": (4, 1, 0), "shin.L": (-28, 0, 0)}
call_2 = shaken(act(hover, (0.0, {}), (0.18, LOFT), (0.30, LOFT_ON), (CALL_AT, SLAM), (0.52, SLAM_ON), (0.82, LIFTS), (1.20, {}), lead=1.2), 0.45, 0.32, 2.6, 13.0)

# She gathers the blood from all round with both arms, closes over it, rising, and is thrown open by it at BURST_AT; then she
# holds the sea down under her palms. The whole body does it.
BURST_AT = 0.50
GATHERS = {**twist(0, 20), "root": (0, 0, 0.05), "neck": (-6, 0, 0), "head": (-10, 0, 0), **pair("shoulder", 0, -4, -6),
           **both((0.56, 0.10, 1.12), (0.4, -1, 0), (0.85, 0.35, -0.15), (-0.1, 0.35, 0.95), 4), "thigh.R": (10, -3, 0), "shin.R": (-40, 0, 0),
           "thigh.L": (-4, 3, 0), "shin.L": (-24, 0, 0), **pair("foot", -32)}
HUG = {**hand(".R", (-0.075, 0.135, 1.30), (0.7, 0.5, -0.9), (-0.7, 0.05, 0.75), (-0.1, -1, 0), 30, held=True),
       **hand(".L", (0.075, 0.17, 1.27), (-0.7, 0.5, -0.9), (0.7, 0.05, 0.75), (0.1, -1, 0), 30, held=True), **pair("shoulder", 0, 4, 10)}
CURL = {**twist(14, -62), "root": (0, 0, 0.30), "hips": (-20, 0, 6), "neck": (-8, 0, 0), "head": (-16, 0, 0), **HUG,
        "thigh.R": (74, 0, 0), "shin.R": (-116, 0, 0), "thigh.L": (62, 0, 0), "shin.L": (-108, 0, 0), **pair("foot", -30)}
COIL = {**CURL, **twist(20, -74), "root": (0, 0, 0.35), "hips": (-24, 0, 8), "neck": (-9, 0, 0), "head": (-19, 0, 0), "thigh.R": (82, 0, 0), "shin.R": (-124, 0, 0),
        "thigh.L": (72, 0, 0), "shin.L": (-116, 0, 0)}
OPEN = {**twist(0, 38), "root": (0, 0, 0.52), "neck": (8, 0, 0), "head": (15, 0, 0), **pair("shoulder", 0, -12, -8),
        **hand(".R", (0.60, -0.06, 1.72), (0.3, -0.7, -0.7), (0.85, -0.1, 0.5), (-0.1, 0.9, 0.4), -16, -14),
        **hand(".L", (-0.62, -0.04, 1.66), (-0.3, -0.7, -0.7), (-0.9, -0.1, 0.45), (0.1, 0.9, 0.4), -16, -14),
        "thigh.R": (4, -15, 0), "shin.R": (-34, 0, 0), "thigh.L": (-16, 9, 0), "shin.L": (-12, 0, 0), **pair("foot", -36)}
OPEN_ON = {**OPEN, **twist(0, 50), "root": (0, 0, 0.60), "neck": (8, 0, 0), "head": (18, 0, 0), "thigh.R": (-2, -17, 0), "shin.R": (-42, 0, 0), "thigh.L": (-22, 10, 0)}
PRESSES = {**OPEN, **twist(0, 14), "root": (0, 0, 0.50), "neck": (0, 0, 0), "head": (0, 0, 0), **pair("shoulder", 0, 2, 4),
           **hand(".R", (0.53, 0.20, 1.30), (0.6, -0.7, 0.3), (0.75, 0.55, 0.15), (0, 0.2, -1), -10, -8),
           **hand(".L", (-0.54, 0.22, 1.26), (-0.6, -0.7, 0.3), (-0.75, 0.55, 0.15), (0, 0.2, -1), -10, -8),
           "thigh.R": (22, 0, -8), "shin.R": (-60, 0, 0), "thigh.L": (-6, 3, 0), "shin.L": (-14, 0, 0)}
PRESSES_ON = {**PRESSES, **twist(0, 6), "root": (0, 0, 0.36), **hand(".R", (0.50, 0.23, 1.16), (0.6, -0.7, 0.3), (0.75, 0.55, 0.1), (0, 0.15, -1), -6, -6),
              **hand(".L", (-0.51, 0.25, 1.13), (-0.6, -0.7, 0.3), (-0.75, 0.55, 0.1), (0, 0.15, -1), -6, -6)}
burst = shaken(act(hover, (0.0, {}), (0.17, GATHERS), (0.36, CURL), (0.44, COIL), (BURST_AT, OPEN), (0.60, OPEN_ON), (0.92, PRESSES), (1.22, PRESSES_ON), (1.70, {}), lead=0.6),
               0.50, 0.55, 3.4, 12.0)

JOLT = {"hips": (6, 0, -4), "spine": (9, 0, -7), "chest": (17, 3, -13), "neck": (-6, 0, 4), "head": (-20, -6, 12), **pair("shoulder", 0, -8),
        **pair("upper_arm", 20, -28), **pair("forearm", 44)}
hurt = act(hover, (0.0, {}), (0.06, JOLT), (0.17, {"spine": (-3, 0, 2), "chest": (-7, 0, 4), "head": (5, 0, -3)}), (0.40, {}), lead=0.3)

takeoff = act(fly_up, (0.0, hang(0, 8.0)), (0.10, {**twist(0, -20), "root": (0, 0, -0.07), "thigh.R": (52, 0, 0), "shin.R": (-88, 0, 0), "thigh.L": (36, 2, 0),
                                                   "shin.L": (-68, 0, 0), **pair("upper_arm", 26, -22), **pair("forearm", 50)}),
              (0.26, {**twist(0, 24), "root": (0, 0, 0.03), **pair("upper_arm", -24, -20), "thigh.R": (0, -1, 0), "shin.R": (-6, 0, 0)}), (0.50, {}))
land = act(idle, (0.0, fly_down(0)), (0.16, {**twist(0, -22), "root": (0, 0, 0.0), "thigh.R": (46, 0, 0), "shin.R": (-82, 0, 0), "thigh.L": (30, 3, 0), "shin.L": (-60, 0, 0),
                                             **pair("upper_arm", 2, -40), **pair("forearm", 26), **pair("hand", 34)}),
           (0.42, {"root": (0, 0, 0.07), "chest": (4, 0, 0)}), (0.80, {}))

# What held her up is gone: she drops on her knees, sways and goes over on her side.
FLUNG = {**twist(-24, 36), "neck": (-4, 0, 4), "head": (-16, -6, 10), **pair("shoulder", 0, -8), "upper_arm.R": (26, -52, 0), "upper_arm.L": (14, 44, 0),
         **pair("forearm", 40), "thigh.R": (14, -4, 0), "shin.R": (-40, 0, 0)}
GIVES = {"hips": (-6, 0, 0), "spine": (4, 0, 0), "chest": (10, 0, -4), "neck": (4, 0, 0), "head": (10, 0, 0), "upper_arm.R": (6, -44, 0),
         "upper_arm.L": (2, 40, 0), **pair("forearm", 26), **pair("thigh", 30, -3), **pair("shin", -84), **pair("foot", -34)}
KNEES = {"root": (0, 0, -0.5), "lies": (1.0, 90.0), "hips": (-4, 0, 0), "spine": (-7, 0, 0), "chest": (-17, 0, 3), "neck": (-12, 0, 0), "head": (-22, 0, 4),
         "upper_arm.R": (20, -10, 0), "upper_arm.L": (18, 9, 0), **pair("forearm", 10), **pair("hand", -6), **fingers(".R", 22), **fingers(".L", 24),
         **pair("thigh", 16, -5), **pair("shin", -112), **pair("foot", -42)}
SWAYS = {**KNEES, "hips": (6, 6, -6), "spine": (2, 6, -4), "chest": (-6, 9, -6), "neck": (-4, 8, 0), "head": (-12, 14, -4), "upper_arm.R": (8, -16, 0)}
TIPS = {**KNEES, "lies": (1.0, 62.0), "hips": (2, -44, 10), "spine": (-6, -12, 6), "chest": (-10, -12, 10), "neck": (-6, -8, 0), "head": (-10, -14, 8),
        "upper_arm.R": (52, -6, 0), "forearm.R": (30, 0, 0), "upper_arm.L": (26, 26, 0), "thigh.R": (30, -4, 0), "shin.R": (-96, 0, 0),
        "thigh.L": (22, 4, 0), "shin.L": (-104, 0, 0)}
# On her left side, one hand open ahead of her on the ground, the other where it fell.
LIES = {"root": (0, 0, -0.85), "lies": (1.0, 30.0), "hips": (-12, -82, 16), "spine": (-6, -4, 8), "chest": (-10, -5, 12), "neck": (-8, 0, 0), "head": (-14, -4, 10),
        "shoulder.R": (0, 0, 8), **hand(".R", (-0.24, 0.41, 0.905), (0.4, 0.1, 1), (0.35, 1, 0.08), (0, 0.05, -1), 7),
        **hand(".L", (-0.66, 0.34, 0.892), (1, 0.3, 0.02), (-0.75, 0.7, 0), (0.1, 0, 1), 26), "thigh.R": (34, 4, 0), "shin.R": (-62, 0, 0),
        "thigh.L": (46, -1, 0), "shin.L": (-78, 0, 0), **pair("foot", -36)}
LANDS = {**LIES, "neck": (-6, -6, 0), "head": (-6, -14, 14), "chest": (-6, -9, 12)}


def still(t):
    return {**hang(0, 8.0), **cloak(0, 4.0, 6, 0.0, 4), "lies": (0.0, 90.0)}


death = act(still, (0.0, {}), (0.11, FLUNG), (0.36, GIVES), (0.56, KNEES), (0.86, SWAYS), (1.16, TIPS), (1.40, LANDS), (1.60, LIES), (2.0, LIES), lead=0.8)

# The fire lifts her by the chest, the limbs hang; then it is hers again.
LIFTED = {"root": (0, 0, -0.34), "lies": (1.0, 60.0), "hips": (26, -30, 8), "spine": (12, -6, 0), "chest": (20, -6, 0), "neck": (10, 0, 0), "head": (24, 0, 0),
          "upper_arm.R": (-34, -18, 0), "upper_arm.L": (-30, 20, 0), **pair("forearm", 10), **pair("hand", -20), **fingers(".R", 18), **fingers(".L", 18),
          "thigh.R": (-8, -3, 0), "shin.R": (-46, 0, 0), "thigh.L": (4, 4, 0), "shin.L": (-62, 0, 0), **pair("foot", -36)}
RISEN = {**twist(0, 34), "root": (0, 0, 0.10), "neck": (6, 0, 0), "head": (14, 0, 0), "upper_arm.R": (-20, -46, 0),
         "upper_arm.L": (-18, 44, 0), **pair("forearm", 12), **pair("hand", -16), **fingers(".R", -6), **fingers(".L", -6), "thigh.R": (4, -3, 0),
         "shin.R": (-26, 0, 0), "thigh.L": (-4, 3, 0), "shin.L": (-14, 0, 0), **pair("foot", -32)}
WAKES = {**twist(0, -14), "root": (0, 0, 0.06), "neck": (-4, 0, 0), "head": (-4, 0, 0), **pair("upper_arm", 8, -26), **pair("forearm", 38),
         **fingers(".R", 40), **fingers(".L", 40)}
revive = act(still, (0.0, LIES), (0.12, LIES), (0.52, LIFTED), (0.88, RISEN), (1.14, WAKES), (1.55, {}))

# She comes down wrapped in herself and opens.
WRAPPED = {**CURL, **twist(0, -48), "neck": (-8, 0, 0), "head": (-14, 0, 0), "root": (0, 0, 0.55), "thigh.R": (40, 2, 0), "shin.R": (-80, 0, 0), "thigh.L": (26, -2, 0),
           "shin.L": (-62, 0, 0), **pair("foot", -34)}
UNFOLDS = {**OPEN, **twist(0, 20), "root": (0, 0, 0.03), "neck": (4, 0, 0), "head": (8, 0, 0), **hand(".R", (0.52, 0.10, 1.30), (0.4, -0.8, -0.5), (0.8, 0.3, -0.3), (0, 0.5, -0.8), 0),
           **hand(".L", (-0.52, 0.12, 1.28), (-0.4, -0.8, -0.5), (-0.8, 0.3, -0.3), (0, 0.5, -0.8), 0)}
appear = act(idle, (0.0, WRAPPED), (0.45, {**WRAPPED, "root": (0, 0, 0.16)}), (0.80, UNFOLDS), (1.60, {}))

# name -> (seconds, pose at t); the looping ones end where they begin.
CLIPS = {
    "idle": (8.0, idle), "weak_idle": (4.0, weak_idle), "walk": (4.0, lambda t: along(t, 4.0, 0.35)), "run": (2.4, lambda t: along(t, 2.4, 0.65)),
    "hover": (6.0, hover), "fly": (2.0, lambda t: along(t, 2.0, 1.0)), "fly_up": (1.6, fly_up), "fly_down": (2.4, fly_down),
    "takeoff": (0.50, takeoff), "land": (0.80, land), "stunned": (4.0, stunned), "hurt": (0.40, hurt), "death": (2.0, death),
    "revive": (1.55, revive), "appear": (1.60, appear),
    "cast": (0.66, cast), "cast_2": (0.66, cast_2), "channel": (3 * BEAT, channel), "call": (1.20, call), "call_2": (1.20, call_2), "burst": (1.70, burst),
}

# When she is on the ground, 0 to 1 at the seconds between: her lowest point is laid on it.
DOWN = {"death": ((0.40, 0.0), (0.56, 1.0), (2.0, 1.0)), "revive": ((0.0, 1.0), (0.14, 1.0), (0.45, 0.0))}
# How thick she is where a bone begins: what touches the ground.
THICK = {"hips": 0.105, "spine": 0.085, "chest": 0.10, "head": 0.09, "upper_arm": 0.035, "forearm": 0.035, "hand": 0.03, "fingers": 0.02,
         "fingertips": 0.015, "shin": 0.085, "foot": 0.04, "shoulder": 0.05}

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
    return min(heights + [b.tail.z for b in skeleton.pose.bones if b.name.split(".")[0] in ("foot", "fingertips", "head")])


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
