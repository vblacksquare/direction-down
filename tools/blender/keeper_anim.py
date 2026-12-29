"""Animations of the Keeper of the Drowned Harbour (keeper.py), baked by vat.py.

Poses are computed here: the shell carries everything; the beacon sways on it, its lamp turns and its hoods open; the
legs and the claw are solved by two-segment IK from where the feet and the hand should be; the boom is two hinges, the
anchor hangs from it or flies to where it is thrown, and the chain is laid between the two.
Blender space: front +Y, up +Z, the creature's right is +X.

The clips of the telegraphed attacks are named after the "anim" of the attack definitions (mods/core/keeper.gd), their
windup matching the attack's, with a socket where it strikes.
"""

import json
import math
import os

from mathutils import Euler, Matrix, Vector

import keeper as k
import vat

IDLE_TIME = 4.8
WALK_TIME = 1.6
WALK_DUTY = 0.6
WALK_STRIDE = 2.5  # 2.6 m/s at that duty: the speed of its definition
ARRIVAL = 3.6  # the windups of the attacks in mods/core/keeper.gd, and their recoveries
ARRIVAL_END = 1.0
CLAW = 1.0
CLAW_END = 0.7
ANCHOR = 1.4
ANCHOR_END = 0.3
ANCHOR_THROW = 12.0  # where the flung anchor lies, ahead of it (Keeper.THROW)
HAUL = 1.8
HAUL_END = 1.0
FLARES = 1.6
FLARES_CYCLE = 0.8  # one round of its sideways steps
FLARES_END = 0.6
SCUTTLE = 0.73  # how far a planted foot goes by: 2.6 m/s and its item's 10 %, at 0.8, half as large again
SCUTTLE_DUTY = 0.6
SPOUT = 1.25
SPOUT_END = 0.5
SURGE = 3.8
SURGE_END = 2.0
BEACON = 2.0
BEACON_LOOP = 3.6  # half a turn of the lamp: 50 degrees a second, like its beam (Keeper.LIGHT_SPIN)
BEACON_TIME = 5.0  # how long the beam burns (Keeper.LIGHT_TIME)
BEACON_END = 1.5
ROAR = 2.0
DEATH_TIME = 4.2

SIDES = k.SIDES
LEG_NAMES = ["%s%d" % (side, i) for side in SIDES for i in range(3)]
# Tripod gait: these step together, the other three half a cycle later.
FIRST_TRIPOD = ("l0", "r1", "l2")
CHAIN_REST = (k.ANCHOR_RING - k.BOOM_TIP).length


def _smooth(x):
    return x * x * (3 - 2 * x)


EASE = {"smooth": _smooth, "in": lambda x: x * x, "out": lambda x: 1 - (1 - x) * (1 - x), "snap": lambda x: x ** 3,
        "line": lambda x: x}


# ---------------------------------------------------------------- posing

