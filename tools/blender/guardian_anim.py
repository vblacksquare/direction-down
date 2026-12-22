"""Animations of the planet guardian (guardian.py), baked by vat.py.

Every part moves rigidly with its bone. Poses are computed here: the hips carry the chest, the chest the
arms, neck, halo; arms and legs are solved by two-segment IK from where the hands and paws should be.
Blender space: front +Y, up +Z, the creature's right is +X.

The clips of the telegraphed attacks are named after the "anim" of the attack definitions (mods/core/boss.gd),
their windup matching the attack's, with a socket where it strikes: the game lines that moment up with the
telegraph, so a changed windup still lands in step.
"""

import math

import bpy
from mathutils import Euler, Matrix, Vector

import guardian as g
import vat

IDLE_TIME = 3.6
WALK_TIME = 1.47
WALK_STRIDE = 2.0
WALK_DUTY = 0.62
RUN_TIME = 0.9
RUN_STRIDE = 2.2
RUN_DUTY = 0.58
ATTACK_TIME = 1.9
STRIKE = 1.3  # the swipe lands: the same moment as the golem's throw the boss used to play
RECOVER = 0.4  # EnemyAttackDef.recover
ARRIVAL = 2.5  # the windups of the attacks in mods/core/boss.gd
SLAM = 1.1
STOMP = 1.3
QUAKE = 1.4
LEAP = 1.2
SUMMON = 2.0
BEAMS = 1.8
BEAMS_LOOP = 3.0
ROAR_TIME = 1.4
DEATH_TIME = 2.6

NECK_BASE = Vector((0.0, 0.1, 4.0))
SKULL = Vector((0.0, 0.8, 4.36))

SIDES = g.SIDES


def _smooth(x):
    return x * x * (3 - 2 * x)


EASE = {"smooth": _smooth, "in": lambda x: x * x, "out": lambda x: 1 - (1 - x) * (1 - x), "snap": lambda x: x ** 3}


# ---------------------------------------------------------------- posing


def _rest():
    pose = {
        "lift": 0.0,  # the whole creature off the ground
        "offset": Vector(), "pitch": 0.0, "roll": 0.0, "yaw": 0.0,  # hips (+ pitch: nose up)
        "bend": 0.0, "twist": 0.0, "lean": 0.0,  # chest about the waist
        "neck": 0.0, "head": 0.0, "look": 0.0, "jaw": 0.0,
        "spin": 0.0, "halo": 1.0,  # turn and size of the ring
        "tail": 0.0, "sway": 0.0,  # up and sideways
    }
    for side, s in SIDES.items():
        pose["hand_" + side] = Vector()  # where the wrist goes, from its rest place, riding the chest
        pose["to_" + side] = g.mirror(g.WRIST, s)  # where it goes in the world...
        pose["grip_" + side] = 0.0  # ...and how much that counts
        pose["curl_" + side] = 0.0  # + turns the claws forward and up
        pose["paw_" + side] = Vector()
        pose["toe_" + side] = 0.0
    return pose


def _pose(base=None, **changes):
    """A pose from the rest pose (or `base`). hands, to, grip, curl, paws, toes set both sides at once;
    vectors given for one side are mirrored for the left when set for both."""
    pose = dict(base if base else _rest())
    for key, value in changes.items():
        both = {"hands": "hand_", "to": "to_", "grip": "grip_", "curl": "curl_", "paws": "paw_", "toes": "toe_"}
        if key in both:
            for side, s in SIDES.items():
                pose[both[key] + side] = g.mirror(Vector(value), s) if isinstance(value, tuple) else value
        else:
            pose[key] = Vector(value) if isinstance(value, tuple) else value
    return pose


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
    return (Matrix.Translation(pivot) @ Euler((x, y, z)).to_matrix().to_4x4() @ Matrix.Translation(-pivot))


def _basis(axis, hint):
    z = axis.normalized()
    x = (hint - z * hint.dot(z)).normalized()
    return Matrix((x, z.cross(x), z)).transposed()


def _perp(v, axis):
    a = axis.normalized()
    return (v - a * v.dot(a)).normalized()


