"""Animations of the sunken log turtle (mire_fauna.turtle), baked by vat.py.

Unhurt it lies sunk to its shell, a tussock with dead wood in it (idle); once it has been hit it stands (idle@2,
EnemyDef.bearings). It walks on its feet and its claws, a foot and the other side's hand together. It swipes with one
claw; struck hard it draws in and then throws itself down on both (`slam`).

Blender space: front +Y, up +Z. A positive turn about X lifts what points forwards.
"""

import math

from mathutils import Matrix, Vector

import vat
from army_anim import _keys
from mire_rig import Rig, move, turn

# How far it lies sunk while it waits, metres of the model: the shell and its dead wood stay above the water.
SUNK = 1.16
MOVE_TIME = 0.95
STRIDE = 0.92  # metres a planted hand or foot travels back under the body
DUTY = 0.6  # share of the cycle it is planted
SIDES = (("l", -1.0), ("r", 1.0))


def animate(obj, out_dir):
    rig = Rig(obj)
    j = rig.joints

    def apply(p):
        rig.root = move(z=-p.get("sink", 0.0)) @ turn(Vector(), 0.0, 0.0, p.get("spin", 0.0))
        torso = move(p.get("sway", 0.0), p.get("lunge", 0.0), p.get("bob", 0.0)) @ turn(
            j["core"], p.get("pitch", 0.0), p.get("roll", 0.0), p.get("yaw", 0.0))
        rig.put("torso", torso)
        rig.put("belly", torso @ move(0.0, -0.5 * p.get("under", 0.0), -0.28 * p.get("under", 0.0)))
        # the head comes back into the shell as it draws in
        pull = p.get("pull", 0.0)
        under = p.get("under", 0.0)  # ... and right down under it, asleep
        neck = torso @ move(0.0, -0.52 * pull - 0.2 * under, -0.2 * pull - 0.62 * under) @ turn(
            j["neck"], p.get("neck", 0.0), 0.0, p.get("look", 0.0) * 0.5)
        rig.put("neck", neck)
        rig.put("head", neck @ turn(j["head"], p.get("nod", 0.0), p.get("tilt", 0.0), p.get("look", 0.0) * 0.6))
        for side, s in SIDES:
            foot = j["ankle_" + side] + Vector((s * p.get("fx_" + side, 0.0), p.get("fy_" + side, 0.0),
                                                p.get("fz_" + side, 0.0)))
            rig.limb(("thigh_" + side, "shin_" + side, "foot_" + side), ("hip_" + side, "knee_" + side, "ankle_" + side),
                     torso, foot, Vector((s * 0.4, 1.0, 0.2)), turn(Vector(), p.get("toe_" + side, 0.0)))
            hand = j["wrist_" + side] + Vector((s * p.get("hx_" + side, 0.0), p.get("hy_" + side, 0.0),
                                                p.get("hz_" + side, 0.0)))
            rig.limb(("arm_" + side, "fore_" + side, "hand_" + side),
                     ("shoulder_" + side, "elbow_" + side, "wrist_" + side),
                     torso @ move(-s * 0.3 * under, -0.25 * under, -0.55 * under), hand,
                     Vector((s * 1.0, p.get("elbow_y", -0.55), p.get("elbow_z", 0.1))),
                     turn(Vector(), p.get("claw_" + side, 0.0), 0.0, -s * p.get("palm_" + side, 0.0)))

    def both(name, value):
        return {name + "_l": value, name + "_r": value}

    # ------------------------------------------------------------ the poses

    mound = dict({"sink": SUNK, "pull": 1.0, "under": 1.0, "pitch": -0.34, "nod": -0.3, "neck": -0.3},
                 **both("hx", -0.62), **both("hy", -0.55), **both("hz", 0.12))

    def lie(t):
        w = math.tau * t / 4.0
        out = dict(mound)
        out["bob"] = 0.02 * math.sin(w)
        out["roll"] = 0.012 * math.sin(w)
        return out

    def stand(t):
        w = math.tau * t / 3.0
        return dict({"bob": 0.025 * math.sin(w), "pitch": 0.025 * math.sin(w), "look": 0.28 * math.sin(w * 1.0 + 0.6),
                     "nod": 0.06 * math.sin(2 * w), "neck": 0.04 * math.sin(w + 1.0)}, **both("hy", 0.0))

    def step(u):
        """Where a planted limb is along the way at u of its cycle: back while it stands, up and on again."""
        u %= 1.0
        if u < DUTY:
            return STRIDE * (0.5 - u / DUTY), 0.0
        v = (u - DUTY) / (1.0 - DUTY)
        return STRIDE * (-0.5 + v * v * (3 - 2 * v)), math.sin(math.pi * v)

    def walk(t):
        u = t / MOVE_TIME
        w = math.tau * u
        out = {"bob": -0.14 + 0.045 * math.cos(2 * w), "pitch": -0.14 + 0.03 * math.sin(2 * w),
               "roll": 0.07 * math.sin(w), "yaw": 0.07 * math.cos(w), "sway": -0.06 * math.sin(w),
               "nod": 0.14 - 0.06 * math.sin(2 * w), "look": -0.06 * math.cos(w), "neck": 0.05 * math.sin(2 * w + 0.8)}
        # a foot and the other side's claw go together
        for name, side, shift, lift in (("f", "l", 0.0, 0.2), ("h", "r", 0.02, 0.3), ("f", "r", 0.5, 0.2),
                                        ("h", "l", 0.52, 0.3)):
            y, z = step(u + shift)
            out[name + "y_" + side] = y
            out[name + "z_" + side] = z * lift
        for side, _ in SIDES:
            out["claw_" + side] = -0.5 * out["hz_" + side] * 2.0
        return out

    swipe = [(0.0, {}),
             (0.34, {"yaw": 0.34, "roll": 0.14, "bob": 0.04, "lunge": -0.08, "hx_r": 0.18, "hy_r": -0.55, "hz_r": 1.25,
                     "claw_r": 0.8, "look": -0.2, "nod": 0.1, "elbow_z": 0.6}),
             (0.5, {"yaw": 0.4, "roll": 0.16, "bob": 0.05, "lunge": -0.1, "hx_r": 0.22, "hy_r": -0.6, "hz_r": 1.34,
                    "claw_r": 0.95, "look": -0.25, "elbow_z": 0.7}),
             (0.62, {"yaw": -0.34, "roll": -0.1, "pitch": -0.22, "bob": -0.14, "lunge": 0.22, "hx_r": -0.95,
                     "hy_r": 0.72, "hz_r": 0.34, "claw_r": -0.4, "look": 0.2, "nod": -0.15, "neck": -0.15}),
             (0.8, {"yaw": -0.42, "roll": -0.12, "pitch": -0.22, "bob": -0.14, "lunge": 0.2, "hx_r": -1.15, "hy_r": 0.4,
                    "hz_r": 0.1, "claw_r": -0.5, "look": 0.25}),
             (1.35, {})]

    drawn = dict({"pull": 1.0, "bob": -0.3, "pitch": -0.12, "neck": -0.2, "nod": -0.35}, **both("hx", -0.6),
                 **both("hy", 0.1), **both("hz", 0.72), **both("claw", 0.5))
    shiver = dict(drawn, bob=-0.34, roll=0.06)
    up = dict({"bob": 0.16, "pitch": 0.42, "lunge": -0.12, "neck": 0.2, "nod": 0.25, "elbow_z": 1.2, "pull": 0.1},
              **both("hx", -0.34), **both("hy", -0.1), **both("hz", 1.95), **both("claw", 1.2))
    down = dict({"bob": -0.5, "pitch": -0.55, "lunge": 0.34, "nod": 0.3, "neck": -0.1, "elbow_z": 0.7},
                **both("hx", -0.36), **both("hy", 0.82), **both("hz", -0.06), **both("claw", -0.25))
    slam = [(0.0, {}), (0.14, {"bob": 0.05, "pitch": 0.14, "nod": 0.2}), (0.38, drawn), (0.6, shiver), (0.78, drawn),
            (1.08, up), (1.22, down), (1.32, dict(down, bob=-0.46, pitch=-0.5)), (1.9, dict(down, bob=-0.52)),
            (2.6, {})]

    fall = [(0.0, {}),
            (0.24, {"bob": 0.06, "pitch": 0.34, "lunge": -0.18, "nod": 0.4, "hx_r": 0.3, "hz_r": 0.6, "hx_l": 0.25,
                    "hz_l": 0.45, "claw_l": 0.6, "claw_r": 0.8}),
            (0.55, {"bob": -0.2, "pitch": 0.1, "roll": 0.16, "lunge": -0.1, "nod": -0.1, "fy_l": -0.2}),
            (1.05, dict({"bob": -0.66, "pitch": -0.62, "roll": 0.1, "lunge": 0.3, "neck": -0.25, "nod": -0.1},
                        **both("hx", 0.24), **both("hy", 0.62), **both("hz", -0.02), **both("fx", 0.1))),
            (1.2, dict({"bob": -0.6, "pitch": -0.56, "roll": 0.1, "lunge": 0.3, "neck": -0.3, "nod": -0.3},
                       **both("hx", 0.26), **both("hy", 0.64), **both("fx", 0.1))),
            (1.6, dict({"bob": -0.68, "pitch": -0.64, "roll": 0.11, "lunge": 0.3, "neck": -0.42, "nod": -0.35,
                        "tilt": 0.3, "look": 0.3, "pull": 0.25},
                       **both("hx", 0.3), **both("hy", 0.64), **both("hz", -0.04), **both("fx", 0.12)))]

    # Out of the black water: first the dead wood, then the whole tussock, which shakes and settles.
    rise = [(0.0, dict(mound, sink=2.75, spin=0.5)), (0.34, dict(mound, sink=2.0, spin=0.28, roll=0.12)),
            (0.66, dict(mound, sink=0.86, spin=0.04, roll=-0.1, pitch=-0.05)),
            (0.86, dict(mound, sink=1.04, roll=0.05)), (1.1, lie(0.0))]

    front = lambda y, z: Vector((0.0, y, z))
    vat.bake_vat(obj, [
        vat.Clip("idle", 4.0, lambda t: apply(lie(t)), fps=6.0),
        vat.Clip("idle@2", 3.0, lambda t: apply(stand(t)), fps=10.0),
        vat.Clip("move", MOVE_TIME, lambda t: apply(walk(t)), speed=round(STRIDE / (DUTY * MOVE_TIME), 3)),
        vat.Clip("attack", swipe[-1][0], lambda t: apply(_keys(t, swipe)), loop=False),
        vat.Clip("slam", slam[-1][0], lambda t: apply(_keys(t, slam)), loop=False),
        vat.Clip("appear", rise[-1][0], lambda t: apply(_keys(t, rise)), loop=False),
        vat.Clip("death", fall[-1][0], lambda t: apply(_keys(t, fall)), loop=False),
    ], out_dir, sockets=[
        vat.Socket("strike", "attack", 0.62, lambda: front(1.3, 0.8)),
        vat.Socket("blow", "slam", 1.22, lambda: front(1.6, 0.3)),
    ], fps=16.0, drop_bits=(3, 3))