def _rest():
    pose = {
        "lift": 0.0,  # the whole creature, feet and all, off the ground or under it
        "offset": Vector(), "pitch": 0.0, "roll": 0.0, "yaw": 0.0,  # the shell over its feet (+ pitch: rears)
        "sway_x": 0.0, "sway_y": 0.0, "fall": 0.0,  # the tower on the shell; fall: it goes over forwards
        "lamp": 0.0, "open": 0.0,  # the light's turn, and how far its hoods stand open
        "jaws": 0.0, "droop": 0.0,
        "claw": Vector(),  # where the wrist goes, from its rest place, riding the shell
        "curl": 0.0, "swing": 0.0, "grip": 0.0,  # the hand up and sideways; the pincer: + wider, -GAPE shut
        "boom_p": 0.0, "boom_y": 0.0, "boom_f": 0.0,  # the crane: up, outwards, its far half
        "throw": 0.0, "at": Vector(k.ANCHOR), "tip": 0.0,  # the anchor: how far it has left its hang, to where, tipped
        "spread": 0.0,  # feet drawn out sideways
    }
    for leg in LEG_NAMES:
        pose["foot_" + leg] = Vector()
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
    # Each part is turned by the plane the limb bends in, not by the pole itself: a joint bent past a right angle takes
    # the lower part's axis through the pole, and there the part would spin half a turn between two frames.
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
    put("jaws", body @ _rot(k.JAWS, pose["jaws"]))
    for side, s in SIDES.items():
        put("eye_" + side, body @ _rot(k.mirror(k.EYE, s), -pose["droop"]))

    tower = body @ _rot(k.TOWER_FOOT, pose["sway_x"] - pose["fall"], pose["sway_y"])
    put("tower", tower)
    put("lamp", tower @ k.LEAN @ _rot(k.LAMP_AT, z=pose["lamp"]) @ k.LEAN.inverted())
    for i in range(k.SHUTTERS):
        a = math.tau * (i + 0.5) / k.SHUTTERS
        hinge = Vector((k.TOWER_FOOT.x + math.cos(a) * 0.95, k.TOWER_FOOT.y + math.sin(a) * 0.95, 7.74))
        swung = Matrix.Translation(hinge) @ Matrix.Rotation(-pose["open"], 4, Vector((-math.sin(a), math.cos(a), 0.0))) \
            @ Matrix.Translation(-hinge)
        put("shutter_%d" % i, tower @ k.LEAN @ swung @ k.LEAN.inverted())

    # The claw.
    end, lower = _solve(put, body @ k.SHOULDER, (k.SHOULDER, k.ELBOW, k.WRIST), body @ (k.WRIST + pose["claw"]), turn,
                        ("arm_upper", "arm_fore"))
    hand = _place(end, Euler((pose["curl"], 0.0, pose["swing"])).to_matrix() @ lower, k.WRIST)
    put("hand", hand)
    put("pincer", hand @ _rot(k.JAW_PIVOT, max(pose["grip"], -k.GAPE - 0.06)))

    # The crane, its anchor and the chain between them.
    upper = body @ _rot(k.BOOM_ROOT, pose["boom_p"], 0.0, pose["boom_y"])
    fore = upper @ _rot(k.BOOM_MID, pose["boom_f"])
    put("boom_upper", upper)
    put("boom_fore", fore)
    tip = fore @ k.BOOM_TIP
    hang = Vector((tip.x, tip.y + 0.05, max(0.0, tip.z - (k.BOOM_TIP.z - k.ANCHOR.z)) + min(0.0, pose["lift"])))
    crown = hang.lerp(pose["at"] + lift, pose["throw"])
    anchor = _place(crown, Euler((pose["tip"], 0.0, 0.0)).to_matrix(), k.ANCHOR)
    put("anchor", anchor)
    _lay_chain(put, tip, anchor @ k.ANCHOR_RING, min(0.0, pose["lift"]))

    # The legs.
    for side, s in SIDES.items():
        for i in range(3):
            hip, knee, foot = (k.mirror(v, s) for v in k.LEGS[i])
            goal = foot + pose["foot_%s%d" % (side, i)] + Vector((s * pose["spread"], 0.0, 0.0)) + lift
            _solve(put, body @ hip, (hip, knee, foot), goal, turn, ("thigh_%s%d" % (side, i), "shin_%s%d" % (side, i)))


def _lay_chain(put, tip, ring, floor):
    """The links between the boom's tip and the anchor's ring: sagging when slack, drawn out when thrown far."""
    way = ring - tip
    distance = way.length
    sag = max(0.0, CHAIN_REST - distance)
    stretch = max(1.0, distance / CHAIN_REST)
    rest_way = (k.ANCHOR_RING - k.BOOM_TIP).normalized()

    def at(t):
        p = tip + way * t + Vector((0.0, 0.0, -sag * 0.6 * math.sin(math.pi * t)))
        p.z = max(p.z, floor + 0.08)
        return p

    # Each link takes its side from the one before: the shortest turn from the rest pose would twirl a link that comes
    # to lie the other way round.
    rest_frame = _basis(rest_way, Vector((1.0, 0.0, 0.0)))
    first = at(0.5 / k.CHAIN_LINKS + 0.04) - at(0.0)
    across = rest_way.rotation_difference(first.normalized()) @ Vector((1.0, 0.0, 0.0))
    for i in range(k.CHAIN_LINKS):
        t = (i + 0.5) / k.CHAIN_LINKS
        along = at(min(t + 0.04, 1.0)) - at(max(t - 0.04, 0.0))
        if along.length > 1e-4:
            turned = _basis(along, across)
            across = turned.col[0].copy()
            turned = (turned @ rest_frame.transposed()).to_4x4()
        else:
            turned = Matrix()
        put("chain_%d" % i, Matrix.Translation(at(t)) @ turned @ Matrix.Scale(stretch, 4, rest_way)
            @ Matrix.Translation(-k.chain_rest(i)))