def _solve(armature, root, rest, target, turn, names):
    """Two-segment IK: the bones names[0] (root..mid) and names[1] (mid..end) reach from `root` posed (a
    point) to `target`, the joint bending as in the rest pose, turned by `turn` with the body. rest: the three
    joints in the rest pose. Returns (end point, rotation of the lower segment)."""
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
    vat.set_bone(armature, names[0], _place(root, upper, r0))
    vat.set_bone(armature, names[1], _place(joint, lower, r1))
    return end_point, lower


def _place(at, rotation, rest):
    """Moves a part from `rest` to `at`, turned by `rotation` about that point."""
    return Matrix.Translation(at) @ rotation.to_4x4() @ Matrix.Translation(-rest)


def _apply(armature, pose):
    lift = Vector((0.0, 0.0, pose["lift"]))
    hips = Matrix.Translation(pose["offset"] + lift) @ _rot(g.PELVIS, pose["pitch"], pose["roll"], pose["yaw"])
    chest = hips @ _rot(g.WAIST, pose["bend"], pose["lean"], pose["twist"])
    turn = chest.to_3x3()
    vat.set_bone(armature, "pelvis", hips)
    vat.set_bone(armature, "chest", chest)
    neck = chest @ _rot(NECK_BASE, pose["neck"], 0.0, pose["look"] * 0.4)
    head = neck @ _rot(SKULL, pose["head"], 0.0, pose["look"] * 0.6)
    vat.set_bone(armature, "neck", neck)
    vat.set_bone(armature, "head", head)
    vat.set_bone(armature, "jaw", head @ _rot(g.JAW, -pose["jaw"]))
    vat.set_bone(armature, "ring", chest @ _rot(g.HUB, y=pose["spin"])
                 @ Matrix.Translation(g.HUB) @ Matrix.Scale(pose["halo"], 4) @ Matrix.Translation(-g.HUB))
    part = hips
    for i, pivot in enumerate(g.TAIL):
        part = part @ _rot(pivot, -pose["tail"] * (1.0 if i == 0 else 0.55), 0.0, pose["sway"] * (0.5 + 0.2 * i))
        vat.set_bone(armature, "tail_%d" % i, part)

    for side, s in SIDES.items():
        shoulder, elbow, wrist = (g.mirror(v, s) for v in (g.SHOULDER, g.ELBOW, g.WRIST))
        root = chest @ shoulder
        rides = chest @ (wrist + pose["hand_" + side])
        target = rides.lerp(pose["to_" + side] + lift, pose["grip_" + side])
        end, lower = _solve(armature, root, (shoulder, elbow, wrist), target, turn,
                            ("upper_" + side, "fore_" + side))
        curl = Euler((pose["curl_" + side], 0.0, 0.0)).to_matrix()
        vat.set_bone(armature, "hand_" + side, _place(end, curl @ lower, wrist))

        hip, knee, hock, paw = (g.mirror(v, s) for v in (g.HIP, g.KNEE, g.HOCK, g.PAW))
        foot = paw + pose["paw_" + side] + lift
        toe = pose["toe_" + side]
        ankle = foot + Euler((toe * 0.6, 0.0, 0.0)).to_matrix() @ (hock - paw)
        root = hips @ hip
        reached, _ = _solve(armature, root, (hip, knee, hock), ankle, hips.to_3x3(),
                            ("thigh_" + side, "shin_" + side))
        foot += reached - ankle  # out of reach: the leg stretches as far as it goes
        swing = (hock - paw).rotation_difference(reached - foot).to_matrix()
        vat.set_bone(armature, "meta_" + side, _place(foot, swing, paw))
        vat.set_bone(armature, "paw_" + side, _place(foot, Euler((toe, 0.0, 0.0)).to_matrix(), paw))


# ---------------------------------------------------------------- clips


def _idle(t):
    """Slow breathing, a look around, the halo rocking. Starts in the rest pose."""
    w = math.tau * t / IDLE_TIME
    breath = (1.0 - math.cos(2 * w)) / 2
    pose = _pose(offset=(0.06 * math.sin(w), 0.0, -0.07 * breath), bend=0.035 * breath, neck=-0.05 * breath,
                 head=0.08 * math.sin(w), look=0.28 * math.sin(w), jaw=0.1 * breath, spin=0.22 * math.sin(w),
                 sway=0.18 * math.sin(w), tail=0.06 * (1.0 - math.cos(w)))
    for side, s in SIDES.items():
        pose["hand_" + side] = Vector((s * 0.07 * breath, 0.05 * math.sin(w) * s, 0.06 * breath))
        pose["curl_" + side] = 0.1 * breath
    return pose


