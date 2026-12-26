"""Animations of the Great Roots' creatures (roots_fauna.py), baked by vat.py. roots_<name>_anim.py call these.

Rigid pieces about their joints, as the fauna of the first planets: Blender space, front +Y, up +Z, a positive turn
about X swinging what hangs down forwards (and so lifting what points forwards), about Z turning +X towards the
front. Each comes into the world its own way (`appear`, ending in the first pose of `idle`).

The thicket has a second look for when it is badly hurt (the clips `idle@2` and `move@2`, shown at half health): the
hem of its crown gone, the rest drooping. It shakes itself when that happens (`roar`).
"""

import math

from mathutils import Vector

import army
import vat
from army_anim import _keys, _move, _root, _scale, _turn, _weights

## Positions and normals lose their lowest bits: a big crown of leaves packs poorly otherwise.
DROP = (3, 5)


def _rig(obj):
    name = obj.name
    joints = army.RIGS[name]["joints"]
    armature = vat.rig(obj, _weights(obj, name))
    bones = set(army.RIGS[name]["bones"])

    def put(bone, matrix, p):
        """Poses a bone, the whole body with it as `p` lifts and squashes it (army_anim._root)."""
        if bone in bones:
            vat.set_bone(armature, bone, _root(p) @ matrix)

    return joints, put


def _plus(a, b):
    out = dict(a)
    for name, value in b.items():
        out[name] = out.get(name, 0.0) + value
    return out


# ---------------------------------------------------------------- the shaggy thicket

## What badly hurt looks like, added to a pose: `thin` sheds the hem, `droop` lets the rest of the crown hang.
HURT = {"thin": 1.0, "droop": 0.3, "duck": -0.08, "lean": -0.07, "head": -0.06}
## Its crown's bunches and how far each lags behind the others when they sway.
BUNCHES = (("crown_top", 0.0), ("crown_r", 0.9), ("crown_l", 2.1), ("crown_b", 3.0), ("shed_r", 1.6),
           ("shed_l", 3.9), ("shed_b", 4.6))


