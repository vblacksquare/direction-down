"""The mage's animations, named after the states of AnimStates. She floats: no clip has steps in it.

author(skeleton) puts one NLA track per clip on the armature; mage.py exports them. A pose is bone -> degrees round
the armature's axes, from the rest pose: +X swings what hangs down to the front, -X leans the torso forward and bends a
knee, -Y takes the right arm away from the body. pair() mirrors a pose of the right side to the left.
"""

import math

import bpy
from mathutils import Euler, Quaternion, Vector

FPS = 30
STEP = 2  # frames between keys


def pair(bone, x=0.0, y=0.0, z=0.0):
    return {bone + ".R": (x, y, z), bone + ".L": (x, -y, -z)}


def wave(t, period, phase=0.0):
    return math.sin(2 * math.pi * (t / period - phase))


def ease(t, a, b):
    u = min(max((t - a) / (b - a), 0.0), 1.0)
    return u * u * (3 - 2 * u)


def cloak(t, period, back, sway=5.0, spread=0.0):
    """The cloak trails `back` degrees behind her; the wave runs down it. One period is a whole number of waves."""
    out = {}
    for side, m in ((".R", 1), (".L", -1)):
        for chain, late in (("in", 0.0), ("out", 0.12)):
            for k in range(4):
                w = wave(t, period, 0.16 * k + late + (0.07 if m < 0 else 0.0))
                bend = back * (0.62 if k == 0 else 0.15) + sway * w * (0.35 + 0.35 * k)
                out["cloak_%s_%d%s" % (chain, k, side)] = (-bend, -m * (spread * (0.6 if k == 0 else 0.2) + sway * 0.25 * w), 0)
    return out


def fingers(curl):
    return {**pair("fingers", 0, curl, 0), **pair("fingertips", 0, curl * 1.2, 0)}


def floating(t, period, lift=0.05, knee=1.0):
    """Hanging in the air, breathing: what the standing clips and the casts are built on."""
    b, late = wave(t, period), wave(t, period, 0.2)
    return {
        "root": (0, 0, lift + 0.016 * b),
        "hips": (-3 + 1.0 * late, 0, 0), "spine": (1.5 * b, 0, 0), "chest": (2 + 1.5 * late, 0, 0),
        "neck": (-2, 0, 0), "head": (2 - 1.5 * b, 0, 0),
        "thigh.R": (16 * knee + 2 * late, -2, 0), "shin.R": (-34 * knee - 3 * late, 0, 0), "foot.R": (-14, 0, 0),
        "thigh.L": (3 * knee + 1.5 * b, 3, 0), "shin.L": (-12 * knee - 2 * b, 0, 0), "foot.L": (-10, 0, 0),
        **pair("upper_arm", -6 + 2 * late, -9 - 2 * b), **pair("forearm", 20 + 3 * late, 0), **pair("hand", 6, 6),
        **fingers(14 + 3 * b), **cloak(t, period, 9, 4.0, 0),
    }


def idle(t):
    return floating(t, 4.0)


def weak_idle(t):
    b = wave(t, 2.0)
    return {**floating(t, 2.0, 0.02, 1.3), "chest": (-14 + 3 * b, 0, 0), "neck": (-10, 0, 0), "head": (-10, 0, 0),
            "upper_arm.R": (10, -4, 0), "upper_arm.L": (34, 8, 0), "forearm.L": (78, 0, -30)}


def hover(t):
    p = floating(t, 3.0, 0.0, 1.35)
    return {**p, **pair("upper_arm", -10 + 2 * wave(t, 3.0), -22 - 4 * wave(t, 3.0)), **pair("forearm", 30, 0),
            **pair("hand", 4, 14), **cloak(t, 3.0, 14, 6.0, 3)}


def glide(lean, period, back):
    """Over the ground or through the air: she leans into it, the legs and the cloak trail."""
    def pose(t):
        b, late = wave(t, period), wave(t, period, 0.25)
        return {
            "root": (0, 0, 0.05 + 0.012 * b), "hips": (-lean + 1.5 * late, 0, 1.5 * b), "spine": (lean * 0.12, 0, 0),
            "chest": (lean * 0.18 + 1.5 * b, 0, -2 * b), "neck": (lean * 0.25, 0, 0), "head": (lean * 0.35, 0, 0),
            "thigh.R": (lean * 0.30 + 8 + 2 * b, -2, 0), "shin.R": (-26 - lean * 0.5, 0, 0), "foot.R": (-22, 0, 0),
            "thigh.L": (-lean * 0.05 + 2 * late, 2, 0), "shin.L": (-10 - 2 * late, 0, 0), "foot.L": (-22, 0, 0),
            **pair("upper_arm", -lean * 0.45 + 2 * late, -12 - lean * 0.12), **pair("forearm", 14 + 2 * b, 0),
            **pair("hand", -8, 8), **fingers(10), **cloak(t, period, back, 7.0, 1),
        }
    return pose


