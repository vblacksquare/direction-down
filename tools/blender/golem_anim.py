"""Animations of the boulder golem (golem() in build_models.py), baked by vat.py.

Every rock is weighted to one bone, so it moves as a rigid chunk. Poses are computed here: the torso moves,
the arms follow with two-segment IK from the shoulders to where the fists should be, the feet step under the
belly. Blender space: front +Y, up +Z, the golem's right is +X.
"""

import math

from mathutils import Euler, Matrix, Quaternion, Vector

import vat

IDLE_TIME = 3.2
# Knuckle walk: a fist moves with the foot of the other side.
MOVE_TIME = 1.4
STRIDE = 1.1  # metres a planted limb travels under the body
DUTY = 0.62  # share of the cycle a limb is planted
ATTACK_TIME = 2.2
RELEASE_TIME = 1.3  # the boulder leaves the hands
# A heap of stones that rolls together and stands up; its length is how long the golem takes to come into the
# world (src/shared/enemy_appear.gd).
APPEAR_TIME = 1.2

SIDES = {"r": 1.0, "l": -1.0}
HIPS = Vector((0.0, 0.0, 0.75))  # the torso turns about this point
BELLY = Vector((0.0, 0.0, 1.25))
NECK = Vector((0.0, 0.35, 2.0))
SHOULDER = Vector((1.1, 0.0, 1.95))  # right side; mirror x for the left
ELBOW = Vector((1.36, 0.1, 1.2))
FIST = Vector((1.45, 0.3, 0.42))
LEG = Vector((0.5, 0.05, 0.42))


def _mirror(v, s):
    return Vector((v.x * s, v.y, v.z))


def _anchors():
    """Where golem() puts its rocks, and the bone each one belongs to."""
    out = [((0, 0, 1.25), "belly"),
           ((0, -0.02, 1.88), "torso"), ((0.5, 0.5, 1.55), "torso"), ((-0.42, 0.55, 0.85), "torso"),
           ((0.62, 0.15, 2.38), "torso"), ((-0.75, -0.1, 2.36), "torso"),
           ((0, 0.52, 2.06), "head"), ((0, 0.76, 2.17), "head")]
    for side, s in SIDES.items():
        out += [((s * 0.12, 0.8, 2.07), "head")]
        out += [((s * x, -0.55, z), "torso") for x, z in ((0.25, 2.2), (0.55, 2.05), (0.05, 1.95))]  # crystals
        out += [((s * 1.05, 0.0, 1.98), "shoulder_" + side),
                ((s * 1.32, 0.05, 1.45), "arm_" + side),
                ((s * 1.42, 0.18, 0.95), "fore_" + side),
                ((s * 1.45, 0.3, 0.42), "fist_" + side),
                ((s * 0.5, 0.05, 0.42), "leg_" + side),
                ((s * 0.52, 0.15, 0.2), "foot_" + side)]
        out += [((s * (1.3 + 0.15 * i), 0.7, 0.2), "fist_" + side) for i in range(3)]
    return [(Vector(p), bone) for p, bone in out]


def _weights(mesh):
    anchors = _anchors()
    weights = [None] * len(mesh.vertices)
    for island in vat.islands(mesh):
        centre = sum((mesh.vertices[i].co for i in island), Vector()) / len(island)
        bone = min(anchors, key=lambda a: (a[0] - centre).length_squared)[1]
        for i in island:
            weights[i] = bone
    return weights


# ---------------------------------------------------------------- posing


def _rest_pose():
    pose = {
        "offset": Vector(), "pitch": 0.0, "roll": 0.0, "yaw": 0.0,  # torso
        "belly": 1.0, "head_pitch": 0.0, "head_yaw": 0.0,
    }
    for side, s in SIDES.items():
        pose["fist_" + side] = _mirror(FIST, s)
        pose["fist_pitch_" + side] = 0.0  # + turns the knuckles up and back
        pose["fist_turn_" + side] = 0.0  # + turns the palm inwards
        pose["foot_" + side] = Vector()
        pose["shrug_" + side] = 0.0
    return pose


def _about(pivot, rotation):
    return Matrix.Translation(pivot) @ rotation.to_4x4() @ Matrix.Translation(-pivot)


