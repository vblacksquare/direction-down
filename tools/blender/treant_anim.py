"""Animations of the Rotten Tree (treant.py), baked by vat.py.

Poses are computed here: the hips carry the chest, the chest the arms and the head, the head the jaw and the crown,
which lags behind; arms and legs are solved by two-segment IK from where the hands and feet should be. The bark bends at
the joints: a vertex may be held by two bones.
Blender space: front +Y, up +Z, the creature's right is +X.

The clips of the telegraphed attacks are named after the "anim" of the attack definitions (mods/core/boss.gd),
their windup matching the attack's, with a socket where it strikes: the game lines that moment up with the
telegraph, so a changed windup still lands in step.
"""

import json
import math
import os

import bpy
from mathutils import Euler, Matrix, Vector

import treant as g
import vat

IDLE_TIME = 4.8
WALK_TIME = 1.5
WALK_STRIDE = 2.5
WALK_DUTY = 0.62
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
DEATH_TIME = 3.6

SKULL = Vector((0.0, 0.42, 5.05))
SIDES = g.SIDES
TURNS = ("roll", "yaw", "twist", "lean", "look", "tilt", "sway")  # change sign in a mirrored pose


def _smooth(x):
    return x * x * (3 - 2 * x)


EASE = {"smooth": _smooth, "in": lambda x: x * x, "out": lambda x: 1 - (1 - x) * (1 - x), "snap": lambda x: x ** 3}


# ---------------------------------------------------------------- posing


def _rest():
    pose = {
        "lift": 0.0,  # the whole tree off the ground, or down in it
        "fall": 0.0,  # ... and felled, about its toes
        "offset": Vector(), "pitch": 0.0, "roll": 0.0, "yaw": 0.0,  # hips (+ pitch: leans back)
        "bend": 0.0, "twist": 0.0, "lean": 0.0,  # chest about the waist
        "head": 0.0, "look": 0.0, "tilt": 0.0, "jaw": 0.0,
        "nod": 0.0, "sway": 0.0,  # the crown, against the head
    }
    for side, s in SIDES.items():
        pose["hand_" + side] = Vector()  # where the wrist goes, from its rest place, riding the chest
        pose["to_" + side] = g.mirror(g.WRIST, s)  # where it goes in the world...
        pose["grip_" + side] = 0.0  # ...and how much that counts
        pose["curl_" + side] = 0.0  # + turns the hand forward and up
        pose["fist_" + side] = 0.0  # closes the fingers
        pose["foot_" + side] = Vector()
        pose["toe_" + side] = 0.0
    return pose


BOTH = {"hands": "hand_", "to": "to_", "grip": "grip_", "curl": "curl_", "fist": "fist_", "feet": "foot_", "toes": "toe_"}


def _pose(base=None, **changes):
    """A pose from the rest pose (or `base`). The names in BOTH set both sides at once; vectors are given for the
    right and mirrored for the left."""
    pose = dict(base if base else _rest())
    for key, value in changes.items():
        if key in BOTH:
            for side, s in SIDES.items():
                pose[BOTH[key] + side] = g.mirror(Vector(value), s) if isinstance(value, tuple) else value
        else:
            pose[key] = Vector(value) if isinstance(value, tuple) else value
    return pose


def _mirrored(pose):
    out = {}
    for key, value in pose.items():
        name = key[:-1] + ("l" if key[-1] == "r" else "r") if key[-2:] in ("_r", "_l") else key
        out[name] = g.mirror(value, -1) if isinstance(value, Vector) else -value if key in TURNS else value
    return out


def _keys(keys):
    """pose(t) through (time, pose, easing of the way there)."""
    def pose(t):
        for (t0, a, _), (t1, b, ease) in zip(keys, keys[1:]):
            if t <= t1:
                k = EASE[ease](max(0.0, (t - t0) / max(t1 - t0, 1e-6)))
                return {name: a[name] + (b[name] - a[name]) * k for name in a}
        return keys[-1][1]

    return pose