def fly_up(t):
    p = glide(8, 1.2, 4)(t)
    return {**p, "root": (0, 0, 0), "thigh.R": (6, -1, 0), "shin.R": (-16, 0, 0), "chest": (8, 0, 0), "head": (6, 0, 0),
            **pair("upper_arm", -16, -10), **pair("forearm", 8, 0), **cloak(t, 1.2, 2, 5.0, -4)}


def fly_down(t):
    b = wave(t, 1.0)
    p = floating(t, 1.0, 0.0, 1.7)
    return {**p, "chest": (-6, 0, 0), "head": (-8, 0, 0), **pair("upper_arm", -4, -52 - 4 * b), **pair("forearm", 22, -10),
            **pair("hand", 0, -12), **cloak(t, 1.0, 62, 8.0, 14)}


def mix(a, b, u):
    out = {}
    for k in set(a) | set(b):
        va, vb = a.get(k, (0, 0, 0)), b.get(k, (0, 0, 0))
        out[k] = tuple(x + (y - x) * u for x, y in zip(va, vb))
    return out


def over(base, *keys):
    """A move laid over a floating pose: keys = (seconds, pose), eased from one to the next; {} is the base."""
    def pose(t):
        now = base(t)
        shapes = [(at, {**now, **p}) for at, p in keys]
        for (t0, p0), (t1, p1) in zip(shapes[:-1], shapes[1:]):
            if t <= t1:
                return mix(p0, p1, ease(t, t0, t1))
        return shapes[-1][1]
    return pose


def calm(t):
    return hover(t)


# The hand comes back to the hip and throws the fire straight ahead: it leaves the palm at RELEASE.
RELEASE = 0.18
WIND = {"chest": (4, 0, -24), "spine": (0, 0, -8), "head": (0, 0, 22), "upper_arm.R": (-34, -26, 0), "forearm.R": (88, 0, 0),
        "hand.R": (20, 0, 0), "fingers.R": (0, 40, 0), "upper_arm.L": (30, 24, 0), "forearm.L": (40, 0, 0)}
THROW = {"chest": (-8, 0, 26), "spine": (-2, 0, 8), "head": (4, 0, -26), "upper_arm.R": (92, -6, 0), "forearm.R": (8, 0, 0),
         "hand.R": (46, 0, 0), "fingers.R": (0, -12, 0), "fingertips.R": (0, -8, 0), "upper_arm.L": (-34, 26, 0),
         "forearm.L": (46, 0, 0)}
cast = over(calm, (0.0, {}), (0.09, WIND), (RELEASE, THROW), (0.32, THROW), (0.60, {}))

# The hand goes up, runes round it: she calls something out of the ground or the sky. It comes at 0.45.
RAISE = {"chest": (10, 0, 10), "head": (12, 0, -6), "upper_arm.R": (66, 0, -42), "forearm.R": (96, 0, 0),
         "hand.R": (-38, 0, 0), "fingers.R": (0, -6, 0), "upper_arm.L": (-20, 34, 0), "forearm.L": (34, 0, 0),
         "thigh.R": (34, -2, 0), "shin.R": (-62, 0, 0)}
DROP = {**RAISE, "chest": (-14, 0, 14), "head": (4, 0, -10), "upper_arm.R": (74, -14, 0), "forearm.R": (14, 0, 0), "hand.R": (30, 0, 0)}
call = over(calm, (0.0, {}), (0.26, RAISE), (0.36, RAISE), (0.46, DROP), (0.62, DROP), (0.95, {}))

# Both arms are pulled in and thrown open: the blood bursts out of her.
GATHER = {"hips": (-14, 0, 0), "chest": (-20, 0, 0), "head": (-14, 0, 0), **pair("upper_arm", 44, 10), **pair("forearm", 96, 0, 34),
          **pair("fingers", 0, 50), **pair("thigh", 44, 0), **pair("shin", -78, 0)}
OPEN = {"hips": (6, 0, 0), "chest": (20, 0, 0), "head": (14, 0, 0), **pair("upper_arm", 14, -82), **pair("forearm", 12, -10),
        **pair("hand", -20, 0), **pair("fingers", 0, -10), **pair("thigh", -4, -4), **pair("shin", -14, 0)}
burst = over(calm, (0.0, {}), (0.18, GATHER), (0.24, GATHER), (0.34, OPEN), (0.55, OPEN), (0.95, {}))

JOLT = {"chest": (18, 0, -12), "head": (-16, 0, 8), "hips": (8, 0, 0), **pair("upper_arm", 22, -30), **pair("forearm", 46, 0)}
hurt = over(calm, (0.0, {}), (0.07, JOLT), (0.36, {}))

