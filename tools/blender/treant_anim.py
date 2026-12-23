"""Animations of the Rotten Tree (treant.py), baked by vat.py.

Poses are computed here and the vertices moved by them (no armature): the hips carry the chest, the chest the arms and
the head; arms and legs are solved by two-segment IK from where the hands and feet should be; the bark bends at the
joints, a vertex being held by two bones. What is heavy or loose follows late (FOLLOW), and what hangs hangs straight
down and trails behind (the moss and the vines).
Blender space: front +Y, up +Z, the creature's right is +X.

The clips of the telegraphed attacks are named after the "anim" of the attack definitions (mods/core/boss.gd),
their windup matching the attack's, with a socket where it strikes: the game lines that moment up with the
telegraph, so a changed windup still lands in step. `idle@2`, `walk@3` and the like are how it stands and walks when
hurt (EnemyDef.bearings).
"""

import json
import math
import os

import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector

import treant as g
import vat

IDLE_TIME = 6.0
IDLE_TIMES = {1: IDLE_TIME, 2: 4.0, 3: 3.2}
WALK_TIME = 1.6
WALK_STRIDE = 2.75
WALK_DUTY = 0.64
ARRIVAL = 2.6  # the windups of the attacks in mods/core/boss.gd, and their recoveries
ARRIVAL_END = 0.9
SWIPE = 0.95
SWIPE_END = 0.75
SLAM = 1.35
SLAM_LOOP = 0.6
SLAM_END = 0.7
VINES = 1.5
VINES_LOOP = 1.2
VINES_END = 0.7
ROAR_TIME = 2.2
STAGGER_TIME = 1.1
DEATH_TIME = 5.2

SIDES = g.SIDES
TURNS = ("roll", "yaw", "twist", "lean", "look", "tilt", "sway")  # change sign in a mirrored pose
# What follows late: bone -> (what carries it, where it turns, seconds behind, how much of the way it stays behind).
FOLLOW = {
    "crown": ("head", g.CROWN, 0.22, 0.75),
    "bough": ("chest", g.BOUGH, 0.16, 0.6),
    "branch": ("chest", g.BRANCH, 0.28, 0.9),
}
# Each arm's fingers trail its forearm.
TRAIL = 0.1
# Death: what breaks off, when, and how it goes: (bones, second it breaks, drift m/s, turn axis, turn radians/s).
BREAKS = (
    (("crown",), 1.15, (-2.4, -1.4, 1.6), (1.0, -0.6, 0.0), 1.7),
    (("bough",), 1.9, (2.8, -0.8, 1.2), (0.0, 1.0, 0.2), 1.8),
    (("fore_l", "hand_l", "fingers_l"), 2.45, (-1.9, 1.0, 0.8), (0.2, -1.0, 0.0), 1.2),
    (("branch",), 3.05, (1.6, -2.2, 0.8), (-1.0, 0.3, 0.0), 1.2),
    (("head", "jaw", "eye_r", "eye_l"), 3.5, (0.5, 2.4, 1.6), (-1.0, -0.25, 0.1), 2.0),
    (("fore_r", "hand_r", "fingers_r"), 4.2, (1.5, 0.8, 0.5), (0.0, 1.0, 0.3), 0.9),
)
GRAVITY = 11.0
# The lowest points of each hand and its fingers in the rest pose (Rig fills it): a hand that only hangs from the body
# must not go through the ground when the body sinks.
TIPS = {side: [] for side in SIDES}
# Seconds over which what follows late comes to rest at the end of a clip that returns to standing: the cross-fade to
# the next clip is far shorter than the lag.
SETTLE = 0.4


def _smooth(x):
    return x * x * (3 - 2 * x)


EASE = {"smooth": _smooth, "in": lambda x: x * x, "out": lambda x: 1 - (1 - x) * (1 - x), "snap": lambda x: x ** 3,
        "heave": lambda x: x * x * x * (x * (6 * x - 15) + 10), "linear": lambda x: x}


def _window(t, start, peak, end):
    """0 before `start`, 1 at `peak`, 0 after `end`, smooth all the way."""
    if t <= start or t >= end:
        return 0.0
    return _smooth((t - start) / (peak - start)) if t < peak else _smooth((end - t) / (end - peak))


def _ring(t, start, decay, rate):
    """The shudder after a blow at `start`: a swing that dies out."""
    u = t - start
    return 0.0 if u <= 0.0 else math.sin(u * rate) * math.exp(-u * decay)


# ---------------------------------------------------------------- posing


def _rest():
    """How it stands: hunched, the long arm hanging, the club a little forward."""
    pose = {
        "lift": 0.0,  # the whole tree off the ground, or down in it
        "offset": Vector(), "pitch": 0.0, "roll": 0.0, "yaw": 0.0,  # hips (+ pitch: leans back)
        "bend": 0.0, "twist": 0.0, "lean": 0.0,  # chest about the waist
        "head": 0.0, "look": 0.0, "tilt": 0.0, "jaw": 0.0,
        "nod": 0.0, "sway": 0.0,  # the crown, against the head
        "heart": 1.0, "eyes": 1.0,  # how much of the light is there
    }
    for side, s in SIDES.items():
        pose["hand_" + side] = Vector()  # where the wrist goes, from its rest place, riding the chest
        pose["to_" + side] = g.ARMS[side][2].copy()  # where it goes in the world...
        pose["grip_" + side] = 0.0  # ...and how much that counts
        pose["elbow_" + side] = 0.0  # + swings the elbow out
        pose["curl_" + side] = 0.0  # + turns the hand forward and up
        pose["fist_" + side] = 0.0  # closes the fingers
        pose["foot_" + side] = Vector()
        pose["toe_" + side] = 0.0  # pitch of the foot
        pose["roots_" + side] = 0.0  # + the front roots curl down, the back ones too: torn out of the ground
    return pose


BOTH = {"hands": "hand_", "to": "to_", "grip": "grip_", "curl": "curl_", "fist": "fist_", "feet": "foot_",
        "toes": "toe_", "elbows": "elbow_", "roots": "roots_"}


def _pose(base=None, **changes):
    """A pose from the rest pose (or `base`). The names in BOTH set both sides at once; vectors are given for the
    right and mirrored for the left."""
    pose = dict(base if base else _rest())
    for key, value in changes.items():
        if key in BOTH:
            for side, s in SIDES.items():
                pose[BOTH[key] + side] = g.Vector((value[0] * s, value[1], value[2])) if isinstance(value, tuple) else value
        else:
            pose[key] = Vector(value) if isinstance(value, tuple) else value
    return pose