def _rot(pivot, x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(pivot) @ Euler((x, y, z)).to_matrix().to_4x4() @ Matrix.Translation(-pivot)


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


def _solve(put, root, rest, target, turn, names):
    """Two-segment IK: the bones names[0] and names[1] reach from `root` posed (a point) to `target`, the joint bending
    as in the rest pose, turned by `turn` with the body. rest: the three joints in the rest pose. Returns (end point,
    rotation of the lower segment)."""
    r0, r1, r2 = rest
    a, b = (r1 - r0).length, (r2 - r1).length
    d = target - root
    length = max(min(d.length, a + b - 0.01), abs(a - b) + 0.05)
    along = d.normalized()
    rest_pole = _perp(r1 - r0, r2 - r0)
    pole = _perp(turn @ rest_pole, along)
    x = (a * a - b * b + length * length) / (2 * length)
    joint = root + along * x + pole * math.sqrt(max(a * a - x * x, 0.0))
    end_point = root + along * length
    upper = _basis(joint - root, pole) @ _basis(r1 - r0, rest_pole).transposed()
    lower = _basis(end_point - joint, pole) @ _basis(r2 - r1, rest_pole).transposed()
    put(names[0], _place(root, upper, r0))
    put(names[1], _place(joint, lower, r1))
    return end_point, lower


def _apply(armature, pose):
    felled = _rot(Vector((0.0, 0.9, 0.0)), -pose["fall"])

    def put(name, deform):
        vat.set_bone(armature, name, felled @ deform)

    lift = Vector((0.0, 0.0, pose["lift"]))
    hips = Matrix.Translation(pose["offset"] + lift) @ _rot(g.PELVIS, pose["pitch"], pose["roll"], pose["yaw"])
    chest = hips @ _rot(g.WAIST, pose["bend"], pose["lean"], pose["twist"])
    turn = chest.to_3x3()
    put("pelvis", hips)
    put("chest", chest)
    head = chest @ _rot(SKULL, pose["head"], pose["tilt"], pose["look"])
    put("head", head)
    put("jaw", head @ _rot(g.JAW, -pose["jaw"]))
    put("crown", head @ _rot(g.CROWN, pose["nod"], pose["sway"]))

    for side, s in SIDES.items():
        shoulder, elbow, wrist = (g.mirror(v, s) for v in (g.SHOULDER, g.ELBOW, g.WRIST))
        rides = chest @ (wrist + pose["hand_" + side])
        target = rides.lerp(pose["to_" + side], pose["grip_" + side])
        end, lower = _solve(put, chest @ shoulder, (shoulder, elbow, wrist), target, turn, ("upper_" + side, "fore_" + side))
        hand = _place(end, Euler((pose["curl_" + side], 0.0, 0.0)).to_matrix() @ lower, wrist)
        put("hand_" + side, hand)
        put("fingers_" + side, hand @ _rot(wrist + Vector((0.0, 0.5, -0.8)), -pose["fist_" + side]))

        hip, knee, ankle = (g.mirror(v, s) for v in (g.HIP, g.KNEE, g.ANKLE))
        goal = ankle + pose["foot_" + side] + lift
        reached, _ = _solve(put, hips @ hip, (hip, knee, ankle), goal, hips.to_3x3(), ("thigh_" + side, "shin_" + side))
        put("foot_" + side, _place(reached, Euler((pose["toe_" + side], 0.0, 0.0)).to_matrix(), ankle))


# ---------------------------------------------------------------- clips


def _idle(t):
    """It stands as if the wind held it up: a slow breath, the crown swaying after the head."""
    w = math.tau * t / IDLE_TIME
    breath = (1.0 - math.cos(2 * w)) / 2
    pose = _pose(offset=(0.07 * math.sin(w), 0.0, -0.06 * breath), lean=0.025 * math.sin(w), bend=-0.05 + 0.04 * breath,
                 head=-0.08 + 0.05 * math.cos(w), look=0.16 * math.sin(w), tilt=0.05 * math.sin(w - 0.6), jaw=0.12 * breath,
                 sway=0.06 * math.sin(w - 1.1), nod=0.03 * math.sin(2 * w - 1.0))
    for side, s in SIDES.items():
        pose["hand_" + side] = Vector((s * 0.05 * breath, 0.07 * math.sin(w - 0.8) * s, 0.05 * breath))
        pose["fist_" + side] = 0.12 * breath
    return pose


def _step(q, stride, duty, height):
    """A foot at q in 0..1 from the moment it lands: (offset, how high in its swing)."""
    if q < duty:
        return Vector((0.0, stride * (0.5 - q / duty), 0.0)), 0.0
    u = (q - duty) / (1.0 - duty)
    high = math.sin(math.pi * u)
    return Vector((0.0, stride * (_smooth(u) - 0.5), height * high)), high


def _walk(t):
    """A trudge: the trunk rolls over each planted root, the arms swing like cut boughs."""
    p = (t / WALK_TIME) % 1.0
    w = math.tau * p
    drop = abs(math.sin(w)) ** 0.7
    pose = _pose(offset=(0.2 * math.cos(w - 1.95), 0.05, 0.16 * drop - 0.26), pitch=-0.05, roll=0.07 * math.cos(w - 1.95),
                 yaw=0.1 * math.cos(w), twist=-0.18 * math.cos(w), bend=-0.12 - 0.04 * (1.0 - drop),
                 lean=-0.05 * math.cos(w - 1.95), head=0.02 + 0.05 * math.cos(2 * w), jaw=0.08,
                 sway=0.08 * math.cos(w - 3.0), nod=0.07 * math.cos(2 * w - 1.2))
    for side, s in SIDES.items():
        phase = p if side == "r" else p + 0.5
        move, high = _step(phase % 1.0, WALK_STRIDE, WALK_DUTY, 0.6)
        pose["foot_" + side] = move
        pose["toe_" + side] = -0.4 * high
        arm = math.cos(math.tau * phase - 0.25)
        pose["hand_" + side] = Vector((s * 0.08, -0.6 * arm, 0.2 * abs(arm)))
    return pose


def _swipe(left=False):
    """One arm is drawn far back and sweeps the whole ground in front, from its own side to the other."""
    wind = _pose(yaw=-0.14, twist=-0.6, bend=0.06, offset=(0.12, -0.2, -0.22), head=-0.02, look=0.45, jaw=0.3, sway=0.08,
                 grip_r=1.0, to_r=(4.1, -1.3, 3.5), curl_r=0.5, hand_l=(0.1, 0.5, 0.3))
    cocked = _pose(wind, twist=-0.76, offset=(0.16, -0.3, -0.3), to_r=(3.9, -1.9, 3.7), jaw=0.45)
    hit = _pose(yaw=0.08, twist=0.16, bend=-0.44, pitch=-0.08, offset=(0.0, 0.4, -0.62), head=0.2, look=-0.05, jaw=0.7,
                sway=-0.14, nod=-0.1, grip_r=1.0, to_r=(1.5, 3.9, 1.5), curl_r=0.35, hand_l=(-0.35, -0.7, 0.5))
    through = _pose(hit, yaw=0.16, twist=0.72, bend=-0.34, offset=(-0.12, 0.35, -0.5), to_r=(-2.3, 3.2, 1.9), look=0.1, sway=0.16)
    over = _pose(through, twist=0.8, to_r=(-2.7, 2.6, 2.3), jaw=0.3)
    poses = [_rest(), wind, cocked, hit, through, over, _rest()]
    if left:
        poses = [_mirrored(p) for p in poses]
    times = [(0.0, None), (0.5, "smooth"), (0.76, "smooth"), (SWIPE, "in"), (SWIPE + 0.14, "out"), (SWIPE + 0.26, "out"),
             (SWIPE + SWIPE_END, "smooth")]
    return _keys([(t, p, e) for (t, e), p in zip(times, poses)])


def _beaten():
    """Both fists in the ground."""
    return _pose(bend=-0.82, pitch=-0.16, offset=(0, 0.55, -0.95), head=0.45, jaw=0.4, nod=-0.18, grip=1.0, to=(0.75, 3.75, 0.85),
                 curl=0.15, fist=1.1, feet=(0.15, 0.0, 0.0))


def _slam():
    """Both fists high over the crown, a long creak, and down: the ground wave starts where they land."""
    up = _pose(bend=0.3, offset=(0, -0.2, 0.0), head=-0.18, jaw=0.35, grip=1.0, to=(1.5, 0.3, 7.6), curl=0.3, fist=1.1, nod=0.1)
    top = _pose(up, bend=0.44, pitch=0.06, offset=(0, -0.36, 0.04), to=(0.8, -0.5, 8.1), jaw=0.75, nod=0.18)
    return _keys([(0.0, _rest(), None), (0.72, up, "smooth"), (1.12, top, "out"), (SLAM, _beaten(), "snap")])


def _slam_loop(t):
    w = math.tau * t / SLAM_LOOP
    pose = _beaten()
    pose["offset"] = pose["offset"] + Vector((0.0, 0.0, 0.04 * math.sin(2 * w)))
    pose["nod"] += 0.06 * math.sin(3 * w)
    pose["sway"] = 0.05 * math.sin(2 * w)
    return pose


def _rooted():
    """The hands are roots again: driven into the ground on both sides, the vines grow from them."""
    return _pose(bend=-0.5, pitch=-0.08, offset=(0, 0.15, -1.0), head=-0.1, jaw=0.5, grip=1.0, to=(2.5, 2.1, 0.55), curl=-0.1,
                 feet=(0.25, 0.0, 0.0))


def _vines():
    rear = _pose(bend=0.22, offset=(0, -0.15, -0.1), head=-0.25, jaw=0.5, grip=1.0, to=(3.1, 1.0, 5.6), curl=0.6, nod=0.1)
    deep = _pose(_rooted(), offset=(0, 0.18, -1.1), bend=-0.56)
    return _keys([(0.0, _rest(), None), (0.5, rear, "smooth"), (0.8, deep, "snap"), (1.0, _rooted(), "out"), (VINES, _rooted(), "smooth")])


def _vines_loop(t):
    """It strains, and with each throw the whole trunk jerks (two a cycle)."""
    w = math.tau * t / VINES_LOOP
    jerk = max(0.0, math.sin(2 * w)) ** 3
    pose = _rooted()
    pose["bend"] += 0.16 * jerk
    pose["head"] -= 0.18 * jerk
    pose["jaw"] += 0.35 * jerk
    pose["twist"] = 0.12 * math.sin(w)
    pose["look"] = 0.2 * math.sin(w)
    pose["nod"] = -0.12 * max(0.0, math.sin(2 * w - 0.8)) ** 2
    pose["sway"] = 0.07 * math.sin(w - 0.7)
    return pose


def _arrival():
    """A dead crown breaks through the ground, then two hands, and it hauls itself out."""
    under = _pose(lift=-8.4, bend=-0.35, head=0.25, grip=1.0, to=(2.3, 1.7, -2.2), curl=0.4)
    crown = _pose(under, lift=-5.9, sway=0.1)
    hands = _pose(crown, lift=-5.5, to=(2.7, 1.9, 1.0), curl=0.2, sway=-0.06)
    hold = _pose(hands, lift=-5.3, to=(2.7, 2.0, 0.5), curl=-0.2, jaw=0.3)
    haul = _pose(hold, lift=-1.6, bend=-0.55, head=-0.1, jaw=0.6)
    out = _pose(offset=(0, 0.1, -0.7), bend=-0.5, head=-0.15, jaw=0.6, grip=1.0, to=(2.7, 2.0, 0.6), curl=-0.2, feet=(0.2, 0, 0))
    moan = _pose(offset=(0, -0.1, -0.15), bend=0.26, head=-0.35, jaw=1.0, hands=(0.7, -0.2, 0.8), curl=0.4, nod=0.12)
    return _keys([(0.0, under, None), (0.7, crown, "out"), (1.15, crown, "smooth"), (1.45, hands, "out"), (1.65, hold, "in"),
                  (1.8, hold, "smooth"), (ARRIVAL - 0.12, haul, "in"), (ARRIVAL, out, "smooth"), (ARRIVAL + 0.42, moan, "smooth"),
                  (ARRIVAL + ARRIVAL_END, _rest(), "smooth")])


def _death():
    """It tries to stand, the roots let go, and it comes down like any felled tree."""
    hit = _pose(offset=(0, -0.25, -0.15), bend=0.3, lean=0.12, head=-0.3, jaw=0.9, hands=(0.5, -0.2, 0.7), nod=0.15)
    still = _pose(offset=(0.05, 0.0, -0.05), bend=0.05, head=0.1, jaw=0.35, hands=(0.1, 0.1, 0.1), sway=0.06)
    lean = _pose(still, fall=0.16, nod=-0.1)
    down = _pose(fall=1.47, bend=0.06, head=-0.1, jaw=0.7, hands=(0.9, -0.55, 2.3), curl=0.5, look=0.35, nod=0.05,
                 toes=0.15)
    bounce = _pose(down, fall=1.41, nod=-0.1, hands=(0.9, -0.45, 2.1))
    return _keys([(0.0, _rest(), None), (0.4, hit, "out"), (1.0, still, "smooth"), (1.8, lean, "in"), (2.65, down, "in"),
                  (2.82, bounce, "out"), (3.0, down, "in"), (DEATH_TIME, down, "smooth")])


def _clips():
    """(name, seconds, pose(t), loop, speed, fps, strike time or None)"""
    return [
        ("idle", IDLE_TIME, _idle, True, 0.0, 5, None),
        ("walk", WALK_TIME, _walk, True, round(WALK_STRIDE / (WALK_DUTY * WALK_TIME), 3), 12, None),
        ("swipe_right", SWIPE + SWIPE_END, _swipe(), False, 0.0, 14, SWIPE),
        ("swipe_left", SWIPE + SWIPE_END, _swipe(left=True), False, 0.0, 14, SWIPE),
        ("arrival", ARRIVAL + ARRIVAL_END, _arrival(), False, 0.0, 10, ARRIVAL),
        ("slam", SLAM, _slam(), False, 0.0, 14, SLAM),
        ("slam_loop", SLAM_LOOP, _slam_loop, True, 0.0, 15, None),
        ("slam_end", SLAM_END, _keys([(0.0, _beaten(), None), (SLAM_END, _rest(), "smooth")]), False, 0.0, 10, None),
        ("vines", VINES, _vines(), False, 0.0, 12, VINES),
        ("vines_loop", VINES_LOOP, _vines_loop, True, 0.0, 12, None),
        ("vines_end", VINES_END, _keys([(0.0, _rooted(), None), (VINES_END, _rest(), "smooth")]), False, 0.0, 10, None),
        ("death", DEATH_TIME, _death(), False, 0.0, 8, None),
    ]


def rigged(obj):
    """The armature, weighted by the bones treant.py stored on every vertex."""
    first, second, share = (obj.data.attributes[name].data for name in (g.BONE_LAYER, g.SECOND_LAYER, g.SHARE_LAYER))
    weights = []
    for i in range(len(obj.data.vertices)):
        a, b, k = g.BONES[first[i].value - 1], g.BONES[second[i].value - 1], share[i].value
        weights.append({a: 1.0 - k, b: k} if a != b else a)
    return vat.rig(obj, weights)


def animate(obj, out_dir):
    armature = rigged(obj)

    def clip(pose):
        return lambda t: _apply(armature, pose(t))

    def hand(side):
        def point():
            bone = obj.data.attributes[g.BONE_LAYER].data
            posed = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
            held = [v.co for i, v in enumerate(posed.vertices) if g.BONES[bone[i].value - 1] == "hand_" + side]
            return sum(held, Vector()) / len(held)
        return point

    clips, sockets = [], []
    for name, seconds, pose, loop, speed, fps, strike in _clips():
        clips.append(vat.Clip(name, seconds, clip(pose), loop=loop, speed=speed, fps=fps))
        if strike is not None:
            sockets.append(vat.Socket(name, name, strike, hand("l" if name == "swipe_left" else "r")))
    vat.bake_vat(obj, clips, out_dir, sockets=sockets, drop_bits=(2, 5))
    _alias(os.path.join(out_dir, obj.name + ".anim.json"), "attack", "swipe_right")


def _alias(path, name, of):
    """The clip `name` is the clip `of`, strike and all, without baking its frames twice."""
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"][name] = meta["clips"][of]
    meta["sockets"][name] = dict(meta["sockets"][of], clip=name)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
