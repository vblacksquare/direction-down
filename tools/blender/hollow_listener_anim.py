"""Animations of the blind listener (hollow_fauna.listener), baked by vat.py.

It goes on its long arms like a great ape, hands and feet set down where they are and never sliding, and everything it
does is told by its head: the horn swings to hear, the ears turn, the grin opens to cry. attack is one arm swept down,
maul both arms from overhead, cry the call that brings the others.

Blender space: front +Y, up +Z. A positive turn about X lifts what points forwards.
"""

import math

from mathutils import Matrix, Vector

import army
import vat
from army_anim import _keys, _root, _turn, _weights

SIDES = (("l", -1.0), ("r", 1.0))
# Where each hand and foot is in the walk cycle: diagonal pairs move together.
ARM_PHASE = {"l": 0.0, "r": 0.5}
LEG_PHASE = {"l": 0.52, "r": 0.02}


def _bone(a, b, a2, b2):
    """The matrix that takes the piece from a to b to where it lies from a2 to b2."""
    turn = (b - a).rotation_difference(b2 - a2).to_matrix().to_4x4()
    return Matrix.Translation(a2) @ turn @ Matrix.Translation(-a)


def _reach(root, end, upper, lower, pole):
    """The middle joint of a limb from root to end, bent towards pole; the end as far as the limb gets."""
    way = end - root
    far = max(0.05, min(way.length, (upper + lower) * 0.998))
    way = way.normalized() if way.length > 1e-6 else Vector((0.0, 0.0, -1.0))
    along = (upper * upper - lower * lower + far * far) / (2.0 * far)
    aside = math.sqrt(max(upper * upper - along * along, 0.0))
    bend = pole - way * pole.dot(way)
    bend = bend.normalized() if bend.length > 1e-6 else Vector((0.0, 1.0, 0.0))
    return root + way * along + bend * aside, root + way * far


