"""Animations of the Guardian (guardian.py), baked by vat.py.

Poses are computed here: the body carries the city on it; the fists and feet are solved by two-segment IK to where they
should be in the world; the towers lag behind the body and the bells swing in them; the chains are laid from the wrists
and the back to their stakes, whipped, or left hanging once torn.
Blender space: front +Y, up +Z, the creature's right is +X.

The clips of the telegraphed attacks are named after the "anim" of the attack definitions (mods/core/guardian.gd), their
windup matching the attack's, with a socket where it strikes. The fight has three states of the body, which the clips
of each phase keep: chained; torn loose, the nests open; the furnace doors torn open as well.
"""

import json
import math
import os

from mathutils import Euler, Matrix, Vector

import guardian as k
import vat

IDLE_TIME = 4.0
WALK_TIME = 2.0
WALK_DUTY = 0.62
WALK_STRIDE = 2.9  # 2.3 m/s at that duty: the speed of its definition

# The windups of the attacks in mods/core/guardian.gd, and their recoveries.
ARRIVAL, ARRIVAL_END = 5.2, 1.4
LASH, LASH_END = 1.45, 0.8
HAMMER, HAMMER_END = 1.65, 0.9
FISSURE, FISSURE_END = 1.85, 0.9
LEAP, LEAP_END = 1.55, 0.9
UNCHAIN, UNCHAIN_END = 2.4, 1.2
TOLL, TOLL_END = 1.8, 0.9
HEAVE, HEAVE_END = 1.55, 0.8
FLAIL, FLAIL_END = 1.45, 0.8
IGNITE, IGNITE_END = 2.2, 1.0
GAZE, GAZE_LOOP, GAZE_END = 1.7, 2.0, 0.8
CROWN, CROWN_LOOP, CROWN_END = 1.7, 2.0, 0.8
ERUPT, ERUPT_END = 1.55, 0.8
DEATH_TIME = 6.0
# Asleep under the square (guardian_sleep.gd draws it so before the fight): how deep it lies, the seconds its bells
# take to touch once, and how long the waking is before it goes on as the arrival does.
SLEEP_LIFT = -5.4
SLEEP, WAKE = 2.0, 3.2
DOOR_SWING = math.radians(118.0)
NEST_SWING = math.radians(74.0)
HIDDEN = Matrix.Scale(0.0, 4)


def _smooth(x):
    return x * x * (3 - 2 * x)


EASE = {"smooth": _smooth, "in": lambda x: x * x, "out": lambda x: 1 - (1 - x) * (1 - x), "snap": lambda x: x ** 3,
        "line": lambda x: x}

SIDES = k.SIDES


# ---------------------------------------------------------------- posing

def _rest():
    pose = {
        "lift": 0.0,  # the whole creature, feet and all, off the ground or under it
        "offset": Vector(), "pitch": 0.0, "roll": 0.0, "yaw": 0.0,  # the body over its feet (+ pitch: rears)
        "head_p": 0.0, "head_y": 0.0, "jaw": 0.0, "lid": 0.0,
        "sway_x": 0.0, "sway_y": 0.0, "ring": 0.0, "fall": 0.0,  # the towers, the swing of their bells; fall: they go over
        "tail": 0.0, "tail_up": 0.0,
        "doors": 0.0, "nests": 0.0, "gear": 0.0,
        "chained": 1.0,  # 0: the chains are torn
        "burst": 0.0,  # the links torn loose fly apart
        "spread": 0.0,
    }
    for side in SIDES:
        pose["hand_" + side] = Vector()  # where the fist goes, from its place on the ground
        pose["curl_" + side] = 0.0  # + knuckles forward and up
        pose["foot_" + side] = Vector()
        pose["whip_" + side] = 0.0  # the wrist chain flung out, its stake at the end
        pose["tip_" + side] = Vector()  # to where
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
        return keys[-1][1]

    return pose


def _shaken(clip, start, end, amount=0.05, rate=34.0):
    """The clip with a tremble between `start` and `end` seconds: strain, fury."""
    def pose(t):
        p = dict(clip(t))
        if start < t < end:
            fade = min((t - start) / 0.3, (end - t) / 0.3, 1.0)
            p["offset"] = p["offset"] + Vector((amount * math.sin(t * rate) * fade, 0.0, 0.0))
            p["sway_y"] += 0.6 * amount * math.sin(t * rate * 0.8) * fade
            p["head_y"] += 1.4 * amount * math.sin(t * rate * 0.53) * fade
        return p

    return pose


# --- the three states of the body ------------------------------------------------------------------------------------

def _chained():
    return _rest()


def _loose():
    """Torn free: higher in the shoulders, the nests ajar."""
    return _pose(chained=0.0, nests=0.35, offset=(0.0, 0.0, 0.1), jaw=0.14, head_p=0.05)


def _fury():
    """The furnace open: low, wide, the head out, everything shaking."""
    return _pose(chained=0.0, nests=0.6, doors=1.0, offset=(0.0, 0.2, -0.35), pitch=-0.07, head_p=0.14, jaw=0.34,
                 spread=0.3, hand_r=(0.45, 0.35, 0.0), hand_l=(-0.45, 0.35, 0.0))


STATES = {1: _chained, 2: _loose, 3: _fury}


