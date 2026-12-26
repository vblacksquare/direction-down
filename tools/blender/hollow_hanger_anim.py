"""Animations of the hanger (hollow_fauna.hanger), baked by vat.py.

It is awake (idle, move, attack) or one more tooth of stone: folded on the ground (lurk) or hung head down from the vault
(hang), which is the same model turned over with its feet against the rock above. drop is how it comes down from there and
rouse how it wakes on the ground. The server holds it under the vault (mods/core/hollow_fauna.gd), so the clips only
turn it over and fold it.

Blender space: front +Y, up +Z. A positive turn about X lifts what points forwards.
"""

import math

from mathutils import Matrix, Vector

import army
import vat
from army_anim import _keys, _root, _turn, _weights

LEGS = 7
# The middle of the model's height: it turns over about this.
MIDDLE = 0.86
# How far the body comes down when it folds on the ground.
FOLDED = -0.36
# Which half of the legs a leg steps with.
PHASE = (0.0, 0.5, 0.0, 0.5, 0.0, 0.5, 0.25)


def _out(joints, n):
    hip = joints["hip_%d" % n]
    d = Vector((hip.x, hip.y, 0.0))
    return d.normalized()


def _bone(a, b, a2, b2):
    """The matrix that takes the piece from a to b to where it lies from a2 to b2."""
    turn = (b - a).rotation_difference(b2 - a2).to_matrix().to_4x4()
    return Matrix.Translation(a2) @ turn @ Matrix.Translation(-a)


def _reach(hip, foot, upper, lower, out):
    """The knee of a leg from hip to foot, bent up and outwards; the foot as far as the leg gets."""
    way = foot - hip
    far = max(0.05, min(way.length, (upper + lower) * 0.995))
    way = way.normalized() if way.length > 1e-6 else Vector((0.0, 0.0, -1.0))
    along = (upper * upper - lower * lower + far * far) / (2.0 * far)
    aside = math.sqrt(max(upper * upper - along * along, 0.0))
    pole = Vector((out.x * 0.55, out.y * 0.55, 1.0)).normalized()
    pole = pole - way * pole.dot(way)
    pole = pole.normalized() if pole.length > 1e-6 else out
    return hip + way * along + pole * aside, hip + way * far


