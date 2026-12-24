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


def composed(t, period):
    """How she holds herself when nothing is asked of her: tall, the chin up, her hands behind her, her breath quiet and her
    head turning slowly from one side to the other, once in a period."""
    def b(part, ahead=0.0):
        return wave(t, period / 2, part, ahead)

    def s(part, ahead=0.0):
        return wave(t, period, part, ahead)

    return {"root": (0.007 * s("hips"), 0.005 * s("hips", 0.25), 0.012 * b("hips")),
            "hips": (-1 + 0.5 * b("hips"), 2.0 + 0.8 * s("hips"), -4 + 1.2 * s("hips")), "spine": (1.5 + 0.7 * b("spine"), -1.5, 1.5 - 0.5 * s("spine")),
            "chest": (4 + 1.3 * b("chest"), -1, 2.5 - 0.6 * s("chest")), "neck": (1 - 0.3 * b("neck"), 0, 2.5 * s("neck", -0.05)),
            "head": (2 - 0.7 * b("head"), 1.5 + 1.8 * s("head", 0.2), 1 + 7 * s("head")),
            **folded(b("shoulder"), b("hand"))}


def idle(t):
    """Standing: her weight on the left leg, the right knee drawn in before it, its toes barely touching."""
    def s(part, ahead=0.0):
        return wave(t, 8.0, part, ahead)

    def b(part):
        return wave(t, 4.0, part)

    return {**composed(t, 8.0), "root": (0.007 * s("hips"), 0.005 * s("hips", 0.25), 0.05 + 0.012 * b("hips")),
            "thigh.L": (-1 - 0.5 * s("thigh"), -0.4, 0), "shin.L": (-3 + 0.8 * s("shin"), 0, 0), "foot.L": (-12 + 1.5 * s("foot"), 0, 0),
            "thigh.R": (10 + 1.2 * s("thigh", 0.1), 0.8, 0), "shin.R": (-24 - 1.5 * s("shin", 0.1), 0, 0), "foot.R": (-30 - 2 * s("foot", 0.1), 0, 0),
            **cloak(t, 4.0, 9, 4.0)}


def weak_idle(t):
    """Bent, sinking and catching herself again: the right arm has dropped, the left hand has not left the small of her back."""
    b, sag = wave(t, 2.0, "chest"), wave(t, 4.0)
    return {**hang(t, 4.0, 2, 0.015, 1.4, 1.6), **twist(-10 + 2 * sag, -30 + 5 * b, 7), "neck": (-8, 0, 0), "head": (-10 - 2 * b, 5 * sag, 4),
            "upper_arm.R": (14 + 3 * sag, -20, 0), "forearm.R": (12, 0, 0),
            **{key: value for key, value in folded().items() if key.endswith(".L")}, **cloak(t, 4.0, 5, 3.0)}


def folded(rise=0.0, late=0.0):
    """Both hands behind her at the small of the back, the left one round the right wrist: that is how she is carried through
    the air. rise and late: her breath, and the same later: the arms go with it, barely."""
    return {**pair("shoulder", 0, -1.5 + 1.2 * rise, -13),
            # The fingers go out behind the wrist they hold, not down: curled, they sank into her as she leant.
            **hand(".L", (-0.070, -0.212 - 0.003 * rise, 1.082 + 0.006 * late), (-0.42, -1, 0.05), (1, -0.30, -0.20), (-0.05, 1, -0.05),
                   12 + 3 * late, 16, held=True),
            **hand(".R", (0.028, -0.160 - 0.003 * rise, 1.078 + 0.006 * late), (0.42, -1, 0.05), (-0.42, -0.04, -0.91), (0.2, -1, -0.05),
                   18 + 3 * late, -20, held=True)}


def hover(t):
    """High up, still: her hands behind her, one long leg under her, the other knee drawn a little forward, both toes
    pointed."""
    def b(part, ahead=0.0):
        return wave(t, 4.0, part, ahead)

    return {**composed(t, 8.0),
            "thigh.L": (-1 - 0.8 * b("thigh"), -0.5, 0), "shin.L": (-5 + 1.2 * b("shin"), 0, 0), "foot.L": (-22 + 2 * b("foot"), 0, 0),
            "thigh.R": (15 + 1.4 * b("thigh"), 0.6, 0), "shin.R": (-36 - 2.0 * b("shin"), 0, 0), "foot.R": (-30 - 2.5 * b("foot"), 0, 0),
            **cloak(t, 4.0, 10, 5.0, 3)}


