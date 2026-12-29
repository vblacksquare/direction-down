"""Animations of the Salt Colossus (salt_colossus.py), baked by vat.py as bone matrices.

Poses are computed here: the hips carry everything; the chest turns on the waist and carries the mantle, the rings and
the arms; the legs are solved by two-segment IK from where the blades should stand. An arm can leave its ring and hang
on a chain of links, which are folded away inside its collar until then.
Blender space: front +Y, up +Z, the creature's right is +X.

The clips of its blows are named after the "anim" of the attack definitions (mods/core/salt_colossus.gd), their windup
matching the attack's, with a socket where it strikes. "idle@2" and "walk@2" are how it bears itself once its right
arm has come off the ring (the enemy's `bearings`).
"""

import json
import math
import os

from mathutils import Euler, Matrix, Vector

import army
import salt_colossus as c
import vat

IDLE_TIME = 5.2
WALK_TIME = 2.4
WALK_DUTY = 0.62
# Metres a second of the model (the game makes it 1.5 times as large, so this is 2.4 m/s there: its definition's speed).
WALK_SPEED = 1.6
WALK_STRIDE = WALK_SPEED * WALK_DUTY * WALK_TIME
# The windups and recoveries of the attacks in mods/core/salt_colossus.gd.
ARRIVAL, ARRIVAL_END = 3.6, 1.0
STAB, STAB_END = 1.1, 0.8
ROLL, ROLL_END = 1.5, 2.4
CAUGHT = ROLL + 1.85  # the rolled ring is back and on its shoulder (the game's bow reaches it then)
BRINE, BRINE_END = 1.4, 0.8
VOLLEY, VOLLEY_LOOP, VOLLEY_END = 1.4, 2.0, 0.7
SWING, SWING_END = 1.7, 1.5
SLUICE, SLUICE_END = 3.0, 2.5
# The strides it takes while it throws (STRIDES in the game): the seconds into the throw each blade lands, right, left,
# right; how long a step is in the air; how far the game carries the body with each (7.5 m), in model units; and how far
# behind a blade is left before it is dragged.
LANDS = (VOLLEY, 2.25, 3.1)
IN_AIR = 0.6
PACE = 5.0
DRAG = 3.4
ROAR = 2.2
DEATH_TIME = 4.6
FIFTH = math.tau / 5.0  # a ring has five knobs: turned this far it looks the same


def _smooth(x):
    return x * x * (3 - 2 * x)


EASE = {"smooth": _smooth, "in": lambda x: x * x, "out": lambda x: 1 - (1 - x) * (1 - x), "snap": lambda x: x ** 3,
        "line": lambda x: x}

VECTORS = ("off", "foot_r", "foot_l")
NUMBERS = ("lift", "pitch", "roll", "yaw", "c_pitch", "c_yaw", "c_roll", "m_pitch", "h_pitch", "h_yaw", "spin_r",
           "spin_l", "size_r", "size_l", "arm_r", "arm_l", "out_r", "out_l", "fore_r", "fore_l", "loose_r", "loose_l",
           "knee_up")


def _rest():
    pose = {name: 0.0 for name in NUMBERS}
    pose["size_r"] = pose["size_l"] = 1.0
    pose.update({name: Vector() for name in VECTORS})
    return pose


def _pose(base=None, **changes):
    pose = dict(base if base else _rest())
    for key, value in changes.items():
        pose[key] = Vector(value) if isinstance(value, tuple) else value
    return pose


def _mix(a, b, t):
    return {name: a[name] + (b[name] - a[name]) * t for name in a}


def _keys(keys):
    """pose(t) through (time, pose, easing of the way there)."""
    def pose(t):
        for (t0, a, _), (t1, b, ease) in zip(keys, keys[1:]):
            if t <= t1:
                return _mix(a, b, EASE[ease](max(0.0, (t - t0) / max(t1 - t0, 1e-6))))
        return dict(keys[-1][1])

    return pose


# ---------------------------------------------------------------- posing

