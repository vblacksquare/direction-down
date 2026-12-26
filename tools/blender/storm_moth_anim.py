"""Animations of the storm moth (storm_fauna.py), baked by vat.py.

Every part moves as a rigid piece about its joint. Blender space: front +Y, up +Z. A positive turn about X swings what
hangs down forwards and so lifts what points forwards.

`call` is the blow it is for: it lifts the staff, plants it in the air before it and holds while the sky answers; the
socket "strike" is the moment the lightning falls (mods/core/storm_fauna.gd's windup). `attack` is the sweep of the
staff at whoever stands under it.
"""

import math

from mathutils import Matrix, Vector

import army
import vat
from army_anim import _keys, _move, _root, _scale, _smooth, _turn, _weights

## Seconds into `call` at which the lightning falls: the windup of the attack (mods/core/storm_fauna.gd).
CALL_STRIKE = 1.6
SWIPE_STRIKE = 0.42


def animate(obj, out_dir):
    name = obj.name
    joints = army.RIGS[name]["joints"]
    armature = vat.rig(obj, _weights(obj, name))
    bones = set(army.RIGS[name]["bones"])

    def apply(p):
        # "gone": how much of it is not there yet (it condenses out of the cloud as it appears).
        root = _root(p) @ _scale(joints["hips"] + Vector((0.0, 0.0, 0.5)), max(1.0 - p.get("gone", 0.0), 0.001))

        def put(bone, matrix):
            if bone in bones:
                vat.set_bone(armature, bone, root @ matrix)

        torso = _move(y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) \
            @ _turn(joints["hips"], p.get("lean", 0.0), p.get("roll", 0.0), p.get("twist", 0.0))
        put("torso", torso)
        put("head", torso @ _turn(joints["neck"], p.get("head", 0.0), p.get("tip", 0.0), p.get("look", 0.0)))

        arms = {}
        for side, s in (("l", -1.0), ("r", 1.0)):
            # "out" raises an arm sideways: a turn about Y, mirrored.
            upper = torso @ _turn(joints["shoulder_" + side], p.get("arm_" + side, 0.0),
                                  -s * p.get("out_" + side, 0.0), -s * p.get("in_" + side, 0.0))
            fore = upper @ _turn(joints["elbow_" + side], p.get("fore_" + side, 0.0))
            arms[side] = fore
            put("arm_" + side, upper)
            put("fore_" + side, fore)

        # The staff stays in the right hand but keeps its own way up, as a banner does.
        hand = joints["hand_r"]
        held = arms["r"] @ hand
        put("staff", _move(*(held - hand)) @ _move(z=p.get("lift", 0.0))
            @ _turn(hand, p.get("staff", 0.0), p.get("staff_roll", 0.0), p.get("twist", 0.0) * 0.3))

        # Legs hang: they trail when it flies and swing when it sways.
        for side, s in (("l", -1.0), ("r", 1.0)):
            thigh = torso @ _turn(joints["hip_" + side], p.get("thigh_" + side, 0.0), -s * p.get("spread", 0.0))
            put("thigh_" + side, thigh)
            put("shin_" + side, thigh @ _turn(joints["knee_" + side], -p.get("knee_" + side, 0.0)))
        put("apron", torso @ _turn(joints["apron"], p.get("apron", 0.0), p.get("apron_roll", 0.0)))
        put("apron_back", torso @ _turn(joints["apron_back"], p.get("apron_back", 0.0), p.get("apron_roll", 0.0)))

        # Wings: "flap" lifts the tips (a turn about Y, mirrored), "fold" sweeps them back (about Z).
        for side, s in (("l", -1.0), ("r", 1.0)):
            put("wing_" + side, torso @ _turn(joints["wing_" + side], p.get("wing_pitch", 0.0), -s * p.get("flap", 0.0),
                                              -s * p.get("fold", 0.0)))
            put("hind_" + side, torso @ _turn(joints["hind_" + side], p.get("wing_pitch", 0.0) * 0.6,
                                              -s * p.get("flap_hind", 0.0), -s * p.get("fold", 0.0) * 0.8))

    def beat(w, amount, lift=0.0):
        """One beat of the wings at phase w: a quick stroke down and a slower rise, the hind pair a step behind."""
        a = lift + amount * (math.sin(w) + 0.22 * math.sin(2 * w))
        b = lift * 0.6 + amount * 0.75 * (math.sin(w - 0.9) + 0.2 * math.sin(2 * w - 1.8))
        return {"flap": a, "flap_hind": b, "fold": 0.08 * math.cos(w)}

    # ------------------------------------------------------------ hover

    idle_time = 2.4

    def idle(t):
        w = math.tau * t / idle_time
        out = beat(w * 6, 0.34, 0.04)
        out.update({"bob": 0.05 * math.sin(w * 2) - 0.012 * math.sin(w * 6), "lean": 0.02 * math.sin(w),
                    "head": 0.05 * math.sin(w * 2 + 0.7), "look": 0.2 * math.sin(w),
                    "thigh_l": 0.1 + 0.07 * math.sin(w * 2 - 0.6), "thigh_r": 0.02 + 0.07 * math.sin(w * 2 - 1.4),
                    "knee_l": 0.3 + 0.06 * math.sin(w * 2 - 1.2), "knee_r": 0.22 + 0.06 * math.sin(w * 2 - 2.0),
                    "apron": 0.07 + 0.05 * math.sin(w * 2 - 1.0), "apron_back": -0.06 - 0.05 * math.sin(w * 2 - 1.0),
                    "arm_l": 0.06 * math.sin(w * 2 - 0.5), "fore_l": 0.08 * math.sin(w * 2 - 1.0),
                    "staff": 0.03 * math.sin(w * 2)})
        return out

    move_time = 1.2

    def fly(t):
        w = math.tau * t / move_time
        out = beat(w * 3, 0.46, -0.02)
        out.update({"bob": 0.06 * math.sin(w * 3 - 1.1), "lean": -0.36, "head": 0.34,
                    "thigh_l": -0.5 + 0.08 * math.sin(w), "thigh_r": -0.62 - 0.08 * math.sin(w), "knee_l": 0.55,
                    "knee_r": 0.42, "apron": -0.3 + 0.08 * math.sin(w * 3), "apron_back": -0.55,
                    "arm_l": -0.4, "fore_l": 0.25, "arm_r": -0.1, "staff": -0.34, "staff_roll": 0.2, "wing_pitch": 0.3})
        return out

    # ------------------------------------------------------------ the call

    def call(t):
        hang = idle(0.0)
        keys = [
            (0.0, hang),
            # gathers: folds over the staff, wings drawn down
            (0.22, {"lean": -0.24, "bob": -0.14, "arm_r": 0.3, "arm_l": 0.3, "flap": -0.5, "flap_hind": -0.4,
                    "head": -0.2, "lift": -0.06, "thigh_l": 0.5, "thigh_r": 0.3, "knee_l": 0.8, "knee_r": 0.6}),
            # throws it up as high as it can reach, the other hand after it
            (0.56, {"arm_r": 1.3, "in_r": 0.35, "fore_r": 0.55, "lift": 0.5, "staff": 0.08, "arm_l": 2.3,
                    "out_l": 0.35, "fore_l": 0.35, "lean": 0.2, "head": 0.36, "bob": 0.22, "flap": 0.85,
                    "flap_hind": 0.45, "fold": -0.1, "thigh_l": 0.3, "thigh_r": 0.1, "knee_l": 0.4, "knee_r": 0.3,
                    "apron": -0.2}),
            # plants it in the air before it: a blow that stops dead
            (0.76, {"arm_r": 0.62, "in_r": 0.62, "fore_r": 0.35, "lift": -0.18, "staff": -0.04, "arm_l": 2.5,
                    "out_l": 0.3, "fore_l": 0.3, "lean": -0.14, "head": -0.1, "bob": -0.1, "flap": 0.9,
                    "flap_hind": 0.62, "thigh_l": 0.55, "thigh_r": 0.35, "knee_l": 0.9, "knee_r": 0.7, "apron": 0.4,
                    "apron_back": -0.3, "staff_roll": -0.04}),
            (0.95, {"arm_r": 0.7, "in_r": 0.62, "fore_r": 0.4, "lift": -0.08, "arm_l": 2.45, "out_l": 0.3,
                    "fore_l": 0.3, "lean": -0.04, "head": 0.22, "bob": -0.02, "flap": 0.72, "flap_hind": 0.46,
                    "thigh_l": 0.4, "thigh_r": 0.22, "knee_l": 0.6, "knee_r": 0.45, "apron": 0.2,
                    "apron_back": -0.2}),
            # holds, the head thrown back to the clouds and the open hand up to them, rising
            (CALL_STRIKE - 0.14, {"arm_r": 0.76, "in_r": 0.62, "fore_r": 0.44, "lift": 0.02, "arm_l": 2.75,
                                  "out_l": 0.25, "fore_l": 0.25, "lean": 0.12, "head": 0.48, "bob": 0.12,
                                  "flap": 0.98, "flap_hind": 0.68, "thigh_l": 0.28, "thigh_r": 0.12, "knee_l": 0.45,
                                  "knee_r": 0.32}),
            # the sky answers: the hand chops down at the mark, the wings clap
            (CALL_STRIKE, {"arm_r": 0.55, "in_r": 0.6, "fore_r": 0.32, "lift": -0.2, "staff": -0.14, "arm_l": 0.9,
                           "in_l": 0.1, "fore_l": 0.1, "lean": -0.3, "head": -0.36, "bob": -0.18, "flap": -0.65,
                           "flap_hind": -0.55, "thigh_l": -0.15, "thigh_r": -0.25, "knee_l": 0.2, "knee_r": 0.2,
                           "apron": -0.25, "apron_back": -0.4, "lunge": 0.08}),
            (CALL_STRIKE + 0.28, {"arm_r": 0.45, "in_r": 0.42, "fore_r": 0.26, "lift": -0.12, "staff": -0.08,
                                  "arm_l": 0.6, "lean": -0.2, "head": -0.22, "bob": -0.12, "flap": -0.4,
                                  "flap_hind": -0.34, "apron": -0.12}),
            (CALL_STRIKE + 0.9, hang),
        ]
        out = _keys(t, keys)
        if 0.95 < t < CALL_STRIKE - 0.04:  # it trembles with what it is drawing down, the wings shivering
            k = _smooth((t - 0.95) / 0.4)
            out["flap"] = out.get("flap", 0.0) + 0.14 * k * math.sin(t * 62.0)
            out["flap_hind"] = out.get("flap_hind", 0.0) - 0.12 * k * math.sin(t * 62.0)
            out["staff_roll"] = out.get("staff_roll", 0.0) + 0.02 * k * math.sin(t * 47.0)
        return out

    # ------------------------------------------------------------ the sweep of the staff

    def swipe(t):
        hang = idle(0.0)
        keys = [
            (0.0, hang),
            (0.26, {"twist": -0.6, "lean": 0.12, "arm_r": 0.5, "out_r": 0.5, "staff": 0.3, "staff_roll": 0.5,
                    "arm_l": 0.5, "flap": 0.7, "flap_hind": 0.4, "bob": 0.06}),
            (SWIPE_STRIKE, {"twist": 0.55, "lean": -0.3, "arm_r": 0.95, "in_r": 0.7, "staff": -1.25,
                            "staff_roll": -0.35, "arm_l": -0.3, "lunge": 0.22, "bob": -0.1, "flap": -0.55,
                            "flap_hind": -0.4, "thigh_l": -0.35, "thigh_r": -0.2, "head": 0.15}),
            (0.6, {"twist": 0.7, "lean": -0.24, "arm_r": 0.7, "in_r": 0.8, "staff": -1.05, "staff_roll": -0.45,
                   "lunge": 0.16, "bob": -0.06, "flap": 0.2, "head": 0.1}),
            (1.1, hang),
        ]
        return _keys(t, keys)

    # ------------------------------------------------------------ coming and reeling

    def appear(t):
        # Drops out of the cloud above, wings shut round it, and throws them open.
        keys = [
            (0.0, {"gone": 1.0, "rise": 3.4, "fold": 1.5, "flap": 0.9, "flap_hind": 0.6, "thigh_l": 0.9, "thigh_r": 0.7,
                   "knee_l": 1.5, "knee_r": 1.3, "lean": -0.3, "head": -0.3, "tall": 0.1, "spin": 3.0, "arm_l": 0.6,
                   "wide": -0.3}),
            (0.12, {"rise": 2.8, "fold": 1.5, "flap": 0.9, "flap_hind": 0.6, "thigh_l": 0.9, "thigh_r": 0.7,
                    "knee_l": 1.5, "knee_r": 1.3, "lean": -0.3, "head": -0.3, "spin": 2.6, "arm_l": 0.6}),
            (0.34, {"rise": 0.5, "fold": 1.35, "flap": 0.8, "flap_hind": 0.5, "thigh_l": 0.8, "thigh_r": 0.6,
                    "knee_l": 1.3, "knee_r": 1.1, "lean": -0.2, "spin": 0.5, "arm_l": 0.5}),
            (0.52, {"rise": -0.14, "fold": -0.3, "flap": 0.95, "flap_hind": 0.7, "out_l": 0.9, "arm_l": 0.4,
                    "thigh_l": -0.1, "thigh_r": -0.2, "lean": 0.14, "head": 0.28, "lift": 0.14}),
            (0.72, {"rise": 0.08, "flap": -0.55, "flap_hind": -0.4, "out_l": 0.4, "head": 0.1}),
            (1.0, idle(0.0)),
        ]
        return _keys(t, keys)

    def stagger(t):
        keys = [
            (0.0, idle(0.0)),
            (0.14, {"lean": 0.5, "head": -0.3, "bob": -0.18, "flap": -0.7, "flap_hind": -0.6, "thigh_l": 0.7,
                    "thigh_r": 0.5, "knee_l": 0.9, "knee_r": 0.7, "arm_l": 0.9, "out_l": 0.6, "lunge": -0.14,
                    "staff": 0.3, "apron": 0.45}),
            (0.34, {"lean": 0.32, "head": -0.14, "bob": -0.12, "flap": 0.5, "flap_hind": 0.3, "thigh_l": 0.4,
                    "thigh_r": 0.3, "knee_l": 0.6, "knee_r": 0.5, "arm_l": 0.4, "staff": 0.16}),
            (0.8, idle(0.0)),
        ]
        return _keys(t, keys)

    fork = joints["hand_r"] + Vector((-0.04, 0.0, 1.25))  # the light in the fork of the staff, above the hand
    vat.bake_vat(obj, [
        vat.Clip("idle", idle_time, lambda t: apply(idle(t)), fps=16.0),
        vat.Clip("move", move_time, lambda t: apply(fly(t)), speed=3.6),
        vat.Clip("call", CALL_STRIKE + 0.9, lambda t: apply(call(t)), loop=False),
        vat.Clip("attack", 1.1, lambda t: apply(swipe(t)), loop=False),
        vat.Clip("appear", 1.0, lambda t: apply(appear(t)), loop=False),
        vat.Clip("stagger", 0.8, lambda t: apply(stagger(t)), loop=False),
    ], out_dir, sockets=[
        vat.Socket("strike", "attack", SWIPE_STRIKE, lambda: fork + Vector((-0.6, 0.6, -1.4))),
        vat.Socket("call", "call", CALL_STRIKE, lambda: fork),
    ], fps=20.0)