def _place(at, rotation, rest):
    """Moves a chunk from `rest` to `at`, turned by `rotation` about that point."""
    return Matrix.Translation(at) @ rotation.to_4x4() @ Matrix.Translation(-rest)


def _basis(axis, hint):
    z = axis.normalized()
    x = (hint - z * hint.dot(z)).normalized()
    return Matrix((x, z.cross(x), z)).transposed()


def _elbow(shoulder, fist, s):
    """Two-segment IK with the elbow bending outwards and back. Arms longer than their reach let the rocks
    drift apart, which suits a creature of loose stones."""
    pole = Vector((s, -0.35, 0.0))
    d = fist - shoulder
    along = d.normalized()
    pole = (pole - along * pole.dot(along)).normalized()
    half = (ELBOW - SHOULDER).length
    bend = math.sqrt(max(half * half - (d.length / 2) ** 2, 0.0))
    return (shoulder + fist) / 2 + pole * min(bend, 0.45), pole


def _apply(armature, pose, put=None):
    put = put or (lambda bone, motion: vat.set_bone(armature, bone, motion))
    torso = Matrix.Translation(pose["offset"]) @ _about(
        HIPS, Euler((pose["pitch"], pose["roll"], pose["yaw"])).to_matrix())
    turn = torso.to_3x3()
    put("torso", torso)
    put("belly", torso @ _about(BELLY, Matrix.Scale(pose["belly"], 3)))
    put("head", torso @ _about(NECK, Euler((pose["head_pitch"], 0.0, pose["head_yaw"])).to_matrix()))

    for side, s in SIDES.items():
        rest_s, rest_e, rest_f = (_mirror(v, s) for v in (SHOULDER, ELBOW, FIST))
        shoulder = torso @ rest_s + Vector((0.0, 0.0, pose["shrug_" + side]))
        fist = pose["fist_" + side]
        elbow, pole = _elbow(shoulder, fist, s)
        rest_pole = _elbow(rest_s, rest_f, s)[1]
        upper = _basis(elbow - shoulder, pole) @ _basis(rest_e - rest_s, rest_pole).transposed()
        lower = _basis(fist - elbow, pole) @ _basis(rest_f - rest_e, rest_pole).transposed()
        put("arm_" + side,
                     _place((shoulder + elbow) / 2, upper, (rest_s + rest_e) / 2))
        put("fore_" + side,
                     _place((elbow + fist) / 2, lower, (rest_e + rest_f) / 2))
        # The shoulder rock rides the torso and leans a little after the arm.
        lean = turn.to_quaternion().slerp(upper.to_quaternion(), 0.2).to_matrix()
        put("shoulder_" + side, _place(shoulder, lean, rest_s))
        hand = Euler((pose["fist_pitch_" + side], -s * pose["fist_turn_" + side], 0.0)).to_matrix()
        put("fist_" + side, _place(fist, hand, rest_f))

        step = pose["foot_" + side]
        hip = _mirror(LEG, s)
        put("foot_" + side, Matrix.Translation(step))
        put("leg_" + side, Matrix.Translation((torso @ hip - hip) * 0.5 + step * 0.6))


# ---------------------------------------------------------------- clips


def _idle(t):
    """Heavy breathing and a slow sway on planted fists. Starts in the rest pose."""
    w = math.tau * t / IDLE_TIME
    breath = (1.0 - math.cos(w)) / 2
    pose = _rest_pose()
    pose["offset"] = Vector((0.04 * math.sin(w), 0.0, 0.075 * breath))
    pose["pitch"] = 0.05 * breath
    pose["roll"] = 0.03 * math.sin(w)
    pose["belly"] = 1.0 + 0.035 * breath
    pose["head_pitch"] = -0.08 * (1.0 - math.cos(w - 0.7)) / 2
    pose["head_yaw"] = 0.1 * math.sin(w)
    for side in SIDES:
        pose["shrug_" + side] = 0.05 * breath
    return pose


def _step(q, height):
    """Where a limb is relative to its rest place, q in 0..1 from the moment it lands: planted and passing
    under the body, then lifted forward and slammed down. Also returns how high in its swing it is."""
    if q < DUTY:
        return Vector((0.0, STRIDE * (0.5 - q / DUTY), 0.0)), 0.0
    u = (q - DUTY) / (1.0 - DUTY)
    ease = u * u * (3 - 2 * u)
    lift = math.sin(math.pi * u ** 0.8) if u < 1.0 else 0.0
    return Vector((0.0, STRIDE * (ease - 0.5), height * lift)), lift