takeoff = over(fly_up, (0.0, floating(0, 4.0)), (0.12, {**GATHER, "chest": (-8, 0, 0)}), (0.30, {}), (0.45, {}))


def stunned(t):
    a, b = wave(t, 2.0), wave(t, 2.0, 0.25)
    p = floating(t, 2.0, 0.0, 1.2)
    return {**p, "chest": (-18 + 4 * a, 5 * b, 0), "neck": (-12, 6 * a, 0), "head": (-16 + 4 * b, 8 * a, 0),
            **pair("upper_arm", 12 + 4 * a, -5), **pair("forearm", 16, 0)}


KNEEL = {"root": (0, 0.02, -0.54), "hips": (-6, 0, 0), "chest": (-24, 0, 0), "head": (-22, 0, 0), **pair("thigh", 22, 0),
         **pair("shin", -112, 0), **pair("foot", -40, 0), **pair("upper_arm", 16, -8), **pair("forearm", 14, 0),
         **{"cloak_%s_%d%s" % (c, k, s): (-8, 0, 0) for c in ("in", "out") for k in range(4) for s in (".R", ".L")}}
LIE = {"root": (0, 0.25, -0.84), "hips": (-86, 0, 10), "chest": (-4, 0, 6), "head": (8, 0, 40), "thigh.R": (6, -6, 0),
       "shin.R": (-20, 0, 0), "thigh.L": (-2, 8, 0), "shin.L": (-6, 0, 0), **pair("foot", -30, 0),
       "upper_arm.R": (150, -30, 0), "forearm.R": (30, 0, 0), "upper_arm.L": (-4, 42, 0), "forearm.L": (6, 0, 0)}


def still(t):
    return {**floating(0, 4.0), **cloak(0, 4.0, 6, 0.0, 6)}


REST = {**LIE, **cloak(0, 1.0, -10, 0.0, 16)}
death = over(still, (0.0, {}), (0.18, JOLT), (0.75, KNEEL), (0.95, KNEEL), (1.55, REST), (1.8, REST))
revive = over(still, (0.0, REST), (0.25, REST), (0.75, KNEEL), (1.35, {}))

# name -> (seconds, pose at t); the looping ones end where they begin.
CLIPS = {
    "idle": (4.0, idle), "weak_idle": (2.0, weak_idle), "walk": (2.0, glide(9, 2.0, 20)), "run": (1.6, glide(18, 1.6, 34)),
    "hover": (3.0, hover), "fly": (1.6, glide(40, 1.6, 40)), "fly_up": (1.2, fly_up), "fly_down": (1.0, fly_down),
    "takeoff": (0.45, takeoff), "stunned": (2.0, stunned), "hurt": (0.36, hurt), "death": (1.8, death), "revive": (1.35, revive),
    "cast": (0.60, cast), "call": (0.95, call), "burst": (0.95, burst),
}


# Bones that turn a part of the way with the limb they sit on: the joints of metal and the shawl on her shoulders.
PARTLY = {"elbow": ("forearm", 0.5), "wrist": ("hand", 0.5), "knee": ("shin", 0.5), "ankle": ("foot", 0.5), "drape": ("upper_arm", 0.75)}


def turned(shape, name):
    """The turn of a bone, round the armature's axes."""
    limb, share = PARTLY.get(name[:-2], (name[:-2], 1.0))
    q = Euler([math.radians(a) for a in shape.get(limb + name[-2:], (0, 0, 0))]).to_quaternion()
    return Quaternion().slerp(q, share)


def author(skeleton):
    bpy.context.scene.render.fps = FPS
    bones = skeleton.pose.bones
    for b in bones:
        b.rotation_mode = "QUATERNION"
    data = skeleton.animation_data_create()
    for name, (length, pose) in CLIPS.items():
        action = bpy.data.actions.new(name)
        data.action = action
        last = {}
        frames = list(range(0, round(length * FPS), STEP)) + [round(length * FPS)]
        for frame in frames:
            shape = pose(min(frame / FPS, length))
            for b in bones:
                rest = b.bone.matrix_local.to_3x3()
                if b.name == "root":  # its three numbers are metres, not degrees
                    b.location = rest.inverted() @ Vector(shape.get("root", (0, 0, 0)))
                    b.keyframe_insert("location", frame=frame)
                    continue
                q = (rest.inverted() @ turned(shape, b.name).to_matrix() @ rest).to_quaternion()
                if b.name in last and last[b.name].dot(q) < 0:
                    q.negate()
                last[b.name] = q
                b.rotation_quaternion = q
                b.keyframe_insert("rotation_quaternion", frame=frame)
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