# ---------------------------------------------------------------- clips

def _idle(t):
    """It stands and waits for ships: a slow breath, the beacon swaying after it, the lamp turning a little."""
    w = math.tau * t / IDLE_TIME
    breath = (1.0 - math.cos(2 * w)) / 2
    return _pose(offset=(0.05 * math.sin(w), 0.0, -0.09 * breath), roll=0.012 * math.sin(w),
                 sway_x=0.022 * math.sin(w - 1.0), sway_y=0.03 * math.sin(w - 1.6), jaws=0.16 * breath, droop=0.08 * breath,
                 claw=(0.1 * math.sin(w), 0.05 * math.sin(w - 0.7), 0.14 * breath), grip=-0.12 * max(0.0, math.sin(2 * w)) ** 6,
                 boom_p=0.035 * math.sin(w - 0.4), boom_y=0.03 * math.sin(w), lamp=0.35 * math.sin(w))


def _step(q, stride, duty, height):
    """A foot at q in 0..1 from the moment it lands."""
    if q < duty:
        return Vector((0.0, stride * (0.5 - q / duty), 0.0))
    u = (q - duty) / (1.0 - duty)
    return Vector((0.0, stride * (_smooth(u) - 0.5), height * math.sin(math.pi * u)))


def _walk(t):
    """Three legs at a time; the shell rocks and the beacon lags behind it, the anchor drags at the end of its chain."""
    p = (t / WALK_TIME) % 1.0
    w = math.tau * p
    pose = _pose(offset=(0.09 * math.sin(w), 0.0, -0.1 + 0.12 * abs(math.sin(w))), roll=0.035 * math.sin(w),
                 yaw=0.035 * math.cos(w), pitch=-0.02, sway_y=0.05 * math.sin(w - 1.4), sway_x=0.03 * math.sin(2 * w - 1.2),
                 jaws=0.08, claw=(0.0, 0.14 * math.cos(w), 0.18 * abs(math.sin(w))), boom_p=0.08 + 0.06 * math.sin(2 * w),
                 boom_y=0.06 * math.sin(w - 0.8))
    for leg in LEG_NAMES:
        phase = p if leg in FIRST_TRIPOD else p + 0.5
        pose["foot_" + leg] = _step(phase % 1.0, WALK_STRIDE, WALK_DUTY, 0.95)
    return pose


def _claw():
    """The claw goes back and up, open, and comes down across everything in front."""
    wind = _pose(yaw=-0.16, pitch=0.07, offset=(0.1, -0.25, 0.05), claw=(0.7, -1.5, 1.7), curl=0.5, swing=-0.45, grip=0.22,
                 jaws=0.3, sway_y=-0.04, boom_y=0.2)
    cocked = _pose(wind, yaw=-0.22, claw=(0.8, -1.8, 2.0), swing=-0.55, grip=0.3)
    hit = _pose(yaw=0.22, pitch=-0.14, offset=(-0.1, 0.65, -0.45), claw=(-2.4, 1.2, -0.4), curl=0.3, swing=0.5,
                grip=-k.GAPE, jaws=0.55, sway_x=-0.07, sway_y=0.06, boom_y=0.35, boom_p=0.15)
    through = _pose(hit, yaw=0.32, claw=(-3.3, 0.7, -0.2), swing=0.85, sway_y=0.09)
    return _keys([(0.0, _rest(), None), (0.55, wind, "smooth"), (0.82, cocked, "smooth"), (CLAW, hit, "snap"),
                  (CLAW + 0.16, through, "out"), (CLAW + CLAW_END, _rest(), "smooth")])


