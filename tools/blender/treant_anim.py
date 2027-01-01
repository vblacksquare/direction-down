"""Animations of the Rotten Tree (treant.py), baked by vat.py as bones (vat.bake_bones).

Poses are computed here and the vertices moved by them (no armature; the game gets the same as bones, see _Bones): the hips carry the chest, the chest the arms, the
head and the two halves of its torn front; the arms are solved by two-segment IK from where the hands should be, and the
whole tree tips over about its foot (`fell`); the bark bends at the joints, a vertex being held by two bones. What is heavy or loose follows late (FOLLOW), and what hangs hangs straight
down and trails behind (the moss and the vines).
Blender space: front +Y, up +Z, the creature's right is +X.

The clips of the telegraphed attacks are named after the "anim" of the attack definitions (mods/core/boss.gd),
their windup matching the attack's, with a socket where it strikes: the game lines that moment up with the
telegraph, so a changed windup still lands in step. `idle@2` and `idle@3` are how it stands when hurt (EnemyDef.bearings),
and `death_down` is how it dies where it lies.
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
# The windups of the attacks in mods/core/boss.gd, how long what they hold goes round, and their recoveries.
ARRIVAL = 3.6
ARRIVAL_END = 1.6
TOPPLE = 1.75  # leaning back till then; from here it comes down (mods/core/boss.gd: TOPPLE)
FALL = 2.4
LIE = 3.0
RISE = 1.7
ROOTS = 1.4
ROOTS_LOOP = 1.4
ROOTS_END = 0.9
SINK = 1.5
BURST = 1.6
BURST_END = 1.2
ROAR_TIME = 2.2
STAGGER_TIME = 1.1
DEATH_TIME = 5.2
DOWN_TIME = 3.6

SIDES = g.SIDES
TURNS = ("roll", "yaw", "twist", "lean", "look", "tilt", "sway")  # change sign in a mirrored pose
# What follows late: bone -> (what carries it, where it turns, seconds behind, how much of the way it stays behind).
FOLLOW = {
    "crown": ("head", g.CROWN, 0.18, 0.55),
    "bough": ("head", g.BOUGH, 0.24, 0.6),
    "branch": ("chest", g.BRANCH, 0.28, 0.9),
}
# Each arm's fingers trail its forearm.
TRAIL = 0.1
# Death: what breaks off, when, and how it goes: (bones, second it breaks, drift m/s, turn axis, turn radians/s).
BREAKS = (
    (("crown",), 1.15, (-3.0, -1.4, 1.6), (1.0, -0.6, 0.0), 1.3),
    (("bough",), 1.9, (3.4, -0.8, 1.2), (0.0, 1.0, 0.2), 1.4),
    (("fore_l", "hand_l", "fingers_l"), 2.45, (-2.2, 1.2, 0.8), (0.2, -1.0, 0.0), 0.9),
    (("branch",), 3.05, (1.8, -2.8, 0.8), (-1.0, 0.3, 0.0), 1.0),
    (("head", "jaw", "eye_r", "eye_l"), 3.5, (0.6, 2.8, 1.4), (-1.0, -0.25, 0.1), 1.4),
    (("fore_r", "hand_r", "fingers_r"), 4.2, (1.8, 1.0, 0.5), (0.0, 1.0, 0.3), 0.7),
)
GRAVITY = 11.0
# What it tips over about as it falls: the edge of the hole it stands in.
FOOT = Vector((0.0, -0.2, 0.0))
# The lowest points of each hand and its fingers in the rest pose (Rig fills it): a hand that only hangs from the body
# must not go through the ground when the body sinks.
TIPS = {side: [] for side in SIDES}
# Seconds over which what follows late comes to rest at the end of a clip that returns to standing: the cross-fade to
# the next clip is far shorter than the lag.
SETTLE = 0.4


def _smooth(x):
    return x * x * (3 - 2 * x)


EASE = {"smooth": _smooth, "in": lambda x: x * x, "out": lambda x: 1 - (1 - x) * (1 - x), "snap": lambda x: x ** 3,
        "heave": lambda x: x * x * x * (x * (6 * x - 15) + 10), "linear": lambda x: x, "tip": lambda x: x ** 2.2}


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
    """How it stands: hunched far forward over its arms, the claws and the club on the ground."""
    pose = {
        "lift": 0.0,  # the whole tree off the ground, or down in it
        "offset": Vector(), "pitch": 0.0, "roll": 0.0, "yaw": 0.0,  # hips (+ pitch: leans back)
        "bend": 0.0, "twist": 0.0, "lean": 0.0,  # chest about the waist
        "head": 0.0, "look": 0.0, "tilt": 0.0, "jaw": 0.0,
        "nod": 0.0, "sway": 0.0,  # the crown, against the head
        "heart": 1.0, "eyes": 1.0,  # how much of the light is there
        "gape": 0.12,  # how far the torn front is spread
        "fell": 0.0, "fell_up": 0.0,  # the whole tree tipped forward about its foot (radians; - leans back), and raised
        "high": 0.0,  # added to the height of both "to"
        "collar": 1.0,  # the roots round its foot, out of the ground
    }
    for side, s in SIDES.items():
        pose["hand_" + side] = Vector()  # where the wrist goes, from its rest place, riding the chest
        pose["to_" + side] = g.ARMS[side][2].copy()  # where it goes in the world...
        pose["grip_" + side] = 1.0  # ...and how much that counts: standing, the hands are on the ground
        pose["elbow_" + side] = 0.0  # + swings the elbow out
        pose["curl_" + side] = 0.0  # + turns the hand forward and up
        pose["fist_" + side] = 0.0  # closes the fingers
    return pose


BOTH = {"hands": "hand_", "to": "to_", "grip": "grip_", "curl": "curl_", "fist": "fist_", "elbows": "elbow_"}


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
    # Each part is turned by the plane the limb bends in, not by the pole itself: a joint bent past a right angle takes
    # the lower part's axis through the pole, and there the part would spin half a turn between two frames.
    bend, rest_bend = along.cross(pole), (r2 - r0).normalized().cross(rest_pole)
    upper = _basis(joint - root, bend.cross(joint - root)) @ _basis(r1 - r0, rest_bend.cross(r1 - r0)).transposed()
    lower = _basis(end_point - joint, bend.cross(end_point - joint)) @ _basis(r2 - r1, rest_bend.cross(r2 - r1)).transposed()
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
    out["stem"] = Matrix.Translation(Vector((pose["offset"].x * 0.3, pose["offset"].y * 0.3, 0.0)) + lift)
    out["pelvis"] = hips
    out["chest"] = chest
    head = chest @ _rot(g.NECK, pose["head"], pose["tilt"], pose["look"])
    out["head"] = head
    out["jaw"] = head @ _rot(g.JAW, -pose["jaw"] * 0.35) @ Matrix.Translation((0.0, 0.03 * pose["jaw"], -0.3 * pose["jaw"]))
    out["crown"] = head @ _rot(g.CROWN, pose["nod"], pose["sway"])
    out["bough"] = chest @ _rot(g.BOUGH, pose["nod"] * 0.5, pose["sway"] * 0.7)
    out["branch"] = chest @ _rot(g.BRANCH, pose["nod"] * -0.6, pose["sway"])
    out["heart"] = chest @ _scaled(pivots["heart"], pose["heart"])
    for side, s in SIDES.items():
        out["rib_" + side] = chest @ Matrix.Translation((s * 0.22 * pose["gape"], 0.0, 0.0)) \
            @ _rot(g.RIBS[side], z=-0.8 * s * pose["gape"])
    for bone in ("eye_r", "eye_l"):
        out[bone] = head @ _scaled(pivots[bone], pose["eyes"])

    short = {}
    for side, s in SIDES.items():
        shoulder, elbow, wrist = g.ARMS[side]
        rides = chest @ (wrist + pose["hand_" + side])
        target = rides.lerp(pose["to_" + side] + Vector((0.0, 0.0, pose["high"])), pose["grip_" + side])
        for attempt in range(4):
            end, lower, short["hand_" + side] = _solve(out, chest @ shoulder, (shoulder, elbow, wrist), target, turn,
                                                       ("upper_" + side, "fore_" + side), pose["elbow_" + side] * s)
            hand = _place(end, Euler((pose["curl_" + side], 0.0, 0.0)).to_matrix() @ lower, wrist)
            out["hand_" + side] = hand
            out["fingers_" + side] = hand @ _rot(wrist + Vector((0.0, 0.6, -0.9)), -pose["fist_" + side])
            # (a hand reaching for a place of its own, pose["grip_*"], may well be driven into the ground)
            low = min(((out[bone + side] @ point).z for bone, point in TIPS[side]), default=0.0)
            deep = -(low - lift.z + 0.05) * (1.0 - pose["grip_" + side])
            if deep < 0.01:
                break
            target = target + Vector((0.0, 0.0, deep))
    if pose["fell"] or pose["fell_up"]:
        tipped = Matrix.Translation((0.0, 0.0, pose["fell_up"])) @ _rot(FOOT, -pose["fell"])
        for bone in out:
            out[bone] = tipped @ out[bone]
    up = min(max(pose["collar"], 0.0), 1.0)
    out["base"] = Matrix.Translation((0.0, 0.0, -2.6 * (1.0 - up))) @ _scaled(Vector((0.0, -0.75, 0.0)), 0.25 + 0.75 * up)
    out["short"] = short
    return out


class _Bones:
    """The tree for vat.bake_bones: its bones, then two for every strand (see Rig.skin)."""

    def __init__(self, rig):
        self.rig = rig
        self.bones = list(g.BONES) + ["strand_%d_%s" % (i, end) for i in range(len(rig.anchors)) for end in "ab"]
        self.first, self.second = rig.first.copy(), rig.second.copy()
        self.share = rig.share[:, 0].copy()
        ids = rig.hanging
        self.first[ids] = len(g.BONES) + 2 * rig.strand
        self.second[ids] = self.first[ids] + 1
        self.share[ids] = np.minimum(rig.hang[ids] / 2.2, 1.0) ** 1.5
        self.hangs = np.zeros(len(rig.rest))
        self.hangs[ids] = 1.0
        self.depth = np.zeros(len(rig.rest))
        self.depth[ids] = rig.anchor[ids, 2] - rig.rest[ids, 2]

    def matrices(self):
        """As the last Rig.skin left them."""
        return self.rig.posed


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
        trail *= np.minimum(1.0, 0.85 / np.maximum(length, 1e-6))
        # The strand's cross-section turns with its bone about the vertical, and it hangs down whatever that does.
        ahead = held[:, :3, 1]
        yaw = np.arctan2(-ahead[:, 0], ahead[:, 1])
        ids = self.hanging
        i = self.strand
        d = self.rest[ids] - self.anchor[ids]
        c, s = np.cos(yaw[i]), np.sin(yaw[i])
        down = self.hang[ids]
        flat = np.column_stack((c * d[:, 0] - s * d[:, 1], s * d[:, 0] + c * d[:, 1], d[:, 2]))
        far = np.minimum(down / 2.2, 1.0)[:, None] ** 1.5
        breeze = np.column_stack((0.09 * np.sin(t * math.tau / 3.0 + i * 1.7), 0.07 * np.sin(t * math.tau / 2.0 + i), 0 * down))
        hung = anchor[i] + flat + (trail[i] + breeze) * far
        # The same, as bones for the game: a strand's bone turns it about where it hangs from, and a second one beside
        # it is that moved by the trail and the breeze; a vertex follows the second as far as it hangs.
        strands = np.zeros((2 * len(self.anchors), 4, 4))
        turn = np.zeros((len(self.anchors), 3, 3))
        turn[:, 0, 0] = turn[:, 1, 1] = np.cos(yaw)
        turn[:, 1, 0] = np.sin(yaw)
        turn[:, 0, 1] = -turn[:, 1, 0]
        turn[:, 2, 2] = 1.0
        strands[:, :3, :3] = np.repeat(turn, 2, axis=0)
        strands[:, :3, 3] = np.repeat(anchor - np.einsum("nij,nj->ni", turn, self.anchors), 2, axis=0)
        phase = np.arange(len(self.anchors))
        sway = np.column_stack((0.09 * np.sin(t * math.tau / 3.0 + phase * 1.7),
                                0.07 * np.sin(t * math.tau / 2.0 + phase), 0 * phase))
        strands[1::2, :3, 3] += trail + sway
        strands[:, 3, 3] = 1.0
        self.posed = np.concatenate((stack, strands))
        # On the ground it lies.
        floor = np.minimum(anchor[i][:, 2], 0.03)
        hung[:, 2] = np.maximum(hung[:, 2], floor)
        out[ids] = hung
        return out

    def bones_of(self):
        """This rig as vat.bake_bones asks for one."""
        return _Bones(self)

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


# ---------------------------------------------------------------- how it stands

# How far it stands out of its rest pose, which brings the ground to the line of it on the trunk; and how much higher its
# hands go for it than the numbers below say.
STOOD = -g.SOIL
HIGH = 3.2


def _stand(**changes):
    """How it stands: a dead tree. Upright, its foot in the ground, both arms held up and out for boughs."""
    return _pose(_pose(lift=STOOD, high=HIGH, offset=(0.0, -0.1, 0.0), pitch=0.05, bend=0.3, head=-0.12, jaw=0.15, to_r=(5.5, 0.4, 8.7),
                       to_l=(-5.0, 0.6, 7.9), elbows=0.55, curl=0.35, fist=-0.25, nod=0.04), **changes)


def _bearing(n):
    """The pose it stands in: whole; torn further open; nearly dead and at its worst."""
    if n == 2:
        return _stand(bend=0.18, lean=-0.07, roll=0.03, head=0.0, tilt=-0.14, jaw=0.55, to_l=(-5.3, 0.9, 6.6), gape=0.55,
                      heart=1.3, eyes=1.4, nod=-0.05)
    if n == 3:
        return _stand(bend=0.02, lean=-0.12, roll=0.07, head=0.12, tilt=-0.22, jaw=0.95, to_r=(5.9, 1.0, 7.2),
                      to_l=(-5.2, 1.5, 4.9), gape=1.0, heart=1.6, eyes=1.7, nod=-0.08, fist_r=-0.3)
    return _stand()


def _idle(n):
    """It sways as a tall tree does, slowly and from the foot; a creak, and the head turns where no head should be. Hurt,
    it heaves and cannot hold itself still."""
    base = _bearing(n)
    seconds = IDLE_TIMES[n]
    breaths = {1: 1, 2: 2, 3: 3}[n]

    def pose(t):
        w = math.tau * t / seconds
        breath = (1.0 - math.cos(w * breaths)) / 2
        p = dict(base)
        p["roll"] = base["roll"] + 0.065 * math.sin(w)
        p["lean"] = base["lean"] + 0.085 * math.sin(w - 0.5)
        p["bend"] = base["bend"] - 0.13 * breath
        p["head"] = base["head"] - 0.1 * breath
        p["jaw"] = base["jaw"] + 0.3 * breath * (0.5 + 0.3 * n)
        p["gape"] = base["gape"] + 0.16 * breath * n
        p["sway"] = 0.07 * math.sin(w - 0.8)
        p["nod"] = base["nod"] + 0.03 * math.sin(2 * w)
        p["heart"] = base["heart"] * (1.0 + 0.14 * breath)
        for side, s in SIDES.items():
            p["to_" + side] = base["to_" + side] + Vector((0.8 * math.sin(w - 0.9) + s * 0.5 * breath,
                                                           0.9 * math.sin(w + s * 1.2),
                                                           -s * 0.65 * math.sin(w - 0.9) - 0.45 * breath))
            p["fist_" + side] = base["fist_" + side] + 0.35 * math.sin(w * 2 + s)
        if n == 1:
            look = _window(t, 2.2, 3.2, 4.4) - _window(t, 4.0, 4.7, 5.6) * 0.6
            p["look"] += 0.5 * look
            p["twist"] += 0.12 * look
            p["nod"] += 0.05 * _ring(t, 1.5, 3.0, 16.0) * _window(t, 1.48, 1.7, 2.9)
        else:
            twitch = _window(t, seconds * 0.55, seconds * 0.6, seconds * 0.72)
            p["head"] += 0.2 * twitch
            p["jaw"] += 0.5 * twitch
            p["twist"] += (-0.07 if n == 2 else -0.12) * twitch
            p["look"] += 0.16 * math.sin(w) * (n - 1)
        return p

    return pose


# ---------------------------------------------------------------- attacks


def _lying(**changes):
    """Felled: on its face at full length, as a felled tree lies: the trunk straight, both boughs still spread so that it
    reads as one from any side."""
    return _pose(_stand(bend=0.08, head=-0.35, jaw=0.9, to_r=(8.4, -0.2, 5.6), to_l=(-8.0, -0.1, 5.2), elbows=0.5,
                        curl=0.2, fist=-0.3, heart=1.8, eyes=1.7, gape=0.9, fell=1.52, fell_up=0.9), **changes)


def _fall():
    """It leans back, and back, creaking, its boughs drawn up high and wide, hangs there, and comes down whole, like a
    felled tree: hits, bounces, and settles."""
    brace = _stand(bend=-0.12, head=0.25, jaw=0.2, to_r=(4.6, 1.8, 7.8), to_l=(-4.3, 1.8, 7.2), fist=0.3, heart=1.2, fell=0.08)
    draw = _stand(bend=0.22, head=-0.35, jaw=0.9, to_r=(7.6, -1.8, 8.4), to_l=(-7.2, -1.7, 7.9), elbows=0.35, fist=-0.4,
                  heart=1.8, gape=0.7, fell=-0.3)
    back = _stand(bend=0.3, head=-0.5, jaw=1.5, to_r=(7.8, -3.6, 8.6), to_l=(-7.4, -3.5, 8.1), elbows=0.3, fist=-0.5,
                  heart=2.4, eyes=1.9, gape=1.1, fell=-0.52)
    over = _stand(bend=0.28, head=-0.45, jaw=1.6, to_r=(7.6, -3.8, 8.0), to_l=(-7.2, -3.7, 7.6), elbows=0.35, fist=-0.5,
                  heart=2.3, eyes=1.8, gape=1.1, fell=0.12, fell_up=0.1)
    down = _lying(head=-0.15, jaw=1.6, bend=0.22, to_r=(8.0, -2.2, 6.4), to_l=(-7.6, -2.1, 6.0))
    keys = _keys([(0.0, _stand(), None), (0.4, brace, "smooth"), (1.1, draw, "smooth"), (1.5, back, "out"),
                  (TOPPLE, back, "smooth"), (TOPPLE + 0.22, over, "in"), (FALL, down, "tip")])

    def pose(t):
        p = keys(t)
        strain = _window(t, 0.7, 1.45, TOPPLE + 0.15)
        p["lean"] += 0.035 * math.sin(t * 33.0) * strain
        p["nod"] += 0.09 * math.sin(t * 29.0) * strain
        p["jaw"] += 0.2 * math.sin(t * 27.0) * strain
        p["collar"] = 1.0
        return p

    return pose


def _lie(t):
    """It lies there and strains: the boughs claw at the earth, it heaves its trunk a little up and drops again."""
    w = math.tau * t / LIE
    drop = _ring(t, 0.0, 6.0, 20.0)  # the bounce as it lands
    heave = _window(t, LIE * 0.4, LIE * 0.72, LIE * 0.95)
    p = _lying()
    p["fell"] -= 0.1 * abs(drop) + 0.16 * heave ** 1.5
    p["fell_up"] += 0.5 * abs(drop) + 0.2 * heave
    p["bend"] += 0.16 * heave + 0.1 * drop
    p["head"] += -0.2 * heave
    p["look"] = 0.35 * math.sin(w * 2.0)
    p["jaw"] += 0.4 * math.sin(w * 4.0)
    p["heart"] += 0.35 * math.sin(w * 3.0)
    p["nod"] = 0.2 * drop
    p["sway"] = 0.12 * drop
    for side, s in SIDES.items():
        rake = math.sin(w * 2.0 + (0.0 if s > 0 else 2.2))
        p["to_" + side] = p["to_" + side] + Vector((-0.5 * s * max(rake, 0.0), 1.9 * max(rake, 0.0), -0.9 * max(-rake, 0.0)))
        p["fist_" + side] += 0.7 * rake
    return p


def _rise():
    """It plants both boughs in the earth and heaves the whole trunk up with a groan, sways past upright and settles."""
    plant = _lying(head=-0.3, jaw=0.6, to_r=(5.6, 4.2, 6.6), to_l=(-5.3, 4.2, 6.2), elbows=0.8, fist=0.6, fell=1.48, gape=0.6)
    push = _lying(head=-0.55, jaw=1.4, bend=0.35, to_r=(5.2, 5.6, 5.4), to_l=(-4.9, 5.6, 5.0), elbows=0.6, fist=0.6, fell=1.05,
                  fell_up=1.1)
    lift = _stand(bend=0.42, head=-0.4, jaw=1.2, fell=0.5, fell_up=0.4, to_r=(5.9, 2.0, 7.4), to_l=(-5.6, 2.0, 7.0))
    sway = _stand(bend=-0.05, head=0.2, jaw=0.5, fell=-0.16, to_r=(6.0, -0.8, 8.2), to_l=(-5.6, -0.7, 7.8))
    return _keys([(0.0, _lying(), None), (0.35, plant, "smooth"), (0.75, push, "in"), (1.05, lift, "linear"),
                  (1.4, sway, "out"), (RISE, _stand(), "smooth")])


def _driven():
    """Both arms in the earth before it, the trunk bowed over them: what it does down there goes on by itself."""
    return _stand(high=0.0, bend=-0.85, pitch=-0.5, offset=(0.0, 0.3, -0.3), head=0.45, jaw=1.1, nod=-0.1, to_r=(2.9, 6.3, 0.6),
                  to_l=(-2.8, 6.1, 0.8), curl=0.0, fist_r=0.4, fist_l=0.3, elbows=0.5, heart=2.0, eyes=1.6, gape=1.0)


def _roots():
    """It rears, its claws spread over its crown, and drives both arms into the ground."""
    up = _stand(bend=0.48, pitch=0.12, head=-0.5, jaw=1.3, to_r=(4.3, -0.5, 10.3), to_l=(-4.0, -0.4, 9.8), elbows=0.7, curl=0.5,
                fist=-0.4, heart=2.0, eyes=1.7, gape=1.0, nod=0.1)
    fall = _pose(up, high=1.6, bend=-0.3, pitch=-0.2, to_r=(3.8, 5.2, 5.0), to_l=(-3.6, 5.0, 4.8))
    deep = _pose(_driven(), bend=-0.95, to_r=(2.9, 6.3, 0.0), to_l=(-2.8, 6.1, 0.2))
    keys = _keys([(0.0, _stand(), None), (0.55, up, "out"), (0.9, up, "smooth"), (1.06, fall, "in"), (1.16, deep, "linear"),
                  (ROOTS, _driven(), "out")])

    def pose(t):
        p = keys(t)
        shake = _window(t, 0.45, 0.8, 1.0)
        p["nod"] += 0.06 * math.sin(t * 37.0) * shake
        p["jaw"] += 0.2 * math.sin(t * 29.0) * shake
        p["offset"] = p["offset"] + Vector((0.0, 0.0, _stuck(t, 1.16) * (1.0 - _smooth(min(1.0, t / ROOTS)))))
        return p

    return pose


def _stuck(t, start):
    """How it shudders after the fists hit at `start`."""
    return 0.24 * _ring(t, start, 7.0, 30.0)


def _roots_loop(t):
    """It works its roots forward: with each one that breaks out the whole trunk heaves (two a cycle)."""
    w = math.tau * t / ROOTS_LOOP
    jerk = max(0.0, math.sin(2 * w)) ** 3
    p = _driven()
    p["bend"] += 0.14 * jerk + 0.02 * math.sin(w)
    p["head"] -= 0.24 * jerk
    p["jaw"] += 0.4 * jerk
    p["heart"] += 0.4 * jerk
    p["twist"] = 0.12 * math.sin(w)
    p["look"] = 0.18 * math.sin(w)
    p["sway"] = 0.05 * math.sin(w)
    for side, s in SIDES.items():
        p["to_" + side] = p["to_" + side] + Vector((0.0, 0.0, -0.4 * max(0.0, math.sin(w) * s)))
    return p


def _roots_end():
    strain = _pose(_driven(), bend=-0.6, pitch=-0.35, head=0.3, jaw=0.6, heart=1.2)
    free = _stand(high=1.8, bend=0.0, pitch=-0.1, head=0.0, to_r=(4.6, 3.4, 4.6), to_l=(-4.2, 3.3, 4.2), fist=0.4, gape=0.35)
    return _keys([(0.0, _driven(), None), (0.3, strain, "smooth"), (0.6, free, "in"), (ROOTS_END, _stand(), "smooth")])


def _gone(**changes):
    """All of it under the ground."""
    return _pose(_pose(lift=-14.5, bend=0.3, to_r=(1.7, 0.0, -2.5), to_l=(-1.6, 0.0, -2.7), elbows=0.4, fist=0.4, heart=0.6,
                       collar=0.0), **changes)


def _sink():
    """The earth takes it back: it shudders, claws at the air, and goes straight down, its hands last."""
    brace = _stand(bend=0.1, jaw=0.9, to_r=(5.0, 1.4, 6.6), to_l=(-4.7, 1.5, 6.1), fist=0.4, heart=1.6, gape=0.5)
    reach = _pose(brace, lift=-2.6, bend=0.34, head=-0.5, jaw=1.5, to_r=(3.0, 0.2, 8.2), to_l=(-2.9, 0.3, 7.7), fist=-0.4, collar=0.9)
    half = _pose(reach, lift=-7.6, high=1.5, to_r=(2.2, 0.1, 4.0), to_l=(-2.1, 0.2, 3.6), collar=0.55)
    return _keys([(0.0, _stand(), None), (0.4, brace, "smooth"), (0.72, reach, "in"), (1.1, half, "linear"), (SINK, _gone(), "in")])


def _burst():
    """Out of the ground at once, as tall as it is: the crown breaks through, and then the whole of it, past its height."""
    tip = _gone(lift=-11.2, to_r=(1.8, 0.0, 1.2), to_l=(-1.7, 0.0, 0.8), jaw=1.0)
    out = _stand(lift=-1.0, bend=0.4, head=-0.5, jaw=1.7, to_r=(2.6, -0.4, 10.0), to_l=(-2.5, -0.3, 9.6), elbows=0.6, fist=0.4,
                 heart=2.4, eyes=2.0, gape=1.1, collar=0.7)
    top = _stand(lift=2.0, bend=0.42, head=-0.6, jaw=1.9, to_r=(3.6, -0.5, 11.2), to_l=(-3.4, -0.4, 10.8), elbows=0.5, curl=0.5,
                 fist=-0.4, heart=2.5, eyes=2.0, gape=1.2)
    drop = _stand(lift=0.7, bend=0.1, jaw=1.2, to_r=(6.2, 1.0, 7.4), to_l=(-5.7, 1.1, 6.8), heart=1.8, gape=0.8)
    return _keys([(0.0, _gone(), None), (BURST - 0.45, _gone(), "linear"), (BURST - 0.12, tip, "in"), (BURST, out, "linear"),
                  (BURST + 0.18, top, "out"), (BURST + 0.5, drop, "smooth"), (BURST + BURST_END, _stand(), "smooth")])


def _arrival():
    """The ground breaks. Its antlers rise through it; one claw comes out high and falls on the earth, then the ram; on
    them it drags itself up out of the ground, and stands up to its full height, and bellows."""
    under = _pose(lift=-13.0, bend=-0.3, head=0.35, to_r=(3.0, 2.0, -4.0), to_l=(-2.9, 2.0, -4.0), curl=0.4, heart=0.0,
                  eyes=0.0, gape=0.0, collar=0.0)
    tines = _pose(under, lift=-10.2, roll=0.16, sway=0.08)
    claw = _pose(tines, lift=-8.8, to_r=(3.8, 2.4, 3.9), curl_r=-0.5, fist_r=-0.5, roll=0.1)
    grab = _pose(claw, lift=-8.4, to_r=(4.6, 3.7, 1.35), curl_r=0.1, fist_r=0.6)
    ram = _pose(grab, lift=-7.9, to_l=(-3.6, 2.4, 4.2), curl_l=-0.4, roll=-0.06)
    plant = _pose(ram, lift=-7.4, to_l=(-4.2, 3.4, 1.7), curl_l=0.1, bend=-0.45)
    strain = _pose(plant, lift=-6.4, bend=-0.6, head=0.5, jaw=0.5, eyes=1.6, heart=0.7, gape=0.3, collar=0.3)
    half = _pose(strain, lift=-3.0, bend=-0.55, head=0.1, jaw=0.9, heart=1.3, gape=0.6, collar=0.8)
    rear = _stand(lift=1.2, bend=0.44, pitch=0.1, head=-0.4, jaw=1.3, to_r=(4.4, 0.0, 10.4), to_l=(-4.1, 0.2, 9.9), elbows=0.7,
                  fist=0.8, heart=2.0, gape=1.0, eyes=1.8)
    out = _pose(_driven(), bend=-0.75, to_r=(3.6, 6.0, 1.0), to_l=(-3.4, 5.7, 1.2))
    bellow = _stand(bend=0.4, pitch=0.08, head=-0.62, jaw=1.8, to_r=(6.2, 0.9, 8.8), to_l=(-5.7, 1.0, 8.2), curl=0.6, fist=-0.35,
                    heart=2.3, gape=1.15, eyes=2.0, nod=0.1)
    keys = _keys([(0.0, under, None), (0.9, _pose(under, lift=-11.6), "linear"), (1.35, tines, "out"),
                  (1.75, claw, "out"), (2.0, grab, "snap"), (2.25, ram, "out"), (2.45, plant, "snap"), (2.65, strain, "smooth"),
                  (3.05, half, "in"), (3.4, rear, "out"), (ARRIVAL, out, "snap"), (ARRIVAL + 0.25, out, "smooth"),
                  (ARRIVAL + 0.55, bellow, "out"), (ARRIVAL + 1.1, bellow, "smooth"), (ARRIVAL + ARRIVAL_END, _stand(), "smooth")])

    def pose(t):
        p = keys(t)
        pull = _window(t, 2.4, 2.8, 3.2)
        p["roll"] += 0.07 * math.sin(t * 19.0) * pull
        p["twist"] += 0.09 * math.sin(t * 13.0) * pull
        roar = _window(t, ARRIVAL + 0.4, ARRIVAL + 0.6, ARRIVAL + 1.2)
        p["look"] += 0.2 * math.sin(t * 21.0) * roar
        p["nod"] += 0.07 * math.sin(t * 34.0) * roar
        p["jaw"] += 0.15 * math.sin(t * 27.0) * roar
        p["gape"] += 0.08 * math.sin(t * 29.0) * roar
        return p

    return pose


# ---------------------------------------------------------------- reactions and the end


def _roar():
    """It folds up round its own light, and then throws everything open and bellows."""
    draw = _stand(bend=-0.35, head=0.5, jaw=0.2, to_r=(3.2, 2.4, 5.2), to_l=(-3.0, 2.4, 4.9), fist=0.8, heart=0.7, gape=0.0)
    out = _stand(bend=0.46, pitch=0.12, head=-0.65, jaw=1.85, to_r=(6.3, 0.6, 9.2), to_l=(-5.8, 0.7, 8.6), curl=0.6, fist=-0.35,
                 heart=2.5, eyes=2.0, nod=0.1, gape=1.2)
    keys = _keys([(0.0, _stand(), None), (0.5, draw, "smooth"), (0.72, out, "snap"), (1.6, out, "smooth"),
                  (ROAR_TIME, _stand(), "heave")])

    def pose(t):
        p = keys(t)
        roar = _window(t, 0.66, 0.9, 1.75)
        p["look"] += 0.24 * math.sin(t * 17.0) * roar
        p["twist"] += 0.08 * math.sin(t * 27.0) * roar
        p["nod"] += 0.1 * math.sin(t * 31.0) * roar
        p["jaw"] += 0.2 * math.sin(t * 23.0) * roar
        p["gape"] += 0.1 * math.sin(t * 37.0) * roar
        return p

    return pose


def _stagger():
    """Hit hard: the whole trunk is knocked back, and sways upright again."""
    hit = _stand(pitch=0.1, bend=0.5, twist=0.3, lean=0.14, head=-0.6, tilt=0.24, jaw=1.4, to_r=(6.3, -0.8, 7.0), to_l=(-4.6, 1.4, 6.0),
                 heart=0.35, nod=0.14, gape=0.7, fell=-0.14)
    give = _stand(bend=0.0, twist=0.12, lean=-0.1, head=0.35, jaw=0.8, to_r=(5.0, 2.0, 6.6), to_l=(-4.4, 2.2, 5.8), heart=0.7,
                  nod=-0.1, fell=0.07)
    return _keys([(0.0, _stand(), None), (0.12, hit, "out"), (0.5, give, "smooth"), (STAGGER_TIME, _stand(), "smooth")])


def _death():
    """It tries to stay up while it comes apart: an antler breaks, then the other, the ram falls off, and then the tree
    that could not be felled goes over, slowly, and lies. The light goes out last."""
    hit = _stand(bend=0.44, lean=0.12, twist=0.18, head=-0.5, jaw=1.6, nod=0.1, heart=2.2, eyes=1.8, gape=1.2, fell=-0.08)
    sway = _stand(bend=0.05, lean=-0.13, head=0.25, tilt=-0.16, jaw=0.8, heart=0.9, gape=0.8, to_r=(5.6, 1.4, 6.4),
                  to_l=(-4.8, 1.6, 5.2), fell=0.06)
    up = _stand(bend=0.3, lean=0.1, head=-0.3, tilt=0.1, jaw=1.3, heart=1.5, gape=1.0, to_r=(4.8, 0.2, 8.6), fell=-0.1)
    last = _stand(bend=0.4, head=-0.5, jaw=1.7, heart=1.6, eyes=1.0, gape=1.1, to_r=(4.0, -0.4, 9.6), to_l=(-4.0, 0.8, 5.4), fell=-0.2)
    down = _lying(head=0.1, jaw=1.2, to_r=(4.4, 0.6, 8.0), heart=0.0, eyes=0.0, gape=0.3, bend=-0.1, fell=1.54, fell_up=1.5)
    keys = _keys([(0.0, _bearing(3), None), (0.24, hit, "out"), (0.72, sway, "smooth"), (1.2, up, "smooth"), (1.7, sway, "smooth"),
                  (2.5, last, "smooth"), (2.9, last, "smooth"), (4.15, down, "tip"), (4.32, _pose(down, fell=1.47, fell_up=1.7), "out"),
                  (4.52, down, "in"), (DEATH_TIME, down, "smooth")])

    def pose(t):
        p = keys(t)
        p["nod"] += 0.09 * _ring(t, 1.15, 4.0, 18.0) + 0.08 * _ring(t, 4.15, 5.0, 16.0)
        p["twist"] += 0.05 * math.sin(t * 21.0) * _window(t, 0.3, 0.9, 2.0)
        flicker = _window(t, 1.3, 1.45, 1.6) + _window(t, 2.3, 2.42, 2.7) + _window(t, 3.45, 3.6, 3.85)
        p["heart"] *= 1.0 - 0.75 * min(1.0, flicker)
        p["eyes"] *= 1.0 - 0.7 * min(1.0, flicker)
        return p

    return pose


def _death_down():
    """Killed where it lies: it heaves itself half up once more, and drops, and the light goes out."""
    heave = _lying(bend=0.5, head=-0.8, jaw=1.9, to_r=(3.9, 3.4, 5.8), to_l=(-3.7, 3.3, 5.5), elbows=0.8, heart=2.4, eyes=2.0,
                   gape=1.2, fell=1.2, fell_up=1.6)
    down = _lying(head=0.1, jaw=1.2, to_r=(4.4, 0.6, 8.0), heart=0.0, eyes=0.0, gape=0.3, bend=-0.1, fell=1.54, fell_up=1.5)
    keys = _keys([(0.0, _lying(), None), (0.9, heave, "smooth"), (1.25, _pose(heave, heart=1.2), "smooth"), (1.7, _pose(down, heart=0.8, eyes=0.7), "in"),
                  (1.86, _pose(down, fell=1.48, heart=0.7, eyes=0.6), "out"), (2.02, _pose(down, heart=0.6, eyes=0.5), "in"),
                  (3.0, down, "smooth"), (DOWN_TIME, down, "smooth")])

    def pose(t):
        p = keys(t)
        p["look"] += 0.2 * math.sin(t * 15.0) * _window(t, 0.3, 0.9, 1.5)
        p["jaw"] += 0.2 * math.sin(t * 24.0) * _window(t, 0.4, 0.9, 1.6)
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
    out = []
    for n, fps in ((1, 6), (2, 6), (3, 8)):
        out.append(("idle" if n == 1 else "idle@%d" % n, IDLE_TIMES[n], _idle(n), True, 0.0, fps, None, ()))
    out += [
        ("arrival", ARRIVAL + ARRIVAL_END, _arrival(), False, 0.0, 10, ARRIVAL, ()),
        ("fall", FALL, _fall(), False, 0.0, 20, FALL, ()),
        ("fall_loop", LIE, _lie, True, 0.0, 20, None, ()),
        ("fall_end", RISE, _rise(), False, 0.0, 14, None, ()),
        ("roots", ROOTS, _roots(), False, 0.0, 12, ROOTS, ()),
        ("roots_loop", ROOTS_LOOP, _roots_loop, True, 0.0, 12, None, ()),
        ("roots_end", ROOTS_END, _roots_end(), False, 0.0, 10, None, ()),
        ("sink", SINK, _sink(), False, 0.0, 14, SINK, ()),
        ("sink_loop", 1.0, lambda t: _gone(), True, 0.0, 2, None, ()),
        ("burst", BURST + BURST_END, _burst(), False, 0.0, _fps(BURST + BURST_END, BURST, 16), BURST, ()),
        ("roar", ROAR_TIME, _roar(), False, 0.0, 10, None, ()),
        ("stagger", STAGGER_TIME, _stagger(), False, 0.0, 14, None, ()),
        ("death", DEATH_TIME, _death(), False, 0.0, 10, None, BREAKS),
        ("death_down", DOWN_TIME, _death_down(), False, 0.0, 12, None, ()),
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
            sockets.append(vat.Socket(name, name, strike, hand("l", "r")))
    vat.bake_bones(obj, rig.bones_of(), clips, out_dir, sockets=sockets)
    meta = os.path.join(out_dir, obj.name + ".anim.json")
    _alias(meta, "attack", "roots")
    _ground(meta, g.BONES.index("base"))
    rig.write(rig.rest)


def _ground(path, bone):
    """The roots round its foot do not turn with the tree (EnemyAnim.grounded)."""
    with open(path) as fh:
        meta = json.load(fh)
    meta["grounded"] = bone
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")


def _alias(path, name, of):
    """The clip `name` is the clip `of`, strike and all, without baking its frames twice."""
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"][name] = meta["clips"][of]
    meta["sockets"][name] = dict(meta["sockets"][of], clip=name)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