def _mirrored(pose):
    out = {}
    for key, value in pose.items():
        name = key[:-1] + ("l" if key[-1] == "r" else "r") if key[-2:] in ("_r", "_l") else key
        if isinstance(value, Vector):
            out[name] = Vector((-value.x, value.y, value.z))
        else:
            out[name] = -value if key in TURNS else value
    return out


def _mix(a, b, k):
    return {name: a[name] + (b[name] - a[name]) * k for name in a}


def _keys(keys):
    """pose(t) through (time, pose, easing of the way there)."""
    def pose(t):
        for (t0, a, _), (t1, b, ease) in zip(keys, keys[1:]):
            if t <= t1:
                return _mix(a, b, EASE[ease](min(1.0, max(0.0, (t - t0) / max(t1 - t0, 1e-6)))))
        return dict(keys[-1][1])

    return pose


def _rot(pivot, x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(pivot) @ Euler((x, y, z)).to_matrix().to_4x4() @ Matrix.Translation(-pivot)


def _turned(pivot, q):
    return Matrix.Translation(pivot) @ q.to_matrix().to_4x4() @ Matrix.Translation(-pivot)


def _scaled(pivot, k):
    return Matrix.Translation(pivot) @ Matrix.Scale(max(k, 0.001), 4) @ Matrix.Translation(-pivot)


def _basis(axis, hint):
    z = axis.normalized()
    x = (hint - z * hint.dot(z)).normalized()
    return Matrix((x, z.cross(x), z)).transposed()


def _perp(v, axis):
    a = axis.normalized()
    return (v - a * v.dot(a)).normalized()


def _place(at, rotation, rest):
    """Moves a part from `rest` to `at`, turned by `rotation` about that point."""
    return Matrix.Translation(at) @ rotation.to_4x4() @ Matrix.Translation(-rest)


def _solve(out, root, rest, target, turn, names, swing=0.0):
    """Two-segment IK: the bones names[0] and names[1] reach from `root` posed (a point) to `target`, the joint bending
    as in the rest pose, turned by `turn` with the body and by `swing` about the line from root to target. rest: the
    three joints in the rest pose. Returns (end point, rotation of the lower segment, how short of the target)."""
    r0, r1, r2 = rest
    a, b = (r1 - r0).length, (r2 - r1).length
    d = target - root
    length = max(min(d.length, a + b - 0.004), abs(a - b) + 0.05)
    along = d.normalized()
    rest_pole = _perp(r1 - r0, r2 - r0)
    pole = _perp(turn @ rest_pole, along)
    if swing:
        pole = Quaternion(along, swing) @ pole
    x = (a * a - b * b + length * length) / (2 * length)
    joint = root + along * x + pole * math.sqrt(max(a * a - x * x, 0.0))
    end_point = root + along * length
    upper = _basis(joint - root, pole) @ _basis(r1 - r0, rest_pole).transposed()
    lower = _basis(end_point - joint, pole) @ _basis(r2 - r1, rest_pole).transposed()
    out[names[0]] = _place(root, upper, r0)
    out[names[1]] = _place(joint, lower, r1)
    return end_point, lower, d.length - length


def _bones(pose, pivots):
    """bone -> the matrix that takes its vertices from the rest pose to this pose."""
    out = {}
    lift = Vector((0.0, 0.0, pose["lift"]))
    hips = Matrix.Translation(pose["offset"] + lift) @ _rot(g.PELVIS, pose["pitch"], pose["roll"], pose["yaw"])
    chest = hips @ _rot(g.WAIST, pose["bend"], pose["lean"], pose["twist"])
    turn = chest.to_3x3()
    out["pelvis"] = hips
    out["chest"] = chest
    head = chest @ _rot(g.NECK, pose["head"], pose["tilt"], pose["look"])
    out["head"] = head
    out["jaw"] = head @ _rot(g.JAW, -pose["jaw"] * 0.35) @ Matrix.Translation((0.0, 0.03 * pose["jaw"], -0.3 * pose["jaw"]))
    out["crown"] = head @ _rot(g.CROWN, pose["nod"], pose["sway"])
    out["bough"] = chest @ _rot(g.BOUGH, pose["nod"] * 0.5, pose["sway"] * 0.7)
    out["branch"] = chest @ _rot(g.BRANCH, pose["nod"] * -0.6, pose["sway"])
    out["heart"] = chest @ _scaled(pivots["heart"], pose["heart"])
    for bone in ("eye_r", "eye_l"):
        out[bone] = head @ _scaled(pivots[bone], pose["eyes"])

    short = {}
    for side, s in SIDES.items():
        shoulder, elbow, wrist = g.ARMS[side]
        rides = chest @ (wrist + pose["hand_" + side])
        target = rides.lerp(pose["to_" + side], pose["grip_" + side])
        for attempt in range(4):
            end, lower, short["hand_" + side] = _solve(out, chest @ shoulder, (shoulder, elbow, wrist), target, turn,
                                                       ("upper_" + side, "fore_" + side), pose["elbow_" + side] * s)
            hand = _place(end, Euler((pose["curl_" + side], 0.0, 0.0)).to_matrix() @ lower, wrist)
            out["hand_" + side] = hand
            out["fingers_" + side] = hand @ _rot(wrist + Vector((0.0, 0.4, -0.6)), -pose["fist_" + side])
            # (a hand reaching for a place of its own, pose["grip_*"], may well be driven into the ground)
            low = min(((out[bone + side] @ point).z for bone, point in TIPS[side]), default=0.0)
            deep = -(low - lift.z + 0.05) * (1.0 - pose["grip_" + side])
            if deep < 0.01:
                break
            target = target + Vector((0.0, 0.0, deep))

        hip, knee, ankle = g.LEGS[side]
        goal = ankle + pose["foot_" + side] + lift
        reached, _, short["foot_" + side] = _solve(out, hips @ hip, (hip, knee, ankle), goal, hips.to_3x3(),
                                                   ("thigh_" + side, "shin_" + side))
        foot = _place(reached, Euler((pose["toe_" + side], 0.0, 0.0)).to_matrix(), ankle)
        out["foot_" + side] = foot
        curl = pose["roots_" + side]
        out["toes_" + side] = foot @ _rot(ankle, -0.55 * curl)
        out["heel_" + side] = foot @ _rot(ankle, 0.45 * curl)
    out["short"] = short
    return out


class Rig:
    """The mesh of treant.py and how its vertices follow the bones."""

    def __init__(self, obj):
        self.obj = obj
        mesh = obj.data
        n = len(mesh.vertices)
        data = mesh.attributes
        self.rest = np.zeros(n * 3, dtype=np.float32)
        mesh.vertices.foreach_get("co", self.rest)
        self.rest = self.rest.reshape(n, 3).astype(np.float64)

        def read(name, kind, size=1):
            out = np.zeros(n * size, dtype=kind)
            data[name].data.foreach_get("vector" if size > 1 else "value", out)
            return out.reshape(n, size) if size > 1 else out

        first, second = (read(name, np.int32) - 1 for name in g.BONE_LAYERS[:2])
        self.first, self.second = first, second
        self.share = read(g.BONE_LAYERS[2], np.float32).astype(np.float64)[:, None]
        self.anchor = read(g.ANCHOR_LAYER, np.float32, 3).astype(np.float64)
        self.hang = read(g.HANG_LAYER, np.float32).astype(np.float64)
        self.hanging = np.nonzero(self.hang > 0)[0]
        self.pivots = {}
        for name in ("heart", "eye_r", "eye_l"):
            self.pivots[name] = Vector(self.rest[first == g.BONES.index(name)].mean(axis=0))
        self.index = {name: np.nonzero(first == i)[0] for i, name in enumerate(g.BONES)}
        for side in SIDES:
            points = [(bone, Vector(self.rest[i])) for bone in ("hand_", "fingers_") for i in self.index[bone + side]]
            TIPS[side] = sorted(points, key=lambda item: item[1].z)[:24]
        # The strands: the hanging vertices that share an anchor.
        anchors, self.strand = np.unique(np.round(self.anchor[self.hanging], 4), axis=0, return_inverse=True)
        self.strand = self.strand.reshape(-1)
        self.anchors = anchors
        owner = np.zeros(len(anchors), dtype=np.int64)
        owner[self.strand] = first[self.hanging]
        self.owner = owner

    def matrices(self, pose, t, seconds, loop, settle=1.0):
        """The bones at t seconds into a clip, the loose ones late by `settle` of their lag."""
        at = lambda u: _bones(pose(u % seconds if loop else max(u, 0.0)), self.pivots)
        now = at(t)
        for bone, (carrier, pivot, lag, keep) in FOLLOW.items():
            now[bone] = self._late(now, at(t - lag), bone, carrier, pivot, keep * settle)
        for side in SIDES:
            bone = "fingers_" + side
            now[bone] = self._late(now, at(t - TRAIL), bone, "fore_" + side, g.ARMS[side][2], 0.6 * settle)
        return now, at

    @staticmethod
    def _late(now, before, bone, carrier, pivot, keep):
        was = before[carrier].to_quaternion() @ now[carrier].to_quaternion().inverted()
        was.make_compatible(Quaternion())
        lag = Quaternion().slerp(was, keep)
        if lag.angle > 0.7:
            lag = Quaternion(lag.axis, 0.7)
        return _turned(now[carrier] @ pivot, lag) @ now[bone]

    def skin(self, bones, before, t, settle=1.0):
        """The vertices posed by `bones`; `before` are the bones a moment ago, which what hangs trails behind."""
        stack = np.array([np.array(bones[name]) for name in g.BONES])
        a, b = stack[self.first], stack[self.second]
        move = lambda m: np.einsum("nij,nj->ni", m[:, :3, :3], self.rest) + m[:, :3, 3]
        out = move(a) * (1.0 - self.share) + move(b) * self.share

        held = stack[self.owner]
        anchor = np.einsum("nij,nj->ni", held[:, :3, :3], self.anchors) + held[:, :3, 3]
        old = np.array([np.array(before[g.BONES[i]]) for i in self.owner])
        was = np.einsum("nij,nj->ni", old[:, :3, :3], self.anchors) + old[:, :3, 3]
        trail = (was - anchor) * 0.9 * settle
        length = np.linalg.norm(trail, axis=1, keepdims=True)
        trail *= np.minimum(1.0, 0.55 / np.maximum(length, 1e-6))
        # The strand's cross-section turns with its bone about the vertical, and it hangs down whatever that does.
        ahead = held[:, :3, 1]
        yaw = np.arctan2(-ahead[:, 0], ahead[:, 1])
        ids = self.hanging
        i = self.strand
        d = self.rest[ids] - self.anchor[ids]
        c, s = np.cos(yaw[i]), np.sin(yaw[i])
        down = self.hang[ids]
        flat = np.column_stack((c * d[:, 0] - s * d[:, 1], s * d[:, 0] + c * d[:, 1], d[:, 2]))
        far = np.minimum(down / 1.4, 1.0)[:, None] ** 1.5
        breeze = np.column_stack((0.05 * np.sin(t * math.tau / 3.0 + i * 1.7), 0.04 * np.sin(t * math.tau / 2.0 + i), 0 * down))
        hung = anchor[i] + flat + (trail[i] + breeze) * far
        # On the ground it lies.
        floor = np.minimum(anchor[i][:, 2], 0.03)
        hung[:, 2] = np.maximum(hung[:, 2], floor)
        out[ids] = hung
        return out

    def write(self, positions):
        self.obj.data.vertices.foreach_set("co", positions.astype(np.float32).ravel())
        self.obj.data.update()

    def applier(self, pose, seconds, loop, breaks=()):
        """t -> the mesh posed, for a clip."""
        fallen = [self._fall(pose, seconds, piece) for piece in breaks]
        # a clip that ends standing must end with everything still, or the next one snaps it into place
        rest, last = _rest(), pose(seconds)
        stands = not loop and all((last[key] - rest[key]).length < 1e-3 if isinstance(rest[key], Vector)
                                  else abs(last[key] - rest[key]) < 1e-3 for key in rest)

        def apply(t):
            settle = _smooth(min(1.0, max(0.0, (seconds - t) / SETTLE))) if stands else 1.0
            bones, at = self.matrices(pose, t, seconds, loop, settle)
            before = at(t - 0.2)
            for names, start, fall in fallen:
                if t > start:
                    for name, matrix in fall(t - start).items():
                        bones[name] = matrix
                        before[name] = matrix
            self.write(self.skin(bones, before, t, settle))

        return apply

    def _fall(self, pose, seconds, piece):
        """A piece that breaks off: it goes its own way from where it was, tumbles, and topples over to lie along the
        ground."""
        names, start, drift, axis, spin = piece
        bones, _ = self.matrices(pose, start, seconds, False)
        held = {name: bones[name].copy() for name in names}
        points = []
        for name in names:
            ids = self.index[name]
            if len(ids):
                m = np.array(held[name])
                points.append(self.rest[ids] @ m[:3, :3].T + m[:3, 3])
        points = np.vstack(points)
        middle = Vector(points.mean(axis=0))
        drift, axis = Vector(drift), Vector(axis).normalized()

        def placed(u):
            move = Vector((drift.x * u, drift.y * u, drift.z * u - 0.5 * GRAVITY * u * u))
            return Matrix.Translation(move) @ _turned(middle, Quaternion(axis, spin * u))

        def lowest(matrix):
            m = np.array(matrix)
            return float((points @ m[2, :3] + m[2, 3]).min())

        u = 0.0
        while u < 2.5 and lowest(placed(u)) > 0.0:
            u += 1.0 / 60.0
        landed = u

        # it does not stand where it came down: what was longest of it ends up lying
        final = np.array(placed(landed))
        lying = points @ final[:3, :3].T + final[:3, 3]
        centre = lying.mean(axis=0)
        long = Vector(np.linalg.svd(lying - centre, full_matrices=False)[2][0])
        flat = Vector((long.x, long.y, 0.0))
        tip = long.rotation_difference(flat.normalized()) if flat.length > 1e-3 else Quaternion()
        centre = Vector(centre)

        def at(u):
            matrix = placed(min(u, landed))
            over = EASE["in"](min(max((u - landed) / 0.45, 0.0), 1.0))
            matrix = _turned(centre, Quaternion().slerp(tip, over)) @ matrix
            hop = max(0.0, _ring(u, landed + 0.45, 7.0, 14.0)) * 0.2
            sink = -0.06 * _smooth(min(max(u - landed, 0), 1))
            low = lowest(matrix)
            drop = -low if u >= landed else -min(low, 0.0)
            matrix = Matrix.Translation((0.0, 0.0, drop + hop + sink)) @ matrix
            return {name: matrix @ held[name] for name in names}

        return names, start, at


# ---------------------------------------------------------------- how it stands and walks


def _bearing(n):
    """The pose it stands in: whole, hurt, or nearly dead."""
    if n == 2:
        return _pose(offset=(0.2, 0.05, -0.34), bend=-0.25, lean=-0.14, roll=0.04, head=0.06, tilt=-0.19, jaw=0.3,
                     hand_l=(0.0, 0.3, -0.35), hand_r=(0.05, 0.45, -0.1), fist=0.15, nod=-0.07)
    if n == 3:
        return _pose(offset=(0.18, 0.08, -0.34), bend=-0.32, lean=-0.1, roll=0.05, head=0.14, tilt=-0.2, jaw=0.55,
                     grip_l=0.85, to_l=(-2.6, 1.7, 1.25), curl_l=0.35, hand_r=(-0.25, 0.45, -0.25), fist_r=0.35, nod=-0.1)
    return _rest()


def _idle(n):
    """It stands as if the wind held it up: a slow breath, a creak, now and then a look round."""
    base = _bearing(n)
    seconds = IDLE_TIMES[n]
    breaths = {1: 1, 2: 2, 3: 3}[n]

    def pose(t):
        w = math.tau * t / seconds
        breath = (1.0 - math.cos(w * breaths)) / 2
        p = dict(base)
        p["offset"] = base["offset"] + Vector((0.2 * math.sin(w), 0.0, -0.17 * breath))
        p["lean"] = base["lean"] + 0.065 * math.sin(w)
        p["bend"] = base["bend"] + 0.14 * breath
        p["head"] = base["head"] - 0.11 * breath
        p["jaw"] = base["jaw"] + 0.25 * breath * (n / 2)
        p["sway"] = 0.09 * math.sin(w)
        p["nod"] = base["nod"] + 0.05 * math.sin(2 * w)
        p["heart"] = 1.0 + 0.12 * breath * n - (0.45 if n == 3 else 0.0) * (_window(t, 1.9, 2.0, 2.15) + _window(t, 2.3, 2.38, 2.6))
        for side, s in SIDES.items():
            p["hand_" + side] = base["hand_" + side] + Vector((s * 0.22 * breath, 0.18 * math.sin(w) * s, 0.2 * breath))
            p["fist_" + side] = base["fist_" + side] + 0.18 * math.sin(math.pi * t / seconds) ** 2 * (1.0 + s * 0.6) / 2
        if n == 1:
            # a creak: the trunk settles with a jerk, and the crown is left shaking
            creak = _window(t, 1.5, 1.62, 2.3)
            p["twist"] += 0.07 * creak
            p["lean"] += -0.04 * creak
            p["offset"] = p["offset"] + Vector((0, 0, -0.07 * creak))
            p["nod"] += 0.07 * _ring(t, 1.62, 3.0, 16.0) * _window(t, 1.6, 1.8, 3.0)
            # it looks round, slowly, to one side and a little to the other
            look = _window(t, 2.6, 3.5, 4.6) * 1.0 - _window(t, 4.2, 4.9, 5.8) * 0.55
            p["look"] += 0.5 * look
            p["twist"] += 0.13 * look
            p["tilt"] += -0.08 * look
        else:
            # it cannot hold itself still
            twitch = _window(t, seconds * 0.55, seconds * 0.6, seconds * 0.72)
            p["head"] += 0.16 * twitch
            p["twist"] += (-0.06 if n == 2 else -0.1) * twitch
            p["look"] += 0.14 * math.sin(w) * (n - 1)
        return p

    return pose


def _step(q, stride, duty, height):
    """A foot at q in 0..1 from the moment it lands: (offset, how far through its swing, -1 on the ground)."""
    if q < duty:
        return Vector((0.0, stride * (0.5 - q / duty), 0.0)), -1.0
    u = (q - duty) / (1.0 - duty)
    # it sticks for a moment: the roots have to tear out of the ground before it goes
    go = _smooth(min(1.0, max(0.0, (u - 0.14) / 0.86)))
    high = math.sin(math.pi * u) ** 0.8
    return Vector((0.0, stride * (go - 0.5), height * high)), u


def _walk(n):
    """A trudge: its weight goes over the leg that stands, each step lands with a thud, the arms swing late."""
    base = _bearing(n)
    heavy = {1: 1.0, 2: 1.25, 3: 1.5}[n]

    def pose(t):
        p = (t / WALK_TIME) % 1.0
        w = math.tau * p
        over = math.cos(w - math.tau * WALK_DUTY / 2)  # + over the right foot
        rise = -math.cos(2 * (w - math.tau * WALK_DUTY / 2))  # low at each landing, high over the standing leg
        thud = sum(math.exp(-((p - at) % 1.0) * 16.0) * min(1.0, ((p - at) % 1.0) * 40.0) for at in (0.0, 0.5))
        out = dict(base)
        out["offset"] = base["offset"] * 0.6 + Vector((0.42 * over, 0.08, -0.3 + 0.13 * rise - 0.16 * thud * heavy))
        out["pitch"] = -0.04
        out["roll"] = base["roll"] + 0.11 * over
        out["yaw"] = 0.12 * math.cos(w)
        out["twist"] = -0.24 * math.cos(w - 0.3)
        out["bend"] = base["bend"] - 0.12 - 0.07 * thud * heavy
        out["lean"] = base["lean"] - 0.03 * over
        out["head"] = base["head"] + 0.1 * thud - 0.02
        out["tilt"] = base["tilt"] + 0.05 * over
        out["jaw"] = base["jaw"] + 0.12 * thud
        out["sway"] = 0.03 * over
        out["nod"] = base["nod"] - 0.05 * thud
        for side, s in SIDES.items():
            phase = p if side == "r" else (p + 0.5) % 1.0
            move, u = _step(phase, WALK_STRIDE, WALK_DUTY, 0.62 if n < 3 or side == "r" else 0.3)
            out["foot_" + side] = move
            if u < 0.0:
                out["toe_" + side] = 0.0
                # they take hold: spread flat and dig in just after landing
                out["roots_" + side] = -0.16 * _window(phase, 0.0, 0.07, 0.3)
            else:
                out["toe_" + side] = -0.45 * math.sin(math.pi * min(1.0, u * 1.25)) + 0.12 * _window(u, 0.6, 0.82, 1.0)
                out["roots_" + side] = math.sin(math.pi * u) ** 1.5
            swing = math.cos(math.tau * phase - 0.5)
            long = 1.15 if side == "r" else 0.7
            out["hand_" + side] = base["hand_" + side] + Vector((s * 0.12, -0.75 * swing * long, 0.3 * abs(swing) * long))
            out["fist_" + side] = base["fist_" + side] + 0.15 - 0.12 * swing
            out["curl_" + side] = base["curl_" + side] - 0.12 * swing
        if n == 3:  # the club drags
            out["to_l"] = Vector((-2.7, 0.9 - 0.45 * math.cos(math.tau * ((p + 0.5) % 1.0) - 0.9), 1.2))
        return out

    return pose


# ---------------------------------------------------------------- attacks


def _swipe(left=False):
    """One arm is drawn far back, the trunk wound after it, and it sweeps the whole ground in front."""
    wind = _pose(yaw=-0.18, twist=-0.62, bend=0.08, lean=-0.06, offset=(0.2, -0.24, -0.24), head=-0.02, look=0.5, jaw=0.4,
                 grip_r=1.0, to_r=(4.3, -0.9, 3.9), curl_r=0.55, elbow_r=0.4, hand_l=(0.1, 0.7, 0.5), heart=1.25)
    cocked = _pose(wind, twist=-0.86, bend=0.14, offset=(0.26, -0.38, -0.34), to_r=(3.9, -2.05, 4.3), jaw=0.6, fist_r=-0.25,
                   heart=1.4)
    reach = _pose(cocked, twist=-0.34, bend=-0.14, offset=(0.1, 0.05, -0.46), to_r=(4.7, 1.2, 2.9), head=0.1, look=0.25)
    hit = _pose(yaw=0.08, twist=0.18, bend=-0.5, pitch=-0.1, lean=0.08, offset=(-0.05, 0.55, -0.78), head=0.22, look=-0.05,
                jaw=0.85, grip_r=1.0, to_r=(1.0, 4.45, 1.55), curl_r=0.55, fist_r=-0.2, hand_l=(-0.45, -0.9, 0.7), heart=1.3)
    through = _pose(hit, yaw=0.2, twist=0.72, bend=-0.4, lean=0.14, offset=(-0.22, 0.45, -0.66), to_r=(-2.2, 3.55, 1.75),
                    look=0.1, fist_r=0.3)
    over = _pose(through, twist=0.88, bend=-0.3, to_r=(-2.95, 2.35, 2.4), jaw=0.35, head=0.12)
    drag = _pose(over, twist=0.62, bend=-0.34, offset=(-0.14, 0.25, -0.62), to_r=(-2.4, 2.3, 1.45), jaw=0.2, heart=1.0)
    if left:
        # The club is heavier: lower, more of the trunk behind it, and it drags further.
        wind = _pose(wind, to_r=(4.0, -0.8, 3.3), offset=(0.3, -0.26, -0.36), lean=-0.12)
        cocked = _pose(cocked, to_r=(3.7, -1.85, 3.6), offset=(0.36, -0.4, -0.46), lean=-0.14, bend=0.06)
        hit = _pose(hit, to_r=(0.8, 4.1, 1.45), offset=(-0.05, 0.6, -0.9), bend=-0.56)
        drag = _pose(drag, offset=(-0.2, 0.2, -0.8), to_r=(-2.5, 2.0, 1.2), bend=-0.44)
    poses = [_rest(), wind, cocked, reach, hit, through, over, drag, _rest()]
    if left:
        poses = [_rest()] + [_mirrored(p) for p in poses[1:-1]] + [_rest()]
    times = [(0.0, None), (0.48, "smooth"), (0.76, "out"), (0.86, "in"), (SWIPE, "linear"), (SWIPE + 0.1, "out"),
             (SWIPE + 0.22, "out"), (SWIPE + 0.4, "smooth"), (SWIPE + SWIPE_END, "heave")]
    keys = _keys([(t, p, e) for (t, e), p in zip(times, poses)])
    side = -1.0 if left else 1.0

    def pose(t):
        p = keys(t)
        shake = _window(t, 0.5, 0.66, 0.82)  # it strains at the top
        p["twist"] += side * 0.025 * math.sin(t * 46.0) * shake
        p["nod"] += 0.05 * math.sin(t * 38.0) * shake
        return p

    return pose


def _beaten():
    """Both fists in the ground."""
    return _pose(bend=-0.86, pitch=-0.18, offset=(0.0, 0.62, -1.05), head=0.42, jaw=0.6, nod=-0.14, grip=1.0,
                 to_r=(1.15, 3.85, 1.6), to_l=(-1.0, 3.6, 1.35), curl=0.1, fist_r=0.85, fist_l=0.6, feet=(0.2, 0.0, 0.0),
                 heart=1.5)


def _slam():
    """It gathers itself, both arms go up wide of the head, it creaks at the top, and down: the ground wave starts
    where they land."""
    gather = _pose(bend=-0.26, offset=(0.0, 0.0, -0.45), head=0.18, jaw=0.2, grip=1.0, to_r=(3.3, 1.2, 1.9),
                   to_l=(-3.0, 1.2, 2.1), fist=0.5, elbows=0.3, heart=1.15)
    wide = _pose(gather, bend=0.04, offset=(0.0, -0.1, -0.2), head=-0.05, to_r=(4.5, 0.6, 4.9), to_l=(-3.9, 0.6, 5.3),
                 elbows=0.6, curl=0.3, jaw=0.45, heart=1.3)
    up = _pose(wide, bend=0.3, offset=(0.0, -0.24, 0.02), head=-0.2, grip=1.0, to_r=(2.5, 0.0, 7.7), to_l=(-2.1, 0.2, 7.5),
               elbows=0.9, jaw=0.7, fist=0.9, heart=1.5)
    top = _pose(up, bend=0.46, pitch=0.08, offset=(0.0, -0.42, 0.06), to_r=(1.9, -0.8, 7.9), to_l=(-1.5, -0.6, 7.6),
                head=-0.3, jaw=0.95, heart=1.8)
    fall = _pose(top, bend=-0.2, pitch=-0.04, offset=(0.0, 0.1, -0.35), to_r=(2.2, 2.9, 5.9), to_l=(-1.9, 2.7, 5.6),
                 head=0.05, elbows=0.6)
    keys = _keys([(0.0, _rest(), None), (0.3, gather, "smooth"), (0.62, wide, "in"), (0.92, up, "out"), (1.15, top, "smooth"),
                  (1.24, fall, "in"), (SLAM, _beaten(), "linear")])

    def pose(t):
        p = keys(t)
        shake = _window(t, 0.95, 1.08, 1.2)
        p["lean"] += 0.035 * math.sin(t * 44.0) * shake
        p["nod"] += 0.06 * math.sin(t * 35.0) * shake
        return p

    return pose


def _stuck(t, start):
    """How it shudders after the fists hit at `start`."""
    return 0.16 * _ring(t, start, 7.0, 30.0)


def _slam_loop(t):
    w = math.tau * t / SLAM_LOOP
    pose = _beaten()
    pose["offset"] = pose["offset"] + Vector((0.0, 0.0, 0.05 * math.sin(w)))
    pose["bend"] += 0.03 * math.sin(w)
    pose["nod"] += 0.07 * math.sin(2 * w)
    pose["head"] += 0.03 * math.sin(2 * w)
    pose["sway"] = 0.04 * math.sin(w)
    pose["jaw"] += 0.15 * math.sin(w)
    return pose


def _slam_end():
    """It hauls the fists out, heavily, and only then stands up."""
    strain = _pose(_beaten(), bend=-0.62, pitch=-0.06, offset=(0.0, 0.3, -0.85), head=0.5, jaw=0.3, heart=1.0)
    free = _pose(bend=-0.3, offset=(0.0, 0.15, -0.5), head=0.3, jaw=0.25, grip=0.7, to_r=(2.2, 2.6, 2.3),
                 to_l=(-2.1, 2.3, 2.1), fist=0.4, elbows=0.2)
    sag = _pose(bend=-0.1, offset=(0.0, 0.0, -0.22), head=0.14, jaw=0.15)
    return _keys([(0.0, _beaten(), None), (0.2, strain, "smooth"), (0.36, free, "in"), (0.54, sag, "out"),
                  (SLAM_END, _rest(), "smooth")])


def _rooted():
    """The hands are roots again: driven into the ground on both sides, the vines grow from them."""
    return _pose(bend=-0.55, pitch=-0.08, offset=(0.0, 0.18, -1.05), head=-0.12, jaw=0.6, grip=1.0, to_r=(3.3, 2.2, 1.35),
                 to_l=(-2.9, 2.0, 1.2), curl=-0.12, fist_r=-0.2, fist_l=-0.1, elbows=0.35, feet=(0.28, 0.0, 0.0), heart=1.5)


def _vines():
    rear = _pose(bend=0.3, offset=(0.0, -0.2, -0.05), head=-0.32, jaw=0.75, grip=1.0, to_r=(3.9, 0.7, 6.4),
                 to_l=(-3.3, 0.9, 5.6), curl=0.6, elbows=0.5, nod=0.1, heart=1.3)
    hang = _pose(rear, bend=0.4, offset=(0.0, -0.3, 0.0), to_r=(3.7, 0.3, 6.9), to_l=(-3.2, 0.6, 6.0), head=-0.4, jaw=0.95)
    deep = _pose(_rooted(), offset=(0.0, 0.22, -1.22), bend=-0.64, head=0.2, heart=1.8)
    keys = _keys([(0.0, _rest(), None), (0.42, rear, "smooth"), (0.66, hang, "out"), (0.84, deep, "snap"),
                  (1.1, _rooted(), "out"), (VINES, _rooted(), "smooth")])

    def pose(t):
        p = keys(t)
        p["offset"] = p["offset"] + Vector((0.0, 0.0, _stuck(t, 0.84) * (1.0 - _smooth(min(1.0, t / VINES)))))
        p["nod"] += 0.6 * _stuck(t, 0.84) * (1.0 - _smooth(min(1.0, t / VINES)))
        return p

    return pose


def _vines_loop(t):
    """It strains, and with each throw the whole trunk heaves (two a cycle)."""
    w = math.tau * t / VINES_LOOP
    jerk = max(0.0, math.sin(2 * w)) ** 3
    pose = _rooted()
    pose["bend"] += 0.22 * jerk
    pose["offset"] = pose["offset"] + Vector((0.0, -0.1 * jerk, 0.16 * jerk))
    pose["head"] -= 0.26 * jerk
    pose["jaw"] += 0.35 * jerk
    pose["heart"] += 0.35 * jerk - 0.1 * math.sin(2 * w)
    pose["twist"] = 0.16 * math.sin(w)
    pose["look"] = 0.22 * math.sin(w)
    pose["sway"] = 0.05 * math.sin(w)
    return pose


def _vines_end():
    tear = _pose(_rooted(), bend=-0.36, offset=(0.0, 0.05, -0.75), head=0.2, jaw=0.4, heart=1.0)
    free = _pose(bend=0.04, offset=(0.0, -0.1, -0.35), head=0.0, grip=0.6, to_r=(3.4, 1.6, 2.9), to_l=(-3.0, 1.4, 2.6),
                 fist=0.45, roots=0.0)
    return _keys([(0.0, _rooted(), None), (0.18, tear, "smooth"), (0.42, free, "in"), (VINES_END, _rest(), "smooth")])


def _arrival():
    """A dead spar breaks through the ground, then a hand and the club; it hauls itself out, rears and strikes."""
    under = _pose(lift=-8.6, bend=-0.3, head=0.3, grip=1.0, to_r=(2.6, 1.6, -2.4), to_l=(-2.4, 1.4, -2.6), curl=0.4, heart=0.0,
                  eyes=0.0)
    spar = _pose(under, lift=-6.3, roll=0.16, sway=0.1)
    claw = _pose(spar, lift=-5.9, to_r=(3.2, 2.0, 2.2), curl_r=-0.3, roll=0.08, fist_r=-0.3)
    grab = _pose(claw, lift=-5.75, to_r=(3.4, 2.4, 0.9), curl_r=0.1, fist_r=0.7)
    club = _pose(grab, lift=-5.2, to_l=(-3.0, 1.8, 2.4), roll=-0.06)
    plant = _pose(club, lift=-4.9, to_l=(-3.1, 2.2, 0.9), bend=-0.5)
    strain = _pose(plant, lift=-4.2, bend=-0.62, head=0.45, jaw=0.4, eyes=1.0, heart=0.5)
    half = _pose(strain, lift=-1.9, bend=-0.58, head=0.15, jaw=0.7, heart=1.0)
    rear = _pose(lift=-0.15, bend=0.34, offset=(0.0, -0.2, 0.0), head=-0.3, jaw=0.9, grip=1.0, to_r=(3.0, 0.4, 7.2),
                 to_l=(-2.6, 0.5, 6.7), elbows=0.7, fist=0.8, heart=1.5)
    out = _pose(offset=(0.0, 0.35, -0.9), bend=-0.62, head=0.25, jaw=0.7, grip=1.0, to_r=(2.7, 3.0, 1.45),
                to_l=(-2.4, 2.8, 1.25), curl=-0.1, feet=(0.22, 0.0, 0.0), heart=1.7)
    moan = _pose(offset=(0.0, -0.12, -0.2), bend=0.24, head=-0.42, jaw=1.25, hands=(0.85, -0.2, 0.9), curl=0.4, heart=1.9)
    keys = _keys([(0.0, under, None), (0.45, spar, "out"), (0.8, spar, "smooth"), (1.05, claw, "out"), (1.2, grab, "snap"),
                  (1.45, club, "out"), (1.62, plant, "snap"), (1.8, strain, "smooth"), (2.14, half, "in"), (2.42, rear, "out"),
                  (ARRIVAL, out, "snap"), (ARRIVAL + 0.16, _pose(out, bend=-0.5, offset=(0.0, 0.3, -0.78)), "out"),
                  (ARRIVAL + 0.48, moan, "smooth"), (ARRIVAL + ARRIVAL_END, _rest(), "smooth")])

    def pose(t):
        p = keys(t)
        pull = _window(t, 1.6, 1.9, 2.3)
        p["roll"] += 0.07 * math.sin(t * 19.0) * pull
        p["twist"] += 0.09 * math.sin(t * 13.0) * pull
        p["offset"] = p["offset"] + Vector((0.0, 0.0, _stuck(t, ARRIVAL)))
        p["look"] += 0.07 * math.sin(t * 34.0) * _window(t, ARRIVAL + 0.3, ARRIVAL + 0.45, ARRIVAL + 0.75)
        return p

    return pose


# ---------------------------------------------------------------- reactions and the end


def _roar():
    """It draws itself up, and bellows with everything spread."""
    draw = _pose(bend=-0.55, offset=(0.0, -0.1, -0.7), head=0.45, jaw=0.15, hands=(-0.75, 0.75, 0.35), fist=0.8, heart=0.6)
    out = _pose(bend=0.44, pitch=0.08, offset=(0.0, 0.05, 0.02), head=-0.62, jaw=1.5, grip=1.0, to_r=(4.6, 0.7, 6.0),
                to_l=(-4.0, 0.6, 5.5), curl=0.6, fist=-0.3, elbows=0.55, heart=2.1, eyes=1.7, feet=(0.3, 0.0, 0.0), nod=0.12)
    hold = _pose(out, bend=0.24, pitch=0.03, offset=(0.0, 0.3, -0.35), head=-0.4, to_r=(4.3, 1.4, 5.0), to_l=(-3.8, 1.3, 4.5))
    keys = _keys([(0.0, _rest(), None), (0.5, draw, "smooth"), (0.72, out, "snap"), (1.6, hold, "smooth"),
                  (ROAR_TIME, _rest(), "heave")])

    def pose(t):
        p = keys(t)
        roar = _window(t, 0.66, 0.9, 1.75)
        p["look"] += 0.26 * math.sin(t * 17.0) * roar
        p["twist"] += 0.08 * math.sin(t * 27.0) * roar
        p["nod"] += 0.16 * math.sin(t * 31.0) * roar
        p["jaw"] += 0.15 * math.sin(t * 23.0) * roar
        return p

    return pose


def _stagger():
    """Hit hard: thrown back, a knee giving, and it catches itself."""
    hit = _pose(offset=(-0.2, -0.85, -0.3), pitch=0.18, bend=0.5, twist=0.42, lean=0.2, head=-0.6, tilt=0.24, jaw=1.1,
                hand_r=(1.4, -0.5, 2.1), hand_l=(-0.6, 0.4, 1.5), fist=-0.3, heart=0.3, nod=0.2, foot_r=(0.1, -0.6, 0.45))
    give = _pose(offset=(0.24, -0.7, -1.05), pitch=0.04, bend=-0.42, twist=0.2, lean=-0.12, head=0.45, jaw=0.6,
                 hand_r=(0.6, 0.5, -0.2), hand_l=(-0.3, 0.3, -0.3), heart=0.6, nod=-0.14, foot_r=(0.15, -0.9, 0.0))
    catch = _pose(give, offset=(0.12, -0.45, -0.75), bend=-0.3, head=0.2, jaw=0.35, nod=0.05)
    step = _pose(offset=(-0.05, -0.1, -0.35), bend=-0.14, head=0.1, jaw=0.25, foot_r=(0.08, -0.4, 0.4))
    return _keys([(0.0, _rest(), None), (0.12, hit, "out"), (0.38, give, "in"), (0.62, catch, "smooth"),
                  (0.84, step, "smooth"), (STAGGER_TIME, _rest(), "smooth")])


def _death():
    """It tries to stay up while it comes apart: the spar breaks, the bough drops, its knees give, the club falls off,
    the face splits from the trunk, and what is left folds forward. The light goes out last."""
    hit = _pose(offset=(0.0, -0.4, -0.2), bend=0.4, lean=0.14, twist=0.2, head=-0.45, jaw=1.3, hands=(0.7, -0.2, 0.9),
                nod=0.15, heart=1.8, eyes=1.5)
    sway = _pose(offset=(0.22, -0.1, -0.35), bend=-0.14, lean=-0.14, head=0.25, tilt=-0.16, jaw=0.6, hands=(0.1, 0.2, -0.1),
                 heart=0.8)
    up = _pose(offset=(-0.14, -0.05, -0.2), bend=0.16, lean=0.08, head=-0.25, tilt=0.1, jaw=0.95, hand_r=(0.3, 0.2, 0.5),
               heart=1.3)
    knee = _pose(offset=(0.34, 0.15, -0.95), roll=0.14, bend=-0.3, lean=0.1, head=0.3, jaw=0.6, grip=1.0, to_r=(2.9, 1.9, 1.5),
                 to_l=(-2.3, 1.4, 2.1), heart=0.7, eyes=0.8)
    knees = _pose(knee, offset=(0.05, 0.3, -1.38), roll=0.02, bend=-0.42, lean=-0.06, head=0.45, to_r=(2.7, 2.6, 1.25),
                  to_l=(-2.3, 2.2, 1.5), heart=0.85)
    last = _pose(knees, offset=(0.0, 0.15, -1.3), bend=-0.2, head=-0.1, jaw=1.1, heart=1.1, eyes=1.0)
    down = _pose(knees, offset=(0.35, 0.7, -1.9), pitch=-0.2, roll=0.34, bend=-1.34, lean=0.2, twist=0.3, head=0.45,
                 jaw=0.9, to_r=(4.6, 3.0, 1.35), to_l=(-3.2, 2.0, 0.7), fist=-0.2, curl=0.3, heart=0.0, eyes=0.0, nod=-0.3,
                 foot_r=(0.5, -0.5, 0.0), foot_l=(-0.3, -0.75, 0.0))
    rest = _pose(down, offset=(0.36, 0.72, -1.95), bend=-1.38)
    # (it dies from how it stands when nearly dead)
    keys = _keys([(0.0, _bearing(3), None), (0.24, hit, "out"), (0.72, sway, "smooth"), (1.15, up, "smooth"), (1.5, sway, "smooth"),
                  (2.05, knee, "in"), (2.3, _pose(knee, offset=(0.32, 0.15, -0.82)), "out"), (2.75, knees, "in"),
                  (3.2, last, "smooth"), (4.15, down, "in"), (4.32, _pose(down, bend=-1.24), "out"), (4.52, rest, "in"),
                  (DEATH_TIME, rest, "smooth")])

    def pose(t):
        p = keys(t)
        p["nod"] += 0.12 * _ring(t, 1.15, 4.0, 18.0) + 0.1 * _ring(t, 4.15, 5.0, 16.0)
        p["twist"] += 0.05 * math.sin(t * 21.0) * _window(t, 0.3, 0.9, 2.0)
        # the light gutters as it dies
        flicker = _window(t, 1.3, 1.45, 1.6) + _window(t, 2.3, 2.42, 2.7) + _window(t, 3.45, 3.6, 3.85)
        p["heart"] *= 1.0 - 0.75 * min(1.0, flicker)
        p["eyes"] *= 1.0 - 0.7 * min(1.0, flicker)
        return p

    return pose


def _fps(seconds, strike, fps):
    """A frame rate near `fps` at which a frame falls on the moment of the blow."""
    steps = round(seconds * fps)
    for d in range(steps):
        for n in (steps + d, steps - d):
            if abs(strike * n / seconds - round(strike * n / seconds)) < 1e-6:
                return n / seconds
    return fps


def _clips():
    """(name, seconds, pose(t), loop, speed, fps, strike time or None, what breaks off)"""
    speed = round(WALK_STRIDE / (WALK_DUTY * WALK_TIME), 3)
    out = []
    for n, fps in ((1, 6), (2, 6), (3, 8)):
        out.append(("idle" if n == 1 else "idle@%d" % n, IDLE_TIMES[n], _idle(n), True, 0.0, fps, None, ()))
    for n in (1, 2, 3):
        out.append(("walk" if n == 1 else "walk@%d" % n, WALK_TIME, _walk(n), True, speed, 11.25, None, ()))
    swipe = SWIPE + SWIPE_END
    out += [
        ("swipe_right", swipe, _swipe(), False, 0.0, _fps(swipe, SWIPE, 20), SWIPE, ()),
        ("swipe_left", swipe, _swipe(left=True), False, 0.0, _fps(swipe, SWIPE, 20), SWIPE, ()),
        ("arrival", ARRIVAL + ARRIVAL_END, _arrival(), False, 0.0, 10, ARRIVAL, ()),
        ("slam", SLAM, _slam(), False, 0.0, 14, SLAM, ()),
        ("slam_loop", SLAM_LOOP, _slam_loop, True, 0.0, 15, None, ()),
        ("slam_end", SLAM_END, _slam_end(), False, 0.0, 10, None, ()),
        ("vines", VINES, _vines(), False, 0.0, 12, VINES, ()),
        ("vines_loop", VINES_LOOP, _vines_loop, True, 0.0, 12, None, ()),
        ("vines_end", VINES_END, _vines_end(), False, 0.0, 10, None, ()),
        ("roar", ROAR_TIME, _roar(), False, 0.0, 10, None, ()),
        ("stagger", STAGGER_TIME, _stagger(), False, 0.0, 14, None, ()),
        ("death", DEATH_TIME, _death(), False, 0.0, 10, None, BREAKS),
    ]
    return out


def animate(obj, out_dir):
    rig = Rig(obj)

    def hand(*sides):
        def point():
            ids = np.concatenate([rig.index["hand_" + side] for side in sides])
            posed = np.array([obj.data.vertices[int(i)].co for i in ids])
            return Vector(posed.mean(axis=0))
        return point

    clips, sockets = [], []
    for name, seconds, pose, loop, speed, fps, strike, breaks in _clips():
        clips.append(vat.Clip(name, seconds, rig.applier(pose, seconds, loop, breaks), loop=loop, speed=speed, fps=fps))
        if strike is not None:
            point = {"swipe_left": hand("l"), "slam": hand("l", "r")}.get(name, hand("r"))
            sockets.append(vat.Socket(name, name, strike, point))
    _report(rig)
    vat.bake_vat(obj, clips, out_dir, sockets=sockets, drop_bits=(2, 5))
    _alias(os.path.join(out_dir, obj.name + ".anim.json"), "attack", "swipe_right")
    rig.write(rig.rest)


def _report(rig):
    """Warns of what would show in the game: a planted foot the leg cannot reach (it would slide)."""
    walk = _walk(1)
    for n in (1, 2, 3):
        walk = _walk(n)
        worst = 0.0
        for i in range(64):
            t = WALK_TIME * i / 64
            short = _bones(walk(t), rig.pivots)["short"]
            for side in SIDES:
                if walk(t)["foot_" + side].z < 1e-4:
                    worst = max(worst, short["foot_" + side])
        print("[treant] walk %d: a planted foot falls short by %.3f m at most" % (n, worst))


def _alias(path, name, of):
    """The clip `name` is the clip `of`, strike and all, without baking its frames twice."""
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"][name] = meta["clips"][of]
    meta["sockets"][name] = dict(meta["sockets"][of], clip=name)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