def _flung():
    """The anchor has bitten into the ground far out, the crane reached after it."""
    return _pose(yaw=-0.24, pitch=-0.13, offset=(0.0, 0.55, -0.4), boom_p=-0.4, boom_y=-0.15, boom_f=-0.3, throw=1.0,
                 at=(0.0, ANCHOR_THROW, 0.15), tip=1.45, sway_x=-0.08, jaws=0.4, claw=(0.5, -0.5, 0.2))


def _anchor():
    """The crane swings the anchor up behind and flings it out in front, where it stays (the haul takes over)."""
    lifted = _pose(yaw=0.14, offset=(-0.08, -0.2, 0.05), boom_p=0.3, boom_y=0.5, boom_f=0.2, sway_y=0.05,
                   throw=0.6, at=(-4.6, 2.4, 2.4), tip=0.5, claw=(0.4, -0.2, 0.3))
    behind = _pose(lifted, yaw=0.26, pitch=0.08, boom_p=0.5, boom_y=0.7, throw=1.0, at=(-4.4, -0.6, 4.4), tip=1.7,
                   sway_x=0.05)
    return _keys([(0.0, _rest(), None), (0.5, lifted, "smooth"), (1.0, behind, "out"), (ANCHOR - 0.14, behind, "smooth"),
                  (ANCHOR, _flung(), "snap"), (ANCHOR + ANCHOR_END, _flung(), "smooth")])


def _haul():
    """It sets its legs and heaves at the chain, lower and further back, then tears the anchor out and home."""
    flung = _flung()
    set_in = _pose(flung, yaw=0.0, pitch=0.06, offset=(0.0, -0.1, -0.8), spread=0.45, boom_p=-0.15, boom_f=-0.1,
                   claw=(-0.2, 0.4, -0.5), grip=-0.25, sway_x=0.04, jaws=0.3, droop=0.2)
    strain = _pose(set_in, pitch=0.24, offset=(0.0, -0.75, -0.7), spread=0.6, boom_p=0.15, boom_f=0.05, sway_x=0.11,
                   jaws=0.7, droop=-0.2, open=0.5)
    torn = _pose(pitch=0.3, offset=(0.0, -0.6, 0.1), boom_p=0.55, boom_y=0.45, boom_f=0.25, throw=0.55,
                 at=(-2.0, 5.0, 3.6), tip=0.7, sway_x=0.1, jaws=0.8, open=0.8, claw=(0.3, -0.4, 0.8))
    home = _pose(pitch=-0.06, offset=(0.0, 0.1, -0.35), boom_p=-0.15, sway_x=-0.05, jaws=0.3)
    clip = _keys([(0.0, flung, None), (0.4, set_in, "smooth"), (HAUL - 0.05, strain, "smooth"), (HAUL, strain, "line"),
                  (HAUL + 0.22, torn, "out"), (HAUL + 0.55, home, "in"), (HAUL + HAUL_END, _rest(), "smooth")])

    def shaking(t):
        pose = clip(t)
        if 0.5 < t < HAUL:  # the chain sings, harder and harder
            shake = math.sin(t * 38.0) * (t - 0.5) / (HAUL - 0.5)
            pose["offset"] = pose["offset"] + Vector((0.05 * shake, 0.04 * shake, 0.0))
            pose["sway_y"] += 0.035 * shake
            pose["boom_p"] += 0.025 * shake
        return pose

    return shaking


def _spout():
    """It rears and beats the water with claw and anchor at once."""
    reared = _pose(pitch=0.24, offset=(0.0, -0.25, 0.45), claw=(0.2, -0.3, 2.6), curl=0.7, grip=0.25, boom_p=0.55,
                   boom_f=0.2, jaws=0.5, sway_x=0.06, droop=-0.2, open=0.3)
    beaten = _pose(pitch=-0.12, offset=(0.0, 0.3, -0.55), claw=(-0.5, 0.6, -0.35), curl=0.3, grip=-0.2, boom_p=-0.55,
                   boom_f=-0.2, jaws=0.3, sway_x=-0.09, open=0.3)
    return _keys([(0.0, _rest(), None), (0.7, reared, "smooth"), (SPOUT - 0.2, _pose(reared, pitch=0.28), "smooth"),
                  (SPOUT, beaten, "snap"), (SPOUT + SPOUT_END, _rest(), "smooth")])