def _move(t):
    """Slow, weighty knuckle walk: the body rolls onto the planted fist and drops on every landing."""
    p = (t / MOVE_TIME) % 1.0
    pose = _rest_pose()
    side_w = math.cos(math.tau * (p - 0.31))  # 1 while the left fist swings, -1 while the right one does
    drop = abs(math.sin(math.tau * p)) ** 0.7
    pose["offset"] = Vector((0.1 * side_w, 0.1, 0.13 * drop - 0.11))
    pose["pitch"] = -0.14 - 0.03 * (1.0 - drop)
    pose["roll"] = 0.13 * side_w
    pose["yaw"] = 0.11 * math.cos(math.tau * p)  # the leading shoulder comes forward
    pose["belly"] = 1.0 + 0.025 * (1.0 - drop)
    pose["head_pitch"] = 0.12 + 0.05 * math.cos(2 * math.tau * p - 0.8)
    pose["head_yaw"] = -0.07 * math.cos(math.tau * p)
    for side, s in SIDES.items():
        offset = 0.0 if side == "r" else 0.5
        move, lift = _step((p + offset) % 1.0, 0.42)
        pose["fist_" + side] = _mirror(FIST, s) + move + Vector((s * 0.06 * lift, 0.0, 0.0))
        pose["fist_pitch_" + side] = -0.35 * lift
        pose["shrug_" + side] = 0.12 * lift
        pose["foot_" + side] = _step((p + offset + 0.5) % 1.0, 0.24)[0]
    return pose


def _hands(offset_y, offset_z, pitch, head, x, y, z, fist_pitch, turn=0.0, shrug=0.0, belly=1.0):
    """A pose of the throw: both arms do the same."""
    pose = _rest_pose()
    pose["offset"] = Vector((0.0, offset_y, offset_z))
    pose["pitch"], pose["head_pitch"], pose["belly"] = pitch, head, belly
    for side, s in SIDES.items():
        pose["fist_" + side] = Vector((s * x, y, z))
        pose["fist_pitch_" + side] = fist_pitch
        pose["fist_turn_" + side] = turn
        pose["shrug_" + side] = shrug
    return pose


# (time, pose, easing of the way there)
def _throw_keys():
    return [
        (0.0, _rest_pose(), None),
        # squat over the rock and take hold of it
        (0.36, _hands(0.08, -0.22, -0.34, 0.16, 0.68, 1.1, 0.46, -0.2, 0.3), "smooth"),
        # swing it up in front of the body, over the head
        (0.66, _hands(0.02, -0.04, -0.04, 0.0, 0.98, 1.45, 2.05, 1.2, 0.45, 0.06), "in"),
        (0.96, _hands(-0.1, 0.1, 0.3, -0.24, 0.74, 0.15, 3.35, 2.5, 0.45, 0.16, 1.03), "out"),
        # lean far back under its weight
        (1.14, _hands(-0.2, 0.04, 0.46, -0.36, 0.74, -0.65, 3.05, 2.9, 0.45, 0.18, 1.05), "smooth"),
        # heave: the rock leaves the hands
        (RELEASE_TIME, _hands(0.14, 0.02, -0.14, 0.06, 0.7, 1.3, 3.0, 1.6, 0.35, 0.14), "in"),
        # follow through down and in front
        (1.52, _hands(0.3, -0.24, -0.52, 0.3, 0.86, 1.75, 0.95, 0.5, 0.1, 0.02, 0.97), "out"),
        (1.74, _hands(0.2, -0.18, -0.34, 0.2, 1.12, 1.25, 0.45, -0.1), "smooth"),
        (ATTACK_TIME, _rest_pose(), "smooth"),
    ]


EASE = {"smooth": lambda x: x * x * (3 - 2 * x), "in": lambda x: x * x, "out": lambda x: 1 - (1 - x) * (1 - x)}


def _attack(t):
    keys = _throw_keys()
    for (t0, a, _), (t1, b, ease) in zip(keys, keys[1:]):
        if t <= t1:
            k = EASE[ease](max(0.0, (t - t0) / (t1 - t0)))
            return {name: a[name] + (b[name] - a[name]) * k for name in a}
    return keys[-1][1]


