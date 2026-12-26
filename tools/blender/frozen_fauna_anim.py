"""Animations of the Frozen Reach's fauna (frozen_fauna.py), baked by vat.py. frozen_hammer_anim.py and
frozen_blades_anim.py call these.

Every part moves as a rigid piece about its joint. Legs and arms are solved from where the foot and the hand should be,
so that feet stay where they stand. Blender space: front +Y, up +Z. A positive turn about X lifts what points forwards.

`appear` is how each one comes into the world; it ends in the first pose of `idle`.
"""

import math

from mathutils import Euler, Matrix, Vector

import army
import vat
from army_anim import IDLE_FPS, _weights

SIDES = (("l", -1.0), ("r", 1.0))


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


EASE = {"smooth": smooth, "in": lambda x: x * x * x, "out": lambda x: 1 - (1 - x) * (1 - x), "line": lambda x: x}


def mix(a, b, t):
    return {n: a[n] + (b[n] - a[n]) * t for n in a}


def keys(t, frames):
    """frames = [(time, pose, easing of the way there)]: the pose between them."""
    for (t0, a, _), (t1, b, ease) in zip(frames, frames[1:]):
        if t <= t1:
            return mix(a, b, EASE[ease](max(0.0, (t - t0) / max(t1 - t0, 1e-6))))
    return frames[-1][1]