def _surge():
    """The ninth wave: it gathers itself, stands up as high as its legs go with everything raised, and drops."""
    low = _pose(offset=(0.0, 0.0, -0.9), claw=(-0.3, 0.2, -0.6), boom_p=-0.25, droop=0.3, spread=0.3)
    high = _pose(offset=(0.0, -0.1, 1.15), pitch=0.14, claw=(0.3, -0.2, 2.9), curl=0.8, grip=0.3, boom_p=0.65, boom_y=0.35,
                 boom_f=0.3, jaws=0.55, open=1.0, droop=-0.3, spread=-0.2)
    higher = _pose(high, offset=(0.0, -0.2, 1.35), pitch=0.2, claw=(0.4, -0.4, 3.2), open=1.5, lamp=1.2)
    down = _pose(offset=(0.0, 0.25, -1.15), pitch=-0.1, claw=(-0.4, 0.5, 0.2), curl=0.32, grip=-k.GAPE, boom_p=-0.6,
                 boom_f=-0.25, jaws=0.7, open=0.5, sway_x=-0.12, spread=0.55, lamp=1.2)
    # It lies spent a while: this is when it can be got at.
    spent = _pose(down, offset=(0.0, 0.2, -0.95), sway_x=0.05, jaws=0.35, open=0.2, droop=0.7)
    clip = _keys([(0.0, _rest(), None), (0.7, low, "smooth"), (2.0, high, "smooth"), (SURGE - 0.25, higher, "smooth"),
                  (SURGE, down, "snap"), (SURGE + 0.35, spent, "out"),
                  (SURGE + 1.35, _pose(spent, offset=(0.0, 0.2, -1.05), jaws=0.1), "smooth"),
                  (SURGE + SURGE_END, _rest(), "smooth")])

    def shaking(t):
        pose = clip(t)
        if 1.6 < t < SURGE - 0.1:  # the strain of holding it
            shake = math.sin(t * 34.0) * min((t - 1.6) / 1.4, 1.0)
            pose["offset"] = pose["offset"] + Vector((0.035 * shake, 0.0, 0.0))
            pose["sway_y"] += 0.02 * shake
        return pose

    return shaking


def _lit():
    """It sets its feet and throws the hoods open: the beacon's stance."""
    return _pose(offset=(0.0, 0.0, -0.55), spread=0.45, open=1.85, claw=(0.2, -0.5, -0.5), grip=-0.25, boom_p=-0.3,
                 boom_y=0.3, droop=0.35, jaws=0.1)


def _beacon():
    half = _pose(offset=(0.0, 0.0, -0.2), open=0.4, claw=(0.0, -0.2, 0.4), sway_x=0.05, spread=0.2)
    return _keys([(0.0, _rest(), None), (0.7, half, "smooth"), (BEACON - 0.25, _pose(_lit(), open=1.2), "smooth"),
                  (BEACON, _lit(), "snap")])


def _beacon_end():
    """The beam goes out; it sags on its legs, hoods still open, before it gathers itself."""
    lamp = math.pi * BEACON_TIME / BEACON_LOOP  # where the loop left the lamp
    out = _pose(_lit(), lamp=lamp)
    sagged = _pose(out, offset=(0.0, 0.1, -0.85), droop=0.7, sway_x=-0.08, open=1.4, jaws=0.35, claw=(0.1, 0.1, -0.8))
    return _keys([(0.0, out, None), (0.4, sagged, "out"), (0.95, _pose(sagged, jaws=0.15), "smooth"),
                  (BEACON_END, _pose(lamp=math.tau), "smooth")])


def _signal():
    """Low on its legs, hoods half open, the claw drawn up out of the way: the flares' stance."""
    return _pose(offset=(0.0, 0.0, -0.3), spread=0.25, open=1.3, claw=(0.3, -0.4, 1.1), curl=0.4, grip=0.15,
                 boom_p=0.2, boom_y=0.35, sway_x=0.04, jaws=0.2)


def _flares():
    crouched = _pose(offset=(0.0, 0.0, -0.75), spread=0.35, open=0.2, claw=(0.2, -0.3, 0.2), sway_x=-0.05, droop=0.2)
    return _keys([(0.0, _rest(), None), (0.7, crouched, "smooth"), (FLARES - 0.25, _pose(_signal(), open=0.8), "smooth"),
                  (FLARES, _pose(_signal(), sway_x=-0.08, open=1.6), "snap")])