def _step(q, stride, duty, height):
    """A paw at q in 0..1 from the moment it lands: (offset, how high in its swing)."""
    if q < duty:
        return Vector((0.0, stride * (0.5 - q / duty), 0.0)), 0.0
    u = (q - duty) / (1.0 - duty)
    high = math.sin(math.pi * u)
    return Vector((0.0, stride * (_smooth(u) - 0.5), height * high)), high


def _walk(t):
    """A heavy stride: the hips drop on every landing, the arms swing against the legs."""
    p = (t / WALK_TIME) % 1.0
    w = math.tau * p
    drop = abs(math.sin(w)) ** 0.7
    pose = _pose(offset=(0.14 * math.cos(w - 1.95), 0.05, 0.18 * drop - 0.2), pitch=-0.05,
                 roll=0.06 * math.cos(w - 1.95), yaw=0.09 * math.cos(w), twist=-0.16 * math.cos(w),
                 bend=-0.1 - 0.03 * (1.0 - drop), neck=0.08, head=0.05 * math.cos(2 * w), sway=0.3 * math.sin(w),
                 tail=0.15, spin=0.12 * math.sin(w), jaw=0.06)
    for side, s in SIDES.items():
        phase = p if side == "r" else p + 0.5
        move, high = _step(phase % 1.0, WALK_STRIDE, WALK_DUTY, 0.55)
        pose["paw_" + side] = move
        pose["toe_" + side] = -0.45 * high
        arm = math.cos(math.tau * phase)  # forward when the leg of its side is back
        pose["hand_" + side] = Vector((s * 0.05, -0.55 * arm, 0.2 * max(0.0, -arm)))
        pose["curl_" + side] = 0.25 * max(0.0, -arm)
    return pose


def _run(t):
    """The rage: a low, bounding charge, claws flung wide, the halo spinning."""
    p = (t / RUN_TIME) % 1.0
    w = math.tau * p
    bounce = abs(math.sin(w))
    pose = _pose(offset=(0.1 * math.cos(w - 1.8), 0.25, 0.34 * bounce - 0.45), pitch=-0.2, yaw=0.12 * math.cos(w),
                 twist=-0.22 * math.cos(w), bend=-0.28, neck=0.26, head=0.14, jaw=0.5 + 0.12 * math.sin(2 * w),
                 spin=w, tail=0.55 + 0.15 * math.sin(2 * w), sway=0.35 * math.sin(w))
    for side, s in SIDES.items():
        phase = p if side == "r" else p + 0.5
        move, high = _step(phase % 1.0, RUN_STRIDE, RUN_DUTY, 0.75)
        pose["paw_" + side] = move + Vector((0.0, 0.2, 0.0))
        pose["toe_" + side] = -0.7 * high
        arm = math.cos(math.tau * phase)
        pose["hand_" + side] = Vector((s * 0.3, -0.85 * arm - 0.1, 0.55 + 0.25 * max(0.0, -arm)))
        pose["curl_" + side] = 0.45
    return pose


def _attack():
    """The living claw rakes across the front; the siege fist braces behind."""
    rest = _rest()
    wind = _pose(yaw=-0.1, twist=-0.62, bend=0.12, offset=(0, -0.2, -0.15), head=-0.05, look=0.3, jaw=0.35,
                 tail=0.25, sway=-0.35, curl_r=0.6)
    wind.update(hand_r=Vector((0.75, -1.25, 1.55)), hand_l=Vector((0.1, 0.65, 0.35)))
    cocked = _pose(wind, twist=-0.72, offset=(0, -0.28, -0.2))
    cocked["hand_r"] = Vector((0.85, -1.4, 1.75))
    hit = _pose(yaw=0.1, twist=0.42, bend=-0.46, pitch=-0.08, offset=(0, 0.45, -0.42), neck=0.2, jaw=0.6,
                sway=0.3, tail=0.4, grip_r=1.0, curl_r=-0.55)
    hit.update(to_r=Vector((0.25, 3.0, 1.75)), hand_l=Vector((-0.35, -0.6, 0.45)))
    through = _pose(hit, twist=0.74, bend=-0.38, offset=(0, 0.35, -0.36), curl_r=-0.2)
    through["to_r"] = Vector((-1.5, 2.0, 1.35))
    return _keys([(0.0, rest, None), (0.7, wind, "smooth"), (1.08, cocked, "smooth"), (STRIKE, hit, "snap"),
                  (1.48, through, "out"), (ATTACK_TIME, rest, "smooth")])