def _ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# The order in which the stones take their places: from the ground up.
BUILD_ORDER = ("foot_r", "foot_l", "leg_r", "leg_l", "belly", "fist_r", "fist_l", "torso", "fore_r", "fore_l",
               "arm_r", "arm_l", "shoulder_r", "shoulder_l", "head")


def _centres():
    """bone -> the middle of its rocks in the rest pose."""
    at = {}
    for p, bone in _anchors():
        at.setdefault(bone, []).append(p)
    return {bone: sum(points, Vector()) / len(points) for bone, points in at.items()}


def _appear(armature, t):
    """Loose stones work up out of the ground all round, roll in to a heap and build themselves into the golem from
    the feet up, which sags under its own weight and settles into idle's first frame. Below z = 0 is under ground."""
    k = t / APPEAR_TIME
    target = {}
    _apply(armature, _idle(0.0), lambda bone, motion: target.__setitem__(bone, motion))
    centres = _centres()
    # The weight settling on it at the end.
    sag = -0.16 * math.sin(math.pi * _ss(0.8, 1.0, k)) * (1.0 - _ss(0.8, 1.0, k) * 0.5)
    for order, bone in enumerate(BUILD_ORDER):
        if k >= 1.0:
            vat.set_bone(armature, bone, target[bone])
            continue
        rest = centres[bone]
        goal = target[bone] @ rest
        goal_turn = target[bone].to_quaternion()
        # Where it starts and where it lies in the heap: scattered by its place in the order, the golden angle apart.
        angle = order * 2.39996 + 0.7
        way = Vector((math.cos(angle), math.sin(angle), 0.0))
        far = way * (1.55 + 0.55 * ((order * 5) % 7) / 6.0) + Vector((0.0, 0.0, -0.75))
        low = 0.26 + 0.55 * (order / (len(BUILD_ORDER) - 1.0))
        heap = way * (0.62 - 0.4 * order / len(BUILD_ORDER)) + Vector((0.0, 0.0, low))
        roll_axis = Vector((-way.y, way.x, 0.0))

        born = 0.012 * order
        surface = _ss(born, born + 0.2, k)
        gather = _ss(born + 0.06, 0.44 + 0.008 * order, k)
        stand = _ss(0.42 + 0.022 * order, 0.62 + 0.022 * order, k)

        # Up through the ground, then rolling in along it, bouncing a little.
        start = Vector((far.x, far.y, far.z + (0.3 - far.z) * surface))
        at = start.lerp(heap, gather)
        at.z += 0.2 * abs(math.sin(math.pi * 2.0 * gather)) * (1.0 - gather) * surface
        rolled = Quaternion(roll_axis, -(1.0 - gather) * 6.5) @ Quaternion((0.3, 0.5, 0.8), order * 1.9)
        # The jostle of the heap before it rises.
        jostle = _ss(0.3, 0.42, k) * (1.0 - stand)
        at += way * (0.035 * math.sin(40.0 * k + order)) * jostle

        turn = rolled.slerp(goal_turn, stand)
        at = at.lerp(goal, stand)
        at.z += 0.28 * math.sin(math.pi * stand)
        if not bone.startswith("foot_"):
            at.z += sag
        vat.set_bone(armature, bone, Matrix.Translation(at) @ turn.to_matrix().to_4x4() @ Matrix.Translation(-rest))


def animate(obj, out_dir):
    armature = vat.rig(obj, _weights(obj.data))

    def clip(pose):
        return lambda t: _apply(armature, pose(t))

    def hands():
        pose = _attack(RELEASE_TIME)
        return (pose["fist_r"] + pose["fist_l"]) / 2

    vat.bake_vat(obj, [
        vat.Clip("idle", IDLE_TIME, clip(_idle)),
        vat.Clip("move", MOVE_TIME, clip(_move), speed=round(STRIDE / (DUTY * MOVE_TIME), 3)),
        vat.Clip("attack", ATTACK_TIME, clip(_attack), loop=False),
        vat.Clip("appear", APPEAR_TIME, lambda t: _appear(armature, t), loop=False),
    ], out_dir, sockets=[vat.Socket("throw", "attack", RELEASE_TIME, hands)])