def turn(pivot, x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(Vector(pivot)) @ Euler((x, y, z)).to_matrix().to_4x4() @ Matrix.Translation(-Vector(pivot))


def place(at, rotation, rest):
    """Moves a part from `rest` to `at`, turned by `rotation` (3x3) about that point."""
    return Matrix.Translation(at) @ rotation.to_4x4() @ Matrix.Translation(-Vector(rest))


def basis(axis, hint):
    z = axis.normalized()
    x = (hint - z * hint.dot(z)).normalized()
    return Matrix((x, z.cross(x), z)).transposed()


def perp(v, axis):
    a = axis.normalized()
    return (v - a * v.dot(a)).normalized()


def solve(root, rest, target, body_turn):
    """Two-segment IK from `root` (posed) to `target`, the joint bending as at rest, turned by `body_turn`. rest: the
    three joints. Returns (upper matrix, lower matrix, end point)."""
    r0, r1, r2 = rest
    a, b = (r1 - r0).length, (r2 - r1).length
    d = target - root
    length = max(min(d.length, a + b - 0.004), abs(a - b) + 0.02)
    along = d.normalized()
    rest_pole = perp(r1 - r0, r2 - r0)
    pole = perp(body_turn @ rest_pole, along)
    x = (a * a - b * b + length * length) / (2 * length)
    joint = root + along * x + pole * math.sqrt(max(a * a - x * x, 0.0))
    end = root + along * length
    bend, rest_bend = along.cross(pole), (r2 - r0).normalized().cross(rest_pole)
    upper = basis(joint - root, bend.cross(joint - root)) @ basis(r1 - r0, rest_bend.cross(r1 - r0)).transposed()
    lower = basis(end - joint, bend.cross(end - joint)) @ basis(r2 - r1, rest_bend.cross(r2 - r1)).transposed()
    return place(root, upper, r0), place(joint, lower, r1), end


class Rig:
    """The model's armature, posed by bone names; `root` moves the whole body (appear and death)."""

    def __init__(self, obj):
        self.joints = army.RIGS[obj.name]["joints"]
        self.bones = set(army.RIGS[obj.name]["bones"])
        self.armature = vat.rig(obj, _weights(obj, obj.name))
        self.root = Matrix.Identity(4)

    def put(self, bone, matrix):
        if bone in self.bones:
            vat.set_bone(self.armature, bone, self.root @ matrix)

    def leg(self, side, hips, body_turn, offset, pitch):
        """Thigh and shin from the hips to the foot's place (its rest place plus `offset`); the foot stays flat but for
        `pitch` (+ toes up)."""
        hip, knee, ankle = (self.joints[n + "_" + side] for n in ("hip", "knee", "ankle"))
        upper, lower, end = solve(hips @ hip, (hip, knee, ankle), ankle + offset, body_turn)
        self.put("thigh_" + side, upper)
        self.put("shin_" + side, lower)
        self.put("foot_" + side, place(end, Euler((pitch, 0.0, 0.0)).to_matrix(), ankle))

    def arm(self, side, torso, hand, curl=0.0, roll=0.0):
        """Upper arm and forearm from the shoulder to `hand` (in the model's space). The forearm's matrix, its hand
        turned further by curl (about X) and roll (about Y), is returned for what the hand holds."""
        shoulder, elbow, wrist = (self.joints[n + "_" + side] for n in ("shoulder", "elbow", "wrist"))
        upper, lower, end = solve(torso @ shoulder, (shoulder, elbow, wrist), hand, torso.to_3x3())
        lower = turn(end, curl, roll, 0.0) @ lower
        self.put("arm_" + side, upper)
        self.put("fore_" + side, lower)
        return lower, end


def step(u, duty, stride, height):
    """A foot's (y, z) at phase u of its cycle: planted and drawn back for `duty` of it, then swung forward."""
    u %= 1.0
    if u < duty:
        return stride * (0.5 - u / duty), 0.0
    s = (u - duty) / (1.0 - duty)
    return stride * (smooth(s) - 0.5), height * math.sin(math.pi * s)


def bake(obj, rig, apply, idle, idle_time, move, move_time, speed, clips, sockets, fps=20.0):
    """idle and move as functions of time, `clips` = [(name, seconds, pose(t))] played once."""
    out = [vat.Clip("idle", idle_time, lambda t: apply(idle(t)), fps=IDLE_FPS),
           vat.Clip("move", move_time, lambda t: apply(move(t)), speed=round(speed, 3))]
    out += [vat.Clip(name, seconds, lambda t, p=pose: apply(p(t)), loop=False) for name, seconds, pose in clips]
    vat.bake_vat(obj, out, out_dir_of[obj.name], sockets=sockets, fps=fps, drop_bits=(2, 2))


out_dir_of = {}


# ---------------------------------------------------------------- the horned icebreaker

HAMMER_STRIKE = 0.62
HAMMER_SLAM = 1.1
HAMMER_SLAM_END = 0.75


def hammer(obj, out_dir):
    """Waddles with the sledge dragged behind. Near, it swings the sledge up and down on who is before it; from further
    off it heaves it overhead in both fists and drives it into the ground."""
    out_dir_of[obj.name] = out_dir
    rig = Rig(obj)
    j = rig.joints
    fist_r, sledge = j["wrist_r"], j["sledge"]
    way_rest = (sledge - fist_r).normalized()
    across_rest = way_rest.cross(Vector((0.0, 0.0, 1.0))).normalized()
    rest_frame = basis(way_rest, across_rest)

    def rest():
        return {"bob": 0.0, "lunge": 0.0, "lean": 0.0, "roll": 0.0, "twist": 0.0,
                "nod": 0.0, "tip": 0.0, "look": 0.0, "gape": 0.0,
                "hand_l": j["wrist_l"].copy(), "curl_l": 0.0,
                "hand_r": fist_r.copy(), "head": sledge.copy(), "across": across_rest.copy(),
                "foot_l": Vector(), "foot_r": Vector(), "pitch_l": 0.0, "pitch_r": 0.0,
                "rise": 0.0, "fall": 0.0}

    def p(base=None, **changes):
        out = dict(base or rest())
        for name, value in changes.items():
            out[name] = Vector(value) if isinstance(value, tuple) else value
        return out

    def apply(q):
        rig.root = Matrix.Translation((0.0, 0.0, q["rise"])) @ turn((0.0, -0.32, 0.0), q["fall"])
        move_ = Matrix.Translation((0.0, q["lunge"], q["bob"]))
        hips = move_ @ turn(j["hips"], q["lean"] * 0.3, q["roll"] * 0.5, q["twist"] * 0.4)
        torso = move_ @ turn(j["hips"], q["lean"], q["roll"], q["twist"])
        rig.put("torso", torso)
        head = torso @ turn(j["neck"], q["nod"], q["tip"], q["look"])
        rig.put("head", head)
        rig.put("jaw", head @ turn(j["jaw"], -q["gape"]))
        rig.arm("l", torso, q["hand_l"], curl=q["curl_l"])
        lower, hand = rig.arm("r", torso, q["hand_r"])
        rig.put("fore_r", lower)
        way = (q["head"] - hand).normalized()
        turned = basis(way, q["across"]) @ rest_frame.transposed()
        rig.put("hammer", place(hand, turned, fist_r))
        for side, _ in SIDES:
            rig.leg(side, hips, hips.to_3x3(), q["foot_" + side], q["pitch_" + side])

    def idle(t):
        w = math.tau * t / 3.2
        breath = (1.0 - math.cos(w)) / 2
        return p(bob=-0.025 * breath, lean=-0.025 * breath, tip=0.12 * math.sin(w), look=0.1 * math.sin(w),
                 nod=0.04 * math.sin(2 * w), gape=0.06 + 0.16 * breath,
                 hand_l=j["wrist_l"] + Vector((0.0, 0.0, -0.02 * breath)),
                 hand_r=fist_r + Vector((0.0, 0.0, -0.015 * breath)))

    stride, duty, period = 0.5, 0.56, 0.58

    def walk(t):
        u = (t / period) % 1.0
        swing = math.sin(math.tau * u)
        q = p(bob=-0.07 + 0.045 * abs(math.cos(math.tau * u)), lean=-0.12, roll=0.11 * math.cos(math.tau * u),
              twist=0.13 * swing, tip=-0.08 * math.cos(math.tau * u), nod=0.06 * math.sin(2 * math.tau * u),
              gape=0.2 + 0.08 * math.sin(2 * math.tau * u))
        for side, shift in (("l", 0.0), ("r", 0.5)):
            y, z = step(u + shift, duty, stride, 0.13)
            q["foot_" + side] = Vector((0.0, y, z))
            q["pitch_" + side] = 0.35 * z / 0.13
        q["hand_l"] = j["wrist_l"] + Vector((0.0, -0.22 * swing, 0.08 * abs(swing)))
        q["hand_r"] = fist_r + Vector((0.0, -0.1 + 0.03 * swing, -0.02))
        # the sledge drags after, hopping over the ice
        q["head"] = sledge + Vector((0.04, -0.14 + 0.05 * swing, 0.05 * max(0.0, math.sin(2 * math.tau * u))))
        return q

    start = idle(0.0)
    raise_ = p(start, lean=0.2, bob=0.03, twist=-0.35, nod=0.2, gape=0.55, hand_r=(0.52, -0.22, 1.42),
               head=(0.62, -0.88, 1.78), hand_l=(-0.7, 0.42, 0.72), foot_l=(0.0, 0.1, 0.0), lunge=-0.05)
    held = p(raise_, hand_r=(0.5, -0.26, 1.47), head=(0.58, -0.93, 1.72), gape=0.62, lean=0.24)
    over = p(held, hand_r=(0.45, 0.2, 1.45), head=(0.45, 0.2, 2.2), lean=0.0, lunge=0.05)
    smash = p(start, lean=-0.4, bob=-0.13, lunge=0.2, twist=0.2, nod=-0.14, gape=0.35, hand_r=(0.32, 0.55, 0.55),
              head=(0.18, 1.3, 0.16), across=(1.0, 0.1, 0.0), hand_l=(-0.75, 0.0, 0.62), foot_l=(0.0, 0.16, 0.0))
    # The way back: out to its side, so that the sledge is not dragged through the ground under the hand.
    out_to_side = p(start, hand_r=(0.68, 0.14, 0.76), head=(1.3, 0.12, 0.66), lean=-0.12)
    swing_keys = [(0.0, start, "smooth"), (0.3, raise_, "smooth"), (0.46, held, "smooth"), (0.53, over, "in"),
                  (HAMMER_STRIKE, smash, "line"), (0.8, p(smash, bob=-0.1, lean=-0.34), "out"),
                  (1.08, out_to_side, "smooth"), (1.35, start, "smooth")]

    # Overhead in both fists, the belly thrust out; then everything into the ground.
    both_up = p(start, lean=0.34, bob=0.05, nod=0.28, gape=0.7, hand_r=(0.18, 0.02, 1.64), head=(0.12, -0.56, 2.08),
                across=(1.0, 0.0, 0.0), hand_l=(-0.16, -0.04, 1.62), curl_l=0.4, lunge=-0.08,
                foot_l=(0.0, 0.08, 0.0), foot_r=(0.0, -0.08, 0.0))
    top = p(both_up, hand_r=(0.18, -0.1, 1.68), head=(0.12, -0.74, 1.98), hand_l=(-0.16, -0.12, 1.66), lean=0.4,
            gape=0.75, bob=0.08)
    ground = p(start, lean=-0.62, bob=-0.19, lunge=0.22, nod=0.1, gape=0.5, hand_r=(0.14, 0.72, 0.42),
               head=(0.0, 1.42, 0.14), across=(1.0, 0.0, 0.0), hand_l=(-0.14, 0.68, 0.46),
               foot_l=(-0.05, 0.14, 0.0), foot_r=(0.05, -0.06, 0.0))
    slam_keys = [(0.0, start, "smooth"), (0.5, both_up, "smooth"), (0.86, top, "smooth"),
                 (0.98, p(top, hand_r=(0.18, 0.4, 1.56), head=(0.08, 0.55, 2.2), hand_l=(-0.12, 0.4, 1.56), lean=0.0),
                  "in"),
                 (HAMMER_SLAM, ground, "line"), (HAMMER_SLAM + 0.2, p(ground, bob=-0.16, lean=-0.56), "out"),
                 (HAMMER_SLAM + 0.48, out_to_side, "smooth"), (HAMMER_SLAM + HAMMER_SLAM_END, start, "smooth")]

    # Out of the ice sledge first, a heave, and a shake of the head.
    under = p(start, rise=-2.3, hand_r=(0.45, 0.05, 1.6), head=(0.55, -0.2, 2.28), nod=0.4, gape=0.6,
              hand_l=(-0.42, 0.3, 1.35))
    appear_keys = [(0.0, under, "smooth"), (0.3, p(under, rise=-1.2), "out"),
                   (0.52, p(start, rise=-0.28, lean=-0.3, bob=-0.14, nod=-0.3, hand_r=(0.6, 0.2, 0.9),
                                head=(0.75, -0.1, 1.55), hand_l=(-0.7, 0.45, 0.55), gape=0.1), "smooth"),
                   (0.68, p(start, tip=0.4, look=0.3, gape=0.6, roll=0.08, bob=0.02), "smooth"),
                   (0.82, p(start, tip=-0.34, look=-0.25, gape=0.4, roll=-0.07), "smooth"),
                   (1.05, start, "smooth")]

    # Topples over backwards, the sledge flung from its hand.
    reel = p(start, lean=0.25, nod=0.35, gape=0.75, hand_l=(-0.85, 0.2, 1.05), hand_r=(0.75, 0.05, 0.95),
             head=(1.15, -0.35, 1.0))
    lie = p(reel, fall=1.5, rise=0.21, gape=0.45, nod=-0.1, tip=0.25, hand_r=(0.85, -0.1, 0.8),
            head=(1.5, -0.1, 0.32), foot_l=(0.0, 0.1, 0.16), foot_r=(0.0, 0.0, 0.05))
    death_keys = [(0.0, start, "smooth"), (0.2, reel, "out"), (0.62, lie, "in"),
                  (0.74, p(lie, fall=1.4, rise=0.29), "out"), (0.9, lie, "in")]

    socket = lambda point: (lambda: point)
    bake(obj, rig, apply, idle, 3.2, walk, period, stride / (duty * period),
         [("attack", 1.35, lambda t: keys(t, swing_keys)),
          ("slam", HAMMER_SLAM + HAMMER_SLAM_END, lambda t: keys(t, slam_keys)),
          ("appear", 1.05, lambda t: keys(t, appear_keys)),
          ("death", 0.9, lambda t: keys(t, death_keys))],
         [vat.Socket("strike", "attack", HAMMER_STRIKE, socket(Vector((0.18, 1.3, 0.3)))),
          vat.Socket("slam", "slam", HAMMER_SLAM, socket(Vector((0.0, 1.42, 0.2))))])


# ---------------------------------------------------------------- the gaunt rimeling

BLADES_STRIKE = 0.42


def blades(obj, out_dir):
    """Stands dead still; goes in a low rush with the blades swept back; ends it by shutting them across."""
    out_dir_of[obj.name] = out_dir
    rig = Rig(obj)
    j = rig.joints

    def rest():
        q = {"bob": 0.0, "lunge": 0.0, "lean": 0.0, "roll": 0.0, "twist": 0.0, "hunch": 0.0,
             "nod": 0.0, "tip": 0.0, "look": 0.0, "rise": 0.0, "fall": 0.0}
        for side, _ in SIDES:
            q["hand_" + side] = j["wrist_" + side].copy()
            q["foot_" + side] = Vector()
            q["pitch_" + side] = 0.0
            # The blade about its hand: x tips it (+ back), y rolls it (+ towards the middle for the left), z turns it.
            q["blade_" + side] = Vector()
        return q

    def p(base=None, **changes):
        out = dict(base or rest())
        for name, value in changes.items():
            out[name] = Vector(value) if isinstance(value, tuple) else value
        return out

    def both(q, hand, blade, foot=None):
        """The same for the two sides, mirrored: hand and blade are those of the right one."""
        out = dict(q)
        for side, s in SIDES:
            out["hand_" + side] = Vector((s * hand[0], hand[1], hand[2]))
            out["blade_" + side] = Vector((blade[0], s * blade[1], s * blade[2]))
            if foot is not None:
                out["foot_" + side] = Vector((s * foot[0], foot[1], foot[2]))
        return out

    def apply(q):
        rig.root = Matrix.Translation((0.0, 0.0, q["rise"])) @ turn((0.0, 0.5, 0.0), -q["fall"])
        move_ = Matrix.Translation((0.0, q["lunge"], q["bob"]))
        hips = move_ @ turn(j["hips"], q["lean"] * 0.4, q["roll"] * 0.5, q["twist"] * 0.5)
        torso = hips @ turn(j["chest"], q["lean"] * 0.6 + q["hunch"], q["roll"] * 0.5, q["twist"] * 0.5)
        rig.put("torso", hips)
        rig.put("chest", torso)
        rig.put("head", torso @ turn(j["neck"], q["nod"], q["tip"], q["look"]))
        for side, _ in SIDES:
            lower, hand = rig.arm(side, torso, q["hand_" + side])
            wrist = j["wrist_" + side]
            rig.put("blade_" + side, place(hand, Euler(q["blade_" + side]).to_matrix(), wrist))
            rig.leg(side, hips, hips.to_3x3(), q["foot_" + side], q["pitch_" + side])

    start = p()

    def idle(t):
        # Stillness is its sign: one small tick of the head in all that time, and no breath.
        u = t / 3.6
        tick = max(0.0, 1.0 - abs(u - 0.62) / 0.035) if 0.585 < u < 0.655 else 0.0
        held = 1.0 if 0.655 <= u < 0.93 else max(0.0, 1.0 - (u - 0.93) / 0.03) if u >= 0.93 else 0.0
        a = max(tick if u < 0.655 else 0.0, held)
        return p(tip=0.22 * a, look=0.12 * a, bob=0.004 * math.sin(math.tau * u))

    stride, duty, period = 1.15, 0.36, 0.46

    def run(t):
        u = (t / period) % 1.0
        swing = math.sin(math.tau * u)
        q = p(bob=-0.2 + 0.09 * abs(math.sin(math.tau * u + 0.5)), lean=-0.42, hunch=-0.05,
              twist=0.1 * swing, nod=0.4, lunge=0.18)
        for side, shift in (("l", 0.0), ("r", 0.5)):
            s = -1.0 if side == "l" else 1.0
            y, z = step(u + shift, duty, stride, 0.34)
            q["foot_" + side] = Vector((-s * 0.24, y + 0.05, z))
            q["pitch_" + side] = -0.6 * max(0.0, z) / 0.34 + 0.15
            q["hand_" + side] = Vector((s * 0.9, -0.14 - s * 0.07 * swing, 1.02 + 0.03 * swing * s))
            q["blade_" + side] = Vector((1.18 + 0.07 * swing * s, 0.0, s * 0.12))
        return q

    wide = both(p(lean=0.14, bob=0.02, nod=-0.1, lunge=-0.12), (1.22, 0.02, 1.7), (0.2, 0.42, 0.0))
    set_ = both(p(wide, lean=0.2), (1.26, -0.04, 1.76), (0.28, 0.5, 0.0))
    # Both blades come down and in, one across the other before its face.
    cross = p(lean=-0.34, bob=-0.14, lunge=0.3, nod=0.18)
    cross = both(cross, (0.3, 0.86, 1.14), (-0.95, -0.62, 0.0))
    cross["hand_l"] = Vector((-0.24, 0.9, 1.2))
    cross["hand_r"] = Vector((0.28, 0.78, 1.04))
    cross["foot_l"] = Vector((0.1, 0.38, 0.0))
    cut = [(0.0, start, "smooth"), (0.22, wide, "out"), (0.32, set_, "smooth"), (BLADES_STRIKE, cross, "in"),
           (0.78, p(cross, lean=-0.3), "out"), (1.2, start, "smooth")]

    # Under the ice as it stood, folded; it comes up, stiff, and breaks into its stance.
    folded = both(p(rise=-2.55, lean=-0.6, nod=-0.6, bob=-0.35), (0.3, 0.55, 0.95), (-0.1, -0.5, 0.0))
    up = both(p(rise=-0.5, lean=-0.55, nod=-0.6, bob=-0.3), (0.32, 0.55, 0.95), (-0.1, -0.48, 0.0))
    stuck = both(p(rise=-0.1, lean=-0.5, nod=-0.55, bob=-0.28), (0.34, 0.55, 0.96), (-0.1, -0.46, 0.0))
    snap = both(p(lean=0.16, nod=0.2, bob=0.06), (1.12, 0.14, 1.34), (0.1, 0.3, 0.0))
    appear_keys = [(0.0, folded, "smooth"), (0.34, up, "out"), (0.56, stuck, "smooth"), (0.66, snap, "out"),
                   (0.76, p(snap, tip=0.3, lean=0.08), "smooth"), (1.0, start, "smooth")]

    sag = both(p(lean=-0.25, bob=-0.25, nod=-0.5, tip=0.3), (0.95, 0.36, 0.8), (-0.3, 0.3, 0.0))
    down = both(p(sag, fall=1.15, rise=-0.04, bob=-0.5, lean=-0.3, nod=-0.3), (1.05, 0.6, 0.85), (-0.7, 0.9, 0.0),
                foot=(0.08, -0.3, 0.0))
    death_keys = [(0.0, start, "smooth"), (0.3, sag, "out"), (0.85, down, "in"), (1.0, p(down, fall=1.1), "out"),
                  (1.1, down, "in")]

    bake(obj, rig, apply, idle, 3.6, run, period, stride / (duty * period),
         [("attack", 1.2, lambda t: keys(t, cut)), ("appear", 1.0, lambda t: keys(t, appear_keys)),
          ("death", 1.1, lambda t: keys(t, death_keys))],
         [vat.Socket("strike", "attack", BLADES_STRIKE, lambda: Vector((0.0, 1.3, 1.2)))], fps=24.0)