def _arrival():
    """It drops out of the sky, lands in a crouch with both fists and roars upright."""
    air = _pose(lift=24.0, bend=0.15, neck=-0.2, head=-0.2, jaw=0.3, tail=0.5, hands=(0.55, -0.3, 1.5),
                curl=0.4, paws=(0.1, 0.1, 0.8), toes=-0.6)
    near = _pose(air, lift=3.5, bend=-0.15, hands=(0.4, 0.5, 1.9), jaw=0.6)
    land = _pose(offset=(0, 0.15, -1.15), bend=-0.6, pitch=-0.08, neck=0.35, head=0.2, jaw=0.2, halo=1.12,
                 tail=0.7, grip=1.0, curl=-0.3, paws=(0.2, 0.05, 0.0))
    land.update(to_r=Vector((2.0, 1.7, 1.0)), to_l=Vector((-2.0, 1.7, 1.0)))
    rise = _pose(offset=(0, 0, -0.45), bend=0.1, neck=-0.25, head=-0.25, jaw=0.7, hands=(0.5, 0.2, 0.55),
                 curl=0.4, paws=(0.1, 0.0, 0.0))

    def pose(t):
        if t < ARRIVAL:
            k = min(1.0, t / ARRIVAL)
            out = {n: air[n] + (near[n] - air[n]) * (k ** 3) for n in air}
            out["lift"] = 24.0 * (1.0 - k * k) * 0.94 + 24.0 * 0.06 * (1.0 - k)  # falls faster and faster
            out["spin"] = math.tau * 2 * k
            return out
        return after(t)

    after = _keys([(ARRIVAL, land, None), (ARRIVAL + 0.2, land, "smooth"), (ARRIVAL + RECOVER, rise, "smooth")])
    return pose


def _slam():
    """Both arms up over the head and down in front: the cone."""
    rest = _rest()
    up = _pose(bend=0.34, offset=(0, -0.22, 0.05), neck=-0.15, jaw=0.4, tail=0.2, curl=0.7, grip=1.0, halo=1.08)
    up.update(to_r=Vector((1.3, 0.15, 5.6)), to_l=Vector((-1.3, 0.15, 5.6)))
    top = _pose(up, bend=0.46, offset=(0, -0.32, 0.1), jaw=0.6)
    top.update(to_r=Vector((1.1, -0.35, 5.55)), to_l=Vector((-1.1, -0.35, 5.55)))
    hit = _pose(bend=-0.78, pitch=-0.14, offset=(0, 0.45, -0.75), neck=0.4, head=0.25, jaw=0.2, tail=0.75,
                curl=-0.45, grip=1.0, halo=0.94, paws=(0.12, 0.0, 0.0))
    hit.update(to_r=Vector((1.0, 2.75, 1.05)), to_l=Vector((-1.0, 2.75, 1.05)))
    held = _pose(hit, offset=(0, 0.42, -0.68), bend=-0.72)
    return _keys([(0.0, rest, None), (0.62, up, "smooth"), (0.9, top, "out"), (SLAM, hit, "snap"),
                  (SLAM + 0.16, held, "out"), (SLAM + RECOVER, rest, "smooth")])


def _stomp():
    """The built leg comes up high and drives into the ground: the shockwave to jump over."""
    rest = _rest()
    lift = _pose(offset=(0.34, -0.05, 0.06), roll=0.1, bend=0.12, lean=0.06, neck=-0.1, jaw=0.35, sway=0.3,
                 halo=1.05)
    lift.update(paw_l=Vector((-0.15, 0.55, 1.45)), toe_l=-0.5, hand_r=Vector((0.55, -0.1, 0.7)),
                hand_l=Vector((-0.6, 0.0, 1.1)), curl_r=0.4)
    top = _pose(lift, bend=0.24, jaw=0.6, halo=1.14, spin=1.2)
    top.update(paw_l=Vector((-0.18, 0.75, 1.85)), hand_r=Vector((0.65, -0.2, 0.95)), hand_l=Vector((-0.7, -0.1, 1.45)))
    hit = _pose(offset=(-0.22, 0.3, -0.62), roll=-0.07, bend=-0.3, neck=0.25, head=0.2, jaw=0.25, tail=0.6,
                halo=0.9, spin=1.6)
    hit.update(paw_l=Vector((-0.1, 0.6, 0.0)), hand_r=Vector((0.5, 0.3, -0.2)), hand_l=Vector((-0.55, 0.2, -0.3)))
    held = _pose(hit, offset=(-0.2, 0.28, -0.55))
    return _keys([(0.0, rest, None), (0.6, lift, "smooth"), (1.08, top, "smooth"), (STOMP, hit, "snap"),
                  (STOMP + 0.18, held, "out"), (STOMP + RECOVER, _pose(spin=0.0), "smooth")])