def animate(obj, out_dir):
    joints = army.RIGS[obj.name]["joints"]
    armature = vat.rig(obj, _weights(obj, obj.name))
    bones = set(army.RIGS[obj.name]["bones"])
    core = joints["core"]

    def apply(p):
        root = _root(p)
        # turned over about its middle, round the Y axis: the face keeps looking forwards
        turned = p.get("turn", 0.0)
        centre = Vector((0.0, 0.0, MIDDLE))
        flip = _turn(centre, 0.0, math.pi * turned, 0.0)
        body = Matrix.Translation((p.get("sway", 0.0), p.get("lunge", 0.0), p.get("bob", 0.0))) \
            @ _turn(core, p.get("pitch", 0.0), p.get("roll", 0.0), p.get("twist", 0.0))
        whole = root @ flip
        if "body" in bones:
            vat.set_bone(armature, "body", whole @ body)
        for s in (0, 1, 2):
            name = "lid_%d" % s
            if name in bones:
                shut = p.get("blink", 0.0)
                eye = joints[name]
                size = 0.135 if s == 1 else 0.094
                vat.set_bone(armature, name, whole @ body @ Matrix.Translation((0.0, size * 0.5 * shut, -size * 1.2 * shut))
                             @ _turn(eye) @ _scaled(eye, 1.0, 1.0, 1.0 + 1.0 * shut))
        for n in range(LEGS):
            hip = joints["hip_%d" % n]
            knee = joints["knee_%d" % n]
            foot = joints["foot_%d" % n]
            out = _out(joints, n)
            upper, lower = (knee - hip).length, (foot - knee).length
            hip2 = body @ hip
            # standing: the foot is set down and the knee found for it
            step = Vector((p.get("fx_%d" % n, 0.0), p.get("fy_%d" % n, 0.0), p.get("fz_%d" % n, 0.0)))
            want = foot + out * p.get("spread", 0.0) + step
            knee2, foot2 = _reach(hip2, want, upper, lower, out)
            thigh, shin = (knee2 - hip2).normalized(), (foot2 - knee2).normalized()
            # folded against its sides, and clutching the rock above once turned over
            folded = p.get("fold", 0.0)
            if folded > 0.0:
                a = (out * 0.34 + Vector((0.0, 0.0, 0.94))).normalized()
                b = (out * -0.1 + Vector((0.0, 0.0, -1.0))).normalized()
                thigh, shin = thigh.lerp(a, folded).normalized(), shin.lerp(b, folded).normalized()
            gripped = p.get("grip", 0.0)
            if gripped > 0.0:
                a = (out * 0.82 + Vector((0.0, 0.0, 0.42 + 0.04 * math.sin(n * 2.6)))).normalized()
                b = (out * 0.12 + Vector((0.0, 0.0, -1.0))).normalized()
                thigh, shin = thigh.lerp(a, gripped).normalized(), shin.lerp(b, gripped).normalized()
            knee2 = hip2 + thigh * upper
            foot2 = knee2 + shin * lower
            if "thigh_%d" % n in bones:
                vat.set_bone(armature, "thigh_%d" % n, whole @ _bone(hip, knee, hip2, knee2))
            if "shin_%d" % n in bones:
                vat.set_bone(armature, "shin_%d" % n, whole @ _bone(knee, foot, knee2, foot2))

    def _scaled(pivot, x, y, z):
        return Matrix.Translation(pivot) @ Matrix.Diagonal((x, y, z, 1.0)) @ Matrix.Translation(-pivot)

    def blink(t, at, long=0.22):
        u = (t - at) / long
        return math.sin(math.pi * u) if 0.0 <= u <= 1.0 else 0.0

    def idle(t):
        w = math.tau * t / 2.4
        return {"bob": 0.022 * math.sin(w), "pitch": 0.025 * math.sin(w), "twist": 0.05 * math.sin(w * 2.0 + 1.0),
                "blink": blink(t, 1.55), "fy_0": 0.0, "fz_0": 0.09 * blink(t, 0.5, 0.5)}

    duty, stride = 0.6, 0.56
    cycle = 0.6

    def walk(t):
        u = (t / cycle) % 1.0
        out = {"bob": 0.03 * math.cos(math.tau * 2.0 * u), "roll": 0.035 * math.sin(math.tau * u),
               "pitch": -0.05, "sway": 0.02 * math.sin(math.tau * u)}
        for n in range(LEGS):
            v = (u + PHASE[n]) % 1.0
            if v < duty:   # on the ground, carried back under the body
                out["fy_%d" % n] = stride * (0.5 - v / duty)
                out["fz_%d" % n] = 0.0
            else:          # through the air, forwards
                s = (v - duty) / (1.0 - duty)
                out["fy_%d" % n] = stride * (-0.5 + s * s * (3.0 - 2.0 * s))
                out["fz_%d" % n] = 0.19 * math.sin(math.pi * s)
        return out

    # Rears up on its back legs, lifts the front one high and drives it down.
    strike = [(0.0, {}),
              (0.22, {"pitch": 0.28, "bob": 0.1, "lunge": -0.14, "fz_0": 0.62, "fy_0": -0.06, "fz_1": 0.3, "fz_6": 0.3}),
              (0.38, {"pitch": 0.34, "bob": 0.12, "lunge": -0.16, "fz_0": 0.72, "fy_0": -0.04, "fz_1": 0.36,
                      "fz_6": 0.36}),
              (0.5, {"pitch": -0.34, "bob": -0.1, "lunge": 0.26, "fy_0": 0.34, "fz_0": 0.02, "fy_1": 0.16,
                     "fy_6": 0.16}),
              (0.68, {"pitch": -0.24, "bob": -0.07, "lunge": 0.2, "fy_0": 0.3, "fy_1": 0.12, "fy_6": 0.12}),
              (1.0, {})]
    tooth = {"fold": 1.0, "bob": FOLDED}
    fold = [(0.0, {}), (0.18, {"bob": 0.08, "spread": 0.08}), (0.7, dict(tooth))]

    def lurk_loop(t):
        w = math.tau * t / 3.6
        return dict(tooth, blink=max(blink(t, 1.3, 0.3), blink(t, 2.9, 0.18)), pitch=0.012 * math.sin(w))

    # Shudders, swells up and throws its legs out all at once.
    rouse = [(0.0, dict(tooth)),
             (0.16, dict(tooth, roll=0.07)), (0.3, dict(tooth, roll=-0.08)), (0.44, dict(tooth, roll=0.1)),
             (0.58, dict(tooth, roll=-0.08, bob=FOLDED + 0.08)),
             (0.68, {"fold": 0.8, "bob": FOLDED - 0.04, "tall": -0.08, "wide": 0.07}),
             (0.8, {"bob": 0.2, "spread": 0.2, "rise": 0.14, "pitch": 0.16}),
             (0.92, {"bob": -0.14, "spread": 0.22, "pitch": -0.1, "wide": 0.08, "tall": -0.1}),
             (1.2, {"bob": 0.04, "spread": 0.06}),
             (1.8, {})]
    # Grows out of the floor as a tooth of stone, then unfolds.
    grow = [(0.0, dict(tooth, rise=-1.75, twist=0.7)), (0.35, dict(tooth, rise=-0.5, twist=0.25)),
            (0.52, dict(tooth, rise=0.0, tall=0.08, wide=-0.04)),
            (0.66, dict(tooth, tall=-0.06, wide=0.04, blink=1.0)),
            (0.88, {"bob": 0.14, "spread": 0.12}),
            (1.1, {})]
    hung = {"turn": 1.0, "grip": 1.0}
    # Gathers itself, springs for the vault and turns over on the way (the server lifts it meanwhile).
    leap = [(0.0, {}),
            (0.22, {"bob": -0.24, "spread": 0.14, "tall": -0.08, "wide": 0.06, "pitch": 0.08}),
            (0.34, {"bob": 0.16, "tall": 0.14, "wide": -0.08, "spread": -0.14}),
            (0.6, {"turn": 0.55, "fold": 0.8}),
            (0.78, {"turn": 1.0, "grip": 0.5, "fold": 0.5}),
            (0.9, dict(hung, tall=-0.07, wide=0.05))]

    def hang_loop(t):
        w = math.tau * t / 3.6
        return dict(hung, roll=0.03 * math.sin(w), pitch=0.022 * math.sin(2.0 * w + 0.6),
                    blink=max(blink(t, 1.1, 0.34), blink(t, 2.75, 0.2)))

    # Shivers where it hangs, lets go, turns over in the air and lands with every leg wide.
    fall = [(0.0, dict(hung)),
            (0.1, dict(hung, roll=0.08)), (0.2, dict(hung, roll=-0.09)), (0.3, dict(hung, roll=0.1)),
            (0.38, dict(hung, roll=-0.06, tall=0.08, wide=-0.05)),
            (0.56, {"turn": 0.6, "grip": 0.2, "fold": 0.6}),
            (0.78, {"turn": 0.0, "spread": 0.16, "pitch": -0.14, "tall": 0.1, "wide": -0.06}),
            (0.95, {"bob": -0.24, "spread": 0.26, "tall": -0.14, "wide": 0.12, "blink": 0.7}),
            (1.18, {"bob": 0.08, "spread": 0.1, "tall": 0.04}),
            (1.6, {})]
    socket = Vector((0.0, 0.9, 0.35))
    vat.bake_vat(obj, [
        vat.Clip("idle", 2.4, lambda t: apply(idle(t)), fps=12.0),
        vat.Clip("move", cycle, lambda t: apply(walk(t)), speed=stride / (duty * cycle), fps=20.0),
        vat.Clip("attack", 1.0, lambda t: apply(_keys(t, strike)), loop=False),
        vat.Clip("appear", 1.1, lambda t: apply(_keys(t, grow)), loop=False),
        vat.Clip("lurk", 0.7, lambda t: apply(_keys(t, fold)), loop=False),
        vat.Clip("lurk_loop", 3.6, lambda t: apply(lurk_loop(t)), fps=9.0),
        vat.Clip("rouse", 1.8, lambda t: apply(_keys(t, rouse)), loop=False),
        vat.Clip("hang", 0.9, lambda t: apply(_keys(t, leap)), loop=False),
        vat.Clip("hang_loop", 3.6, lambda t: apply(hang_loop(t)), fps=9.0),
        vat.Clip("drop", 1.6, lambda t: apply(_keys(t, fall)), loop=False),
    ], out_dir, sockets=[
        vat.Socket("strike", "attack", 0.5, lambda: socket),
        vat.Socket("lurk", "lurk", 0.7, lambda: socket),
        vat.Socket("rouse", "rouse", 0.8, lambda: socket),
        vat.Socket("hang", "hang", 0.9, lambda: socket),
        vat.Socket("drop", "drop", 0.95, lambda: socket),
    ], fps=18.0, drop_bits=(2, 3))
