"""Animations of the sullen spearfisher (mire_fauna.fisher), baked by vat.py.

It walks on broad webbed feet with its spear upright, stabs with it, and throws it in a high arc (`throw`). The spear
is then gone from its hands: it comes after it hauling on the line (`throw_loop`) and drags it out of the bog
(`throw_end`). The line and the flying spear are drawn by the game (mods/core/mire_fauna.gd).

Blender space: front +Y, up +Z. A positive turn about X lifts what points forwards.
"""

import math

from mathutils import Euler, Matrix, Vector

import vat
from army_anim import _keys
from mire_rig import Rig, move, scale, turn

MOVE_TIME = 0.6
STRIDE = 0.7  # metres a planted foot travels back under the body
DUTY = 0.5
SIDES = (("l", -1.0), ("r", 1.0))
# The throw, in seconds: the spear leaves the hand, and the clip is as long as the attack's windup.
RELEASE = 0.5
LANDS = 1.25
# Where its hand takes hold of the spear standing in the bog, head down, metres of the model; how far it leans
# (mods/core/mire_harpoon.gd LEAN); and where the spear falls as the fisher dies.
STUCK = Vector((0.34, 0.95, 1.35))
STUCK_PITCH = -(math.pi - 0.6)
DROPPED = Vector((0.85, 0.7, 0.07))