def _quake():
    """It rears back and calls the rocks down: arms to the sky, head up, the halo spinning up."""
    rest = _rest()
    reach = _pose(offset=(0, -0.3, -0.25), pitch=0.08, bend=0.3, neck=-0.4, head=-0.35, jaw=0.75, tail=0.2,
                  curl=0.9, grip=1.0, halo=1.15, spin=math.pi)
    reach.update(to_r=Vector((2.7, 0.6, 5.0)), to_l=Vector((-2.7, 0.6, 5.0)))
    peak = _pose(reach, bend=0.4, halo=1.25, spin=math.tau * 1.5, jaw=0.9)
    peak.update(to_r=Vector((2.2, 0.3, 5.7)), to_l=Vector((-2.2, 0.3, 5.7)))
    pull = _pose(offset=(0, 0.2, -0.5), bend=-0.35, neck=0.15, head=0.1, jaw=0.3, tail=0.45, curl=-0.2, grip=1.0,
                 spin=math.tau * 2)
    pull.update(to_r=Vector((2.1, 1.5, 2.3)), to_l=Vector((-2.1, 1.5, 2.3)))
    end = _pose(spin=math.tau * 2)
    return _keys([(0.0, rest, None), (0.6, reach, "smooth"), (1.18, peak, "smooth"), (QUAKE, pull, "snap"),
                  (QUAKE + RECOVER, end, "smooth")])


def _leap():
    """A deep crouch; at the strike the server moves it, and it comes down there."""
    rest = _rest()
    low = _pose(offset=(0, -0.2, -0.95), pitch=-0.1, bend=-0.4, neck=0.45, head=0.25, jaw=0.2, tail=0.5,
                hands=(0.35, -0.9, 0.2), curl=0.2, paws=(0.1, 0.0, 0.0))
    lowest = _pose(low, offset=(0, -0.3, -1.2), bend=-0.5, tail=0.75, jaw=0.45)
    lowest["hand_r"] = Vector((0.45, -1.15, 0.55))
    lowest["hand_l"] = Vector((-0.45, -1.15, 0.55))
    air = _pose(lift=2.6, bend=-0.1, neck=-0.1, jaw=0.8, tail=0.9, hands=(0.5, 0.35, 1.7), curl=0.5,
                paws=(0.1, -0.2, 0.55), toes=-0.6)
    land = _pose(offset=(0, 0.15, -1.05), bend=-0.55, pitch=-0.06, neck=0.3, head=0.2, jaw=0.25, tail=0.65,
                 grip=1.0, curl=-0.35, paws=(0.22, 0.05, 0.0), halo=1.1)
    land.update(to_r=Vector((2.1, 1.6, 1.0)), to_l=Vector((-2.1, 1.6, 1.0)))
    return _keys([(0.0, rest, None), (0.55, low, "smooth"), (LEAP - 0.04, lowest, "smooth"), (LEAP, air, "snap"),
                  (LEAP + 0.13, land, "in"), (LEAP + 0.22, land, "smooth"), (LEAP + RECOVER, rest, "smooth")])


