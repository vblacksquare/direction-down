"""Animations of the Pawnbroker (pawnbroker.py), baked by vat.py.

A pose says where the axe and the bouquet are and which way they point; the hands close round them and the arms follow by
two-segment IK, as the legs follow the feet. The skirts of the coat and the notes under them are pushed by the knees,
swing after the body (`sway`) and stand off by themselves when she calls the debts in (`flare`).
Her face is kind while she waits and stops smiling when she counts.
Blender space: front +Y, up +Z, her right is +X. Poses are in the size she was drawn at; SCALE is put on at the end.

The clips of the telegraphed attacks are named after the "anim" of the attack definitions (mods_src/pawnbroker/boss.gd),
their windup matching the attack's, with a socket where it strikes.
"""

import json
import math
import os

from mathutils import Euler, Matrix, Vector

import pawnbroker as k
import vat

IDLE_TIME = 6.0
WALK_TIME = 1.8
WALK_DUTY = 0.6
WALK_STRIDE = 2.2
ARRIVAL = 3.4  # the windups of the attacks in mods_src/pawnbroker/boss.gd, and their recoveries
ARRIVAL_END = 2.2
LUNGE = 1.3
LUNGE_END = 1.9  # the axe sticks in the ground and she has to tug it out
SWEEP = 0.9
SWEEP_END = 1.0
COLLECT = 1.6
COLLECT_END = 0.8
GRAPH = 0.75  # the first line of a graph, and the second that follows it
GRAPH_END = 0.6
GRAPH_BACK = 0.55
GRAPH_BACK_END = 0.7
COINS = 1.1
COINS_LOOP = 0.45  # from one rap of the axe to the next: the time between two salvos
COINS_END = 0.8
AUDIT = 2.0
AUDIT_LOOP = 4.0  # she taps the axe once a second: the time to answer is running
AUDIT_END = 1.0
ROAR = 2.4
STAGGER = 1.0
DEATH_TIME = 5.4

SIDES = k.SIDES


def _smooth(x):
    return x * x * (3 - 2 * x)


EASE = {"smooth": _smooth, "in": lambda x: x * x, "out": lambda x: 1 - (1 - x) * (1 - x), "snap": lambda x: x ** 3,
        "line": lambda x: x}


# ---------------------------------------------------------------- posing

def _rest():
    """She stands as she was drawn: the axe on the ground beside her, the flowers at her breast."""
    return {
        "lift": 0.0, "offset": Vector(), "yaw": 0.0,  # all of her; the hips over the feet
        "pitch": 0.0, "roll": 0.0, "twist": 0.0,  # the hips (+ pitch: forwards; + roll: to her right)
        "bend": 0.03, "side": 0.0, "turn": 0.05,  # the chest on them (+ turn: to her left)
        "nod": 0.0, "tilt": 0.06, "look": 0.0,  # the head (+ nod: down)
        "axe_at": Vector((1.72, 0.60, 3.80)), "axe_dir": Vector((0.34, 0.34, -0.88)), "axe_edge": Vector((-1.0, 0.0, 0.0)),
        "let_go": Vector(),  # where the right hand is off the axe
        "flowers_at": Vector((-1.12, 1.02, 4.72)), "flowers_dir": Vector((-0.08, 0.22, 1.0)), "flowers_turn": 0.0,
        "elbow_r": 0.25, "elbow_l": -0.45,  # the elbows, turned round the line from shoulder to hand (+: outwards)
        "open_r": 0.0, "open_l": 0.0,  # the fists, 1: open
        "foot_r": Vector((0.10, 0.20, 0.0)), "foot_l": Vector((-0.04, -0.12, 0.0)),
        "toe_r": 0.0, "toe_l": 0.0,  # + : the heel up
        "flare": 0.0, "hem": 0.0, "sway": Vector(), "keys": Vector(),
        "smile": 1.0, "blink": 0.0, "frown": 0.0,
    }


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