def _turn(pivot, x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(pivot) @ Euler((x, y, z)).to_matrix().to_4x4() @ Matrix.Translation(-pivot)


def _scale(pivot, k):
    return Matrix.Translation(pivot) @ Matrix.Diagonal((k, k, k, 1.0)) @ Matrix.Translation(-pivot)


def _basis(axis, hint):
    z = axis.normalized()
    x = (hint - z * hint.dot(z)).normalized()
    return Matrix((x, z.cross(x), z)).transposed()


def _perp(v, axis):
    a = axis.normalized()
    return (v - a * v.dot(a)).normalized()


def _leg(put, side, hip, goal, forward, up):
    """The thigh from `hip` (posed) and the shin to `goal`, the knee bending forward (or up, fallen)."""
    s = c.SIDES[side]
    r0, r1, r2 = (c.mirror(v, s) for v in (c.HIP, c.KNEE, c.TIP))
    a, b = (r1 - r0).length, (r2 - r1).length
    d = goal - hip
    length = max(min(d.length, a + b - 0.005), abs(a - b) + 0.05)
    along = d.normalized()
    rest_pole = _perp(r1 - r0, r2 - r0)
    pole = _perp((forward @ rest_pole).lerp(Vector((0.0, 0.0, 1.0)), up), along)
    x = (a * a - b * b + length * length) / (2 * length)
    knee = hip + along * x + pole * math.sqrt(max(a * a - x * x, 0.0))
    end = hip + along * length
    for name, at, to, rest_at, rest_to in (("thigh_" + side, hip, knee, r0, r1), ("shin_" + side, knee, end, r1, r2)):
        turn = _basis(to - at, pole) @ _basis(rest_to - rest_at, rest_pole).transposed()
        put(name, Matrix.Translation(at) @ turn.to_4x4() @ Matrix.Translation(-rest_at))


def _apply(armature, pose):
    def put(name, deform):
        vat.set_bone(armature, name, deform)

    joints = army.RIGS["salt_colossus"]["joints"]
    lift = Vector((0.0, 0.0, pose["lift"]))
    hips = Matrix.Translation(pose["off"] + lift) @ _turn(joints["hips"], pose["pitch"], pose["roll"], pose["yaw"])
    chest = hips @ _turn(c.WAIST, pose["c_pitch"], pose["c_roll"], pose["c_yaw"])
    mantle = chest @ _turn(c.CHEST, pose["m_pitch"])
    put("hips", hips)
    put("chest", chest)
    put("mantle", mantle)
    put("head", mantle @ _turn(c.NECK, pose["h_pitch"], 0.0, pose["h_yaw"]))
    # The legs: the blades stand where the pose puts them, turned with the body when it spins.
    spun = Matrix.Rotation(pose["yaw"], 3, "Z")
    for side, s in c.SIDES.items():
        goal = spun @ c.mirror(c.TIP, s) + pose["foot_" + side] + lift
        _leg(put, side, hips @ c.mirror(c.HIP, s), goal, hips.to_3x3(), pose["knee_up"])
    for side, s in c.SIDES.items():
        ring = c.mirror(c.RING, s)
        put("ring_" + side, chest @ _turn(ring, 0.0, pose["spin_" + side], 0.0) @ _scale(ring, pose["size_" + side]))
        mount = c.mirror(c.MOUNT, s)
        loose = pose["loose_" + side]
        drop = Matrix.Translation(Vector((s * 0.55 * loose, 0.0, -1.2 * loose)))
        arm = chest @ drop @ _turn(mount, pose["arm_" + side], -s * pose["out_" + side], 0.0)
        put("arm_" + side, arm)
        put("fore_" + side, arm @ _turn(c.mirror(c.ELBOW, s), pose["fore_" + side]))
        # The chain between the bottom of the ring and the collar.
        rest = mount + Vector((0.0, 0.0, -0.2))
        top, low = chest @ (mount + Vector((0.0, 0.0, 0.12))), arm @ rest
        way = low - top
        turn = Vector((0.0, 0.0, -1.0)).rotation_difference(way.normalized()).to_matrix() if way.length > 0.05 \
            else Matrix.Identity(3)
        for i in range(c.LINKS):
            if loose < 0.04:
                deform = Matrix.Translation(low) @ Matrix.Diagonal((0.01, 0.01, 0.01, 1.0)) @ Matrix.Translation(-rest)
            else:
                at = top.lerp(low, (i + 0.5) / c.LINKS)
                deform = Matrix.Translation(at) @ turn.to_4x4() @ Matrix.Rotation(math.pi / 2 * (i % 2), 4, "Z") \
                    @ Matrix.Translation(-rest)
            put("link_%s%d" % (side, i), deform)


# ---------------------------------------------------------------- the clips

def _idle(t):
    """It stands and holds back a water that is not there: a slow breath, the rings rocking, the face searching."""
    w = math.tau * t / IDLE_TIME
    breath = (1.0 - math.cos(2 * w)) / 2
    return _pose(off=(0.08 * math.sin(w), 0.0, -0.12 - 0.1 * breath), roll=0.012 * math.sin(w),
                 c_pitch=0.02 - 0.04 * breath, c_roll=-0.014 * math.sin(w - 0.6), m_pitch=-0.03 * breath,
                 h_yaw=0.28 * math.sin(w) ** 3, h_pitch=-0.05 * math.sin(2 * w),
                 spin_r=0.3 * math.sin(w), spin_l=-0.3 * math.sin(w - 0.8), arm_r=0.05 * math.sin(w - 1.0),
                 arm_l=0.05 * math.sin(w - 1.6), fore_r=0.06 * breath, fore_l=0.05 * breath, out_r=0.03 * breath,
                 out_l=0.03 * breath)


def _step(q, stride, duty, height):
    """A blade at q in 0..1 from the moment it is planted."""
    if q < duty:
        return Vector((0.0, stride * (0.5 - q / duty), 0.0))
    u = (q - duty) / (1.0 - duty)
    return Vector((0.0, stride * (_smooth(u) - 0.5), height * math.sin(math.pi * u) ** 0.8))


def _walk(t):
    """A wader's stride: each blade is drawn high and set down with care, the body swaying over the one that holds."""
    p = (t / WALK_TIME) % 1.0
    w = math.tau * p
    pose = _pose(off=(-0.18 * math.cos(w - 0.6), 0.0, -0.42 + 0.14 * abs(math.sin(w))), roll=-0.03 * math.cos(w - 0.6),
                 yaw=0.05 * math.sin(w), c_yaw=-0.1 * math.sin(w), c_pitch=-0.05, h_yaw=0.06 * math.sin(w),
                 m_pitch=-0.03 * abs(math.cos(w)), spin_r=0.35 * math.sin(w), spin_l=0.35 * math.sin(w),
                 arm_r=-0.2 * math.cos(w - 0.4), arm_l=0.2 * math.cos(w - 0.4), fore_r=0.14 - 0.1 * math.cos(w - 1.0),
                 fore_l=0.14 + 0.1 * math.cos(w - 1.0), out_r=0.05, out_l=0.05)
    pose["foot_r"] = _step(p, WALK_STRIDE, WALK_DUTY, 1.5)
    pose["foot_l"] = _step((p + 0.5) % 1.0, WALK_STRIDE, WALK_DUTY, 1.5)
    return pose


def _idle_loose(t):
    """Its right arm off the ring: it hangs on its chain and swings, and the body leans after it."""
    w = math.tau * t / IDLE_TIME
    pose = _idle(t)
    pose.update({"loose_r": 1.6, "arm_r": 0.2 * math.sin(2 * w), "out_r": 0.42 + 0.09 * math.sin(2 * w - 1.2),
                 "fore_r": 0.1 * math.sin(2 * w - 1.0), "c_roll": 0.07, "c_pitch": -0.1, "h_pitch": -0.1,
                 "spin_r": 0.8 * math.sin(2 * w), "roll": 0.035})
    return pose


def _walk_loose(t):
    p = (t / WALK_TIME) % 1.0
    w = math.tau * p
    pose = _walk(t)
    pose.update({"loose_r": 1.6, "arm_r": 0.5 * math.sin(w - 1.4), "out_r": 0.45 + 0.12 * math.sin(2 * w),
                 "fore_r": 0.2 * math.sin(w - 2.2), "c_roll": 0.08 + 0.04 * math.sin(w), "c_pitch": -0.14,
                 "h_pitch": -0.1, "spin_r": 1.0 * math.sin(w - 0.8)})
    return pose


def _stab(side):
    """One blade is drawn up high and driven down far in front, and drawn out again with an effort."""
    s = c.SIDES[side]
    other = "l" if side == "r" else "r"
    up = _pose(off=(-s * 0.45, -0.35, -0.35), roll=-s * 0.07, c_yaw=-s * 0.22, c_pitch=0.1, h_pitch=-0.18,
               **{"foot_" + side: (s * 0.2, 0.7, 3.5), "arm_" + side: -0.5, "arm_" + other: 0.7,
                  "out_r": 0.3, "out_l": 0.3, "spin_" + side: -s * FIFTH * 2})
    cocked = _pose(up, off=(-s * 0.55, -0.55, -0.2), c_pitch=0.2, **{"foot_" + side: (s * 0.25, 0.5, 4.1)})
    hit = _pose(off=(-s * 0.25, 1.75, -1.2), c_yaw=s * 0.16, c_pitch=-0.24, m_pitch=-0.08, h_pitch=-0.1,
                **{"foot_" + side: (-s * 0.3, 5.7, 0.0), "arm_" + side: -0.75, "arm_" + other: -0.45, "out_r": 0.42,
                   "out_l": 0.42, "spin_" + side: s * FIFTH * 3, "fore_r": 0.35, "fore_l": 0.35})
    sunk = _pose(hit, off=(-s * 0.25, 1.85, -1.34), c_pitch=-0.3, **{"arm_" + side: -0.55})
    drawn = _pose(off=(-s * 0.3, 0.3, -0.3), c_pitch=0.08, **{"foot_" + side: (0.0, 1.8, 1.3), "out_r": 0.2,
                                                             "out_l": 0.2, "spin_" + side: s * FIFTH * 4})
    return _keys([(0.0, _rest(), None), (0.6, up, "smooth"), (STAB - 0.14, cocked, "smooth"), (STAB, hit, "snap"),
                  (STAB + 0.18, sunk, "out"), (STAB + 0.38, sunk, "line"), (STAB + 0.6, drawn, "in"),
                  (STAB + STAB_END, _pose(**{"spin_" + side: s * FIFTH * 5}), "smooth")])


def _roll():
    """The right ring spins up as the arm is drawn back, and is thrown: it rolls away down its lane (the game draws it
    there), the arm drops on its chain, and a new ring is drawn up into its place."""
    back = _pose(off=(0.2, -0.45, -0.55), c_yaw=-0.55, c_pitch=0.08, arm_r=-1.25, out_r=0.45, fore_r=-0.3, arm_l=0.7,
                 out_l=0.25, spin_r=FIFTH * 4, h_yaw=0.4, foot_r=(0.15, -0.9, 0.0))
    held = _pose(back, c_yaw=-0.68, arm_r=-1.45, spin_r=FIFTH * 11)
    throw = _pose(off=(-0.25, 0.85, -0.9), c_yaw=0.42, c_pitch=-0.3, arm_r=1.35, out_r=0.2, fore_r=0.3, arm_l=-0.6,
                  out_l=0.35, spin_r=FIFTH * 14, h_yaw=-0.25, foot_r=(0.15, 0.9, 0.0))
    gone = _pose(throw, size_r=0.02, loose_r=0.7, arm_r=0.6, fore_r=0.1, c_pitch=-0.34)
    hanging = _pose(off=(0.0, 0.2, -0.45), c_pitch=-0.12, loose_r=1.0, size_r=0.02, spin_r=FIFTH * 14, out_r=0.15)
    # Short of a shoulder it waits for the ring, stoops to take it, and reels as it slams home.
    waiting = _pose(hanging, off=(0.15, -0.1, -0.8), c_yaw=0.18, c_pitch=-0.06, h_pitch=-0.25, out_l=0.5, arm_l=0.4,
                    foot_r=(0.3, 0.5, 0.0), foot_l=(-0.3, -0.5, 0.0))
    stoop = _pose(waiting, off=(0.1, 0.4, -1.5), c_yaw=0.3, c_pitch=-0.34, arm_r=0.7)
    caught = _pose(off=(-0.1, -0.5, -0.9), c_yaw=-0.3, c_pitch=0.2, loose_r=0.35, size_r=1.2, spin_r=FIFTH * 19,
                   out_r=0.4, out_l=0.3, h_pitch=0.2, foot_r=(0.3, 0.5, 0.0), foot_l=(-0.3, -0.5, 0.0))
    return _keys([(0.0, _rest(), None), (0.65, back, "smooth"), (ROLL - 0.16, held, "in"), (ROLL, throw, "snap"),
                  (ROLL + 0.1, gone, "out"), (ROLL + 0.45, hanging, "smooth"), (CAUGHT - 0.6, waiting, "smooth"),
                  (CAUGHT - 0.08, stoop, "smooth"), (CAUGHT, caught, "snap"),
                  (CAUGHT + 0.15, _pose(caught, c_pitch=0.3, off=(-0.1, -0.7, -0.8), size_r=1.0), "out"),
                  (ROLL + ROLL_END, _pose(spin_r=FIFTH * 20), "smooth")])


def _sunk():
    """Bent to the ground, both blades of its arms driven into the crust: the brine comes up."""
    return _pose(off=(0.0, 0.3, -3.1), c_pitch=-0.66, m_pitch=-0.1, h_pitch=0.4, arm_r=1.05, arm_l=1.05, out_r=0.45,
                 out_l=0.45, fore_r=0.1, fore_l=0.1, spin_r=FIFTH * 5, spin_l=-FIFTH * 5, foot_r=(0.5, 0.0, 0.0),
                 foot_l=(-0.5, 0.0, 0.0))


def _brine():
    high = _pose(off=(0.0, -0.3, 0.1), c_pitch=0.24, m_pitch=0.08, h_pitch=0.2, arm_r=2.5, arm_l=2.5, out_r=0.4,
                 out_l=0.4, fore_r=0.45, fore_l=0.45, spin_r=FIFTH * 2, spin_l=-FIFTH * 2)
    higher = _pose(high, c_pitch=0.3, arm_r=2.75, arm_l=2.75, spin_r=FIFTH * 3, spin_l=-FIFTH * 3)
    return _keys([(0.0, _rest(), None), (0.75, high, "smooth"), (BRINE - 0.18, higher, "smooth"),
                  (BRINE, _sunk(), "snap")])


def _brine_loop(t):
    w = math.tau * t / 1.0
    pose = _sunk()
    pose["off"] = pose["off"] + Vector((0.03 * math.sin(3 * w), 0.0, 0.05 * math.sin(2 * w)))
    pose["spin_r"] += FIFTH * t
    pose["spin_l"] -= FIFTH * t
    return pose


def _brine_end():
    half = _pose(off=(0.0, 0.0, -0.8), c_pitch=-0.15, arm_r=0.3, arm_l=0.3, out_r=0.2, out_l=0.2,
                 spin_r=FIFTH * 7, spin_l=-FIFTH * 7)
    return _keys([(0.0, _brine_loop(0.0), None), (0.45, half, "smooth"),
                  (BRINE_END, _pose(spin_r=FIFTH * 7, spin_l=-FIFTH * 7), "smooth")])


def _aiming():
    """Arched back with the arms spread and the rings turned up to the sky."""
    return _pose(off=(0.0, -0.45, -0.7), c_pitch=0.34, m_pitch=0.1, h_pitch=0.3, out_r=1.25, out_l=1.25, arm_r=-0.35,
                 arm_l=-0.35, fore_r=0.55, fore_l=0.55, spin_r=FIFTH * 6, spin_l=-FIFTH * 6, foot_r=(0.35, 0.0, 0.0),
                 foot_l=(-0.35, 0.0, 0.0))


def _strides(t):
    """Where the blades stand, against the body the game carries forward, t seconds into the throw."""
    world, up = {"r": 0.0, "l": 0.0}, {"r": 0.0, "l": 0.0}
    gone = 0.0
    for k, land in enumerate(LANDS):
        share = min(max((t - land + IN_AIR) / IN_AIR, 0.0), 1.0)
        if share <= 0.0:
            break
        side, other = ("r", "l") if k % 2 == 0 else ("l", "r")
        gone = PACE * (k + _smooth(share))
        # Each step goes two paces, the last brings the blade under the body.
        goal = PACE * (k + 1) + (2.0 if k < len(LANDS) - 1 else 0.0)
        world[side] += (goal - world[side]) * _smooth(share)
        world[other] = max(world[other], gone - DRAG)
        up[side] = 2.6 * math.sin(math.pi * share) ** 0.8 if share < 1.0 else 0.0
    return Vector((0.0, world["r"] - gone, up["r"])), Vector((0.0, world["l"] - gone, up["l"]))


def _landing(t):
    """The jolt of a blade coming down, 0..1."""
    return max([max(0.0, 1.0 - (t - land) / 0.22) for land in LANDS if t >= land] or [0.0])


def _striding(pose, t):
    """`pose` with the legs of the strides, the hips sunk between blades set far apart."""
    pose["foot_r"], pose["foot_l"] = _strides(t)
    started = min(max((t - LANDS[0] + IN_AIR) / IN_AIR, 0.0), 1.0)
    swaying = 0.3 * (1.0 if pose["foot_l"].z > 0.0 else -1.0 if pose["foot_r"].z > 0.0 else 0.0)
    pose["off"] = pose["off"] + Vector((swaying * started, 0.0, -0.45 * started - 0.4 * _landing(t)))
    return pose


def _throwing():
    """The arms spread and the rings turned up, on the move: less arched than a throw stood still."""
    return _pose(_aiming(), off=(0.0, -0.1, -0.7), c_pitch=0.16, h_pitch=0.12, foot_r=(0.0, 0.0, 0.0),
                 foot_l=(0.0, 0.0, 0.0))


def _volley():
    gathered = _pose(off=(0.0, 0.1, -0.9), c_pitch=-0.3, h_pitch=-0.2, arm_r=1.0, arm_l=1.0, out_r=-0.12, out_l=-0.12,
                     fore_r=0.7, fore_l=0.7, spin_r=FIFTH * 2, spin_l=-FIFTH * 2)
    keys = _keys([(0.0, _rest(), None), (0.7, gathered, "smooth"), (VOLLEY - 0.14, _pose(gathered, c_pitch=-0.36,
                  spin_r=FIFTH * 5, spin_l=-FIFTH * 5), "smooth"), (VOLLEY, _throwing(), "snap")])
    return lambda t: _striding(keys(t), t)


def _volley_loop(t):
    """Three throws from the rings, each a kick backwards, as it strides on."""
    kick = max(0.0, 1.0 - ((t % (VOLLEY_LOOP / 3.0)) / 0.3))
    pose = _throwing()
    pose["c_pitch"] += 0.12 * kick
    pose["off"] = pose["off"] + Vector((0.0, -0.18 * kick, 0.06 * kick))
    pose["out_r"] += 0.14 * kick
    pose["out_l"] += 0.14 * kick
    pose["spin_r"] += FIFTH * 6 * t
    pose["spin_l"] -= FIFTH * 6 * t
    return _striding(pose, VOLLEY + t)


def _volley_end():
    """The blade left behind is drawn up beside the other."""
    turned = FIFTH * (6 + 6 * VOLLEY_LOOP)
    last = _volley_loop(VOLLEY_LOOP)
    keys = _keys([(0.0, last, None), (VOLLEY_END, _pose(spin_r=turned, spin_l=-turned), "smooth")])

    def drawn(t):
        pose = keys(t)
        pose["foot_l"] = pose["foot_l"] + Vector((0.0, 0.0, 1.4 * math.sin(math.pi * min(t / VOLLEY_END, 1.0))))
        return pose

    return drawn


def _open():
    """The sluice opened: its right arm off the ring and hanging, the blades braced wide, the empty ring swollen and
    thrust forward."""
    return _pose(off=(0.0, 0.5, -1.5), c_yaw=0.26, c_pitch=-0.16, m_pitch=-0.05, h_pitch=0.05, h_yaw=0.12,
                 loose_r=1.7, out_r=0.22, arm_r=-0.35, arm_l=-0.55, out_l=0.85, fore_l=0.5, size_r=1.35,
                 foot_r=(1.0, 1.1, 0.0), foot_l=(-0.9, -1.7, 0.0))


def _sluice():
    """The arm comes off the right ring, the whole body leans back against what is coming, and throws itself over it."""
    dropped = _pose(off=(0.0, -0.1, -0.7), loose_r=1.6, out_r=0.2, c_roll=0.1, h_pitch=-0.3, h_yaw=0.45,
                    spin_r=FIFTH * 3, foot_r=(0.9, 0.6, 0.0), foot_l=(-0.8, -0.9, 0.0))
    reared = _pose(_open(), off=(0.0, -0.8, -0.9), c_yaw=-0.2, c_pitch=0.34, m_pitch=0.1, h_pitch=0.4, h_yaw=0.0,
                   size_r=1.15, spin_r=FIFTH * 11, arm_l=0.8, out_l=1.05)
    strained = _pose(reared, c_pitch=0.42, off=(0.0, -0.95, -1.0), size_r=1.3, spin_r=FIFTH * 20)
    clip = _keys([(0.0, _rest(), None), (0.6, dropped, "in"), (1.6, reared, "smooth"), (SLUICE - 0.2, strained, "line"),
                  (SLUICE, _pose(_open(), spin_r=FIFTH * 25), "snap")])

    def shaking(t):
        pose = clip(t)
        hard = min(max((t - 1.2) / 1.6, 0.0), 1.0) * (1.0 if t < SLUICE - 0.1 else 0.0)
        pose["off"] = pose["off"] + Vector((0.07 * math.sin(t * 41.0) * hard, 0.0, 0.0))
        pose["c_roll"] += 0.03 * math.sin(t * 33.0) * hard
        return pose

    return shaking


def _sluice_loop(t):
    w = math.tau * t
    pose = _open()
    pose["off"] = pose["off"] + Vector((0.04 * math.sin(3 * w), 0.05 * math.sin(2 * w), 0.04 * math.sin(4 * w)))
    pose["c_roll"] += 0.02 * math.sin(3 * w)
    pose["size_r"] += 0.04 * math.sin(2 * w)
    pose["spin_r"] += FIFTH * 25 + FIFTH * 10 * t
    return pose


def _sluice_end():
    """Spent: it folds over its knees and heaves, open to a blade, before it takes the arm up again."""
    spent = _pose(off=(0.0, 0.3, -2.1), c_pitch=-0.5, m_pitch=-0.1, h_pitch=-0.35, loose_r=1.7, out_r=0.3, arm_r=0.3,
                  arm_l=0.5, out_l=0.2, spin_r=FIFTH * 37, foot_r=(0.8, 0.8, 0.0), foot_l=(-0.8, -1.0, 0.0))
    heave = _pose(spent, off=(0.0, 0.2, -1.75), c_pitch=-0.38, h_pitch=-0.15)
    return _keys([(0.0, _sluice_loop(0.0), None), (0.45, spent, "out"), (0.95, heave, "smooth"),
                  (1.45, spent, "smooth"), (1.9, _pose(off=(0.0, 0.0, -0.6), c_pitch=-0.12, loose_r=0.5,
                  spin_r=FIFTH * 39), "smooth"), (SLUICE_END, _pose(spin_r=FIFTH * 40), "smooth")])


def _swing():
    """The loose arm: it drops off its ring, is dragged back, and the whole body turns, whipping it round low."""
    dropped = _pose(off=(0.0, -0.1, -0.5), loose_r=1.0, out_r=0.2, c_roll=0.12, h_pitch=-0.2, spin_r=FIFTH * 2)
    back = _pose(off=(0.0, -0.25, -1.7), yaw=-1.15, roll=0.12, c_yaw=-0.4, c_pitch=-0.18, loose_r=2.0, arm_r=-1.0,
                 out_r=0.95, out_l=0.6, spin_r=FIFTH * 4, h_yaw=0.6)
    mid = _pose(off=(0.0, 0.0, -2.4), yaw=math.pi * 0.75, roll=0.24, c_roll=0.22, c_pitch=-0.2, loose_r=2.5, out_r=1.15,
                out_l=0.9, arm_r=-0.15, fore_r=0.1, spin_r=FIFTH * 9)
    round_ = _pose(off=(0.0, 0.0, -1.9), yaw=math.tau - 0.15, roll=0.18, c_roll=0.14, loose_r=2.2, out_r=1.0,
                   arm_r=0.5, out_l=0.6, spin_r=FIFTH * 13)
    home = _pose(yaw=math.tau, spin_r=FIFTH * 15)
    return _keys([(0.0, _rest(), None), (0.55, dropped, "in"), (1.15, back, "smooth"), (SWING - 0.22, _pose(
        back, yaw=-1.3, arm_r=-1.15), "smooth"), (SWING, mid, "in"), (SWING + 0.3, round_, "out"),
        (SWING + 0.55, _pose(round_, yaw=math.tau + 0.12), "smooth"), (SWING + 1.0, _pose(home, off=(0.0, 0.2, -1.0),
        c_pitch=-0.25, h_pitch=-0.25, loose_r=1.2, out_r=0.3), "smooth"), (SWING + SWING_END, home, "smooth")])


def _arrival():
    """It comes up out of the crust: first the hood and the rings, then it unfolds to its full height and strikes the
    ground with both arms."""
    under = _pose(lift=-13.0, off=(0.0, 0.0, -2.0), c_pitch=-0.55, m_pitch=-0.15, h_pitch=-0.4, arm_r=0.5, arm_l=0.5)
    crown = _pose(under, lift=-9.4, spin_r=FIFTH, spin_l=-FIFTH)
    rise = _pose(under, lift=-4.6, c_pitch=-0.42, h_pitch=0.2, spin_r=FIFTH * 4, spin_l=-FIFTH * 4, out_r=0.3,
                 out_l=0.3)
    up = _pose(lift=-0.4, off=(0.0, 0.0, -2.0), c_pitch=-0.3, arm_r=0.3, arm_l=0.3, out_r=0.6, out_l=0.6,
               spin_r=FIFTH * 8, spin_l=-FIFTH * 8)
    reared = _pose(off=(0.0, -0.25, 0.15), c_pitch=0.28, m_pitch=0.08, h_pitch=0.35, arm_r=2.6, arm_l=2.6, out_r=0.55,
                   out_l=0.55, fore_r=0.4, fore_l=0.4, spin_r=FIFTH * 12, spin_l=-FIFTH * 12)
    crash = _pose(_sunk(), spin_r=FIFTH * 15, spin_l=-FIFTH * 15)
    return _keys([(0.0, under, None), (0.9, crown, "out"), (1.85, rise, "smooth"), (2.55, up, "smooth"),
                  (ARRIVAL - 0.22, reared, "smooth"), (ARRIVAL, crash, "snap"), (ARRIVAL + 0.35, crash, "line"),
                  (ARRIVAL + ARRIVAL_END, _pose(spin_r=FIFTH * 15, spin_l=-FIFTH * 15), "smooth")])


def _roar():
    reared = _pose(off=(0.0, -0.3, 0.1), c_pitch=0.3, m_pitch=0.12, h_pitch=0.42, out_r=1.15, out_l=1.15, arm_r=-0.25,
                   arm_l=-0.25, fore_r=0.6, fore_l=0.6, spin_r=FIFTH * 7, spin_l=-FIFTH * 7, foot_r=(0.3, 0.0, 0.0),
                   foot_l=(-0.3, 0.0, 0.0))
    clip = _keys([(0.0, _rest(), None), (0.5, reared, "out"), (1.6, _pose(reared, spin_r=FIFTH * 18,
                  spin_l=-FIFTH * 18), "line"), (ROAR, _pose(spin_r=FIFTH * 20, spin_l=-FIFTH * 20), "smooth")])

    def shaking(t):
        pose = clip(t)
        if 0.5 < t < 1.6:
            pose["off"] = pose["off"] + Vector((0.06 * math.sin(t * 38.0), 0.0, 0.0))
            pose["c_roll"] += 0.03 * math.sin(t * 29.0)
        return pose

    return shaking


def _death():
    """It reels, comes down on its knees, and topples on its face; the arms fall off their rings."""
    reel = _pose(off=(0.3, -0.6, -0.2), c_pitch=0.35, h_pitch=0.3, arm_r=1.2, arm_l=0.9, out_r=0.7, out_l=0.5,
                 spin_r=FIFTH * 3, spin_l=-FIFTH * 2)
    sag = _pose(off=(-0.35, 0.0, -1.2), roll=-0.12, c_pitch=-0.2, c_roll=0.14, h_pitch=-0.3, loose_r=0.8, out_r=0.3,
                spin_r=FIFTH * 4)
    knees = _pose(off=(0.0, 0.2, -3.4), c_pitch=-0.3, m_pitch=-0.1, h_pitch=-0.35, loose_r=1.0, loose_l=0.6, out_r=0.45,
                  out_l=0.45, arm_r=0.2, arm_l=0.3, foot_r=(0.3, -2.4, 0.0), foot_l=(-0.3, -2.4, 0.0),
                  spin_r=FIFTH * 5, spin_l=-FIFTH * 3)
    down = _pose(off=(0.0, 2.2, -5.8), pitch=-1.32, c_pitch=-0.14, h_pitch=0.35, loose_r=1.0, loose_l=1.0, arm_r=1.35,
                 arm_l=1.1, out_r=0.95, out_l=0.8, fore_r=0.15, fore_l=0.2, knee_up=0.85, foot_r=(0.7, -4.2, 0.0),
                 foot_l=(-0.9, -3.6, 0.0), spin_r=FIFTH * 6, spin_l=-FIFTH * 4)
    bounce = _pose(down, off=(0.0, 2.2, -5.45), pitch=-1.26)
    return _keys([(0.0, _rest(), None), (0.55, reel, "out"), (1.3, sag, "smooth"), (2.3, knees, "in"),
                  (2.7, knees, "line"), (3.5, down, "in"), (3.72, bounce, "out"), (3.95, down, "in"),
                  (DEATH_TIME, down, "line")])


def _clips():
    """(name, seconds, pose(t), loop, speed, strike time or None)"""
    return [
        ("idle", IDLE_TIME, _idle, True, 0.0, None),
        ("walk", WALK_TIME, _walk, True, WALK_SPEED, None),
        ("idle@2", IDLE_TIME, _idle_loose, True, 0.0, None),
        ("walk@2", WALK_TIME, _walk_loose, True, WALK_SPEED, None),
        ("stab_r", STAB + STAB_END, _stab("r"), False, 0.0, STAB),
        ("stab_l", STAB + STAB_END, _stab("l"), False, 0.0, STAB),
        ("roll", ROLL + ROLL_END, _roll(), False, 0.0, ROLL),
        ("brine", BRINE, _brine(), False, 0.0, BRINE),
        ("brine_loop", 1.0, _brine_loop, True, 0.0, None),
        ("brine_end", BRINE_END, _brine_end(), False, 0.0, None),
        ("volley", VOLLEY, _volley(), False, 0.0, VOLLEY),
        ("volley_loop", VOLLEY_LOOP, _volley_loop, False, 0.0, None),
        ("volley_end", VOLLEY_END, _volley_end(), False, 0.0, None),
        ("swing", SWING + SWING_END, _swing(), False, 0.0, SWING),
        ("sluice", SLUICE, _sluice(), False, 0.0, SLUICE),
        ("sluice_loop", 1.0, _sluice_loop, True, 0.0, None),
        ("sluice_end", SLUICE_END, _sluice_end(), False, 0.0, None),
        ("arrival", ARRIVAL + ARRIVAL_END, _arrival(), False, 0.0, ARRIVAL),
        ("roar", ROAR, _roar(), False, 0.0, None),
        ("death", DEATH_TIME, _death(), False, 0.0, None),
    ]


def animate(obj, out_dir):
    bones = army.RIGS[obj.name]["bones"]
    tags = obj.data.attributes["bone"].data
    armature = vat.rig(obj, [bones[tags[i].value - 1] for i in range(len(obj.data.vertices))])
    clips, sockets = [], []
    for name, seconds, pose, loop, speed, strike in _clips():
        clips.append(vat.Clip(name, seconds, lambda t, pose=pose: _apply(armature, pose(t)), loop=loop, speed=speed))
        if strike is not None:
            sockets.append(vat.Socket(name, name, strike, lambda: Vector((0.0, 4.0, 1.0))))
    vat.bake_bones(obj, armature, clips, out_dir, sockets=sockets, fps=14.0)
    # The blow of a plain attack is the right blade's, without baking its frames twice.
    path = os.path.join(out_dir, obj.name + ".anim.json")
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"]["attack"] = meta["clips"]["stab_r"]
    meta["sockets"]["attack"] = dict(meta["sockets"]["stab_r"], clip="attack")
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