def _summon():
    """Arms gathered to the heart, the halo winding up, then flung open: the brood arrives."""
    rest = _rest()
    gather = _pose(offset=(0, 0, -0.4), bend=-0.3, neck=0.3, head=0.25, jaw=0.15, grip=1.0, curl=0.35, halo=1.1,
                   spin=math.pi, paws=(0.1, 0.0, 0.0))
    gather.update(to_r=Vector((0.75, 1.8, 3.2)), to_l=Vector((-0.75, 1.8, 3.2)))
    strain = _pose(gather, offset=(0, -0.05, -0.55), bend=-0.38, halo=1.2, spin=math.tau * 2.5, tail=0.35)
    strain.update(to_r=Vector((0.55, 1.6, 3.0)), to_l=Vector((-0.55, 1.6, 3.0)))
    burst = _pose(offset=(0, -0.15, -0.1), bend=0.34, neck=-0.35, head=-0.3, jaw=0.95, grip=1.0, curl=0.8,
                  halo=1.32, spin=math.tau * 3, tail=0.6, paws=(0.1, 0.0, 0.0))
    burst.update(to_r=Vector((3.3, 0.6, 3.9)), to_l=Vector((-3.3, 0.6, 3.9)))
    end = _pose(spin=math.tau * 3)

    keys = _keys([(0.0, rest, None), (0.7, gather, "smooth"), (1.75, strain, "smooth"), (SUMMON, burst, "snap"),
                  (SUMMON + RECOVER, end, "smooth")])

    def pose(t):
        out = dict(keys(t))
        if 0.7 < t < 1.75:  # trembling with the strain
            out["lean"] = 0.035 * math.sin(t * 38.0)
            out["head"] += 0.05 * math.sin(t * 27.0)
        return out

    return pose


def _planted():
    """The beam stance: crouched over, both fists driven into the ground, the halo level behind."""
    pose = _pose(offset=(0, -0.15, -1.0), pitch=-0.05, bend=-0.5, neck=0.5, head=0.15, jaw=0.45, tail=0.6,
                 grip=1.0, curl=-0.2, halo=1.22, paws=(0.3, 0.0, 0.0))
    pose.update(to_r=Vector((2.25, 1.55, 1.15)), to_l=Vector((-2.25, 1.55, 1.15)))
    return pose


def _beams():
    rest = _rest()
    rear = _pose(offset=(0, -0.2, -0.15), bend=0.34, neck=-0.3, head=-0.2, jaw=0.6, grip=1.0, curl=0.6, halo=1.1)
    rear.update(to_r=Vector((2.3, 0.3, 4.9)), to_l=Vector((-2.3, 0.3, 4.9)))
    keys = _keys([(0.0, rest, None), (0.75, rear, "smooth"), (1.3, _planted(), "snap"), (BEAMS, _planted(), "smooth")])

    def pose(t):
        out = dict(keys(t))
        out["spin"] = math.tau * 2 * (t / BEAMS) ** 2  # winds up to two turns
        return out

    return pose


def _beams_loop(t):
    w = math.tau * t / BEAMS_LOOP
    pose = _planted()
    pose["spin"] = w
    pose["offset"] = pose["offset"] + Vector((0.0, 0.0, 0.05 * math.sin(3 * w)))
    pose["halo"] = 1.22 + 0.05 * math.sin(6 * w)
    pose["look"] = 0.25 * math.sin(w)
    pose["jaw"] = 0.45 + 0.15 * math.sin(3 * w)
    pose["sway"] = 0.25 * math.sin(w)
    return pose


def _beams_end():
    return _keys([(0.0, _planted(), None), (RECOVER, _rest(), "smooth")])


def _roar():
    """A new phase: it swells, throws its head up and bellows."""
    rest = _rest()
    crouch = _pose(offset=(0, 0, -0.35), bend=-0.25, neck=0.35, head=0.2, hands=(-0.2, 0.55, 0.45), halo=0.92)
    bellow = _pose(offset=(0, -0.15, -0.05), bend=0.3, neck=-0.35, head=-0.35, jaw=1.0, hands=(1.0, -0.15, 0.85),
                   curl=0.75, halo=1.28, spin=math.pi, tail=0.6)
    keys = _keys([(0.0, rest, None), (0.3, crouch, "smooth"), (0.55, bellow, "snap"), (1.0, bellow, "smooth"),
                  (ROAR_TIME, _pose(spin=math.tau), "smooth")])

    def pose(t):
        out = dict(keys(t))
        if 0.55 < t < 1.05:
            shake = math.sin(t * 55.0)
            out["lean"], out["head"] = 0.04 * shake, out["head"] + 0.05 * shake
        return out

    return pose