def animate(obj, out_dir):
    rig = Rig(obj)
    j = rig.joints

    def apply(p):
        rig.root = move(z=-p.get("sink", 0.0)) @ turn(Vector((0.0, 0.3, 0.05)), p.get("topple", 0.0), p.get("tip", 0.0),
                                                      p.get("spin", 0.0))
        torso = move(p.get("sway", 0.0), p.get("lunge", 0.0), p.get("bob", 0.0)) @ turn(
            j["core"], p.get("pitch", 0.0), p.get("roll", 0.0), p.get("yaw", 0.0))
        breath = p.get("breath", 0.0)
        rig.put("torso", torso)
        rig.put("belly", torso @ scale(Vector((0.0, 0.05, 1.08)), 1.0 + breath, 1.0 + breath * 1.6, 1.0 + breath * 0.5))
        rig.put("rag", torso @ turn(j["rag"], p.get("rag", 0.0)))
        head = torso @ turn(j["head"], p.get("nod", 0.0), p.get("tilt", 0.0), p.get("look", 0.0))
        rig.put("head", head)
        rig.put("jaw", head @ turn(j["jaw"], -p.get("gape", 0.0)))
        rig.put("crest", head @ turn(j["crest"], 0.0, p.get("flick", 0.0)) @ scale(j["crest"], 1.0, 1.0,
                                                                              1.0 + p.get("bristle", 0.0)))
        tail = torso @ turn(j["tail_a"], p.get("tail_lift", 0.0), 0.0, p.get("tail", 0.0))
        rig.put("tail_a", tail)
        rig.put("tail_b", tail @ turn(j["tail_b"], p.get("tail_lift", 0.0) * 0.5, 0.0, p.get("tip_tail", 0.0)))
        for side, s in SIDES:
            foot = j["ankle_" + side] + Vector((s * p.get("fx_" + side, 0.0), p.get("fy_" + side, 0.0),
                                                p.get("fz_" + side, 0.0)))
            rig.limb(("thigh_" + side, "shin_" + side, "foot_" + side), ("hip_" + side, "knee_" + side, "ankle_" + side),
                     torso, foot, Vector((s * 0.35, 1.0, 0.1)), turn(Vector(), p.get("toe_" + side, 0.0)))
        hand_at = {}
        for side, s in SIDES:
            hand = j["wrist_" + side] + Vector((s * p.get("hx_" + side, 0.0), p.get("hy_" + side, 0.0),
                                                p.get("hz_" + side, 0.0)))
            spin = turn(Vector(), p.get("grasp_" + side, 0.0))
            end = rig.limb(("arm_" + side, "fore_" + side, "hand_" + side),
                           ("shoulder_" + side, "elbow_" + side, "wrist_" + side), torso, hand,
                           Vector((s * 1.0, -0.6, p.get("elbow_z_" + side, -0.1))), spin)
            hand_at[side] = (end, spin)
        # The spear: in the right hand, or gone from it, or standing where it fell.
        if p.get("gone", 0.0) > 0.5:
            rig.put("spear", scale(j["core"], 0.001))
            return
        wrist, spin = hand_at["r"]
        grip = wrist + spin @ (j["grip"] - j["wrist_r"])
        grip = rig.root @ grip
        lean = Euler((p.get("aim", 0.0), p.get("lean", 0.0), p.get("twirl", 0.0)))
        loose = min(max(p.get("stuck", 0.0), 0.0), 1.0)
        if loose > 0.0:
            grip = grip.lerp(STUCK, loose)
        fallen = min(max(p.get("drop", 0.0), 0.0), 1.0)
        if fallen > 0.0:
            grip = grip.lerp(DROPPED, fallen)
        # (Set in the model's own space: a falling body does not carry a dropped spear round with it.)
        vat.set_bone(rig.armature, "spear", Matrix.Translation(grip) @ lean.to_matrix().to_4x4()
                     @ Matrix.Translation(-j["grip"]))

    def both(name, value):
        return {name + "_l": value, name + "_r": value}

    # ------------------------------------------------------------ the poses

    def stand(t):
        w = math.tau * t / 3.2
        slow = math.sin(w)
        return {"breath": 0.035 * (1.0 - math.cos(2 * w)) / 2, "bob": 0.014 * math.sin(2 * w), "look": 0.22 * math.sin(w),
                "tilt": 0.05 * math.sin(w + 1.3), "gape": 0.08 * max(0.0, math.sin(2 * w + 0.5)),
                "tail": 0.16 * slow, "tip_tail": 0.24 * math.sin(w - 1.0), "flick": 0.05 * math.sin(3 * w),
                "hz_l": 0.02 * math.sin(2 * w + 0.6), "rag": 0.04 * slow}

    def step(u):
        """Where a planted foot is along the way at u of its cycle: back while it stands, up and on again."""
        u %= 1.0
        if u < DUTY:
            return STRIDE * (0.5 - u / DUTY), 0.0
        v = (u - DUTY) / (1.0 - DUTY)
        return STRIDE * (-0.5 + v * v * (3 - 2 * v)), math.sin(math.pi * v)

    def legs(u, out):
        for side, shift in (("l", 0.0), ("r", 0.5)):
            y, z = step(u + shift)
            out["fy_" + side] = y
            out["fz_" + side] = z * 0.2
            out["toe_" + side] = -0.5 * z

    def walk(t):
        u = t / MOVE_TIME
        w = math.tau * u
        out = {"bob": -0.08 + 0.04 * math.cos(2 * w), "pitch": -0.13, "roll": 0.09 * math.sin(w),
               "yaw": 0.12 * math.cos(w), "sway": -0.045 * math.sin(w), "nod": 0.1 - 0.05 * math.sin(2 * w),
               "look": -0.08 * math.cos(w), "tail": 0.32 * math.sin(w - 0.7), "tip_tail": 0.4 * math.sin(w - 1.6),
               "tail_lift": 0.1, "hy_l": -0.2 * math.cos(w), "hz_l": 0.05, "hz_r": 0.16, "hy_r": 0.04 * math.cos(w),
               "aim": -0.16, "rag": 0.2 * math.sin(2 * w), "breath": 0.012 * math.sin(2 * w)}
        legs(u, out)
        return out

    # A stab: the shaft drawn back level, then the whole body behind it.
    wound = {"yaw": -0.45, "roll": -0.06, "lunge": -0.14, "bob": -0.05, "aim": -1.5, "twirl": -0.16, "hx_r": 0.02,
             "hy_r": -0.5, "hz_r": 0.36, "hx_l": 0.1, "hy_l": 0.4, "hz_l": 0.5, "nod": 0.05, "look": 0.4,
             "bristle": 0.2, "gape": 0.15, "fy_l": 0.18, "fy_r": -0.14}
    thrust = {"yaw": 0.42, "pitch": -0.22, "lunge": 0.3, "bob": -0.14, "aim": -1.62, "twirl": 0.06, "hx_r": -0.34,
              "hy_r": 0.46, "hz_r": 0.18, "hx_l": 0.14, "hy_l": -0.3, "hz_l": 0.3, "nod": 0.14, "look": -0.36,
              "bristle": 0.3, "gape": 0.42, "tail": -0.4, "tail_lift": 0.15, "fy_l": 0.3, "fy_r": -0.2}
    stab = [(0.0, {}), (0.3, wound), (0.38, wound), (0.47, thrust), (0.66, dict(thrust, lunge=0.26, gape=0.25)),
            (1.1, {})]

    # The throw: up over the shoulder, the whole back bent, and away; then it is left pointing after it.
    aloft = {"yaw": -0.5, "pitch": 0.22, "lunge": -0.16, "bob": 0.02, "aim": -1.12, "twirl": -0.1, "hx_r": -0.08,
             "hy_r": -0.5, "hz_r": 1.0, "elbow_z_r": 0.5, "hx_l": 0.06, "hy_l": 0.5, "hz_l": 0.66, "nod": 0.22,
             "look": 0.45, "bristle": 0.4, "gape": 0.3, "tail_lift": 0.2, "tail": 0.3, "fy_l": 0.26, "fy_r": -0.2}
    away = {"yaw": 0.55, "pitch": -0.32, "lunge": 0.24, "bob": -0.14, "aim": -1.85, "hx_r": -0.4, "hy_r": 0.42,
            "hz_r": 0.5, "hx_l": 0.2, "hy_l": -0.34, "hz_l": 0.2, "nod": 0.24, "look": -0.45, "bristle": 0.2,
            "gape": 0.55, "tail": -0.5, "tail_lift": 0.3, "fy_l": 0.32, "fy_r": -0.22}
    line = {"pitch": -0.14, "bob": -0.1, "hx_r": -0.34, "hy_r": 0.34, "hz_r": 0.22, "hx_l": -0.34, "hy_l": 0.4,
            "hz_l": 0.42, "nod": 0.1, "gape": 0.2, "fy_l": 0.2, "fy_r": -0.14, "tail_lift": 0.1}

    def hurl(t):
        out = _keys(t, [(0.0, {}), (0.3, aloft), (RELEASE - 0.08, dict(aloft, hy_r=-0.55, pitch=0.28)),
                        (RELEASE + 0.1, away), (0.86, dict(away, lunge=0.18, gape=0.3)), (LANDS, line)])
        out["gone"] = 1.0 if t >= RELEASE else 0.0
        return out

    def haul(t):
        """After it, the line coming in hand over hand."""
        u = t / (MOVE_TIME * 2.0)
        w = math.tau * u
        out = {"bob": -0.14 + 0.035 * math.cos(4 * w), "pitch": -0.3 + 0.07 * math.sin(2 * w),
               "roll": 0.07 * math.sin(2 * w), "nod": 0.34, "look": 0.08 * math.sin(2 * w), "gape": 0.24,
               "tail": 0.3 * math.sin(2 * w), "tip_tail": 0.4 * math.sin(2 * w - 1.0), "tail_lift": 0.2,
               "rag": 0.2 * math.sin(4 * w), "gone": 1.0}
        for side, shift in (("l", 0.0), ("r", math.pi)):
            out["hx_" + side] = -0.36
            out["hy_" + side] = 0.3 + 0.24 * math.sin(2 * w + shift)
            out["hz_" + side] = 0.28 + 0.16 * math.cos(2 * w + shift)
        legs(u * 2.0, out)
        return out

    grab = {"pitch": -0.45, "lunge": 0.24, "bob": -0.18, "hx_r": -0.48, "hy_r": 0.64, "hz_r": 0.4, "hx_l": -0.44,
            "hy_l": 0.56, "hz_l": 0.62, "nod": 0.45, "gape": 0.2, "stuck": 1.0, "aim": STUCK_PITCH, "fy_l": 0.26,
            "fy_r": -0.18, "tail_lift": 0.35}
    wrench = {"pitch": 0.2, "lunge": -0.14, "bob": 0.02, "hx_r": -0.1, "hy_r": 0.2, "hz_r": 0.75, "hx_l": 0.1,
              "hy_l": 0.25, "hz_l": 0.3, "nod": 0.1, "gape": 0.5, "stuck": 0.0, "aim": -1.1, "bristle": 0.35,
              "fy_l": 0.14, "fy_r": -0.1}
    pull = [(0.0, dict(grab, hy_r=0.5, hz_r=0.3, pitch=-0.3, bob=-0.12)), (0.18, grab),
            (0.3, dict(grab, pitch=-0.54, bob=-0.24)), (0.56, wrench), (0.9, {})]

    fall = [(0.0, {}),
            (0.22, {"pitch": 0.3, "lunge": -0.14, "nod": 0.4, "gape": 0.6, "hx_l": 0.25, "hz_l": 0.5, "hx_r": 0.1,
                    "hz_r": 0.4, "bristle": 0.4, "aim": 0.25, "lean": 0.1}),
            (0.6, {"bob": -0.3, "pitch": -0.1, "nod": -0.2, "gape": 0.4, "hz_l": -0.1, "hx_r": 0.2, "aim": -0.5,
                   "lean": 0.7, "drop": 0.35, "fy_l": -0.18, "topple": -0.2, "tail_lift": -0.1}),
            (1.0, {"bob": -0.32, "topple": -1.3, "nod": 0.1, "gape": 0.3, "hx_l": 0.3, "hy_l": 0.3, "hx_r": 0.3,
                   "hy_r": 0.3, "aim": -1.45, "lean": 1.3, "drop": 1.0, "tail_lift": -0.5, "fy_l": -0.3,
                   "fy_r": -0.3}),
            (1.16, {"bob": -0.3, "topple": -1.2, "nod": -0.06, "gape": 0.5, "hx_l": 0.3, "hy_l": 0.3, "hx_r": 0.3,
                    "hy_r": 0.3, "aim": -1.55, "lean": 1.45, "drop": 1.0, "tail_lift": -0.7, "bristle": -0.3,
                    "fy_l": -0.3, "fy_r": -0.3}),
            (1.6, {"bob": -0.34, "topple": -1.34, "tip": 0.08, "nod": -0.12, "gape": 0.45, "hx_l": 0.34, "hy_l": 0.3,
                   "hx_r": 0.34, "hy_r": 0.3, "aim": -1.55, "lean": 1.45, "drop": 1.0, "tail_lift": -0.4,
                   "tail": 0.4, "bristle": -0.35, "fy_l": -0.3, "fy_r": -0.3})]

    # Out of the black water: the three points of the spear first, then the fin, then the rest of it with a shake.
    rise = [(0.0, {"sink": 2.9, "hz_r": 0.5}), (0.3, {"sink": 2.3, "hz_r": 0.6, "aim": 0.1}),
            (0.74, {"sink": 0.6, "hz_r": 0.4, "nod": -0.3, "pitch": -0.2, "roll": 0.1, "bristle": -0.4}),
            (0.95, {"sink": -0.06, "nod": 0.3, "gape": 0.6, "roll": -0.14, "look": 0.4, "bristle": 0.4, "hx_l": 0.3,
                    "hz_l": 0.4, "tail": 0.5}),
            (1.08, {"roll": 0.12, "look": -0.3, "gape": 0.3, "tail": -0.4}), (1.3, stand(0.0))]

    front = lambda y, z: Vector((0.0, y, z))
    vat.bake_vat(obj, [
        vat.Clip("idle", 3.2, lambda t: apply(stand(t)), fps=10.0),
        vat.Clip("move", MOVE_TIME, lambda t: apply(walk(t)), speed=round(STRIDE / (DUTY * MOVE_TIME), 3)),
        vat.Clip("attack", stab[-1][0], lambda t: apply(_keys(t, stab)), loop=False),
        vat.Clip("throw", LANDS, lambda t: apply(hurl(t)), loop=False),
        vat.Clip("throw_loop", MOVE_TIME * 2.0, lambda t: apply(haul(t))),
        vat.Clip("throw_end", pull[-1][0], lambda t: apply(_keys(t, pull)), loop=False),
        vat.Clip("appear", rise[-1][0], lambda t: apply(_keys(t, rise)), loop=False),
        vat.Clip("death", fall[-1][0], lambda t: apply(_keys(t, fall)), loop=False),
    ], out_dir, sockets=[
        vat.Socket("strike", "attack", 0.47, lambda: front(1.9, 1.1)),
        vat.Socket("release", "throw", LANDS, lambda: front(0.6, 1.9)),
    ], fps=16.0, drop_bits=(3, 3))