def _rot(pivot, x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(pivot) @ Euler((x, y, z)).to_matrix().to_4x4() @ Matrix.Translation(-Vector(pivot))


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
    """Two-segment IK: the bones names[0] and names[1] reach from `root` posed to `target`, the joint bending as in the
    rest pose, turned by `turn` with the body. rest: the three joints. Returns (end point, turn of the lower part)."""
    r0, r1, r2 = rest
    a, b = (r1 - r0).length, (r2 - r1).length
    d = target - root
    length = max(min(d.length, a + b - 0.01), abs(a - b) + 0.05)
    along = d.normalized()
    rest_pole = _perp(r1 - r0, r2 - r0)
    pole = _perp(turn @ rest_pole, along)
    x = (a * a - b * b + length * length) / (2 * length)
    joint = root + along * x + pole * math.sqrt(max(a * a - x * x, 0.0))
    end = root + along * length
    # Each part is turned by the plane the limb bends in, not by the pole itself: an elbow bent past a right angle
    # takes the lower part's axis through the pole, and there the part would spin half a turn between two frames.
    bend, rest_bend = along.cross(pole), (r2 - r0).normalized().cross(rest_pole)
    upper = _basis(joint - root, bend.cross(joint - root)) @ _basis(r1 - r0, rest_bend.cross(r1 - r0)).transposed()
    lower = _basis(end - joint, bend.cross(end - joint)) @ _basis(r2 - r1, rest_bend.cross(r2 - r1)).transposed()
    put(names[0], _place(root, upper, r0))
    put(names[1], _place(joint, lower, r1))
    return end, lower


def _apply(armature, pose):
    def put(name, deform):
        vat.set_bone(armature, name, deform)

    lift = Vector((0.0, 0.0, pose["lift"]))
    body = Matrix.Translation(pose["offset"] + lift) @ _rot(k.BODY_AT, pose["pitch"], pose["roll"], pose["yaw"])
    turn = body.to_3x3()
    put("body", body)

    head = body @ _rot(k.NECK, pose["head_p"], 0.0, pose["head_y"])
    put("head", head)
    put("jaw", head @ _rot(k.grown(k.JAW), -pose["jaw"]))
    lid_at = k.grown(k.EYE_LIVING + Vector((0.0, -0.1, 0.3)))
    put("lid", head @ Matrix.Translation((0.0, 0.0, -0.34 * pose["lid"])) @ _rot(lid_at, -0.5 * pose["lid"]))

    for side, s in SIDES.items():
        hinge = k.FURNACE + Vector((s * k.DOOR_HINGE, 0.36, 0.0))
        put("door_" + side, body @ _rot(hinge, z=s * DOOR_SWING * pose["doors"]))
        put("nest_" + side, body @ _rot(k.mirror(k.NEST_HINGE, s), NEST_SWING * pose["nests"]))
        put("gear_" + side, body @ _rot(k.mirror(k.GEAR, s), s * pose["gear"]))

    fall = pose["fall"]
    big = body @ _rot(k.BIG_TOWER, pose["sway_x"] + fall * 0.3, pose["sway_y"] - fall * 1.15)
    small = body @ _rot(k.SMALL_TOWER, pose["sway_x"] * 1.3 - fall * 0.5, pose["sway_y"] * 1.3 + fall * 1.05)
    put("tower_big", big)
    put("tower_small", small)
    put("bell_big", big @ _rot(k.BIG_BELL, pose["ring"] * 0.3, pose["ring"]))
    put("bell_small", small @ _rot(k.SMALL_BELL, -pose["ring"] * 0.4, -pose["ring"] * 1.15))

    tail = body
    for i, pivot in enumerate((Vector((0.0, -3.2, 3.0)), Vector((0.0, -4.2, 2.2)), Vector((0.15, -5.2, 1.35)))):
        tail = tail @ _rot(pivot, pose["tail_up"] * (0.5 if i else 0.3), 0.0, pose["tail"] * (0.55 + 0.2 * i))
        put("tail_%d" % i, tail)

    # The arms: fists to their places in the world.
    wrists = {}
    for side, s in SIDES.items():
        shoulder, elbow, wrist = (k.mirror(v, s) for v in (k.SHOULDER, k.ELBOW, k.WRIST))
        goal = wrist + pose["hand_" + side] + lift
        end, _ = _solve(put, body @ shoulder, (shoulder, elbow, wrist), goal, turn, ("upper_" + side, "fore_" + side))
        hand = _place(end, Euler((pose["curl_" + side], 0.0, pose["yaw"])).to_matrix(), wrist)
        put("hand_" + side, hand)
        wrists[side] = (hand, put)

        hip, knee, ankle = (k.mirror(v, s) for v in (k.HIP, k.KNEE, k.ANKLE))
        goal = ankle + pose["foot_" + side] + Vector((s * pose["spread"] * 0.6, 0.0, 0.0)) + lift
        end, _ = _solve(put, body @ hip, (hip, knee, ankle), goal, turn, ("thigh_" + side, "shin_" + side))
        put("foot_" + side, _place(end, Euler((0.0, 0.0, pose["yaw"] * 0.5)).to_matrix(), ankle))

    put_collar(put, head, pose)
    for side, s in SIDES.items():
        _lay_wrist_chain(put, side, s, wrists[side][0], pose, lift)
        _lay_back_chain(put, side, s, body, pose, lift)


def put_collar(put, head, pose):
    """The broken chain under the chin hangs straight down, whatever the head does."""
    at = head @ k.COLLAR_AT
    swing = pose["sway_y"] * 2.0 + pose["ring"] * 0.3
    for i in range(k.COLLAR_LINKS):
        rest = k.COLLAR_AT + Vector((0, 0, -0.42 * i))
        here = at + Vector((math.sin(swing) * 0.42 * i, 0.0, -0.42 * i * math.cos(swing)))
        here.z = max(here.z, 0.15 + pose["lift"])
        put("collar_%d" % i, Matrix.Translation(here) @ Matrix.Translation(-rest))


def _link_to(put, name, kind, s, i, at, along):
    """Puts link i of a chain at `at`, lying along `along`."""
    rest, way = k.chain_rest(kind, s, i)
    turned = way.rotation_difference(along.normalized()).to_matrix().to_4x4() if along.length > 1e-5 else Matrix()
    put(name, Matrix.Translation(at) @ turned @ Matrix.Translation(-rest))


def _curve(a, b, c, t):
    return a.lerp(b, t).lerp(b.lerp(c, t), t)


def _lay_wrist_chain(put, side, s, hand, pose, lift):
    chained, whip = pose["chained"], pose["whip_" + side]
    start, end = k.chain_points("wrist", s)
    a = hand @ start
    floor = min(0.0, pose["lift"]) + 0.14
    stake_at = k.mirror(k.WRIST_STAKE, s) + lift
    hung = end + lift
    tip = hung.lerp(pose["tip_" + side], whip)
    mid = (a + tip) * 0.5 + Vector((0.0, -1.2 * whip, -1.4 * (1.0 - whip) + 1.8 * whip))
    count = k.WRIST_LINKS
    for i in range(count):
        name = "wchain_%s%d" % (side, i)
        t = (i + 0.5) / count
        p = _curve(a, mid, tip, t)
        along = _curve(a, mid, tip, min(t + 0.06, 1.0)) - _curve(a, mid, tip, max(t - 0.06, 0.0))
        p.z = max(p.z, floor)
        if chained > 0.5 or whip > 0.01:
            _link_to(put, name, "wrist", s, i, p, along)
        elif i < 4:  # torn: four links hang from the shackle and drag
            drop = 0.46 * (i + 1)
            z = a.z - drop
            loose = Vector((a.x + s * (0.12 * i + max(0.0, floor - z) * 0.7), a.y - 0.1 * i - max(0.0, floor - z),
                            max(z, floor)))
            _link_to(put, name, "wrist", s, i, loose,
                     Vector((s * 0.2, -0.2 - (1.0 if z < floor else 0.0), -1.0 if z >= floor else 0.0)))
        elif pose["burst"] > 0.001 and pose["burst"] < 0.999:  # the rest fly off
            out = Vector((s * (1.6 + 0.5 * i), 1.2 - 0.6 * i, 2.6 - 0.2 * i)) * pose["burst"] * 2.2
            out.z -= 9.0 * pose["burst"] * pose["burst"]
            put(name, Matrix.Translation(out) @ _rot(k.chain_rest("wrist", s, i)[0], pose["burst"] * 9.0 + i, i * 1.3))
        else:
            put(name, HIDDEN)
    if chained > 0.5 or whip > 0.01:  # the stake is torn out and follows its chain
        put("wstake_" + side, Matrix.Translation((tip - hung) * whip + lift)
            @ _rot(stake_at - lift, x=1.6 * whip, z=2.0 * whip))
    else:
        put("wstake_" + side, HIDDEN)


def _lay_back_chain(put, side, s, body, pose, lift):
    start, end = k.chain_points("back", s)
    a = body @ start
    b = end + lift
    floor = min(0.0, pose["lift"]) + 0.14
    count = k.BACK_LINKS
    taut = pose["chained"] > 0.5
    for i in range(count):
        name = "bchain_%s%d" % (side, i)
        t = (i + 0.5) / count
        if taut:
            p = a.lerp(b, t)
            p.z = max(p.z, floor)
            _link_to(put, name, "back", s, i, p, b - a)
        elif i < 3:
            drop = 0.85 * (i + 0.5)
            p = Vector((a.x + s * 0.16 * i, a.y - 0.45 - 0.08 * i, max(a.z - drop, floor)))
            _link_to(put, name, "back", s, i, p, Vector((s * 0.1, -0.1, -1.0)))
        elif 0.001 < pose["burst"] < 0.999:
            rest = k.chain_rest("back", s, i)[0]
            out = Vector((s * (2.4 + 0.4 * i), -1.0 - 0.5 * i, 3.4)) * pose["burst"] * 1.8
            out.z -= 11.0 * pose["burst"] * pose["burst"]
            put(name, Matrix.Translation(out + lift) @ _rot(rest, pose["burst"] * 8.0 - i, i * 0.9))
        else:
            put(name, HIDDEN)
    put("bstake_" + side, Matrix.Translation(lift) if taut else HIDDEN)


# ---------------------------------------------------------------- clips: standing and walking

def _idle(bearing):
    def clip(t):
        w = math.tau * t / IDLE_TIME
        breath = (1.0 - math.cos(2 * w)) / 2
        p = STATES[bearing]()
        fury = bearing == 3
        p["offset"] = p["offset"] + Vector((0.07 * math.sin(w), 0.0, -0.14 * breath))
        p["roll"] += 0.015 * math.sin(w)
        p["head_y"] += 0.16 * math.sin(w) if not fury else 0.09 * math.sin(3 * w)
        p["head_p"] += 0.05 * math.sin(2 * w - 0.6)
        p["jaw"] += 0.16 * breath + (0.3 * max(0.0, math.sin(w - 1.0)) ** 8 if bearing > 1 else 0.0)
        p["lid"] = max(0.0, math.cos(w * 2.0 - 2.2)) ** 18  # it blinks
        p["sway_x"] += 0.02 * math.sin(w - 1.2)
        p["sway_y"] += 0.025 * math.sin(w - 1.8)
        p["ring"] = 0.12 * math.sin(2 * w - 1.0)
        p["tail"] = 0.2 * math.sin(w - 0.5)
        p["gear"] = w * (2.0 if fury else 1.0)  # whole turns: a part of one would be blended back at the wrap
        for side, s in SIDES.items():
            p["hand_" + side] = p["hand_" + side] + Vector((0.0, 0.0, 0.0))
        if fury:  # it cannot hold still
            p["offset"] = p["offset"] + Vector((0.035 * math.sin(14 * w), 0.0, 0.03 * math.sin(11 * w)))
        return p

    return clip


def _step(q, stride, duty, height):
    """A foot at q in 0..1 from the moment it lands."""
    if q < duty:
        return Vector((0.0, stride * (0.5 - q / duty), 0.0))
    u = (q - duty) / (1.0 - duty)
    return Vector((0.0, stride * (_smooth(u) - 0.5), height * math.sin(math.pi * u)))


def _walk(bearing):
    """On its knuckles, a fist with the opposite foot; the city on its back rolls a beat behind."""
    def clip(t):
        phase = (t / WALK_TIME) % 1.0
        w = math.tau * phase
        p = STATES[bearing]()
        p["offset"] = p["offset"] + Vector((0.2 * math.sin(w), 0.0, -0.22 + 0.36 * abs(math.sin(w))))
        p["roll"] += 0.055 * math.sin(w)
        p["yaw"] += 0.06 * math.cos(w)
        p["pitch"] += -0.02 + 0.025 * math.sin(2 * w)
        p["head_y"] -= 0.09 * math.cos(w)
        p["head_p"] += 0.05 * math.sin(2 * w + 0.8)
        p["sway_y"] += 0.07 * math.sin(w - 1.3)
        p["sway_x"] += 0.035 * math.sin(2 * w - 1.0)
        p["ring"] = 0.34 * math.sin(w - 1.8)
        p["tail"] = 0.25 * math.sin(w - 1.0)
        p["gear"] = w
        p["jaw"] += 0.1 * abs(math.sin(w))
        for side, s in SIDES.items():
            offset = 0.0 if side == "r" else 0.5
            fist = _step((phase + offset) % 1.0, WALK_STRIDE, WALK_DUTY, 1.45)
            p["hand_" + side] = p["hand_" + side] + fist
            p["curl_" + side] = -0.6 * (fist.z / 1.45)
            p["foot_" + side] = _step((phase + offset + 0.5) % 1.0, WALK_STRIDE, WALK_DUTY, 0.8)
        return p

    return clip


# ---------------------------------------------------------------- clips: the first phase, chained

def _asleep():
    """Under the square up to the paving on its back: the belfries crooked, the eye shut, no chain of its own to see."""
    return _pose(lift=SLEEP_LIFT, chained=0.0, lid=1.0, head_p=-0.3, fall=0.07, sway_x=0.03)


def _sleep(t):
    """One touch of a bell without wind: it swings and settles; the clip begins and ends at rest."""
    p = _asleep()
    fade = max(0.0, 1.0 - t / SLEEP) ** 2
    p["ring"] = 0.55 * math.sin(math.tau * t / 0.8) * fade
    p["sway_y"] = 0.012 * math.sin(math.tau * t / 0.8 - 0.6) * fade
    return p


def _fists_out():
    return _pose(lift=-4.6, hand_r=(0.5, -0.2, 8.6), hand_l=(-0.5, -0.2, 8.6), curl_r=1.4, curl_l=1.4, lid=0.5,
                 head_p=-0.3, spread=-0.8)


def _wake():
    """The monument gets up: it shudders, its bells going wild, strains against the chains over it, heaves, and its
    fists burst out of the paving, where the arrival takes over (the same pose at the same moment)."""
    asleep = _asleep()
    stir = _pose(asleep, sway_x=0.06, sway_y=0.1, ring=0.9)
    strain = _pose(asleep, lift=-5.2, sway_y=-0.12, ring=-1.0, fall=0.05)
    heave = _pose(asleep, lift=-4.75, sway_y=0.15, sway_x=-0.05, ring=1.0, fall=0.04, lid=0.4)
    wait = _pose(asleep, lift=-4.95, sway_y=-0.05, ring=-0.7, fall=0.02, lid=0.6)
    held = _pose(wait, lift=-4.85, ring=0.5, chained=0.0)
    clip = _keys([(0.0, asleep, None), (0.5, stir, "out"), (1.25, strain, "smooth"), (2.0, heave, "out"),
                  (2.55, wait, "smooth"), (2.75, _pose(held, chained=1.0), "line"), (WAKE, _fists_out(), "snap")])
    return _shaken(clip, 0.15, 2.9, 0.085, 27.0)


def _arrival():
    """The square swells and breaks: the towers come up first, as if a building rose; then both fists burst out, plant,
    and it hauls itself into the air and roars against its chains."""
    under = _pose(lift=-12.5, hand_r=(-1.6, -0.6, 4.4), hand_l=(1.6, -0.6, 4.4), head_p=-0.3, spread=-0.8, lid=1.0)
    towers = _pose(under, lift=-9.0, sway_y=0.16, ring=0.7)
    hump = _pose(towers, lift=-6.3, sway_y=-0.12, ring=-0.7, sway_x=0.08)
    wait = _pose(hump, lift=-6.0, sway_y=0.05, ring=0.4)
    fists = _fists_out()
    plant = _pose(lift=-3.6, hand_r=(0.3, 0.5, 3.6), hand_l=(-0.3, 0.5, 3.6), head_p=0.0, lid=0.0, pitch=0.2,
                  jaw=0.3, ring=-0.5, spread=-0.3)
    haul = _pose(lift=-1.2, hand_r=(0.3, 0.8, 1.2), hand_l=(-0.3, 0.8, 1.2), pitch=0.28, head_p=0.25, jaw=0.5,
                 ring=0.6, offset=(0.0, -0.3, 0.2))
    # It bursts up into the air...
    air = _pose(lift=1.5, pitch=0.62, offset=(0.0, -0.9, 0.8), hand_r=(0.3, -0.3, 6.2), hand_l=(-0.3, -0.3, 6.2),
                curl_r=1.2, curl_l=1.2, head_p=0.3, jaw=1.1, ring=-0.9, sway_x=0.14, tail_up=0.4)
    # ...and comes down on its fists: the strike.
    slam = _pose(offset=(0.0, 0.45, -1.0), pitch=-0.14, hand_r=(0.5, 0.9, 0.0), hand_l=(-0.5, 0.9, 0.0), head_p=-0.1,
                 jaw=0.2, ring=0.9, sway_x=-0.14, spread=0.5)
    roar = _pose(offset=(0.0, -0.5, 0.35), pitch=0.17, hand_r=(0.45, 0.4, 0.0), hand_l=(-0.45, 0.4, 0.0), head_p=0.34,
                 jaw=1.45, ring=-0.6, sway_x=0.06, spread=0.3)
    clip = _keys([(0.0, under, None), (1.1, towers, "out"), (2.0, hump, "smooth"), (2.7, wait, "smooth"),
                  (3.2, fists, "snap"), (3.75, plant, "in"), (4.35, haul, "smooth"), (ARRIVAL - 0.18, air, "out"),
                  (ARRIVAL, slam, "snap"), (ARRIVAL + 0.55, roar, "smooth"), (ARRIVAL + 1.0, _pose(roar, head_y=0.1), "line"),
                  (ARRIVAL + ARRIVAL_END, _rest(), "smooth")])
    return _shaken(_shaken(clip, 1.1, 2.6, 0.09, 26.0), ARRIVAL + 0.55, ARRIVAL + 1.05, 0.08)


def _lash():
    """The right arm goes far back and the chain with it, its stake swinging: then round across everything in front."""
    state = _chained()
    back = _pose(state, yaw=-0.42, pitch=0.12, offset=(0.3, -0.4, 0.1), hand_r=(1.2, -2.6, 3.6), curl_r=0.9, head_y=0.3,
                 jaw=0.3, whip_r=1.0, tip_r=(8.5, -6.5, 5.5), sway_y=-0.08, ring=0.5, hand_l=(-0.4, 0.5, 0.0))
    cocked = _pose(back, yaw=-0.55, tip_r=(5.0, -9.0, 6.5), hand_r=(1.3, -3.0, 4.2))
    mid = _pose(state, yaw=0.05, pitch=-0.1, offset=(0.0, 0.6, -0.45), hand_r=(-0.6, 2.4, 1.0), curl_r=0.5, head_y=0.0,
                jaw=0.6, whip_r=1.0, tip_r=(4.0, 12.5, 1.0), sway_y=0.04, spread=0.4)
    through = _pose(mid, yaw=0.5, hand_r=(-4.2, 1.4, 0.9), tip_r=(-10.5, 6.0, 0.8), head_y=-0.25, sway_y=0.16, ring=-0.8)
    drag = _pose(through, yaw=0.55, hand_r=(-4.0, 0.6, 0.2), tip_r=(-9.5, -0.5, 0.2), jaw=0.3)
    return _keys([(0.0, state, None), (0.6, back, "smooth"), (LASH - 0.3, cocked, "smooth"), (LASH - 0.08, mid, "in"),
                  (LASH + 0.14, through, "out"), (LASH + 0.4, drag, "out"), (LASH + LASH_END, state, "smooth")])


def _hammer(bearing):
    """It rears on its hind legs, both fists over its head, and brings the whole of itself down."""
    def make():
        state = STATES[bearing]()
        up = _pose(state, pitch=0.5, offset=(0.0, -0.7, 0.7), hand_r=(-0.9, -0.6, 7.6), hand_l=(0.9, -0.6, 7.6),
                   curl_r=1.4, curl_l=1.4, head_p=0.28, jaw=0.7, sway_x=0.14, ring=0.7, tail_up=0.4, spread=0.2)
        higher = _pose(up, pitch=0.6, hand_r=(-1.0, -1.2, 8.2), hand_l=(1.0, -1.2, 8.2), jaw=0.85)
        down = _pose(state, pitch=-0.2, offset=(0.0, 0.95, -1.25), hand_r=(-1.1, 2.2, 0.0), hand_l=(1.1, 2.2, 0.0),
                     head_p=-0.1, jaw=0.25, sway_x=-0.17, ring=-1.0, spread=0.65)
        clip = _keys([(0.0, state, None), (0.62, up, "smooth"), (HAMMER - 0.15, higher, "smooth"),
                      (HAMMER, down, "snap"), (HAMMER + 0.35, _pose(down, offset=(0.0, 0.85, -1.05), sway_x=0.08), "out"),
                      (HAMMER + HAMMER_END, state, "smooth")])
        return _shaken(clip, 0.65, HAMMER - 0.2, 0.05)

    return make()


def _fissure():
    """One fist high, the other braced: it drives it into the paving and the cracks run out from it."""
    state = _chained()
    up = _pose(state, yaw=-0.3, pitch=0.24, roll=-0.12, offset=(-0.2, -0.4, 0.4), hand_r=(0.8, -0.2, 6.6), curl_r=1.3,
               hand_l=(-0.6, 0.3, 0.0), head_p=0.2, jaw=0.45, sway_y=-0.1, ring=0.6, spread=0.3)
    higher = _pose(up, yaw=-0.38, hand_r=(1.0, -0.9, 7.4))
    down = _pose(state, yaw=0.16, pitch=-0.19, roll=0.08, offset=(0.1, 0.7, -1.15), hand_r=(-1.5, 2.1, 0.0),
                 curl_r=-0.2, head_p=-0.05, jaw=0.55, sway_y=0.12, ring=-0.9, spread=0.6)
    ground = _pose(down, offset=(0.1, 0.7, -1.0), jaw=0.3)
    clip = _keys([(0.0, state, None), (0.75, up, "smooth"), (FISSURE - 0.14, higher, "smooth"), (FISSURE, down, "snap"),
                  (FISSURE + 0.45, ground, "out"), (FISSURE + FISSURE_END, state, "smooth")])
    return _shaken(clip, FISSURE, FISSURE + 0.5, 0.07, 46.0)


def _leap(bearing):
    """It crouches, throws all of itself up and out of sight, and comes down fists first."""
    state = STATES[bearing]()
    crouch = _pose(state, offset=(0.0, -0.5, -1.3), pitch=0.05, hand_r=(0.5, -0.6, 0.0), hand_l=(-0.5, -0.6, 0.0),
                   head_p=0.15, jaw=0.35, spread=0.6, ring=0.4)
    spring = _pose(state, lift=4.0, pitch=0.42, offset=(0.0, 0.6, 0.6), hand_r=(0.3, 1.2, 4.6), hand_l=(-0.3, 1.2, 4.6),
                   curl_r=1.0, curl_l=1.0, foot_r=(0.0, -1.0, 0.9), foot_l=(0.0, -1.0, 0.9), jaw=0.7, ring=-0.8,
                   tail_up=0.5)
    high = _pose(spring, lift=10.0, pitch=0.08, hand_r=(0.5, 1.6, 2.6), hand_l=(-0.5, 1.6, 2.6))
    land = _pose(state, offset=(0.0, 0.5, -1.45), pitch=-0.13, hand_r=(0.9, 1.5, 0.0), hand_l=(-0.9, 1.5, 0.0),
                 jaw=0.6, sway_x=-0.18, ring=1.1, spread=0.9)
    return _keys([(0.0, state, None), (0.62, crouch, "smooth"), (LEAP - 0.3, crouch, "line"), (LEAP - 0.12, spring, "in"),
                  (LEAP - 0.02, high, "out"), (LEAP + 0.11, land, "snap"), (LEAP + 0.45, _pose(land, sway_x=0.08), "out"),
                  (LEAP + LEAP_END, state, "smooth")])


# ---------------------------------------------------------------- clips: torn loose

def _unchain():
    """It gathers itself against the chains, strains, and tears every one of them out; the lids on its shoulders
    fly open and the bells ring."""
    state = _chained()
    gather = _pose(state, offset=(0.0, -0.2, -1.2), pitch=-0.1, hand_r=(-1.4, 0.4, 0.0), hand_l=(1.4, 0.4, 0.0),
                   head_p=-0.35, jaw=0.05, lid=0.6, spread=0.5)
    strain = _pose(gather, offset=(0.0, -0.7, 0.1), pitch=0.3, hand_r=(0.0, 0.2, 1.4), hand_l=(0.0, 0.2, 1.4),
                   head_p=0.1, jaw=0.4, ring=0.5, lid=0.0)
    taut = _pose(strain, offset=(0.0, -0.4, 0.7), pitch=0.46, hand_r=(0.9, -0.2, 3.4), hand_l=(-0.9, -0.2, 3.4),
                 curl_r=0.9, curl_l=0.9, head_p=0.3, jaw=0.7)
    torn = _pose(taut, chained=0.0, burst=0.02, offset=(0.0, -0.2, 0.95), pitch=0.55, hand_r=(2.2, 0.2, 5.6),
                 hand_l=(-2.2, 0.2, 5.6), curl_r=1.3, curl_l=1.3, jaw=1.4, nests=1.0, ring=-1.2, sway_x=0.15, tail_up=0.5)
    wide = _pose(torn, burst=0.55, head_y=0.2, ring=1.1)
    gone = _pose(wide, burst=1.0, head_y=-0.2, ring=-1.0)
    slam = _pose(_loose(), burst=1.0, offset=(0.0, 0.5, -1.1), pitch=-0.16, hand_r=(0.9, 1.4, 0.0),
                 hand_l=(-0.9, 1.4, 0.0), jaw=0.7, nests=1.0, ring=1.0, spread=0.6)
    clip = _keys([(0.0, state, None), (0.55, gather, "smooth"), (1.35, strain, "smooth"), (UNCHAIN - 0.45, taut, "in"),
                  (UNCHAIN - 0.3, torn, "snap"), (UNCHAIN - 0.05, wide, "line"), (UNCHAIN + 0.3, gone, "line"),
                  (UNCHAIN + 0.62, slam, "in"), (UNCHAIN + UNCHAIN_END, _pose(_loose(), burst=1.0), "smooth")])
    return _shaken(_shaken(clip, 0.7, UNCHAIN - 0.35, 0.07), UNCHAIN - 0.2, UNCHAIN + 0.4, 0.09)


def _toll():
    """It rears and shakes the towers until the bells carry across the city, and the nests gape."""
    state = _loose()
    up = _pose(state, pitch=0.34, offset=(0.0, -0.5, 0.5), hand_r=(0.6, 0.3, 2.6), hand_l=(-0.6, 0.3, 2.6), curl_r=0.8,
               curl_l=0.8, head_p=0.4, jaw=0.9, nests=1.0)
    clip = _keys([(0.0, state, None), (0.55, up, "smooth"), (TOLL, _pose(up, pitch=0.4), "smooth"),
                  (TOLL + 0.4, _pose(up, pitch=0.2, offset=(0.0, -0.2, 0.2)), "smooth"), (TOLL + TOLL_END, state, "smooth")])

    def ringing(t):
        p = dict(clip(t))
        if 0.45 < t < TOLL + 0.45:
            fade = min((t - 0.45) / 0.3, (TOLL + 0.45 - t) / 0.3, 1.0)
            swing = math.sin(math.tau * (t - 0.45) / 0.56)
            p["sway_y"] += 0.17 * swing * fade
            p["ring"] = 1.15 * math.sin(math.tau * (t - 0.6) / 0.56) * fade
            p["roll"] += 0.07 * swing * fade
        return p

    return ringing


def _heave(bearing):
    """It tears a block off its own back and flings it high."""
    state = STATES[bearing]()
    reach = _pose(state, yaw=-0.24, pitch=0.3, offset=(0.2, -0.5, 0.4), hand_r=(-0.9, -3.6, 6.4), curl_r=1.7,
                  head_y=-0.35, jaw=0.3, sway_y=-0.1, ring=0.6)
    wrench = _pose(reach, pitch=0.36, hand_r=(-1.2, -3.2, 6.9), sway_y=-0.16, jaw=0.6)
    flung = _pose(state, yaw=0.3, pitch=-0.14, offset=(-0.1, 0.6, -0.6), hand_r=(-1.2, 3.4, 4.2), curl_r=0.4,
                  head_p=0.2, jaw=0.75, sway_y=0.14, ring=-0.9, spread=0.4)
    return _keys([(0.0, state, None), (0.55, reach, "smooth"), (HEAVE - 0.3, wrench, "smooth"), (HEAVE, flung, "snap"),
                  (HEAVE + 0.3, _pose(flung, hand_r=(-1.6, 3.0, 1.2)), "out"), (HEAVE + HEAVE_END, state, "smooth")])


def _flail():
    """Low, then a whole half turn of the body with the arms out and the torn chains flying."""
    state = _loose()
    wound = _pose(state, yaw=-0.75, offset=(0.0, 0.0, -0.8), hand_r=(1.6, -2.4, 1.6), hand_l=(-0.2, 1.8, 0.6),
                  curl_r=0.7, head_y=0.5, jaw=0.3, spread=0.6, tail=-0.6, ring=0.5)
    mid = _pose(state, yaw=0.1, offset=(0.0, 0.3, -0.9), hand_r=(0.4, 2.8, 1.5), hand_l=(-2.6, -0.6, 1.6), curl_r=0.8,
                curl_l=0.8, jaw=0.8, spread=0.7, whip_r=1.0, tip_r=(5.0, 9.0, 1.4), whip_l=1.0, tip_l=(-8.5, -2.0, 1.4),
                ring=-0.9)
    through = _pose(mid, yaw=0.85, hand_r=(-3.6, 2.0, 1.5), hand_l=(-2.4, -2.6, 1.6), tip_r=(-7.0, 7.0, 1.0),
                    tip_l=(-2.0, -9.0, 1.0), head_y=-0.4, tail=0.8, sway_y=0.18, ring=1.0)
    return _keys([(0.0, state, None), (0.65, wound, "smooth"), (FLAIL - 0.2, _pose(wound, yaw=-0.9), "smooth"),
                  (FLAIL, mid, "in"), (FLAIL + 0.22, through, "out"), (FLAIL + FLAIL_END, state, "smooth")])


# ---------------------------------------------------------------- clips: the furnace

def _ignite():
    """It takes hold of the doors in its own chest and tears them open; the fire takes it."""
    state = _loose()
    bow = _pose(state, offset=(0.0, 0.0, -1.0), pitch=-0.14, head_p=-0.45, lid=0.7, hand_r=(-1.6, 0.6, 0.0),
                hand_l=(1.6, 0.6, 0.0), jaw=0.05)
    rear = _pose(state, pitch=0.52, offset=(0.0, -0.8, 0.6), head_p=0.2, hand_r=(-2.3, 0.8, 2.9), hand_l=(2.3, 0.8, 2.9),
                 curl_r=1.5, curl_l=1.5, jaw=0.4, spread=0.3)
    grip = _pose(rear, hand_r=(-2.9, 1.2, 2.5), hand_l=(2.9, 1.2, 2.5), jaw=0.25)
    torn = _pose(_fury(), doors=1.0, pitch=0.5, offset=(0.0, -0.6, 0.9), hand_r=(1.8, 0.6, 4.6), hand_l=(-1.8, 0.6, 4.6),
                 curl_r=0.9, curl_l=0.9, head_p=0.5, jaw=1.45, nests=1.0, ring=1.1)
    slam = _pose(_fury(), offset=(0.0, 0.6, -1.2), pitch=-0.17, hand_r=(1.0, 1.6, 0.0), hand_l=(-1.0, 1.6, 0.0),
                 jaw=0.8, ring=-1.0, spread=0.7)
    clip = _keys([(0.0, state, None), (0.5, bow, "smooth"), (1.15, rear, "smooth"), (1.65, grip, "smooth"),
                  (IGNITE - 0.22, torn, "snap"), (IGNITE + 0.15, _pose(torn, ring=-1.0, head_y=0.2), "line"),
                  (IGNITE + 0.45, slam, "in"), (IGNITE + IGNITE_END, _fury(), "smooth")])
    return _shaken(_shaken(clip, 1.2, IGNITE - 0.25, 0.06), IGNITE - 0.2, IGNITE + 0.5, 0.11)


def _braced():
    """The stance of the low beams: down on its fists, the chest thrown forward, the doors gaping."""
    return _pose(_fury(), offset=(0.0, 0.3, -1.25), pitch=0.04, hand_r=(1.1, 0.9, 0.0), hand_l=(-1.1, 0.9, 0.0),
                 head_p=0.34, jaw=1.3, spread=0.9, nests=1.0, doors=1.12)


def _gaze():
    state = _fury()
    draw = _pose(state, pitch=0.26, offset=(0.0, -0.6, 0.2), head_p=-0.2, jaw=0.1, doors=0.5, lid=0.5, ring=0.4)
    return _shaken(_keys([(0.0, state, None), (0.8, draw, "smooth"), (GAZE - 0.25, _pose(draw, pitch=0.32), "smooth"),
                          (GAZE, _braced(), "snap")]), 0.8, GAZE - 0.2, 0.05)


def _gaze_loop(t):
    w = math.tau * t / GAZE_LOOP
    p = _braced()
    p["offset"] = p["offset"] + Vector((0.05 * math.sin(9 * w), 0.04 * math.sin(7 * w), 0.05 * math.sin(11 * w)))
    p["head_y"] = 0.12 * math.sin(2 * w)
    p["sway_y"] = 0.04 * math.sin(5 * w)
    p["ring"] = 0.3 * math.sin(3 * w)
    p["gear"] = 6 * w
    return p


def _crowned():
    """The stance of the high beams: reared, the towers upright over it, the bells screaming light."""
    return _pose(_fury(), pitch=0.3, offset=(0.0, -0.4, 0.3), sway_x=-0.3, hand_r=(1.5, 0.4, 0.0), hand_l=(-1.5, 0.4, 0.0),
                 head_p=0.52, jaw=1.4, spread=0.7, nests=1.0)


def _crown():
    state = _fury()
    bow = _pose(state, offset=(0.0, 0.3, -1.4), pitch=-0.2, head_p=-0.3, lid=0.7, sway_x=0.2, ring=-0.5, jaw=0.1)
    return _shaken(_keys([(0.0, state, None), (0.8, bow, "smooth"), (CROWN - 0.3, _pose(bow, sway_x=0.26), "smooth"),
                          (CROWN, _crowned(), "snap")]), 0.8, CROWN - 0.2, 0.05)


def _crown_loop(t):
    w = math.tau * t / CROWN_LOOP
    p = _crowned()
    p["offset"] = p["offset"] + Vector((0.04 * math.sin(9 * w), 0.0, 0.04 * math.sin(11 * w)))
    p["sway_y"] = 0.1 * math.sin(2 * w)
    p["ring"] = 1.0 * math.sin(4 * w)
    p["head_y"] = 0.18 * math.sin(w)
    p["gear"] = 6 * w
    return p


def _erupt():
    """Both fists hammer the ground, one and the other, and the paving answers under the players."""
    state = _fury()
    right = _pose(state, roll=-0.14, yaw=-0.16, offset=(-0.2, 0.0, 0.1), hand_r=(0.6, 0.0, 5.2), curl_r=1.2, pitch=0.16,
                  jaw=0.6)
    r_down = _pose(state, roll=0.1, yaw=0.1, offset=(0.2, 0.4, -0.85), hand_r=(-0.6, 1.3, 0.0), jaw=0.3, ring=-0.7)
    left = _pose(state, roll=0.14, yaw=0.16, offset=(0.2, 0.0, 0.1), hand_l=(-0.6, 0.0, 5.2), curl_l=1.2, pitch=0.16,
                 jaw=0.7, ring=0.6)
    l_down = _pose(state, roll=-0.1, yaw=-0.1, offset=(-0.2, 0.4, -0.85), hand_l=(0.6, 1.3, 0.0), jaw=0.3, ring=-0.7)
    both = _pose(state, pitch=0.44, offset=(0.0, -0.5, 0.7), hand_r=(-0.4, -0.4, 6.6), hand_l=(0.4, -0.4, 6.6),
                 curl_r=1.3, curl_l=1.3, jaw=0.9, head_p=0.35, ring=0.8)
    slam = _pose(state, pitch=-0.18, offset=(0.0, 0.8, -1.3), hand_r=(-0.8, 1.9, 0.0), hand_l=(0.8, 1.9, 0.0),
                 jaw=0.5, ring=-1.1, spread=0.7)
    return _keys([(0.0, state, None), (0.2, right, "out"), (0.36, r_down, "snap"), (0.56, left, "smooth"),
                  (0.72, l_down, "snap"), (ERUPT - 0.12, both, "smooth"), (ERUPT, slam, "snap"),
                  (ERUPT + 0.3, _pose(slam, sway_x=0.1), "out"), (ERUPT + ERUPT_END, state, "smooth")])


def _death():
    """The fire dies. It reels, rears once toward the sky, gives at the knees, and the city comes down with it: the
    towers go over, the eye closes."""
    state = _fury()
    reel = _pose(state, pitch=0.2, offset=(0.3, -0.5, 0.2), roll=0.1, head_p=0.1, jaw=0.8, sway_y=0.16, ring=0.9)
    back = _pose(state, pitch=0.6, offset=(0.0, -0.9, 0.9), hand_r=(0.8, -0.4, 5.4), hand_l=(-0.4, 0.2, 3.0),
                 curl_r=1.2, curl_l=0.8, head_p=0.55, jaw=1.4, ring=-1.0, sway_x=0.12, doors=1.0)
    held = _pose(back, offset=(-0.2, -0.9, 0.8), head_y=0.25, ring=0.8)
    knees = _pose(state, pitch=0.12, roll=-0.14, offset=(-0.3, -0.4, -1.5), hand_r=(0.3, 0.2, 0.0),
                  hand_l=(-1.2, 0.6, 0.0), head_p=-0.15, jaw=0.4, lid=0.45, sway_y=-0.2, ring=-0.7, doors=0.7,
                  spread=0.8)
    down = _pose(knees, pitch=-0.16, roll=0.06, offset=(0.1, 0.3, -2.45), hand_r=(1.6, 1.3, 0.0), hand_l=(-1.6, 1.0, 0.0),
                 curl_r=0.3, curl_l=0.3, head_p=-0.46, jaw=0.15, lid=0.8, spread=1.3, nests=0.2, sway_y=0.04, ring=0.3,
                 tail=0.3)
    breaking = _pose(down, fall=0.35, ring=1.2)
    fallen = _pose(down, fall=1.0, lid=1.0, head_p=-0.52, head_y=0.2, jaw=0.45, doors=0.3, ring=1.5, offset=(0.1, 0.35, -2.6))
    bounce = _pose(fallen, fall=0.93)
    clip = _keys([(0.0, state, None), (0.5, reel, "out"), (1.4, back, "smooth"), (2.3, held, "smooth"),
                  (3.15, knees, "in"), (3.9, down, "in"), (4.35, breaking, "smooth"), (4.95, fallen, "in"),
                  (5.2, bounce, "out"), (5.45, fallen, "in"), (DEATH_TIME, fallen, "smooth")])
    return _shaken(_shaken(clip, 0.1, 1.2, 0.09, 30.0), 1.5, 2.5, 0.06, 44.0)


def _rung(clip, windup, hard=0.7):
    """The bells ring by themselves before a blow: the towers shiver and the bells swing wider as it comes."""
    def pose(t):
        p = dict(clip(t))
        if 0.1 < t < windup + 0.5:
            fade = min((t - 0.1) / 0.5, (windup + 0.5 - t) / 0.4, 1.0)
            swing = math.sin(math.tau * t / 0.52)
            p["ring"] += hard * swing * fade
            p["sway_y"] += 0.035 * hard * swing * fade
        return p

    return pose


def _clips():
    """(name, seconds, pose(t), loop, speed, fps, strike time or None)"""
    speed = round(WALK_STRIDE / (WALK_DUTY * WALK_TIME), 3)
    out = []
    for bearing in (1, 2, 3):
        at = "" if bearing == 1 else "@%d" % bearing
        out.append(("idle" + at, IDLE_TIME, _idle(bearing), True, 0.0, 4 if bearing < 3 else 6, None))
        out.append(("walk" + at, WALK_TIME, _walk(bearing), True, speed, 7, None))
    out += [
        ("arrival", ARRIVAL + ARRIVAL_END, _arrival(), False, 0.0, 6, ARRIVAL),
        ("sleep", SLEEP, _sleep, False, 0.0, 6, None),
        ("wake", WAKE, _wake(), False, 0.0, 10, None),
        ("lash", LASH + LASH_END, _rung(_lash(), LASH), False, 0.0, 9, LASH),
        ("hammer", HAMMER + HAMMER_END, _rung(_hammer(1), HAMMER), False, 0.0, 8, HAMMER),
        ("fissure", FISSURE + FISSURE_END, _rung(_fissure(), FISSURE), False, 0.0, 7, FISSURE),
        ("leap", LEAP + LEAP_END, _rung(_leap(1), LEAP), False, 0.0, 9, LEAP),
        ("hurl", HEAVE + HEAVE_END, _rung(_heave(1), HEAVE), False, 0.0, 8, HEAVE),
        ("unchain", UNCHAIN + UNCHAIN_END, _unchain(), False, 0.0, 8, UNCHAIN),
        ("toll", TOLL + TOLL_END, _toll(), False, 0.0, 7, TOLL),
        ("heave", HEAVE + HEAVE_END, _rung(_heave(2), HEAVE), False, 0.0, 8, HEAVE),
        ("flail", FLAIL + FLAIL_END, _rung(_flail(), FLAIL), False, 0.0, 9, FLAIL),
        ("vault", LEAP + LEAP_END, _rung(_leap(2), LEAP), False, 0.0, 9, LEAP),
        ("ignite", IGNITE + IGNITE_END, _ignite(), False, 0.0, 8, IGNITE),
        ("gaze", GAZE, _gaze(), False, 0.0, 7, GAZE),
        ("gaze_loop", GAZE_LOOP, _gaze_loop, True, 0.0, 6, None),
        ("gaze_end", GAZE_END, _keys([(0.0, _braced(), None), (GAZE_END, _fury(), "smooth")]), False, 0.0, 5, None),
        ("crown", CROWN, _crown(), False, 0.0, 7, CROWN),
        ("crown_loop", CROWN_LOOP, _crown_loop, True, 0.0, 6, None),
        ("crown_end", CROWN_END, _keys([(0.0, _crowned(), None), (CROWN_END, _fury(), "smooth")]), False, 0.0, 5, None),
        ("quake", HAMMER + HAMMER_END, _rung(_hammer(3), HAMMER), False, 0.0, 8, HAMMER),
        ("erupt", ERUPT + ERUPT_END, _rung(_erupt(), ERUPT), False, 0.0, 9, ERUPT),
        ("death", DEATH_TIME, _death(), False, 0.0, 6, None),
    ]
    return out


def rigged(obj):
    """The armature, weighted by the bones guardian.py stored on every vertex."""
    first, second, share = (obj.data.attributes[name].data for name in (k.BONE_LAYER, k.SECOND_LAYER, k.SHARE_LAYER))
    weights = []
    for i in range(len(obj.data.vertices)):
        a, b, part = k.BONES[first[i].value - 1], k.BONES[second[i].value - 1], share[i].value
        weights.append({a: 1.0 - part, b: part} if a != b else a)
    return vat.rig(obj, weights)


def animate(obj, out_dir):
    armature = rigged(obj)

    def clip(pose):
        return lambda t: _apply(armature, pose(t))

    clips, sockets = [], []
    for name, seconds, pose, loop, speed, fps, strike in _clips():
        clips.append(vat.Clip(name, seconds, clip(pose), loop=loop, speed=speed, fps=fps))
        if strike is not None:
            sockets.append(vat.Socket(name, name, strike, lambda: Vector((0.0, 3.5, 3.0))))
    vat.bake_bones(obj, armature, clips, out_dir, sockets=sockets)
    _alias(os.path.join(out_dir, obj.name + ".anim.json"), "attack", "lash")


def _alias(path, name, of):
    """The clip `name` is the clip `of`, strike and all, without baking its frames twice."""
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"][name] = meta["clips"][of]
    meta["sockets"][name] = dict(meta["sockets"][of], clip=name)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