def _flares_loop(t):
    """It skitters to its right, three legs at a time, the lamp kicking as it fires."""
    p = (t / FLARES_CYCLE) % 1.0
    w = math.tau * p
    pose = _signal()
    pose["offset"] = pose["offset"] + Vector((0.0, 0.0, 0.09 * abs(math.sin(w))))
    pose["roll"] = 0.04 * math.sin(w)
    pose["sway_x"] = 0.04 - 0.1 * max(0.0, math.sin(2 * w)) ** 3
    pose["lamp"] = 0.25 * math.sin(w)
    for leg in LEG_NAMES:
        step = _step((p if leg in FIRST_TRIPOD else p + 0.5) % 1.0, SCUTTLE, SCUTTLE_DUTY, 0.8)
        pose["foot_" + leg] = Vector((step.y, 0.0, step.z))  # the creature's right is +X
    return pose


def _beacon_loop(t):
    w = math.tau * t / BEACON_LOOP
    pose = _lit()
    pose["lamp"] = math.pi * t / BEACON_LOOP  # half a turn a BEACON_LOOP; a part of one would be blended back
    pose["offset"] = pose["offset"] + Vector((0.0, 0.0, 0.06 * math.sin(2 * w)))
    pose["sway_x"] = 0.02 * math.sin(2 * w)
    pose["sway_y"] = 0.02 * math.sin(w)
    return pose


def _arrival():
    """The sea is out. First the lamp comes up through the sand, then the claw, and it hauls itself onto its feet."""
    under = _pose(lift=-10.5, claw=(-0.8, -0.6, 2.2), boom_p=0.5, boom_y=-0.2, spread=-1.2)
    light = _pose(under, lift=-7.6, lamp=1.6, sway_y=0.08)
    watch = _pose(light, lift=-7.1, lamp=3.6, sway_y=-0.07)
    hand = _pose(watch, lift=-4.6, claw=(0.2, -0.3, 3.0), curl=0.7, grip=0.3, lamp=4.2)
    haul = _pose(hand, lift=-1.7, pitch=0.3, claw=(0.0, 1.2, 0.4), curl=-0.4, grip=-0.2, spread=-0.5, lamp=5.0, open=0.4,
                 boom_p=0.3, boom_y=0.0, jaws=0.4, sway_x=0.12)
    out = _pose(offset=(0.0, 0.3, -0.8), pitch=-0.1, claw=(-0.4, 0.6, -0.25), curl=0.25, boom_p=-0.5, spread=0.6, lamp=math.tau,
                open=0.3, jaws=0.6, sway_x=-0.1)
    reared = _pose(offset=(0.0, -0.2, 0.4), pitch=0.24, claw=(0.3, -0.3, 2.3), curl=0.6, grip=0.3, boom_p=0.5, jaws=0.8,
                   open=1.3, lamp=math.tau, droop=-0.3, sway_x=0.06)
    return _keys([(0.0, under, None), (1.0, light, "out"), (1.75, watch, "smooth"), (2.35, hand, "snap"),
                  (3.2, haul, "smooth"), (ARRIVAL, out, "snap"), (ARRIVAL + 0.45, reared, "smooth"),
                  (ARRIVAL + ARRIVAL_END, _pose(lamp=math.tau), "smooth")])


def _roar():
    reared = _pose(offset=(0.0, -0.3, 0.55), pitch=0.27, claw=(0.5, -0.4, 2.5), curl=0.6, grip=0.3, boom_p=0.55,
                   boom_y=0.4, jaws=0.85, open=1.6, droop=-0.35, sway_x=0.07, lamp=1.6, spread=0.2)
    clip = _keys([(0.0, _rest(), None), (0.45, reared, "out"), (1.45, _pose(reared, lamp=5.0), "smooth"),
                  (ROAR, _pose(lamp=math.tau), "smooth")])

    def shaking(t):
        pose = clip(t)
        if 0.45 < t < 1.45:
            pose["offset"] = pose["offset"] + Vector((0.05 * math.sin(t * 40.0), 0.0, 0.0))
            pose["sway_y"] += 0.035 * math.sin(t * 31.0)
        return pose

    return shaking