def shaggy(obj, out_dir):
    """Breathes under its leaves, lumbers on its knuckles' swing, sweeps both arms before it (`attack`), drives
    them into the ground to call the roots up (`roots`), pushes up out of the earth as a bush, and settles back
    into one when it dies."""
    joints, put = _rig(obj)

    def apply(p):
        # `crouch`: metres the hips come down, the knees giving way under them and the feet staying put
        crouch = p.get("crouch", 0.0)
        drop = p.get("bob", 0.0) - crouch
        lunge = p.get("lunge", 0.0)
        hips = _move(y=lunge * 0.4, z=drop) @ _turn(joints["hips"], 0.0, p.get("roll", 0.0) * 0.4,
                                                    p.get("twist", 0.0) * 0.4)
        put("hips", hips, p)
        put("cloth", hips @ _turn(joints["cloth"], p.get("cloth", 0.0)), p)
        put("cloth_back", hips @ _turn(joints["cloth_back"], p.get("cloth_back", 0.0)), p)
        torso = _move(y=lunge, z=drop) @ _turn(joints["hips"], p.get("lean", 0.0), p.get("roll", 0.0),
                                               p.get("twist", 0.0)) \
            @ _scale(joints["hips"], 1.0 + p.get("puff", 0.0), 1.0 + p.get("puff", 0.0), 1.0 - p.get("puff", 0.0) * 0.4)
        put("torso", torso, p)
        put("bough", torso @ _turn(joints["bough"], p.get("bough", 0.0), p.get("bough_side", 0.0)), p)

        head = torso @ _move(z=p.get("duck", 0.0)) @ _turn(joints["neck"], p.get("head", 0.0), p.get("tip", 0.0),
                                                           p.get("look", 0.0))
        put("head", head, p)
        droop = p.get("droop", 0.0)
        thin = p.get("thin", 0.0)
        for bone, lag in BUNCHES:
            wave = p.get("rustle", 0.0) * math.sin(p.get("wind", 0.0) - lag)
            flare = p.get("bristle", 0.0)
            pitch = {"crown_b": droop - flare, "shed_b": droop - flare}.get(bone, 0.0) + wave * 0.6
            roll = {"crown_r": droop - flare, "shed_r": droop - flare,
                    "crown_l": flare - droop, "shed_l": flare - droop}.get(bone, 0.0) + wave
            size = 1.0 + flare * 0.35
            if bone.startswith("shed"):
                size *= 1.0 - 0.92 * min(1.0, thin)
            elif bone == "crown_top":
                size *= 1.0 - 0.14 * min(1.0, thin)
                pitch = 0.0
                roll = wave * 0.5
            else:
                size *= 1.0 - 0.3 * min(1.0, thin)
            put(bone, head @ _turn(joints[bone], pitch, roll) @ _scale(joints[bone], size), p)
        put("beard", head @ _turn(joints["beard"], p.get("beard", 0.0), p.get("beard_side", 0.0))
            @ _scale(joints["beard"], 1.0 - 0.25 * min(1.0, thin)), p)

        for side, s in (("l", -1.0), ("r", 1.0)):
            # spread: the arm away from the body sideways; sweep: a raised arm round to the front
            upper = torso @ _turn(joints["shoulder_" + side], p.get("arm", 0.0) + p.get("arm_" + side, 0.0),
                                  -s * p.get("spread", 0.0), s * p.get("sweep", 0.0))
            put("arm_" + side, upper, p)
            put("fore_" + side, upper @ _turn(joints["elbow_" + side],
                                              p.get("fore", 0.0) + p.get("fore_" + side, 0.0),
                                              -s * p.get("fore_spread", 0.0)), p)
            bend = crouch * 1.7
            thigh = _move(y=lunge * 0.4, z=drop) @ _turn(joints["hip_" + side],
                                                         bend + p.get("thigh_" + side, 0.0),
                                                         -s * p.get("straddle", 0.0))
            put("thigh_" + side, thigh, p)
            put("shin_" + side, thigh @ _turn(joints["knee_" + side],
                                              -bend * 1.7 - p.get("knee_" + side, 0.0),
                                              s * p.get("straddle", 0.0)), p)

    def idle(t, length=3.2):
        w = math.tau * t / length
        breath = (1.0 - math.cos(2 * w)) / 2
        return {"crouch": 0.025 * breath, "puff": 0.025 * breath, "lean": -0.015 * breath,
                "look": 0.17 * math.sin(w), "head": 0.04 * math.sin(2 * w + 1.0), "tip": 0.05 * math.sin(w + 0.7),
                "arm_l": 0.05 * math.sin(w), "arm_r": -0.05 * math.sin(w), "spread": 0.04 * breath,
                "fore": 0.05 * breath, "rustle": 0.045, "wind": 2 * w, "beard": 0.06 * math.sin(2 * w - 0.8),
                "cloth": 0.04 * math.sin(2 * w - 1.6), "bough": 0.025 * math.sin(w - 0.5)}

    move_time = 1.3
    swing = 0.42

    def walk(t):
        u = (t / move_time) % 1.0
        w = math.tau * u
        out = {"crouch": 0.03 + 0.07 * math.sin(w) ** 2, "lean": -0.16, "head": 0.12 - 0.05 * math.sin(2 * w - 0.9),
               "roll": 0.1 * math.cos(w), "twist": 0.13 * math.sin(w), "tip": -0.07 * math.cos(w - 0.5),
               "rustle": 0.09, "wind": 2 * w - 0.8, "beard": 0.14 * math.sin(2 * w - 1.4),
               "cloth": 0.2 * math.sin(2 * w - 1.0), "cloth_back": 0.14 * math.sin(2 * w - 1.6),
               "bough": 0.05 * math.sin(2 * w - 2.0), "bough_side": 0.05 * math.cos(w - 1.0), "spread": 0.07}
        for side, shift in (("l", 0.0), ("r", 0.5)):
            v = math.tau * (u + shift)
            out["thigh_" + side] = swing * math.sin(v)
            out["knee_" + side] = swing * 1.35 * max(0.0, math.cos(v))
            out["arm_" + side] = -0.42 * math.sin(v - 0.25) + 0.08
            out["fore_" + side] = 0.18 + 0.2 * max(0.0, -math.sin(v - 0.6))
        return out

    # the sweep: both arms drawn out wide and back, held there, then flung in across the front
    ready = {"arm": 0.25, "spread": 1.3, "sweep": -0.55, "fore": 0.35, "lean": 0.2, "head": 0.12, "crouch": 0.14,
             "puff": 0.07, "bristle": 0.22, "lunge": -0.1}
    sweep = [(0.0, {}),
             (0.42, ready),
             (0.74, _plus(ready, {"sweep": -0.12, "spread": 0.08, "lean": 0.04, "crouch": 0.03})),
             (0.9, {"arm": 0.5, "spread": 1.05, "sweep": 0.8, "fore": 0.12, "lean": -0.36, "lunge": 0.3,
                    "head": 0.14, "crouch": 0.24, "bristle": 0.1, "beard": 0.3}),
             (1.02, {"arm": 0.55, "spread": 0.62, "sweep": 1.35, "fore": 0.3, "lean": -0.48, "lunge": 0.34,
                     "head": 0.2, "crouch": 0.28, "beard": -0.2, "droop": 0.15}),
             (1.3, {"arm": 0.45, "spread": 0.46, "sweep": 1.2, "fore": 0.25, "lean": -0.36, "lunge": 0.24,
                    "head": 0.14, "crouch": 0.22}),
             (1.8, {})]
    # the roots: arms up high and apart, held, then driven down into the ground, and there while the roots are up
    raised = {"arm": 2.5, "spread": 0.55, "fore": 0.45, "lean": 0.22, "head": 0.3, "puff": 0.1, "bristle": 0.3,
              "crouch": -0.0}
    planted = {"arm": 1.05, "spread": 0.3, "fore": -0.3, "lean": -0.72, "head": 0.45, "crouch": 0.52,
               "lunge": 0.12, "straddle": 0.2, "droop": 0.1}
    roots = [(0.0, {}),
             (0.3, {"crouch": 0.16, "lean": -0.12, "spread": 0.5, "arm": -0.25}),
             (0.75, raised),
             (1.15, _plus(raised, {"arm": 0.2, "lean": 0.06, "puff": 0.03, "rustle": 0.1, "wind": 3.0})),
             (1.4, planted),
             (1.5, _plus(planted, {"crouch": 0.05, "lean": -0.05, "droop": 0.2, "rustle": 0.16, "wind": 1.6})),
             (1.66, _plus(planted, {"rustle": 0.12, "wind": 6.0})),
             (1.82, _plus(planted, {"rustle": 0.12, "wind": 10.0, "tip": 0.05})),
             (2.0, _plus(planted, {"crouch": -0.08, "arm": 0.15, "puff": 0.06})),
             (2.45, {})]
    # shaking the loose leaves off as it gets badly hurt, and left with what stays
    shake = [(0.0, {}),
             (0.22, {"crouch": 0.14, "lean": -0.2, "head": -0.2, "spread": 0.55, "arm": 0.3, "bristle": 0.35}),
             (0.34, {"twist": 0.34, "tip": 0.24, "spread": 0.75, "arm": 0.4, "lean": 0.1, "head": 0.15,
                     "bristle": 0.4, "rustle": 0.25, "wind": 0.0, "thin": 0.2}),
             (0.46, {"twist": -0.34, "tip": -0.24, "spread": 0.75, "arm": 0.4, "lean": 0.1, "head": 0.15,
                     "bristle": 0.35, "rustle": 0.25, "wind": 3.1, "thin": 0.5}),
             (0.58, {"twist": 0.28, "tip": 0.18, "spread": 0.65, "arm": 0.3, "rustle": 0.2, "wind": 6.3,
                     "thin": 0.8}),
             (0.72, {"twist": -0.16, "tip": -0.1, "spread": 0.4, "rustle": 0.14, "wind": 9.4, "thin": 1.0,
                     "droop": 0.15}),
             (1.1, _plus(idle(0.0), HURT))]
    # pushes up out of the ground as a bush (only its crown), shivers, then heaves itself up and drops into a stance
    huddle = {"crouch": 0.45, "lean": -0.55, "head": -0.3, "arm": 0.55, "fore": 0.4, "droop": 0.35}
    grow = [(0.0, _plus(huddle, {"rise": -3.3})),
            (0.2, _plus(huddle, {"rise": -1.75, "rustle": 0.22, "wind": 0.0})),
            (0.3, _plus(huddle, {"rise": -1.7, "rustle": 0.22, "wind": 3.1, "twist": 0.2})),
            (0.4, _plus(huddle, {"rise": -1.66, "rustle": 0.22, "wind": 6.3, "twist": -0.2})),
            (0.72, {"rise": 0.12, "lean": 0.16, "head": 0.25, "spread": 0.85, "arm": 0.5, "bristle": 0.35,
                    "tall": 0.05}),
            (0.92, {"crouch": 0.2, "lean": -0.14, "spread": 0.3, "droop": 0.2, "tall": -0.05, "wide": 0.04,
                    "beard": 0.25}),
            (1.2, idle(0.0))]
    # its knees go, it folds forward and lets its crown down over itself: a bush again
    fold = [(0.0, {}),
            (0.18, {"lean": 0.24, "head": 0.3, "spread": 0.6, "arm": 0.3, "bristle": 0.25}),
            (0.55, {"crouch": 0.5, "lean": -0.3, "head": -0.1, "arm": 0.45, "spread": 0.3, "droop": 0.25}),
            (0.85, {"crouch": 0.66, "lean": -0.85, "head": -0.2, "duck": -0.14, "arm": 0.95, "spread": 0.5,
                    "fore": 0.5, "droop": 0.55, "straddle": 0.35, "bough": -0.15}),
            (1.0, {"crouch": 0.62, "lean": -0.78, "head": -0.12, "duck": -0.12, "arm": 0.9, "spread": 0.55,
                   "fore": 0.45, "droop": 0.4, "straddle": 0.35, "bough": -0.08, "thin": 0.6}),
            (1.3, {"crouch": 0.68, "lean": -0.9, "head": -0.24, "duck": -0.16, "arm": 0.95, "spread": 0.55,
                   "fore": 0.5, "droop": 0.6, "straddle": 0.38, "bough": -0.2, "thin": 1.0})]

    leg = joints["hip_r"].z
    speed = 4.0 * leg * math.sin(swing) / move_time
    sweep_at = Vector((0.0, 1.5, 1.0))
    roots_at = Vector((0.0, 1.2, 0.05))
    vat.bake_vat(obj, [
        vat.Clip("idle", 3.2, lambda t: apply(idle(t)), fps=8.0),
        vat.Clip("idle@2", 3.2, lambda t: apply(_plus(idle(t), HURT)), fps=6.0),
        vat.Clip("move", move_time, lambda t: apply(walk(t)), speed=round(speed, 3), fps=14.0),
        vat.Clip("move@2", move_time, lambda t: apply(_plus(walk(t), HURT)), speed=round(speed, 3), fps=12.0),
        vat.Clip("attack", 1.8, lambda t: apply(_keys(t, sweep)), loop=False, fps=14.0),
        vat.Clip("roots", 2.45, lambda t: apply(_keys(t, roots)), loop=False, fps=12.0),
        vat.Clip("roar", 1.1, lambda t: apply(_keys(t, shake)), loop=False, fps=12.0),
        vat.Clip("appear", 1.2, lambda t: apply(_keys(t, grow)), loop=False, fps=13.0),
        vat.Clip("death", 1.3, lambda t: apply(_keys(t, fold)), loop=False, fps=12.0),
    ], out_dir, sockets=[vat.Socket("strike", "attack", 0.9, lambda: sweep_at),
                         vat.Socket("plant", "roots", 1.4, lambda: roots_at)], fps=20.0, drop_bits=DROP)