def along(t, period, sweep):
    """Going somewhere: one line from the crown to the toes, the hands behind her, the legs together and a slow wave running
    down them. sweep: how far, 1 in full flight."""
    def w(part, ahead=0.0):
        return wave(t, period, part, ahead)

    return {
        "root": (0, 0, 0.010 * w("hips")),
        "hips": (0.7 * w("hips"), 1.0, -2.5 + 0.7 * w("hips")), "spine": (3 + 0.6 * w("spine"), -0.6, 0.8), "chest": (6 + 0.9 * w("chest"), -0.3, 1.5 - 0.7 * w("chest")),
        "neck": (1 - 0.4 * w("neck"), 0, 0), "head": (2 - 0.7 * w("head"), 0.8, 0.6 * w("head")),
        **folded(w("shoulder"), w("hand")),
        "thigh.L": (-2 * sweep - 1.2 * w("thigh"), -0.7, 0), "shin.L": (-4 - 3 * sweep + 1.6 * w("shin"), 0, 0), "foot.L": (-24 - 6 * sweep + 2.5 * w("foot"), 0, 0),
        "thigh.R": (4 + 3 * sweep + 1.2 * w("thigh"), 0.7, 0), "shin.R": (-12 - 8 * sweep - 2.0 * w("shin"), 0, 0), "foot.R": (-28 - 6 * sweep - 2.5 * w("foot"), 0, 0),
        **cloak(t, period, 14 * sweep, 4 + 9 * sweep, 4, round((0.45 + 0.55 * sweep) * period)),  # the wind: the springs take half of it
    }


def fly_up(t):
    """She goes up like an arrow: the chin raised, the legs straight and together."""
    w = wave(t, 3.2)
    return {**along(t, 3.2, 0.5), "root": (0, 0, 0.0), "chest": (8 + 1.0 * w, 0, 0), "neck": (4, 0, 0), "head": (9 - 0.8 * w, 0, 0),
            "thigh.R": (3 + 1.2 * w, 0.8, 0), "shin.R": (-9 - 2 * w, 0, 0), "thigh.L": (-2, -0.8, 0), "shin.L": (-4, 0, 0), **pair("foot", -36),
            **cloak(t, 3.2, 4, 12.0, 0, 4)}


def fly_down(t):
    """She comes down looking where she goes, one knee drawn up as if for a step, the cloak flaring behind."""
    w = wave(t, 3.2)
    return {**along(t, 3.2, 0.3), "root": (0, 0, 0.0), "hips": (-3, 1.0, -3), "chest": (-3 + 1.0 * w, -0.3, 2), "neck": (-4, 0, 0), "head": (-8 - 0.8 * w, 1, 0),
            "thigh.L": (2, -0.6, 0), "shin.L": (-10 - 1.5 * w, 0, 0), "foot.L": (-34, 0, 0),
            "thigh.R": (26 + 1.2 * w, 0.8, 0), "shin.R": (-52 - 2 * w, 0, 0), "foot.R": (-34, 0, 0),
            **cloak(t, 3.2, 36, 12.0, 10, 4)}