def _death():
    """It reels, one side gives way, the shell settles on the ground and the beacon it kept goes over."""
    reel = _pose(offset=(0.0, -0.4, 0.3), pitch=0.2, claw=(0.6, -0.4, 1.9), grip=0.3, boom_p=0.45, jaws=0.9, open=1.5,
                 sway_x=0.12, droop=-0.2)
    stagger = _pose(offset=(0.35, 0.0, -0.5), roll=0.16, pitch=-0.04, claw=(0.3, 0.2, -0.9), boom_p=-0.2, jaws=0.4,
                    sway_x=-0.08, sway_y=0.12, droop=0.3, open=1.0, lamp=1.0)
    down = _pose(offset=(0.0, 0.2, -1.55), roll=-0.05, pitch=-0.07, spread=1.0, claw=(0.0, 0.6, 0.3), curl=0.25,
                 boom_p=-0.6, boom_y=0.35, boom_f=-0.3, jaws=0.5, droop=0.9, open=0.9, sway_y=0.04, lamp=1.4)
    toppling = _pose(down, fall=0.3, lamp=1.6)
    fallen = _pose(down, fall=1.28, sway_y=0.24, open=1.7, lamp=1.9, jaws=0.7)
    bounce = _pose(fallen, fall=1.16)
    return _keys([(0.0, _rest(), None), (0.5, reel, "out"), (1.2, stagger, "smooth"), (2.0, down, "in"),
                  (2.45, toppling, "smooth"), (3.1, fallen, "in"), (3.3, bounce, "out"), (3.5, fallen, "in"),
                  (DEATH_TIME, fallen, "smooth")])


def _clips():
    """(name, seconds, pose(t), loop, speed, fps, strike time or None, what the socket follows)"""
    return [
        ("idle", IDLE_TIME, _idle, True, 0.0, 5, None),
        ("walk", WALK_TIME, _walk, True, round(WALK_STRIDE / (WALK_DUTY * WALK_TIME), 3), 10, None),
        ("claw", CLAW + CLAW_END, _claw(), False, 0.0, 11, CLAW),
        ("anchor", ANCHOR + ANCHOR_END, _anchor(), False, 0.0, 10, ANCHOR),
        ("haul", HAUL + HAUL_END, _haul(), False, 0.0, 10, HAUL),
        ("flares", FLARES, _flares(), False, 0.0, 9, FLARES),
        ("flares_loop", FLARES_CYCLE, _flares_loop, True, 0.0, 12, None),
        ("flares_end", FLARES_END, _keys([(0.0, _signal(), None), (FLARES_END, _rest(), "smooth")]), False, 0.0, 8, None),
        ("spout", SPOUT + SPOUT_END, _spout(), False, 0.0, 10, SPOUT),
        ("surge", SURGE + SURGE_END, _surge(), False, 0.0, 7, SURGE),
        ("beacon", BEACON, _beacon(), False, 0.0, 9, BEACON),
        ("beacon_loop", 2 * BEACON_LOOP, _beacon_loop, True, 0.0, 6, None),  # a whole turn of the lamp
        ("beacon_end", BEACON_END, _beacon_end(), False, 0.0, 8, None),
        ("arrival", ARRIVAL + ARRIVAL_END, _arrival(), False, 0.0, 7, ARRIVAL),
        ("roar", ROAR, _roar(), False, 0.0, 8, None),
        ("death", DEATH_TIME, _death(), False, 0.0, 7, None),
    ]


def rigged(obj):
    """The armature, weighted by the bones keeper.py stored on every vertex."""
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
            sockets.append(vat.Socket(name, name, strike, lambda: Vector((0.0, 3.0, 2.0))))
    vat.bake_bones(obj, armature, clips, out_dir, sockets=sockets)
    _alias(os.path.join(out_dir, obj.name + ".anim.json"), "attack", "claw")


def _alias(path, name, of):
    """The clip `name` is the clip `of`, strike and all, without baking its frames twice."""
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"][name] = meta["clips"][of]
    meta["sockets"][name] = dict(meta["sockets"][of], clip=name)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