# ---------------------------------------------------------------- the long-eared rootling


def imp(obj, out_dir):
    """Never still: tips its head and flicks its ears, hops from foot to foot, springs with both claws up, bursts
    out of the ground and flops on its back."""
    joints, put = _rig(obj)

    def apply(p):
        # `spring`: the legs straightening under it (0 crouched as modelled, 1 stretched); `tuck`: drawn up
        spring = p.get("spring", 0.0)
        tuck = p.get("tuck", 0.0)
        crouch = p.get("crouch", 0.0)
        z = p.get("bob", 0.0) - crouch + 0.16 * max(0.0, spring)
        body = _move(y=p.get("lunge", 0.0), z=z) @ _turn(joints["hips"], p.get("lean", 0.0), p.get("roll", 0.0),
                                                         p.get("twist", 0.0))
        for bone in ("hips", "torso"):
            put(bone, body, p)
        put("cape", body @ _turn(joints["cape"], -p.get("flare", 0.0), p.get("cape_side", 0.0)), p)
        head = body @ _move(z=p.get("duck", 0.0)) @ _turn(joints["neck"], p.get("head", 0.0), p.get("tip", 0.0),
                                                          p.get("look", 0.0))
        put("head", head, p)
        for side, s in (("l", -1.0), ("r", 1.0)):
            # an ear: `droop` down, `back` flat against the head; `flick` turns one alone
            put("ear_" + side, head @ _turn(joints["ear_" + side], 0.0,
                                            s * (p.get("droop", 0.0) - p.get("flick_" + side, 0.0)),
                                            -s * p.get("back", 0.0)), p)
        for side, s in (("l", -1.0), ("r", 1.0)):
            upper = body @ _turn(joints["shoulder_" + side], p.get("arm_" + side, 0.0),
                                 s * p.get("low_" + side, 0.0), s * p.get("in_" + side, 0.0))
            put("arm_" + side, upper, p)
            put("fore_" + side, upper @ _turn(joints["elbow_" + side], p.get("fore_" + side, 0.0)), p)
            # the legs: straightened down by the spring, drawn up by the tuck
            down = 0.85 * spring - 0.45 * tuck - 3.0 * crouch
            thigh = _move(y=p.get("lunge", 0.0) * 0.6, z=z) @ _turn(joints["hip_" + side],
                                                                    p.get("leg_" + side, 0.0), s * down)
            shin = thigh @ _turn(joints["knee_" + side], -p.get("knee_" + side, 0.0) - 0.35 * spring + 0.7 * tuck,
                                 -s * down * 1.1)
            put("thigh_" + side, thigh, p)
            put("shin_" + side, shin, p)
            put("foot_" + side, shin @ _turn(joints["ankle_" + side],
                                             -0.75 * max(0.0, spring) - 0.5 * tuck + p.get("toe", 0.0),
                                             s * down * 0.1), p)

    def idle(t):
        w = math.tau * t / 2.4
        # the head stays still and then jerks to one side, as a bird's does
        k = t % 2.4
        tip = _keys(k, [(0.0, {}), (0.7, {}), (0.82, {"tip": 0.3}), (1.55, {"tip": 0.3}), (1.67, {"tip": -0.2}),
                        (2.2, {"tip": -0.2}), (2.4, {})])["tip"]
        flick = _keys(k, [(0.0, {}), (1.0, {}), (1.07, {"f": 0.45}), (1.16, {}), (1.23, {"f": 0.3}), (1.32, {}),
                          (2.4, {})])["f"]
        breath = (1.0 - math.cos(3 * w)) / 2
        return {"crouch": 0.015 * breath, "tip": tip, "look": 0.22 * math.sin(w), "head": 0.05 * math.sin(2 * w),
                "flick_l": flick, "droop": 0.05 * math.sin(3 * w - 1.0), "arm_r": 0.09 * math.sin(2 * w),
                "fore_r": 0.16 * math.sin(3 * w), "arm_l": 0.03 * math.sin(w), "flare": 0.04 * math.sin(3 * w)}

    hop_time = 0.9

    def hop(t):
        u = (t / hop_time) % 1.0
        side = 1.0 if u < 0.5 else -1.0
        v = (u * 2.0) % 1.0  # one hop: off at 0, landing at 0.72, on the ground to 1
        air = math.sin(math.pi * min(1.0, v / 0.72))
        land = math.sin(math.pi * min(1.0, max(0.0, (v - 0.68) / 0.32)))
        push = max(0.0, 1.0 - v / 0.22)
        return {"bob": 0.36 * air, "crouch": 0.1 * land, "spring": push * 0.9, "tuck": 0.9 * air * (1.0 - push),
                "roll": 0.2 * side * air, "twist": -0.14 * side * air, "lean": -0.22 + 0.16 * air,
                "head": 0.16 - 0.14 * air + 0.12 * land, "tip": -0.14 * side * air, "back": 0.5 * air,
                "droop": -0.25 * air + 0.35 * land, "flare": 0.7 * air, "cape_side": 0.2 * side * air,
                "arm_r": -0.5 * air + 0.15, "fore_r": 0.45 * land, "arm_l": 0.75 * air - 0.1,
                "fore_l": 0.4 * air, "low_r": 0.2 * land}

    # crouch, spring with the claws thrown up, both brought down, land
    gather = {"crouch": 0.14, "lean": -0.28, "head": 0.34, "arm_r": 0.2, "fore_r": 0.55, "arm_l": -0.7,
              "back": 0.4, "droop": -0.15, "lunge": -0.1}
    pounce = [(0.0, {}),
              (0.17, gather),
              (0.28, {"bob": 0.16, "spring": 1.0, "lean": 0.1, "head": 0.05, "arm_r": 0.5, "fore_r": 0.6,
                      "arm_l": 1.9, "fore_l": 0.7, "in_l": -0.3, "back": 0.9, "flare": 0.6, "lunge": 0.14}),
              (0.36, {"bob": 0.1, "tuck": 0.6, "lean": -0.34, "head": 0.25, "arm_r": -0.55, "in_r": -0.05,
                      "fore_r": -0.45, "arm_l": 1.15, "in_l": 0.2, "fore_l": 0.1, "back": 1.0, "flare": 0.9,
                      "lunge": 0.34}),
              (0.5, {"crouch": 0.1, "lean": -0.42, "head": 0.3, "arm_r": -1.2, "in_r": 0.0, "fore_r": -0.4,
                     "low_r": 0.3, "arm_l": 0.55, "in_l": 0.25, "back": 0.6, "droop": 0.3, "lunge": 0.3}),
              (0.8, {})]
    # bursts up out of the earth head first, comes down on its toes, shakes its ears and looks about
    burst = [(0.0, {"rise": -1.7, "spin": 2.6, "arm_r": 0.3, "arm_l": 2.4, "back": 1.0, "spring": 0.8}),
             (0.16, {"rise": -0.95, "spin": 1.7, "arm_r": 0.3, "arm_l": 2.4, "back": 1.0, "spring": 0.8}),
             (0.34, {"rise": 0.55, "spin": 0.3, "tuck": 0.9, "arm_l": 1.6, "arm_r": 0.2, "droop": -0.3,
                     "flare": 0.9}),
             (0.52, {"crouch": 0.14, "droop": 0.45, "head": -0.2, "arm_l": -0.1, "tall": -0.12, "wide": 0.1}),
             (0.66, {"crouch": 0.04, "look": 0.55, "tip": 0.22, "flick_r": 0.5}),
             (0.8, {"look": -0.5, "tip": -0.2, "flick_l": 0.5}),
             (1.0, idle(0.0))]
    # knocked off its toes: the arms fly up, it goes over backwards and lies with its ears flat
    flop = [(0.0, {}),
            (0.14, {"bob": 0.2, "lean": 0.55, "head": 0.3, "arm_r": 0.7, "arm_l": 2.0, "spring": 0.5,
                    "back": -0.3, "droop": -0.3, "lunge": -0.1}),
            (0.34, {"bob": 0.06, "lean": 1.15, "head": 0.2, "arm_r": 0.5, "arm_l": 2.2, "tuck": 0.5,
                    "leg_l": 0.9, "leg_r": 0.6, "lunge": -0.22, "flare": -0.3}),
            (0.52, {"crouch": 0.24, "lean": 1.5, "head": -0.1, "arm_r": -0.2, "low_r": 1.2, "arm_l": 0.5,
                    "low_l": -0.5, "leg_l": 1.25, "leg_r": 1.0, "knee_l": 0.3, "droop": 0.5, "lunge": -0.28}),
            (0.64, {"crouch": 0.2, "lean": 1.4, "head": 0.05, "arm_r": -0.1, "low_r": 1.15, "arm_l": -0.25,
                    "low_l": -0.75, "leg_l": 0.85, "leg_r": 0.7, "droop": 0.3, "lunge": -0.28}),
            (0.9, {"crouch": 0.25, "lean": 1.52, "head": -0.22, "tip": 0.3, "arm_r": -0.25, "low_r": 1.3,
                   "arm_l": -0.65, "low_l": -0.9, "leg_l": 1.05, "leg_r": 0.8, "droop": 0.7, "lunge": -0.28})]

    # the warning before it jumps: down low, ears flat, quivering
    crouched = {"crouch": 0.18, "lean": -0.46, "head": 0.55, "arm_r": -0.1, "low_r": 1.35, "fore_r": 0.2, "arm_l": -0.35,
                "back": 0.75, "droop": -0.2, "lunge": -0.12}
    crouch = [(0.0, {}),
              (0.16, crouched),
              (0.27, _plus(crouched, {"twist": 0.09, "tip": 0.08})),
              (0.36, _plus(crouched, {"twist": -0.09, "tip": -0.08})),
              (0.45, _plus(crouched, {"crouch": 0.02, "lunge": -0.05})),
              (0.6, {})]

    claws = Vector((0.0, 0.55, 0.55))
    vat.bake_vat(obj, [
        vat.Clip("idle", 2.4, lambda t: apply(idle(t)), fps=14.0),
        vat.Clip("move", hop_time, lambda t: apply(hop(t)), speed=3.6, fps=22.0),
        vat.Clip("attack", 0.8, lambda t: apply(_keys(t, pounce)), loop=False, fps=22.0),
        vat.Clip("crouch", 0.6, lambda t: apply(_keys(t, crouch)), loop=False, fps=20.0),
        vat.Clip("appear", 1.0, lambda t: apply(_keys(t, burst)), loop=False, fps=20.0),
        vat.Clip("death", 0.9, lambda t: apply(_keys(t, flop)), loop=False, fps=18.0),
    ], out_dir, sockets=[vat.Socket("strike", "attack", 0.36, lambda: claws),
                         vat.Socket("spring", "crouch", 0.45, lambda: claws)], fps=20.0, drop_bits=DROP)