def stunned(t):
    """She hangs from what holds her up like a puppet with loose strings."""
    a, b = wave(t, 4.0), wave(t, 4.0, "hips", 0.25)
    return {**hang(t, 4.0, 2, 0.0, 1.1, 2.0), "hips": (-4 + 2 * a, 3 * b, 3 * a), "spine": (-8 + 2 * b, 2 * a, 0), "chest": (-16 + 3 * a, 5 * b, 0),
            "neck": (-14, 5 * wave(t, 4.0, "neck"), 0), "head": (-18 + 4 * wave(t, 2.0, "head"), 9 * wave(t, 4.0, "head"), 6 * b),
            "upper_arm.R": (8 + 4 * wave(t, 4.0, "upper_arm"), -20, 0), "upper_arm.L": (6 + 5 * wave(t, 4.0, "upper_arm", 0.2), 20, 0),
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


# Her spells are one precise gesture: the hand leaves the small of her back, draws its line and goes back there. It always
# goes round by her side, never through her. OUT and HOME are those two places on the way: a clip begins at OUT, and the
# blend into it carries the hand there.
OUT = hand(".R", (0.36, -0.08, 1.13), (0.7, -1, 0), (0.25, 0.1, -1), (0.25, -0.9, -0.2), 8, -8)
HOME = hand(".R", (0.31, -0.17, 1.09), (0.7, -1, 0), (-0.4, -0.05, -1), (0.1, -1, -0.1), 16, -8)
# The left one, when both are needed.
OUT_TWO = both((0.36, -0.08, 1.13), (0.7, -1, 0), (0.25, 0.1, -1), (0.25, -0.9, -0.2), 8, -8)
HOME_TWO = both((0.31, -0.17, 1.09), (0.7, -1, 0), (-0.4, -0.05, -1), (0.1, -1, -0.1), 16, -8)

# The fire of an item: drawn up to the shoulder and set free by the tips of the fingers. It leaves them at RELEASE.
RELEASE = 0.18
RISING = {**twist(4, 0), **hand(".R", (0.33, 0.19, 1.27), (0.8, -0.6, -0.4), (0.05, 0.7, 0.1), (-0.15, 0.4, -0.9), 10, -8)}
PRESENT = {**twist(24, -3), "shoulder.R": (0, 0, 7), **hand(".R", (0.13, 0.54, 1.44), (0.8, 0, -0.6), (-0.05, 0.75, 0.65), (0, 0.65, -0.75), -8, -10)}
PRESENT_ON = {**PRESENT, **twist(27, -4), **hand(".R", (0.12, 0.56, 1.45), (0.8, 0, -0.6), (-0.05, 0.6, 0.8), (0, 0.8, -0.6), -12, -10)}
cast = act(hover, (0.0, OUT), (0.10, RISING), (RELEASE, PRESENT), (0.34, PRESENT_ON), (0.56, {**OUT, **twist(8)}), (0.73, HOME), (0.90, {}), lead=0.7)

# The same, opened outward: from before her breast the hand is carried aside, palm up, as if showing what has been done.
ACROSS = {**twist(20, -2), **hand(".R", (0.00, 0.27, 1.32), (0.8, 0.1, -0.7), (-0.85, 0.4, 0.3), (0, -0.3, 1), 14, -6)}
OFFER = {**twist(2, -1), **hand(".R", (0.24, 0.48, 1.38), (0.8, -0.2, -0.6), (0.1, 1, 0.1), (-0.2, -0.1, 1), -6, -12)}
OPENED = {**twist(-18, 3), **hand(".R", (0.53, 0.20, 1.42), (0.3, -0.5, -0.8), (0.95, 0.3, 0.1), (-0.1, 0.15, 1), -10, -14)}
cast_2 = act(hover, (0.0, OUT), (0.09, ACROSS), (RELEASE, OFFER), (0.34, OPENED), (0.56, {**OUT, **twist(-6)}), (0.73, HOME), (0.90, {}), lead=0.7)

# Blood is driven out of her for as long as she holds it: the right arm is one long line to the palm, the left hand stays
# behind her. Each beat of the heart moves her a little and closes the fingers (its two knocks as in mods/core/mage_beam.gdshader).
BEAT = 1.0 / 1.5


def knock(t):
    u = (t / BEAT) % 1.0
    return math.exp(-((u - 0.14) / 0.09) ** 2) + 0.5 * math.exp(-((u - 0.42) / 0.11) ** 2)


def channel(t):
    k, s, f = knock(t), wave(t, 3 * BEAT), wave(t, 1.5 * BEAT, "fingers")
    back = 0.028 * k
    return {**hover(0.0), **twist(30 - 4 * k + 1.0 * s, -5 + 4 * k, 1.5 * s), "root": (0, -0.012 * k, 0.012 * s),
            "shoulder.R": (0, -2 * k, 8 - 3 * k),
            **hand(".R", (0.13 + 0.004 * s, 0.56 - back, 1.43 + 0.3 * back), (0.8, 0, -0.6), (-0.03, 0.48 - 0.12 * k, 0.88), (0, 0.88, -0.48),
                   -10 + 16 * k + 2 * f, -10),
            # Long and quiet under it: one knee a little forward.
            "thigh.L": (-5 - 1.5 * k, -0.5, 0), "shin.L": (-8 - 2 * k, 0, 0), "foot.L": (-26, 0, 0),
            "thigh.R": (15 - 2 * k, 0.8, 0), "shin.R": (-34 + 2 * k, 0, 0), "foot.R": (-30, 0, 0)}


# The fire round her: both hands leave her back, lift wide like wings and at CALL_AT press down at her sides, palms to
# the ground, one knee drawn up: the fire stands up round her.
CALL_AT = 0.45
LIFT = {**twist(0, 10), "neck": (3, 0, 0), "head": (7, 0, 0), "root": (0, 0, 0.06), **pair("shoulder", 0, -5, -3),
        **both((0.50, 0.06, 1.50), (0.3, -0.6, -0.8), (0.9, 0.05, 0.4), (-0.35, 0.2, 0.92), -8, -14),
        "thigh.R": (8, 1, 0), "shin.R": (-20, 0, 0), "thigh.L": (16, -0.5, 0), "shin.L": (-36, 0, 0), **pair("foot", -34)}
PRESS = {**twist(0, -6), "neck": (-2, 0, 0), "head": (-6, 0, 0), "root": (0, 0, 0.12),
         **both((0.46, 0.14, 1.03), (0.7, -1, 0.2), (0.8, 0.35, 0.15), (0, -0.1, -1), -8, -12),
         "thigh.R": (0, 1, 0), "shin.R": (-6, 0, 0), "thigh.L": (34, -1, 0), "shin.L": (-72, 0, 0), **pair("foot", -36)}
PRESS_ON = {**PRESS, **twist(0, -8), "root": (0, 0, 0.15), "head": (-8, 0, 0),
            **both((0.50, 0.10, 0.99), (0.7, -1, 0.2), (0.85, 0.3, 0.2), (0, -0.1, -1), -12, -12)}
SETTLE = {**twist(0, 2), "root": (0, 0, 0.04), **both((0.44, 0.02, 1.18), (0.6, -1, -0.2), (0.6, 0.15, -0.75), (0, -0.4, -0.9), 4, -10)}
call = shaken(act(hover, (0.0, OUT_TWO), (0.24, LIFT), (CALL_AT, PRESS), (0.66, PRESS_ON), (0.90, SETTLE), (1.06, HOME_TWO), (1.20, {}), lead=0.8),
              0.46, 0.3, 0.7, 11.0)

# The same, called by one hand: it rises from her side in a slow arc, turns over her head and the fire answers it.
ASIDE = {**twist(-8, -2, 3), "root": (0, 0, 0.02), **hand(".R", (0.55, 0.06, 1.28), (0.3, -1, -0.3), (0.95, 0.15, -0.2), (0, 0, -1), 6, -12),
         "thigh.R": (18, 1, 0), "shin.R": (-40, 0, 0), **pair("foot", -32)}
CROWN = {**twist(8, 13, -5), "neck": (3, 0, 0), "head": (9, 0, 0), "root": (0, 0, 0.12), "shoulder.R": (0, -14, 0),
         **hand(".R", (0.20, 0.08, 1.88), (1, -0.15, 0.1), (-0.85, 0.1, 0.45), (-0.3, 0.15, 0.94), -6, -10),
         "thigh.R": (2, 1, 0), "shin.R": (-10, 0, 0), "thigh.L": (30, -1, 0), "shin.L": (-64, 0, 0), **pair("foot", -36)}
CROWN_ON = {**CROWN, **twist(10, 16, -6), "root": (0, 0, 0.15), "head": (12, 0, 0),
            **hand(".R", (0.17, 0.02, 1.91), (1, -0.15, 0.1), (-0.8, -0.05, 0.6), (-0.45, 0.15, 0.88), -12, -10)}
LOWERS = {**twist(-4, 2), "root": (0, 0, 0.04), **hand(".R", (0.52, 0.02, 1.34), (0.4, -1, -0.2), (0.8, 0.1, -0.55), (0, -0.2, -1), 4, -12)}
call_2 = shaken(act(hover, (0.0, OUT), (0.24, ASIDE), (CALL_AT, CROWN), (0.66, CROWN_ON), (0.90, LOWERS), (1.06, HOME), (1.20, {}), lead=0.8),
                0.45, 0.3, 0.7, 11.0)

# The sea of blood: she gathers it in her hands before her breast, bows over it, and at BURST_AT opens her whole self; then
# she lays her palms over the sea and lets it lie.
BURST_AT = 0.50
CUPPED = {**twist(0, -8), "neck": (-5, 0, 0), "head": (-10, 0, 0), "root": (0, 0, 0.10), **pair("shoulder", 0, 0, 5),
          **both((0.14, 0.29, 1.24), (0.85, -0.2, -0.5), (-0.55, 0.65, 0.35), (-0.25, 0.1, 0.96), 16, -6),
          "thigh.R": (30, 1, 0), "shin.R": (-62, 0, 0), "thigh.L": (8, -1, 0), "shin.L": (-24, 0, 0), **pair("foot", -32)}
BOWED = {**CUPPED, **twist(0, -22), "neck": (-8, 0, 0), "head": (-16, 0, 0), "root": (0, 0, 0.18), "hips": (-8, 0, 0),
         **both((0.11, 0.25, 1.27), (0.85, -0.2, -0.5), (-0.5, 0.45, 0.65), (-0.6, -0.5, 0.6), 30, 2),
         "thigh.R": (44, 1, 0), "shin.R": (-84, 0, 0), "thigh.L": (16, -1, 0), "shin.L": (-40, 0, 0)}
OPEN = {**twist(0, 26), "neck": (6, 0, 0), "head": (13, 0, 0), "root": (0, 0, 0.42), "hips": (2, 0, 0), **pair("shoulder", 0, -10, -8),
        **both((0.60, -0.03, 1.66), (0.2, -0.6, -0.8), (0.88, -0.05, 0.48), (-0.25, 0.75, 0.6), -14, -16),
        "thigh.R": (16, 1, 0), "shin.R": (-38, 0, 0), "thigh.L": (-10, -0.8, 0), "shin.L": (-8, 0, 0), **pair("foot", -38)}
OPEN_ON = {**OPEN, **twist(0, 32), "root": (0, 0, 0.48), "head": (16, 0, 0),
           **both((0.59, -0.07, 1.71), (0.2, -0.6, -0.8), (0.85, -0.15, 0.55), (-0.35, 0.8, 0.5), -16, -16)}
PRESSES = {**twist(0, 4), "neck": (-2, 0, 0), "head": (-6, 0, 0), "root": (0, 0, 0.34), **pair("shoulder", 0, 0, 2),
           **both((0.52, 0.18, 1.20), (0.5, -0.8, 0.2), (0.7, 0.65, 0.1), (0, 0.15, -1), -8, -10),
           "thigh.R": (20, 1, 0), "shin.R": (-46, 0, 0), "thigh.L": (-4, -0.8, 0), "shin.L": (-12, 0, 0), **pair("foot", -36)}
PRESSES_ON = {**PRESSES, "root": (0, 0, 0.24), **both((0.49, 0.20, 1.09), (0.5, -0.8, 0.2), (0.65, 0.65, -0.05), (0, 0.1, -1), -4, -8)}
burst = shaken(act(hover, (0.0, OUT_TWO), (0.25, CUPPED), (0.37, BOWED), (BURST_AT + 0.02, OPEN), (0.72, OPEN_ON), (1.02, PRESSES), (1.28, PRESSES_ON),
                   (1.52, HOME_TWO), (1.70, {}), lead=0.6), 0.50, 0.45, 1.2, 10.0)

# A blow: the right shoulder gives, back and down, and she turns her face from it; only her torso and head move, the game
# keeps her hands where they are. It has to read from behind, so it twists and tilts more than it bows.
JOLT = {"hips": (2, 0, -3), "spine": (5, -9, -11), "chest": (10, -16, -21), "neck": (-4, 3, 13), "head": (-10, 6, 28),
        "shoulder.R": (0, 18, -22), "shoulder.L": (0, -4, -6)}
hurt = act(hover, (0.0, {}), (0.06, JOLT), (0.11, {**JOLT, "head": (-12, 7, 32)}), (0.22, {"chest": (-2, 3, 3), "head": (1, -1, -3)}),
           (0.34, {}), lead=0.3)

takeoff = act(fly_up, (0.0, idle(0.0)), (0.12, {**twist(0, -12), "head": (-6, 0, 0), "root": (0, 0, -0.06), "thigh.R": (40, 0.8, 0), "shin.R": (-72, 0, 0),
                                                "thigh.L": (28, -0.8, 0), "shin.L": (-54, 0, 0), **pair("foot", -28)}),
              (0.28, {**twist(0, 16), "head": (12, 0, 0), "root": (0, 0, 0.02), "thigh.R": (0, 0.8, 0), "shin.R": (-6, 0, 0),
                      "thigh.L": (-2, -0.8, 0), "shin.L": (-4, 0, 0), **pair("foot", -38)}), (0.50, {}))
land = act(idle, (0.0, fly_down(0.0)), (0.18, {**twist(0, -12), "head": (-7, 0, 0), "root": (0, 0, 0.0), "thigh.R": (36, 1, 0), "shin.R": (-66, 0, 0),
                                              "thigh.L": (22, -0.8, 0), "shin.L": (-46, 0, 0), **pair("foot", -24)}),
           (0.46, {"root": (0, 0, 0.07), "chest": (5, 0, 0)}), (0.80, {}))

# What held her up is gone: she drops on her knees, sways and goes over on her side.
FLUNG = {**twist(-24, 36), "neck": (-4, 0, 4), "head": (-16, -6, 10), **pair("shoulder", 0, -8), "upper_arm.R": (26, -52, 0), "upper_arm.L": (14, 44, 0),
         **pair("forearm", 40), **pair("hand", -8), **fingers(".R", 8), **fingers(".L", 10), "thigh.R": (14, -4, 0), "shin.R": (-40, 0, 0)}
GIVES = {"hips": (-6, 0, 0), "spine": (4, 0, 0), "chest": (10, 0, -4), "neck": (4, 0, 0), "head": (10, 0, 0), "upper_arm.R": (6, -44, 0),
         "upper_arm.L": (2, 40, 0), **pair("forearm", 26), **pair("hand", -4), **fingers(".R", 16), **fingers(".L", 18), **pair("thigh", 30, -3), **pair("shin", -84), **pair("foot", -34)}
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
    return {**idle(0.0), **cloak(0, 4.0, 6, 0.0, 4), "lies": (0.0, 90.0)}


death = act(still, (0.0, {}), (0.05, OUT_TWO), (0.14, FLUNG), (0.36, GIVES), (0.56, KNEES), (0.86, SWAYS), (1.16, TIPS), (1.40, LANDS), (1.60, LIES), (2.0, LIES), lead=0.8)

# The fire lifts her by the chest, the limbs hang; then it is hers again.
LIFTED = {"root": (0, 0, -0.34), "lies": (1.0, 60.0), "hips": (26, -30, 8), "spine": (12, -6, 0), "chest": (20, -6, 0), "neck": (10, 0, 0), "head": (24, 0, 0),
          "upper_arm.R": (-34, -18, 0), "upper_arm.L": (-30, 20, 0), **pair("forearm", 10), **pair("hand", -20), **fingers(".R", 18), **fingers(".L", 18),
          "thigh.R": (-8, -3, 0), "shin.R": (-46, 0, 0), "thigh.L": (4, 4, 0), "shin.L": (-62, 0, 0), **pair("foot", -36)}
RISEN = {**twist(0, 34), "root": (0, 0, 0.10), "neck": (6, 0, 0), "head": (14, 0, 0), "upper_arm.R": (-20, -46, 0),
         "upper_arm.L": (-18, 44, 0), **pair("forearm", 12), **pair("hand", -16), **fingers(".R", -6), **fingers(".L", -6), "thigh.R": (4, -3, 0),
         "shin.R": (-26, 0, 0), "thigh.L": (-4, 3, 0), "shin.L": (-14, 0, 0), **pair("foot", -32)}
WAKES = {**twist(0, -14), "root": (0, 0, 0.06), "neck": (-4, 0, 0), "head": (-4, 0, 0), **pair("upper_arm", 8, -26), **pair("forearm", 38),
         **fingers(".R", 40), **fingers(".L", 40)}
revive = act(still, (0.0, LIES), (0.12, LIES), (0.52, LIFTED), (0.88, RISEN), (1.12, WAKES), (1.28, OUT_TWO), (1.42, HOME_TWO), (1.55, {}))

# She comes down folded in herself, her hands crossed on her breast, opens like a flower and puts them behind her.
HUG = {**hand(".R", (-0.085, 0.175, 1.31), (0.8, 0.25, -0.9), (-0.65, -0.05, 0.75), (-0.1, -1, 0), 24, -6, held=True),
       **hand(".L", (0.085, 0.215, 1.26), (-0.8, 0.25, -0.9), (0.65, -0.05, 0.75), (0.1, -1, 0), 24, -6, held=True), **pair("shoulder", 0, 2, 7)}
WRAPPED = {**twist(0, -16), "neck": (-9, 0, 0), "head": (-17, 0, 0), "root": (0, 0, 0.55), "thigh.R": (38, 1, 0), "shin.R": (-76, 0, 0),
           "thigh.L": (14, -1, 0), "shin.L": (-36, 0, 0), **pair("foot", -36), **HUG}
UNFOLDS = {**twist(0, 14), "neck": (4, 0, 0), "head": (8, 0, 0), "root": (0, 0, 0.08),
           **both((0.56, 0.12, 1.30), (0.3, -0.7, -0.7), (0.9, 0.25, -0.2), (0, 0.4, 0.9), -8, -14),
           "thigh.R": (14, 1, 0), "shin.R": (-32, 0, 0), "thigh.L": (-5, -0.6, 0), "shin.L": (-10, 0, 0), **pair("foot", -36)}
appear = act(idle, (0.0, WRAPPED), (0.45, {**WRAPPED, "root": (0, 0, 0.18)}), (0.92, UNFOLDS), (1.24, {**OUT_TWO, "root": (0, 0, 0.06)}), (1.42, HOME_TWO),
             (1.60, {}), lead=0.8)

def ready(t):
    """Ready for the run: she has called her fire and holds it, hanging there and breathing, her face turning a little."""
    def w(part, period=4.0, ahead=0.0):
        return wave(t, period, part, ahead)

    out, late = w("hips", 8.0), w("hand")
    return {**hover(0.0), **PRESS, **twist(1.5 * out, -7 + 1.8 * w("chest")),
            "head": (-6 - 1.2 * w("head"), 1.5 * out, 4 * w("head", 8.0)), "root": (0.010 * out, 0, 0.13 + 0.022 * w("hips")),
            **both((0.48, 0.12, 1.01 + 0.016 * late), (0.7, -1, 0.2), (0.82, 0.32, 0.18), (0, -0.1, -1), -10 + 4 * w("fingers"), -12),
            "thigh.L": (34 + 1.5 * w("thigh"), -1, 0), "shin.L": (-72 - 2.5 * w("shin"), 0, 0), "shin.R": (-6 - 1.5 * w("shin"), 0, 0),
            **pair("foot", -36 - 2 * w("foot")), **cloak(t, 4.0, 9, 5.0)}


# name -> (seconds, pose at t); the looping ones end where they begin.
CLIPS = {
    "idle": (8.0, idle), "weak_idle": (4.0, weak_idle), "walk": (4.8, lambda t: along(t, 4.8, 0.35)), "run": (4.0, lambda t: along(t, 4.0, 0.65)),
    "hover": (8.0, hover), "fly": (3.6, lambda t: along(t, 3.6, 1.0)), "fly_up": (3.2, fly_up), "fly_down": (3.2, fly_down),
    "takeoff": (0.50, takeoff), "land": (0.80, land), "stunned": (4.0, stunned), "ready": (8.0, ready), "hurt": (0.34, hurt), "death": (2.0, death),
    "revive": (1.55, revive), "appear": (1.60, appear),
    "cast": (0.90, cast), "cast_2": (0.90, cast_2), "channel": (3 * BEAT, channel), "call": (1.20, call), "call_2": (1.20, call_2), "burst": (1.70, burst),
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