def animate(obj, out_dir):
    joints = army.RIGS[obj.name]["joints"]
    armature = vat.rig(obj, _weights(obj, obj.name))
    bones = set(army.RIGS[obj.name]["bones"])
    core, neck, jaw = joints["core"], joints["neck"], joints["jaw"]

    def put(name, matrix):
        if name in bones:
            vat.set_bone(armature, name, matrix)

    def apply(p):
        root = _root(p)
        body = Matrix.Translation((p.get("sway", 0.0), p.get("lunge", 0.0), p.get("bob", 0.0))) \
            @ _turn(core, p.get("pitch", 0.0), p.get("roll", 0.0), p.get("twist", 0.0))
        head = body @ _turn(neck, p.get("nod", 0.0), p.get("tilt", 0.0), p.get("look", 0.0))
        put("body", root @ body)
        put("head", root @ head)
        put("jaw", root @ head @ _turn(jaw, -p.get("gape", 0.0), 0.0, 0.0))
        for side, s in SIDES:
            ear = joints["ear_" + side]
            put("ear_" + side, root @ head @ _turn(ear, p.get("prick", 0.0) * 0.5, s * p.get("ear_" + side, 0.0),
                                                   s * p.get("prick", 0.0)))
            for kind, upper_name, lower_name, start, mid, end, pole in (
                    ("h", "arm_", "fore_", "shoulder_", "elbow_", "hand_", Vector((s, -0.75, 0.2))),
                    ("f", "thigh_", "shin_", "hip_", "knee_", "foot_", Vector((s * 0.25, 1.0, 0.25)))):
                a, b, c = joints[start + side], joints[mid + side], joints[end + side]
                step = Vector((s * p.get(kind + "x_" + side, 0.0), p.get(kind + "y_" + side, 0.0),
                               p.get(kind + "z_" + side, 0.0)))
                a2 = body @ a
                b2, c2 = _reach(a2, c + step, (b - a).length, (c - b).length, pole)
                put(upper_name + side, root @ _bone(a, b, a2, b2))
                put(lower_name + side, root @ _bone(b, c, b2, c2))

    def bell(t, at, long):
        u = (t - at) / long
        return math.sin(math.pi * u) if 0.0 <= u <= 1.0 else 0.0

    # It stands and swings the horn about, stops dead on something, and listens.
    listen = [(0.0, {}), (0.5, {"look": 0.5, "tilt": 0.1}), (1.3, {"look": 0.52, "tilt": 0.14, "nod": -0.05}),
              (1.9, {"look": -0.42, "tilt": -0.08}), (2.7, {"look": -0.45, "tilt": -0.16, "nod": 0.06}),
              (3.2, {})]

    def idle(t):
        w = math.tau * t / 3.2
        out = dict(_keys(t, listen))
        out.update({"bob": 0.02 * math.sin(w * 2.0) - 0.02, "gape": 0.04 + 0.04 * math.sin(w * 2.0 + 0.8),
                    "ear_l": 0.3 * bell(t, 0.75, 0.25) + 0.3 * bell(t, 1.05, 0.2),
                    "ear_r": 0.34 * bell(t, 2.2, 0.25), "prick": 0.18 * bell(t, 1.9, 0.8)})
        return out

    hand_stride, hand_duty, foot_stride, cycle = 0.7, 0.62, 0.52, 0.66
    speed = hand_stride / (hand_duty * cycle)
    foot_duty = foot_stride / (speed * cycle)

    def step(u, stride, duty, lift):
        if u < duty:   # on the ground, carried back under the body
            return stride * (0.5 - u / duty), 0.0
        s = (u - duty) / (1.0 - duty)
        return stride * (-0.5 + s * s * (3.0 - 2.0 * s)), lift * math.sin(math.pi * s)

    def walk(t):
        u = (t / cycle) % 1.0
        w = math.tau * u
        out = {"bob": -0.13 + 0.045 * math.cos(w * 2.0 + 0.6), "pitch": -0.13 + 0.03 * math.sin(w * 2.0),
               "roll": 0.07 * math.sin(w), "twist": 0.08 * math.cos(w), "sway": -0.035 * math.sin(w),
               "nod": 0.1 - 0.05 * math.sin(w * 2.0 + 1.0), "look": -0.05 * math.cos(w), "gape": 0.1}
        for side, _s in SIDES:
            y, z = step((u + ARM_PHASE[side]) % 1.0, hand_stride, hand_duty, 0.3)
            out["hy_" + side], out["hz_" + side] = y + 0.06, z
            y, z = step((u + LEG_PHASE[side]) % 1.0, foot_stride, foot_duty, 0.17)
            out["fy_" + side], out["fz_" + side] = y, z
        return out

    # The right arm goes back and up, and is swept down across.
    swipe = [(0.0, {}),
             (0.22, {"twist": -0.3, "pitch": 0.16, "hz_r": 0.95, "hx_r": 0.3, "hy_r": -0.3, "nod": 0.12, "gape": 0.2,
                     "bob": 0.03, "prick": 0.2}),
             (0.4, {"twist": -0.38, "pitch": 0.2, "hz_r": 1.15, "hx_r": 0.34, "hy_r": -0.34, "nod": 0.16,
                    "gape": 0.3, "bob": 0.05, "prick": 0.2}),
             (0.55, {"twist": 0.34, "pitch": -0.28, "bob": -0.2, "lunge": 0.2, "hz_r": -0.02, "hx_r": -0.34,
                     "hy_r": 0.62, "nod": -0.14, "gape": 0.62}),
             (0.75, {"twist": 0.38, "pitch": -0.24, "bob": -0.18, "lunge": 0.18, "hz_r": -0.02, "hx_r": -0.42,
                     "hy_r": 0.56, "gape": 0.3}),
             (1.1, {})]
    # Rears up with both fists over its head and brings the whole of itself down.
    high = {"pitch": 0.36, "bob": 0.12, "lunge": -0.1, "nod": 0.14, "gape": 0.55, "hz_l": 1.95, "hz_r": 1.95,
            "hy_l": 0.42, "hy_r": 0.42, "hx_l": 0.32, "hx_r": 0.32, "prick": 0.3}
    low = {"pitch": -0.42, "bob": -0.34, "lunge": 0.22, "nod": -0.12, "gape": 0.2, "hz_l": -0.04, "hz_r": -0.04,
           "hy_l": 0.56, "hy_r": 0.56, "hx_l": -0.16, "hx_r": -0.16}
    maul = [(0.0, {}), (0.16, {"bob": -0.14, "pitch": -0.1}), (0.5, dict(high)),
            (0.68, dict(high, pitch=0.42, hz_l=2.02, hz_r=2.02, gape=0.7)), (0.85, dict(low)),
            (1.1, dict(low, bob=-0.3, gape=0.05)), (1.5, {})]
    # Gathers itself low, then throws its head back and cries with the whole grin.
    cry_low = {"bob": -0.2, "nod": -0.24, "pitch": -0.1, "gape": 0.0, "prick": -0.3}
    cry_high = {"bob": 0.05, "pitch": 0.28, "nod": 0.42, "gape": 0.95, "prick": 0.55, "hx_l": 0.2, "hx_r": 0.2,
                "hy_l": 0.12, "hy_r": 0.12}

    def cry(t):
        out = dict(_keys(t, [(0.0, {}), (0.3, dict(cry_low)), (0.52, dict(cry_high)), (1.2, dict(cry_high)),
                             (1.6, {})]))
        shake = bell(t, 0.55, 0.75)
        out["tilt"] = 0.09 * shake * math.sin(t * 38.0)
        out["gape"] = out.get("gape", 0.0) + 0.1 * shake * math.sin(t * 27.0)
        return out

    # Heaves itself up out of the floor, head down, then lifts it and listens.
    appear = [(0.0, {"rise": -3.2, "nod": -0.5, "pitch": -0.2, "hz_l": 1.3, "hz_r": 1.1, "spin": 0.4}),
              (0.3, {"rise": -2.0, "nod": -0.5, "pitch": -0.2, "hz_l": 1.9, "hz_r": 1.7, "spin": 0.25}),
              (0.55, {"rise": -0.9, "nod": -0.45, "pitch": -0.2, "hz_l": 0.6, "hz_r": 0.9}),
              (0.82, {"rise": 0.0, "bob": -0.3, "nod": -0.35, "pitch": -0.25, "wide": 0.07, "tall": -0.06}),
              (1.05, {"bob": 0.08, "nod": 0.22, "look": 0.34, "gape": 0.5, "prick": 0.4}),
              (1.22, {"bob": -0.02, "nod": 0.05, "look": -0.28, "gape": 0.15, "prick": 0.2}),
              (1.4, {})]

    vat.bake_vat(obj, [
        vat.Clip("idle", 3.2, lambda t: apply(idle(t)), fps=10.0),
        vat.Clip("move", cycle, lambda t: apply(walk(t)), speed=speed, fps=20.0),
        vat.Clip("attack", 1.1, lambda t: apply(_keys(t, swipe)), loop=False),
        vat.Clip("appear", 1.4, lambda t: apply(_keys(t, appear)), loop=False),
        vat.Clip("maul", 1.5, lambda t: apply(_keys(t, maul)), loop=False),
        vat.Clip("cry", 1.6, lambda t: apply(cry(t)), loop=False),
    ], out_dir, sockets=[
        vat.Socket("strike", "attack", 0.55, lambda: Vector((0.35, 1.05, 0.3))),
        vat.Socket("maul", "maul", 0.85, lambda: Vector((0.0, 1.1, 0.2))),
        vat.Socket("cry", "cry", 0.6, lambda: Vector((0.0, 0.7, 2.1))),
    ], fps=18.0, drop_bits=(2, 3))