def _death():
    """It staggers, drops to its knees and pitches onto its face; the halo sags."""
    rest = _rest()
    hit = _pose(offset=(0, -0.35, -0.1), bend=0.4, lean=0.15, neck=-0.4, head=-0.3, jaw=0.9, hands=(0.6, -0.2, 0.9),
                curl=0.6, halo=1.15)
    sway = _pose(offset=(0.25, 0.0, -0.55), roll=0.12, bend=-0.1, lean=-0.12, neck=0.2, jaw=0.5,
                 hands=(0.15, 0.1, -0.1), spin=1.4)
    knees = _pose(offset=(0.1, 0.25, -1.45), bend=-0.3, neck=0.35, head=0.25, jaw=0.35, grip=1.0, curl=-0.2,
                  spin=2.0, halo=0.95, tail=0.45, paws=(0.3, -0.25, 0.0))
    knees.update(to_r=Vector((2.3, 0.9, 0.95)), to_l=Vector((-2.3, 0.9, 0.95)))
    down = _pose(offset=(0.15, 0.55, -1.45), pitch=-0.3, bend=-0.6, lean=0.08, neck=0.3, head=0.2, jaw=0.55,
                 grip=1.0, curl=-1.0, spin=2.5, halo=0.82, tail=0.22, sway=0.35, paws=(0.45, -0.5, 0.0))
    down.update(to_r=Vector((2.9, 1.2, 1.25)), to_l=Vector((-2.9, 1.5, 1.35)))
    bounce = _pose(down, offset=(0.15, 0.55, -1.35), head=0.05)
    return _keys([(0.0, rest, None), (0.35, hit, "out"), (0.9, sway, "smooth"), (1.45, knees, "in"),
                  (1.95, down, "in"), (2.12, bounce, "out"), (2.3, down, "in"), (DEATH_TIME, down, "smooth")])


def _clips():
    """(name, seconds, pose(t), loop, speed, fps, strike time or None)"""
    return [
        ("idle", IDLE_TIME, _idle, True, 0.0, 5, None),
        ("walk", WALK_TIME, _walk, True, round(WALK_STRIDE / (WALK_DUTY * WALK_TIME), 3), 12, None),
        ("run", RUN_TIME, _run, True, round(RUN_STRIDE / (RUN_DUTY * RUN_TIME), 3), 14, None),
        ("attack", ATTACK_TIME, _attack(), False, 0.0, 12, STRIKE),
        ("arrival", ARRIVAL + RECOVER, _arrival(), False, 0.0, 10, ARRIVAL),
        ("slam", SLAM + RECOVER, _slam(), False, 0.0, 12, SLAM),
        ("stomp", STOMP + RECOVER, _stomp(), False, 0.0, 12, STOMP),
        ("quake", QUAKE + RECOVER, _quake(), False, 0.0, 10, QUAKE),
        ("leap", LEAP + RECOVER, _leap(), False, 0.0, 12.5, LEAP),
        ("summon", SUMMON + RECOVER, _summon(), False, 0.0, 10, SUMMON),
        ("beams", BEAMS, _beams(), False, 0.0, 10, BEAMS),
        ("beams_loop", BEAMS_LOOP, _beams_loop, True, 0.0, 8, None),
        ("beams_end", RECOVER, _beams_end(), False, 0.0, 10, None),
        ("roar", ROAR_TIME, _roar(), False, 0.0, 10, None),
        ("death", DEATH_TIME, _death(), False, 0.0, 10, None),
    ]


def rigged(obj):
    """The armature, weighted by the bone guardian.py stored on every vertex."""
    bone = obj.data.attributes[g.BONE_LAYER].data
    return vat.rig(obj, [g.BONES[bone[i].value - 1] for i in range(len(obj.data.vertices))])


def animate(obj, out_dir):
    armature = rigged(obj)

    def clip(pose):
        return lambda t: _apply(armature, pose(t))

    def hand():
        bone = obj.data.attributes[g.BONE_LAYER].data
        posed = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        claws = [v.co for i, v in enumerate(posed.vertices) if g.BONES[bone[i].value - 1] == "hand_r"]
        return sum(claws, Vector()) / len(claws)

    clips, sockets = [], []
    for name, seconds, pose, loop, speed, fps, strike in _clips():
        clips.append(vat.Clip(name, seconds, clip(pose), loop=loop, speed=speed, fps=fps))
        if strike is not None:
            sockets.append(vat.Socket("swipe" if name == "attack" else name, name, strike, hand))
    vat.bake_vat(obj, clips, out_dir, sockets=sockets, drop_bits=(2, 4))