def _rot(pivot, x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(pivot) @ Euler((x, y, z)).to_matrix().to_4x4() @ Matrix.Translation(-Vector(pivot))


def _about(pivot, axis, angle):
    return Matrix.Translation(pivot) @ Matrix.Rotation(angle, 4, axis) @ Matrix.Translation(-Vector(pivot))


def _frame(axis, hint):
    """Columns: across, axis, hint made square to it."""
    y = axis.normalized()
    z = (hint - y * hint.dot(y)).normalized()
    return Matrix((y.cross(z), y, z)).transposed()


def _basis(axis, hint):
    z = axis.normalized()
    x = (hint - z * hint.dot(z)).normalized()
    return Matrix((x, z.cross(x), z)).transposed()


def _perp(v, axis):
    a = axis.normalized()
    return (v - a * v.dot(a)).normalized()


def _place(at, rotation, rest):
    return Matrix.Translation(at) @ rotation.to_4x4() @ Matrix.Translation(-rest)


OVERREACH = [0.0]


def _limb(put, root, rest, target, turn, swing, names):
    """Two bones from `root` to `target`; the joint keeps to the side it bends to at rest, carried along by the shortest
    way and then turned by `swing` round the line to the target. `turn`: how the body is turned."""
    r0, r1, r2 = rest
    a, b = (r1 - r0).length, (r2 - r1).length
    d = target - root
    OVERREACH[0] = max(OVERREACH[0], d.length - (a + b))
    length = max(min(d.length, a + b - 0.004), abs(a - b) + 0.05)
    along = d.normalized()
    rest_along = (r2 - r0).normalized()
    rest_pole = _perp(r1 - r0, r2 - r0)
    carried = (turn @ rest_along).rotation_difference(along) @ (turn @ rest_pole)
    pole = _perp(Matrix.Rotation(swing, 3, along) @ carried, along)
    x = (a * a - b * b + length * length) / (2 * length)
    joint = root + along * x + pole * math.sqrt(max(a * a - x * x, 0.0))
    end = root + along * length
    bend, rest_bend = along.cross(pole), rest_along.cross(rest_pole)
    upper = _basis(joint - root, bend) @ _basis(r1 - r0, rest_bend).transposed()
    lower = _basis(end - joint, bend) @ _basis(r2 - r1, rest_bend).transposed()
    if names[0]:
        put(names[0], _place(root, upper, r0))
    put(names[1], _place(joint, lower, r1))
    return joint, lower


def _apply(armature, pose):
    grow, shrink = Matrix.Scale(k.SCALE, 4), Matrix.Scale(1.0 / k.SCALE, 4)
    whole = Matrix.Translation(Vector((0.0, 0.0, pose["lift"]))) @ Matrix.Rotation(pose["yaw"], 4, "Z")

    def put(name, deform):
        vat.set_bone(armature, name, grow @ whole @ deform @ shrink)

    hips = Matrix.Translation(pose["offset"]) @ _rot(k.HIPS, -pose["pitch"], pose["roll"], pose["twist"])
    chest = hips @ _rot(k.WAIST, -pose["bend"], pose["side"], pose["turn"])
    head = chest @ _rot(k.NECK, -pose["nod"], pose["tilt"], pose["look"])
    put("hips", hips)
    put("chest", chest)
    put("head", head)
    _face(put, head, pose)

    # What she holds, and the arms after it.
    axe_dir = pose["axe_dir"].normalized()
    x = -_perp(pose["axe_edge"], axe_dir)
    z = -axe_dir
    axe = Matrix.Translation(pose["axe_at"]) @ Matrix((x, z.cross(x), z)).transposed().to_4x4()
    put("axe", axe @ k.axe_rest().inverted())
    _arm(put, chest, "r", pose["axe_at"] + pose["let_go"], axe_dir, pose["elbow_r"], pose["open_r"])
    up = pose["flowers_dir"].normalized()
    x = _perp(Vector((1.0, 0.0, 0.0)), up)
    flowers = Matrix.Translation(pose["flowers_at"]) @ Matrix((x, up.cross(x), up)).transposed().to_4x4() \
        @ Matrix.Rotation(pose["flowers_turn"], 4, "Z")
    put("flowers", flowers @ k.flowers_rest().inverted())
    _arm(put, chest, "l", pose["flowers_at"], up, -pose["elbow_l"], pose["open_l"])

    # The legs. The thighs are under the skirts and only push them.
    turn = hips.to_3x3()
    pushed = {}
    for side, s in SIDES.items():
        hip, knee, ankle = (k.mirror(v, s) for v in (k.HIP, k.KNEE, k.ANKLE))
        goal = ankle + pose["foot_" + side] + Vector((0.0, 0.0, 0.45 * math.sin(max(0.0, pose["toe_" + side]))))
        joint, _ = _limb(put, hips @ hip, (hip, knee, ankle), goal, turn, 0.0, (None, "shin_" + side))
        put("foot_" + side, _place(goal, Euler((-pose["toe_" + side], 0.0, 0.0)).to_matrix(), ankle))
        pushed[s] = hips.inverted() @ joint - knee
    _skirts(put, hips, pose, pushed)
    keys = pose["keys"]
    put("keys", hips @ _rot(k.KEYS, 0.10 * keys.y + max(0.0, pose["flare"]) * 0.8, 0.10 * keys.x))


def _arm(put, chest, side, at, bar, swing, opened):
    s = SIDES[side]
    shoulder, elbow, wrist, grip, thumb, knuckles, fingers = (
        k.mirror(v, s) for v in (k.SHOULDER, k.ELBOW, k.WRIST, k.GRIP, k.THUMB, k.KNUCKLES, k.FINGERS))
    root = chest @ shoulder
    # The fist may lie anywhere round the bar it holds: it takes the side its forearm comes from.
    hint = root + (chest.to_3x3() @ Vector((s * 0.55, -0.35, -0.75))) - at
    turned = _frame(bar, hint)
    # A long reach along the bar bends the wrist: the bar then lies a little across the palm.
    lean = max(-0.62, min(0.62, 1.1 * hint.normalized().dot(bar)))
    turned = turned @ Matrix.Rotation(-lean, 3, "X")
    hand = _place(at, turned, grip)
    put("hand_" + side, hand)
    _limb(put, root, (shoulder, elbow, wrist), hand @ wrist, chest.to_3x3(), swing * s, ("arm_" + side, "fore_" + side))
    close = 1.0 - opened
    base = hand @ _rot(knuckles, y=s * (0.22 * close - 0.25 * opened))
    put("fingers_" + side, base)
    put("tips_" + side, base @ _rot(fingers, y=s * (1.15 * close - 0.1 * opened)))
    put("thumb_" + side, hand @ _rot(thumb, y=s * (0.32 * close + 0.1 * opened)))


def _face(put, head, pose):
    """The smile goes: the lower lip closes over the teeth and the corners of the mouth come down and in."""
    gone = 1.0 - pose["smile"]
    px = k.PX

    def shift(name, u, v, back=0.0):
        put(name, head @ Matrix.Translation(Vector((-u * px, -back, -v * px))))

    shift("lip", 0.0, -19.0 * gone, 0.004 * gone)
    shift("corner_r", 9.0 * gone, 15.0 * gone)
    shift("corner_l", -9.0 * gone, 16.0 * gone)
    lids = max(pose["blink"], 0.26 * pose["frown"])
    for side, s in SIDES.items():
        shift("lid_" + side, 0.0, 34.0 * lids, -0.01 * lids)
        u, v = k.BROWS[side]
        brow = k.face_point(u, v)
        frown = pose["frown"]
        put("brow_" + side, head @ Matrix.Translation(Vector((-s * 0.010 * frown, 0.004 * frown, -0.026 * frown)))
            @ _rot(brow, y=-s * 0.24 * frown))


def _skirts(put, hips, pose, pushed):
    for i in range(k.PANELS):
        a = k.panel_angle(i)
        out = Vector((math.cos(a), math.sin(a), 0.0))
        tangent = Vector((-out.y, out.x, 0.0))
        push = 0.0
        for s, knee in pushed.items():
            near = _smooth(min(max((out.x * s + 0.55) / 0.9, 0.0), 1.0))
            push = max(push, max(0.0, out.dot(Vector((knee.x, knee.y, 0.0)))) / 1.75 * near)
        sway = out.x * pose["sway"].x + out.y * pose["sway"].y
        open_by = push + pose["flare"] + sway
        panel = hips @ _about(k.panel_hinge(i), tangent, -max(open_by, -0.10))
        put("panel_%d" % i, panel)
        ruffle = pose["hem"] * (1.0 + 0.35 * math.sin(i * 2.4)) + 0.9 * sway - 0.35 * push
        put("hem_%d" % i, panel @ _about(k.hem_hinge(i), tangent, -max(ruffle, -0.22)))


# ---------------------------------------------------------------- clips

def _blinks(t, *moments):
    return max([0.0] + [1.0 - abs(t - m) / 0.13 for m in moments if abs(t - m) < 0.13])


def _breathing(pose, t, period, deep=1.0):
    w = math.tau * t / period
    breath = (1.0 - math.cos(w)) / 2
    pose["offset"] = pose["offset"] + Vector((0.0, 0.0, -0.035 * breath * deep))
    pose["bend"] -= 0.025 * breath * deep
    pose["flowers_at"] = pose["flowers_at"] + Vector((0.0, 0.01, 0.05)) * breath * deep
    pose["hem"] += 0.03 * breath
    pose["keys"] = pose["keys"] + Vector((0.5 * math.sin(w), 0.3 * math.sin(w), 0.0))
    return pose


SNIFF = dict(nod=0.36, look=0.30, tilt=-0.10, bend=0.10, flowers_at=(-0.80, 1.06, 4.86), flowers_dir=(0.12, 0.10, 1.0))


def _idle(t):
    """She waits, very kindly, and now and then smells her flowers."""
    calm = _rest()
    smells = _pose(calm, **SNIFF)
    clip = _keys([(0.0, calm, None), (2.2, calm, "line"), (3.0, smells, "smooth"), (3.9, _pose(smells, nod=0.40), "smooth"),
                  (4.7, calm, "smooth"), (IDLE_TIME, calm, "line")])
    pose = _breathing(clip(t), t, IDLE_TIME / 2)
    pose["blink"] = max(_blinks(t, 0.9, 1.9, 5.3), 0.9 * _smooth(min(max(1.0 - abs(t - 3.5) / 0.55, 0.0), 1.0)))
    return pose


def _grim():
    """The second bearing: the axe on her shoulder, no smile, the flowers forgotten at her side."""
    return _pose(axe_at=(1.62, 0.72, 4.62), axe_dir=(0.05, -0.60, 0.80), axe_edge=(1.0, 0.0, 0.0), elbow_r=0.5,
                 flowers_at=(-1.55, 0.72, 3.95), flowers_dir=(-0.35, 0.80, 0.55), elbow_l=-0.1, bend=0.12, nod=0.10,
                 tilt=0.0, turn=0.0, smile=0.0, frown=0.8, foot_r=(0.18, 0.25, 0.0), foot_l=(-0.18, -0.2, 0.0))


def _idle_grim(t):
    pose = _breathing(_grim(), t, IDLE_TIME / 3, 1.7)
    pose["look"] = 0.10 * math.sin(math.tau * t / IDLE_TIME)
    pose["blink"] = _blinks(t, 2.4)
    return pose


def _step(q, stride, duty, height):
    """A foot at q in 0..1 from the moment it lands: (where, how far its heel is up)."""
    if q < duty:
        u = q / duty
        return Vector((0.0, stride * (0.5 - u), 0.0)), 0.55 * max(0.0, (u - 0.72) / 0.28) ** 2 - 0.22 * max(0.0, 1 - u / 0.14)
    u = (q - duty) / (1.0 - duty)
    return Vector((0.0, stride * (_smooth(u) - 0.5), height * math.sin(math.pi * u))), 0.55 * (1 - u) ** 2 - 0.22 * u ** 3


def _walking(base, drag):
    def pose(t):
        p = (t / WALK_TIME) % 1.0
        w = math.tau * p
        out = _pose(base)
        for side, phase in (("r", p), ("l", p + 0.5)):
            at, heel = _step(phase % 1.0, WALK_STRIDE, WALK_DUTY, 0.42)
            out["foot_" + side] = at + Vector((-0.10 * SIDES[side], 0.0, 0.0))
            out["toe_" + side] = heel
        # Down on both feet, up over one; over the foot that carries.
        shift = math.sin(w + 0.35)
        out["offset"] = Vector((0.13 * shift, 0.05, -0.13 - 0.07 * math.cos(2 * w - 0.5)))
        out["roll"] = 0.035 * shift
        out["twist"] = -0.09 * math.cos(w)
        out["turn"] = base["turn"] + 0.15 * math.cos(w)
        out["bend"] = base["bend"] + 0.07
        out["side"] = -0.05 * shift
        out["look"] = -0.06 * math.cos(w)
        out["nod"] = base["nod"] + 0.03 * math.cos(2 * w)
        out["sway"] = Vector((-0.07 * math.sin(w - 0.7), -0.05 - 0.05 * math.sin(2 * w - 0.9), 0.0))
        out["hem"] = 0.05 + 0.04 * math.sin(2 * w - 1.6)
        out["keys"] = Vector((1.6 * math.sin(w - 0.9), 1.3 * math.sin(2 * w - 0.6), 0.0))
        bob = Vector((0.06 * shift, 0.0, 0.05 * math.cos(2 * w - 1.0)))
        out["flowers_at"] = base["flowers_at"] + bob
        if drag:  # the axe is dragged over the ground behind her
            out["axe_at"] = Vector((1.62, -0.36 + 0.12 * math.cos(w), 3.42 + 0.05 * math.cos(2 * w)))
            # on the round of its edge, like a sledge
            out["axe_dir"] = Vector((0.20 + 0.04 * math.sin(w), -0.50, -0.84))
            out["axe_edge"] = Vector((0.0, 0.84, -0.50))
        else:
            out["axe_at"] = base["axe_at"] + bob
        return out

    return pose


CROUCH = dict(offset=(0.0, -0.25, -0.95), pitch=0.10, bend=0.42, foot_r=(0.15, -0.55, 0.0), foot_l=(-0.2, 0.55, 0.0),
              toe_r=0.35, hem=0.18)
DRAWN = dict(axe_at=(1.35, -0.55, 5.55), axe_dir=(0.42, -0.72, 0.50), axe_edge=(0.0, 0.57, 0.82), elbow_r=0.35, turn=-0.45)
AWAY = dict(flowers_at=(-1.95, 0.15, 4.35), flowers_dir=(-0.75, 0.05, 0.70), elbow_l=0.2)


def _lunge():
    """She draws the axe back behind her, smiling, throws herself through the air and brings it down with both feet."""
    crouch = _pose(None, nod=-0.30, frown=0.35, **CROUCH, **DRAWN, **AWAY)
    lower = _pose(crouch, offset=(0.0, -0.35, -1.15), turn=-0.55)
    spring = _pose(lower, lift=3.2, offset=(0.0, 0.2, 0.15), pitch=0.25, bend=-0.15, turn=-0.1, foot_r=(0.1, -1.1, 0.9),
                   foot_l=(-0.1, -0.3, 0.9), toe_r=0.8, toe_l=0.6, axe_at=(1.15, 0.20, 6.55), axe_dir=(0.15, -0.45, 0.88),
                   axe_edge=(0.0, 0.88, 0.45), sway=(0.0, -0.35, 0.0), frown=0.9, smile=0.4)
    high = _pose(spring, lift=8.5, pitch=0.15, axe_at=(1.0, 0.45, 6.70), axe_dir=(0.05, -0.15, 1.0), axe_edge=(0.0, 1.0, 0.1),
                 flare=0.35, hem=0.35, sway=(0.0, 0.0, 0.0))
    land = _pose(None, offset=(0.0, 0.45, -1.25), pitch=0.22, bend=0.62, turn=0.25, nod=-0.45, foot_r=(0.25, -0.45, 0.0),
                 foot_l=(-0.25, 0.95, 0.0), toe_r=0.55, axe_at=(0.62, 1.78, 2.72), axe_dir=(-0.12, 0.74, -0.66),
                 axe_edge=(0.0, -0.66, -0.75), elbow_r=0.3, flowers_at=(-2.05, -0.10, 3.55), flowers_dir=(-0.65, -0.35, 0.70),
                 elbow_l=0.4, flare=0.55, hem=0.45, frown=1.0, smile=0.3)
    settle = _pose(land, offset=(0.0, 0.40, -1.10), flare=0.05, hem=-0.1, bend=0.55)
    # It will not come out: two heaves with her back, the head of the axe staying where it is.
    heave = _pose(settle, offset=(0.0, 0.15, -0.65), pitch=0.04, bend=0.18, nod=-0.05, turn=0.12, axe_at=(0.66, 1.62, 3.05),
                  axe_dir=(-0.10, 0.62, -0.78), flare=0.12, frown=1.0, smile=0.0)
    slip = _pose(settle, bend=0.60, offset=(0.0, 0.45, -1.15), flare=-0.04, smile=0.0)
    harder = _pose(heave, offset=(0.0, -0.05, -0.50), bend=0.05, nod=-0.14, axe_at=(0.72, 1.48, 3.30), flare=0.2, hem=0.2)
    up = _pose(None, offset=(0.0, 0.1, -0.3), bend=0.2, axe_at=(1.55, 1.05, 3.45), smile=0.8, foot_r=(0.12, 0.0, 0.0),
               foot_l=(-0.1, 0.3, 0.0))
    return _keys([(0.0, _rest(), None), (0.55, crouch, "smooth"), (LUNGE - 0.32, lower, "smooth"), (LUNGE - 0.14, spring, "in"),
                  (LUNGE - 0.02, high, "out"), (LUNGE + 0.11, land, "snap"), (LUNGE + 0.40, settle, "out"),
                  (LUNGE + 0.80, heave, "smooth"), (LUNGE + 0.95, slip, "snap"), (LUNGE + 1.35, harder, "smooth"),
                  (LUNGE + 1.60, up, "out"), (LUNGE + LUNGE_END, _rest(), "smooth")])


CLEAR = dict(flowers_at=(-1.95, -0.10, 5.10), flowers_dir=(-0.65, -0.20, 0.75), elbow_l=0.35)


def _sweeps():
    """The bearings of her plotting: the axe drawn far to her left, through the ground before her, out to her right."""
    stance = dict(foot_r=(0.28, 0.45, 0.0), foot_l=(-0.28, -0.45, 0.0), toe_l=0.25)
    left = _pose(None, offset=(-0.10, 0.0, -0.45), twist=0.20, turn=0.72, bend=0.34, side=-0.05, nod=-0.18, look=-0.55, frown=0.25,
                 axe_at=(-0.20, 1.72, 3.72), axe_dir=(-0.86, 0.18, -0.46), axe_edge=(0.35, 0.90, -0.10), elbow_r=0.45,
                 sway=(-0.10, 0.0, 0.0), hem=0.12, **stance, **CLEAR)
    through = _pose(left, offset=(0.0, 0.25, -0.70), twist=0.0, turn=0.05, bend=0.52, look=0.0, nod=-0.36, axe_at=(0.95, 2.02, 3.02),
                    axe_dir=(0.10, 0.80, -0.62), axe_edge=(1.0, 0.0, 0.0), frown=0.7, flare=0.18, hem=0.25)
    right = _pose(through, offset=(0.10, 0.12, -0.50), twist=-0.18, turn=-0.62, bend=0.34, look=0.45, nod=-0.18, axe_at=(2.45, 0.92, 4.20),
                  axe_dir=(0.88, 0.30, 0.10), axe_edge=(0.30, -0.95, 0.0), sway=(0.12, 0.0, 0.0), flare=0.10)
    return left, through, right


def _graph():
    """She draws a line with the axe, as a teacher does on a slate: from her left through the ground to her right."""
    left, through, right = _sweeps()
    lower = _pose(left, offset=(-0.14, -0.05, -0.55), turn=0.80)
    return _keys([(0.0, _rest(), None), (0.36, left, "smooth"), (GRAPH - 0.14, lower, "smooth"), (GRAPH, through, "in"),
                  (GRAPH + 0.12, right, "out"), (GRAPH + 0.24, right, "line"), (GRAPH + GRAPH_END, _rest(), "smooth")])


def _graph_back():
    """And the same way back: it begins where the first line has struck."""
    left, through, right = _sweeps()
    higher = _pose(right, axe_at=(2.40, 0.62, 4.75), axe_dir=(0.80, 0.02, 0.45), turn=-0.72)
    back = _pose(through, axe_edge=(-1.0, 0.0, 0.0), frown=0.9)
    ends = _pose(left, axe_edge=(-0.35, -0.90, 0.10), look=-0.2, bend=0.40)
    return _keys([(0.0, through, None), (0.13, right, "out"), (GRAPH_BACK - 0.15, higher, "smooth"), (GRAPH_BACK, back, "in"),
                  (GRAPH_BACK + 0.12, ends, "out"), (GRAPH_BACK + 0.26, ends, "line"),
                  (GRAPH_BACK + GRAPH_BACK_END, _rest(), "smooth")])


PLANTED = dict(axe_at=(1.42, 1.02, 3.98), axe_dir=(0.10, 0.06, -1.0), axe_edge=(-1.0, 0.0, 0.0), elbow_r=0.55)


def _counting():
    """How she stands while they reckon: bent down to them, unsmiling."""
    return _pose(None, offset=(0.0, 0.10, -0.12), pitch=0.10, bend=0.46, nod=-0.04, tilt=0.12, turn=0.0, smile=0.0, frown=1.0,
                 flowers_at=(-1.05, 1.62, 3.95), flowers_dir=(-0.20, 0.10, 1.0), elbow_l=-0.2, foot_r=(0.18, 0.1, 0.0),
                 foot_l=(-0.18, 0.1, 0.0), flare=0.10, hem=0.10, **PLANTED)


def _audit():
    """The smile goes. She sets the axe before her, the notes on her coat stand up, and she calls all of them in."""
    cold = _pose(None, smile=0.0, frown=0.5, tilt=0.0, nod=0.08, bend=0.0, **dict(PLANTED, axe_at=(1.42, 1.02, 4.35)))
    planted = _pose(cold, **PLANTED, frown=0.8, offset=(0.0, 0.0, -0.10), hem=0.12)
    rising = _pose(planted, offset=(0.0, -0.10, 0.12), bend=-0.20, nod=-0.12, toe_r=0.25, toe_l=0.25, flare=0.62, hem=0.50,
                   flowers_at=(-1.85, 0.35, 6.10), flowers_dir=(-0.35, 0.10, 1.0), elbow_l=0.3)
    full = _pose(rising, flare=0.85, hem=0.75, bend=-0.26, nod=-0.20, flowers_at=(-1.95, 0.25, 6.45), frown=1.0)
    snatch = _pose(_counting(), bend=0.60, flare=-0.05, hem=-0.2, flowers_at=(-0.75, 1.55, 3.90), offset=(0.0, 0.2, -0.30))
    clip = _keys([(0.0, _rest(), None), (0.40, cold, "smooth"), (0.55, planted, "snap"), (1.35, rising, "smooth"),
                  (AUDIT - 0.16, full, "smooth"), (AUDIT, snatch, "in")])

    def ruffled(t):
        pose = clip(t)
        if 0.6 < t < AUDIT - 0.1:
            pose["hem"] += 0.10 * math.sin(t * 21.0) * min((t - 0.6) / 0.7, 1.0)
        return pose

    return ruffled


def _audit_loop(t):
    """The axe taps the seconds; her head goes from one debtor to the next."""
    w = math.tau * t / AUDIT_LOOP
    pose = _counting()
    beat = t % 1.0
    raised = 0.22 * _smooth(min(beat / 0.72, 1.0)) if beat < 0.86 else 0.22 * (1.0 - ((beat - 0.86) / 0.14) ** 2)
    pose["axe_at"] = pose["axe_at"] + Vector((0.0, 0.0, raised))
    pose["look"] = 0.34 * math.sin(w)
    pose["tilt"] = 0.13 * math.cos(w)
    pose["turn"] = 0.10 * math.sin(w - 0.4)
    pose["offset"] = pose["offset"] + Vector((0.05 * math.sin(w), 0.0, -0.02 * math.cos(2 * w)))
    pose["hem"] += 0.05 * math.sin(3 * w)
    pose["blink"] = _blinks(t, 2.7)
    pose["keys"] = Vector((0.5 * math.sin(4 * w), 0.6 * math.sin(4 * w + 0.8), 0.0))
    return pose


def _audit_end():
    reckoned = _pose(_counting(), bend=0.2, nod=0.05, smile=0.2, frown=0.3, flowers_at=(-1.10, 1.25, 4.5))
    return _keys([(0.0, _counting(), None), (0.45, reckoned, "smooth"), (AUDIT_END, _rest(), "smooth")])


def _sweep():
    """The axe taken far back to her right, long enough to be seen, and swung flat through everything before her."""
    stance = dict(foot_r=(0.34, -0.40, 0.0), foot_l=(-0.30, 0.50, 0.0), toe_r=0.2)
    drawn = _pose(None, offset=(0.12, -0.20, -0.40), twist=-0.22, turn=-0.70, bend=0.16, nod=-0.12, look=0.45, frown=0.7, smile=0.4,
                  axe_at=(1.90, -0.30, 4.30), axe_dir=(0.75, -0.65, 0.10), axe_edge=(0.65, 0.75, 0.0), elbow_r=0.45,
                  sway=(0.12, 0.0, 0.0), hem=0.10, **stance, **CLEAR)
    further = _pose(drawn, turn=-0.82, offset=(0.14, -0.24, -0.50), axe_at=(1.95, -0.45, 4.40))
    through = _pose(drawn, offset=(0.0, 0.30, -0.55), twist=0.0, turn=0.15, bend=0.40, look=0.0, nod=-0.30,
                    axe_at=(0.70, 1.75, 3.60), axe_dir=(-0.05, 0.98, -0.20), axe_edge=(-1.0, 0.0, 0.0), flare=0.40, hem=0.45,
                    frown=1.0, sway=(0.0, 0.0, 0.0))
    ended = _pose(through, offset=(-0.12, 0.15, -0.40), twist=0.24, turn=0.75, bend=0.28, look=-0.50, nod=-0.12,
                  axe_at=(-0.55, 1.35, 3.90), axe_dir=(-0.90, 0.35, -0.10), axe_edge=(-0.35, -0.90, 0.0), flare=0.15,
                  sway=(-0.15, 0.0, 0.0))
    return _keys([(0.0, _rest(), None), (0.45, drawn, "smooth"), (SWEEP - 0.13, further, "smooth"), (SWEEP, through, "in"),
                  (SWEEP + 0.12, ended, "out"), (SWEEP + 0.45, ended, "line"), (SWEEP + SWEEP_END, _rest(), "smooth")])


def _collect():
    """She holds the flowers out to what lies on the ground, the axe up, and then takes it all back at once: the rap, and
    the hand to her breast."""
    raised, struck = _raps()
    reach = dict(flowers_at=(-1.70, 1.60, 4.20), flowers_dir=(-0.35, 0.60, 0.70), elbow_l=0.1)
    out = _pose(raised, bend=0.30, nod=-0.20, turn=0.10, smile=0.9, frown=0.0, offset=(0.0, 0.15, -0.20), flare=0.15, **reach)
    far = _pose(out, bend=0.36, offset=(0.0, 0.22, -0.28), flare=0.30, hem=0.20, smile=0.2, frown=0.6)
    taken = _pose(struck, bend=0.05, nod=0.0, turn=-0.08, flowers_at=(-0.60, 0.90, 5.00), flowers_dir=(0.05, 0.10, 1.0),
                  elbow_l=-0.3, flare=0.50, hem=0.40, smile=1.0, frown=0.3)
    return _keys([(0.0, _rest(), None), (0.55, out, "smooth"), (COLLECT - 0.20, far, "smooth"), (COLLECT, taken, "snap"),
                  (COLLECT + 0.35, taken, "line"), (COLLECT + COLLECT_END, _rest(), "smooth")])


def _raps():
    """The axe lifted for a rap on the ground, and the rap."""
    raised = _pose(None, bend=-0.14, nod=-0.14, turn=-0.12, tilt=0.12, axe_at=(1.80, 0.85, 5.35), axe_dir=(0.10, 0.05, -1.0),
                   elbow_r=0.6, flare=0.12, offset=(0.0, -0.05, 0.05), **AWAY)
    struck = _pose(raised, bend=0.16, nod=-0.16, axe_at=(1.80, 0.95, 3.75), offset=(0.0, 0.05, -0.26), flare=0.45, hem=0.45)
    return raised, struck


def _coins():
    """What she is owed she knocks up out of the ground: the first rap, after a long look up at whoever owes it."""
    raised, struck = _raps()
    lifted = _pose(raised, axe_at=(1.80, 0.80, 4.70))
    return _keys([(0.0, _rest(), None), (0.45, lifted, "smooth"), (COINS - 0.16, raised, "smooth"), (COINS, struck, "snap")])


def _coins_loop():
    raised, struck = _raps()
    again = _pose(raised, axe_at=(1.80, 0.88, 4.85), bend=-0.04, flare=0.05)
    return _keys([(0.0, struck, None), (0.27, again, "smooth"), (COINS_LOOP, struck, "snap")])


def _coins_end():
    _, struck = _raps()
    return _keys([(0.0, struck, None), (0.22, _pose(struck, flare=0.05, hem=0.0), "out"), (COINS_END, _rest(), "smooth")])


def _arrival():
    """Out of the sky, axe first, the bouquet held up out of harm's way. Then she looks up, and smiles."""
    falling = _pose(None, lift=46.0, pitch=0.10, bend=-0.05, turn=-0.2, axe_at=(1.0, 0.45, 6.70), axe_dir=(0.05, -0.15, 1.0),
                    axe_edge=(0.0, 1.0, 0.1), flowers_at=(-1.55, 0.30, 5.95), flowers_dir=(-0.25, 0.10, 1.0), elbow_l=0.3,
                    foot_r=(0.0, -0.7, 0.6), foot_l=(0.0, 0.2, 0.5), toe_r=0.6, toe_l=0.4, flare=0.75, hem=0.55, smile=0.0,
                    frown=0.4, blink=1.0)
    near = _pose(falling, lift=9.0)
    land = _pose(None, offset=(0.0, 0.35, -1.45), pitch=0.30, bend=0.66, turn=0.2, nod=0.40, foot_r=(0.25, -0.65, 0.0),
                 foot_l=(-0.25, 0.95, 0.0), toe_r=0.65, axe_at=(0.75, 1.70, 2.62), axe_dir=(-0.05, 0.72, -0.68),
                 axe_edge=(0.0, -0.68, -0.72), elbow_r=0.3, flowers_at=(-1.75, 0.05, 4.65), flowers_dir=(-0.30, 0.0, 1.0),
                 elbow_l=0.3, flare=0.65, hem=0.55, smile=0.0, blink=1.0)
    still = _pose(land, offset=(0.0, 0.32, -1.35), flare=0.10, hem=-0.05)
    looks = _pose(still, nod=-0.42, tilt=0.10, blink=0.0, frown=0.5)
    smiles = _pose(looks, smile=1.0, frown=0.0, tilt=0.18)
    return _keys([(0.0, falling, None), (ARRIVAL - 0.62, falling, "line"), (ARRIVAL - 0.10, near, "line"),
                  (ARRIVAL, land, "line"), (ARRIVAL + 0.35, still, "out"), (ARRIVAL + 0.70, still, "line"),
                  (ARRIVAL + 1.0, looks, "smooth"), (ARRIVAL + 1.35, smiles, "smooth"),
                  (ARRIVAL + ARRIVAL_END, _rest(), "smooth")])


def _roar():
    """She laughs into her flowers, politely; and strikes the ground with the axe."""
    laughs = _pose(None, bend=-0.10, nod=-0.10, tilt=-0.12, flowers_at=(-0.62, 1.05, 4.95), flowers_dir=(0.18, 0.05, 1.0))
    raised = _pose(None, bend=-0.16, nod=-0.05, turn=-0.15, smile=0.0, frown=1.0, tilt=0.0, axe_at=(1.80, 0.75, 5.60),
                   axe_dir=(0.10, 0.05, -1.0), elbow_r=0.6, flare=0.15, **AWAY)
    struck = _pose(raised, bend=0.20, nod=-0.10, axe_at=(1.80, 0.95, 3.70), offset=(0.0, 0.05, -0.30), flare=0.75, hem=0.6)
    clip = _keys([(0.0, _rest(), None), (0.35, laughs, "smooth"), (1.05, laughs, "line"), (1.40, raised, "smooth"),
                  (1.58, struck, "snap"), (1.90, _pose(struck, flare=0.05, hem=0.0), "out"), (ROAR, _rest(), "smooth")])

    def shaking(t):
        pose = clip(t)
        if 0.25 < t < 1.15:
            ha = math.sin(t * 27.0) * min((t - 0.25) / 0.2, (1.15 - t) / 0.2, 1.0)
            pose["bend"] += 0.045 * ha
            pose["nod"] += 0.05 * ha
            pose["offset"] = pose["offset"] + Vector((0.0, 0.0, 0.035 * ha))
        return pose

    return shaking


def _stagger():
    back = _pose(None, offset=(0.05, -0.38, -0.22), pitch=-0.16, bend=-0.20, turn=-0.28, nod=-0.22, look=-0.25, smile=0.0,
                 frown=0.7, blink=0.8, foot_l=(-0.1, -0.75, 0.0), foot_r=(0.12, 0.30, 0.0), axe_at=(1.75, 0.45, 3.85),
                 flowers_at=(-1.45, 0.95, 5.0), sway=(0.0, 0.22, 0.0), keys=(1.0, 4.0, 0.0))
    return _keys([(0.0, _rest(), None), (0.18, back, "out"), (0.45, _pose(back, blink=0.0, sway=(0.0, -0.08, 0.0)), "smooth"),
                  (STAGGER, _rest(), "smooth")])


def _death():
    """The axe goes out of her hand. She kneels, holds the flowers to her, and is tired, that is all."""
    struck = _pose(None, offset=(0.0, -0.35, -0.25), pitch=-0.15, bend=-0.22, nod=-0.25, smile=0.0, frown=0.3,
                   foot_l=(-0.1, -0.7, 0.0), foot_r=(0.12, 0.3, 0.0), axe_at=(2.0, 0.8, 3.75), sway=(0.0, 0.2, 0.0))
    slack = _pose(struck, offset=(0.05, -0.15, -0.45), pitch=0.0, bend=0.22, nod=0.30, look=-0.3, frown=0.0, open_r=1.0,
                  axe_at=(2.15, 0.85, 3.30), axe_dir=(0.50, 0.30, -0.80), let_go=(-0.10, -0.15, 0.35), blink=0.4)
    down = dict(axe_at=(3.55, 1.45, 0.30), axe_dir=(0.55, 0.83, -0.02), axe_edge=(-0.83, 0.55, 0.0))
    knees = dict(foot_r=(0.10, -1.55, 0.10), foot_l=(-0.10, -1.55, 0.10), toe_r=1.0, toe_l=1.0)
    falls = _pose(slack, offset=(0.0, 0.05, -1.0), let_go=(-1.65, -0.75, 2.85), foot_r=(0.1, -0.8, 0.1), foot_l=(-0.1, -0.8, 0.1),
                  toe_r=0.7, toe_l=0.7, flare=0.12, elbow_r=0.2, **down)
    kneels = _pose(None, offset=(0.0, 0.25, -1.85), bend=0.18, nod=0.28, open_r=1.0, let_go=(-1.85, -0.90, 2.05), elbow_r=0.2,
                   flare=0.42, hem=0.55, smile=0.0, blink=0.35, flowers_at=(-0.75, 1.15, 2.85), flowers_dir=(0.1, 0.1, 1.0),
                   **down, **knees)
    looks = _pose(kneels, nod=0.45, look=0.28, tilt=-0.08, smile=0.55, blink=0.45, flowers_at=(-0.55, 1.12, 2.95),
                  let_go=(-2.65, -0.45, 2.15))
    bows = _pose(looks, offset=(0.0, 0.20, -1.95), bend=0.46, nod=0.62, smile=0.55, blink=1.0, flowers_at=(-0.45, 1.35, 2.35))
    return _keys([(0.0, _rest(), None), (0.35, struck, "out"), (1.0, slack, "smooth"), (1.55, falls, "in"),
                  (2.1, kneels, "smooth"), (3.3, looks, "smooth"), (4.5, bows, "smooth"), (DEATH_TIME, bows, "line")])


def _clips():
    """(name, seconds, pose(t), loop, speed, fps, strike time or None)"""
    pace = round(WALK_STRIDE * k.SCALE / (WALK_DUTY * WALK_TIME), 3)
    grim = _grim()
    return [
        ("idle", IDLE_TIME, _idle, True, 0.0, 12, None),
        ("idle@2", IDLE_TIME, _idle_grim, True, 0.0, 8, None),
        ("walk", WALK_TIME, _walking(_rest(), True), True, pace, 24, None),
        ("walk@2", WALK_TIME, _walking(grim, False), True, pace, 24, None),
        ("arrival", ARRIVAL + ARRIVAL_END, _arrival(), False, 0.0, 24, ARRIVAL),
        ("lunge", LUNGE + LUNGE_END, _lunge(), False, 0.0, 30, LUNGE),
        ("sweep", SWEEP + SWEEP_END, _sweep(), False, 0.0, 30, SWEEP),
        ("collect", COLLECT + COLLECT_END, _collect(), False, 0.0, 24, COLLECT),
        ("graph", GRAPH + GRAPH_END, _graph(), False, 0.0, 30, GRAPH),
        ("graph_back", GRAPH_BACK + GRAPH_BACK_END, _graph_back(), False, 0.0, 30, GRAPH_BACK),
        ("coins", COINS, _coins(), False, 0.0, 30, COINS),
        ("coins_loop", COINS_LOOP, _coins_loop(), True, 0.0, 20, None),
        ("coins_end", COINS_END, _coins_end(), False, 0.0, 15, None),
        ("audit", AUDIT, _audit(), False, 0.0, 24, AUDIT),
        ("audit_loop", AUDIT_LOOP, _audit_loop, True, 0.0, 24, None),
        ("audit_end", AUDIT_END, _audit_end(), False, 0.0, 15, None),
        ("roar", ROAR, _roar(), False, 0.0, 30, None),
        ("stagger", STAGGER, _stagger(), False, 0.0, 20, None),
        ("death", DEATH_TIME, _death(), False, 0.0, 20, None),
    ]


def rigged(obj):
    """The armature, weighted by the bones pawnbroker.py stored on every vertex; the mesh grown to her size in the game."""
    first, second, share = (obj.data.attributes[name].data for name in (k.BONE_LAYER, k.SECOND_LAYER, k.SHARE_LAYER))
    weights = []
    for i in range(len(obj.data.vertices)):
        a, b, part = k.BONES[first[i].value - 1], k.BONES[second[i].value - 1], share[i].value
        weights.append({a: 1.0 - part, b: part} if a != b else a)
    obj.data.transform(Matrix.Scale(k.SCALE, 4))
    return vat.rig(obj, weights)


def animate(obj, out_dir):
    armature = rigged(obj)
    held = set(b.name for b in armature.data.bones)

    def clip(name, pose):
        def at(t):
            OVERREACH[0] = 0.0
            _apply(armature, pose(t))
            if OVERREACH[0] > 0.03:
                print("[pawnbroker] %s at %.2f s: a limb is %.2f m short" % (name, t, OVERREACH[0]))
        return at

    missing = [b for b in k.BONES if b not in held]
    if missing:
        raise ValueError("no vertex follows " + ", ".join(missing))
    clips, sockets = [], []
    for name, seconds, pose, loop, speed, fps, strike in _clips():
        clips.append(vat.Clip(name, seconds, clip(name, pose), loop=loop, speed=speed, fps=fps))
        if strike is not None:
            sockets.append(vat.Socket(name, name, strike, lambda: Vector((0.0, 3.0, 2.0))))
    vat.bake_bones(obj, armature, clips, out_dir, sockets=sockets, ink=_ink(obj))
    _alias(os.path.join(out_dir, obj.name + ".anim.json"), "attack", "lunge")


FACE = ("head", "lip", "corner_r", "corner_l", "brow_r", "brow_l", "lid_r", "lid_l")


def _ink(obj):
    """How much of the outline each vertex has: from afar the whole line would fill her eyes, her mouth and the bouquet with
    black. The back of the head keeps it, so that her figure stays drawn."""
    of = {g.index: g.name for g in obj.vertex_groups}
    out = []
    for v in obj.data.vertices:
        held = {of[g.group] for g in v.groups if g.weight > 0.0}
        if held & {"flowers"}:
            out.append(0.3)
        elif held & set(FACE) and v.co.z > 6.2:
            out.append(1.0 - 0.95 * min(max((v.co.y - 0.02) / 0.3, 0.0), 1.0))
        else:
            out.append(1.0)
    return out


def _alias(path, name, of):
    """The clip `name` is the clip `of`, strike and all, without baking its frames twice."""
    with open(path) as fh:
        meta = json.load(fh)
    meta["clips"][name] = meta["clips"][of]
    meta["sockets"][name] = dict(meta["sockets"][of], clip=name)
    with open(path, "w") as fh:
        json.dump(meta, fh, indent="\t")
        fh.write("\n")
