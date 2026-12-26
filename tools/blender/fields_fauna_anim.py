"""Animations of the fauna of the Barren Fields (fields_fauna.py), baked by vat.py. fields_<name>_anim.py call these.

Both walk on a bird's or a locust's leg: the foot is put where it stands and the knee and hock are solved for it, so
nothing slides. Blender space: front +Y, up +Z. A positive turn about X lifts what points forwards.

`appear` is how each one comes up out of the furrow; it ends in the first pose of `idle`.
"""

import math

from mathutils import Matrix, Vector

import army
import vat
from army_anim import IDLE_FPS, _keys, _move, _root, _smooth, _turn, _weights

FORWARD = Vector((0.0, 1.0, 0.0))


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


def _between(a, b, at_a, at_b):
    """The move that takes the segment a-b of the rest pose to at_a-at_b."""
    turn = (b - a).rotation_difference(at_b - at_a).to_matrix().to_4x4()
    return Matrix.Translation(at_a) @ turn @ Matrix.Translation(-a)


def _leg(joints, put, p, side, pelvis, offset, pitch=0.0):
    """Sets the three parts of a leg so that the foot is at its rest place plus `offset`, tipped by `pitch`."""
    hip, knee = joints["hip_" + side], joints["knee_" + side]
    hock = joints["hock_" + side]
    # The foot's rest point: under the toes, straight down from where the model was built.
    foot = Vector((hock.x + (0.02 if side == "r" else -0.02), joints["foot_y"], 0.08))
    target = foot + offset
    ankle = Matrix.Translation(target) @ Matrix.Rotation(pitch, 4, "X") @ Matrix.Translation(-foot)
    at_hip = pelvis @ hip
    want = ankle @ hock
    a, b = (knee - hip).length, (hock - knee).length
    way = want - at_hip
    far = min(max(way.length, abs(a - b) + 0.01), (a + b) * 0.995)
    u = way.normalized()
    pole = FORWARD - u * FORWARD.dot(u)
    pole.normalize()
    cos_a = max(-1.0, min(1.0, (a * a + far * far - b * b) / (2.0 * a * far)))
    at_knee = at_hip + u * (a * cos_a) + pole * (a * math.sqrt(1.0 - cos_a * cos_a))
    at_hock = at_hip + u * far
    put("thigh_" + side, _between(hip, knee, at_hip, at_knee), p)
    put("shin_" + side, _between(knee, hock, at_knee, at_hock), p)
    put("foot_" + side, _move(*(at_hock - want)) @ ankle, p)


def _step(u, stride, lift):
    """Where a walking foot is at `u` of its cycle (0..1): on the ground going back at an even pace for the first half,
    in the air coming forward for the second. Returns (offset, pitch)."""
    u %= 1.0
    if u < 0.5:
        return Vector((0.0, stride * (0.5 - u / 0.5), 0.0)), 0.0
    w = (u - 0.5) / 0.5
    return Vector((0.0, stride * (-0.5 + _smooth(w)), lift * math.sin(math.pi * w))), -0.8 * math.sin(math.pi * w)


# ---------------------------------------------------------------- the locust

STRIDE_L, CYCLE_L = 0.86, 0.56
## The pounce: its blow lands POUNCE_AT seconds in, the last POUNCE_AIR of them in the air (mods/core/fields_fauna.gd).
POUNCE_AT, POUNCE_AIR, POUNCE_HIGH = 1.35, 0.7, 3.2


def locust(obj, out_dir):
    """Rubs its forearms and waits, skitters on bent legs, jabs with the spear, and leaps high to come down on it."""
    joints, put = _rig(obj)
    joints["foot_y"] = 0.08

    def apply(p):
        lean = p.get("lean", 0.0)
        hips = joints["hips"]
        body = _move(p.get("sway_x", 0.0), p.get("lunge", 0.0), p.get("bob", 0.0)) \
            @ _turn(hips, lean, p.get("roll", 0.0), p.get("twist", 0.0))
        pelvis = _move(p.get("sway_x", 0.0), p.get("lunge", 0.0) * 0.7, p.get("bob", 0.0)) \
            @ _turn(hips, lean * 0.3, p.get("roll", 0.0) * 0.5, p.get("twist", 0.0) * 0.4)
        put("torso", body, p)
        belly = pelvis @ _turn(joints["belly"], p.get("belly", 0.0), 0.0, p.get("belly_side", 0.0))
        put("belly", belly, p)
        neck = body @ _turn(joints["neck"], p.get("nod", 0.0), p.get("tip", 0.0), p.get("look", 0.0))
        put("head", neck, p)
        hood = body @ _turn(joints["neck"], p.get("nod", 0.0) * 0.4, p.get("tip", 0.0) * 0.4, p.get("look", 0.0) * 0.4)
        put("hood", hood @ _turn(joints["hood"], p.get("hood", 0.0)), p)
        for side, s in (("l", -1.0), ("r", 1.0)):
            put("feeler_" + side, neck @ _turn(joints["feeler_" + side], p.get("feeler", 0.0) + p.get("feeler_" + side, 0.0),
                                               s * p.get("feelers_out", 0.0)), p)
            put("wing_" + side, body @ _turn(joints["wing_" + side], -p.get("wing_up", 0.0), -s * p.get("wing", 0.0),
                                             s * p.get("wing", 0.0) * 0.8), p)
            upper = body @ _turn(joints["shoulder_" + side], p.get("arm", 0.0) + p.get("arm_" + side, 0.0),
                                 s * p.get("arm_out", 0.0))
            put("arm_" + side, upper, p)
            put("fore_" + side, upper @ _turn(joints["elbow_" + side], p.get("fore", 0.0) + p.get("fore_" + side, 0.0),
                                              0.0, s * p.get("fore_yaw", 0.0) + p.get("rub", 0.0)), p)
            small = body @ _turn(joints["sshoulder_" + side], p.get("sarm_" + side, 0.0), s * p.get("sout_" + side, 0.0))
            put("sarm_" + side, small, p)
            low = small @ _turn(joints["selbow_" + side], p.get("sfore_" + side, 0.0))
            put("sfore_" + side, low, p)
            if side == "r":
                # The spear keeps its own tilt whatever the arm does: a positive `spear` tips its point forwards.
                held = low @ joints["spear"]
                stab = p.get("stab", 0.0)
                put("spear", _move(*(held - joints["spear"])) @ _move(y=stab, z=p.get("spear_up", 0.0))
                    @ _turn(joints["spear"], -p.get("spear", 0.0), p.get("spear_roll", 0.0), p.get("spear_yaw", 0.0)), p)
            step, pitch = p.get("step_" + side, (Vector(), 0.0))
            tuck = p.get("tuck", 0.0)
            offset = step + Vector((s * p.get("wide_feet", 0.0), p.get("foot_" + side, 0.0) - 0.2 * tuck, 0.55 * tuck))
            _leg(joints, put, p, side, pelvis, offset, pitch - 0.9 * tuck)

    def idle(t):
        w = math.tau * t / 2.8
        rub = math.sin(6 * w) * max(0.0, math.sin(w)) ** 2  # now and then it rubs its arms together
        return {"bob": -0.018 * (1 - math.cos(2 * w)), "lean": -0.015 * (1 - math.cos(2 * w)), "look": 0.2 * math.sin(w),
                "nod": 0.05 * math.sin(3 * w), "feeler_l": 0.14 * math.sin(3 * w), "feeler_r": 0.14 * math.sin(3 * w + 2.0),
                "belly": 0.09 * math.sin(4 * w), "rub": 0.1 * rub, "fore_l": 0.07 * rub, "fore_r": -0.07 * rub,
                "sarm_l": 0.06 * math.sin(2 * w)}

    def walk(t):
        u = (t / CYCLE_L) % 1.0
        w = math.tau * u
        return {"step_l": _step(u, STRIDE_L, 0.22), "step_r": _step(u + 0.5, STRIDE_L, 0.22),
                "bob": -0.09 + 0.05 * abs(math.sin(w)), "lean": -0.2, "twist": 0.09 * math.sin(w),
                "roll": 0.05 * math.cos(w), "nod": 0.16, "feeler": -0.25 + 0.1 * math.sin(2 * w),
                "belly": 0.12 * math.sin(2 * w), "belly_side": 0.12 * math.sin(w), "arm": 0.06 * math.sin(2 * w),
                "sarm_l": 0.25 * math.sin(w), "spear": 0.18, "spear_up": 0.12, "sarm_r": -0.08 * math.sin(w), "wing": 0.04 * abs(math.sin(w))}

    jab = [(0.0, {}),
           (0.28, {"twist": -0.45, "lean": 0.1, "lunge": -0.12, "sarm_r": -0.7, "sfore_r": 0.5, "spear": 1.15, "spear_yaw": 0.3, "stab": -0.3,
                   "spear_up": 0.2, "look": 0.3, "arm": 0.15, "feeler": -0.3, "bob": -0.05}),
           (0.42, {"twist": 0.4, "lean": -0.34, "lunge": 0.3, "sarm_r": 0.85, "sfore_r": 0.2, "spear": 1.55, "spear_yaw": 0.42, "stab": 0.45,
                   "spear_up": 0.12, "nod": 0.2, "arm": -0.2, "foot_r": 0.2, "bob": -0.12, "look": -0.2, "wing": 0.3}),
           (0.6, {"twist": 0.3, "lean": -0.26, "lunge": 0.24, "sarm_r": 0.7, "sfore_r": 0.2, "spear": 1.5, "spear_yaw": 0.4, "stab": 0.3,
                  "foot_r": 0.2, "bob": -0.09}),
           (1.0, {})]

    crouch = {"bob": -0.3, "lean": -0.32, "nod": 0.45, "arm": -0.25, "arm_out": 0.25, "sarm_r": 0.9, "sfore_r": 0.9,
              "spear": 1.25, "spear_up": 0.35, "stab": -0.15, "feeler": -0.6, "belly": -0.2, "wide_feet": 0.1,
              "sarm_l": -0.3}
    soar = {"lean": -0.15, "tuck": 1.0, "wing": 1.15, "wing_up": 0.5, "arm": 0.5, "arm_out": 0.65, "sarm_r": 1.9,
            "sfore_r": 0.7, "spear": 2.25, "spear_up": 0.5, "nod": -0.35, "feeler": -0.9, "belly": 0.45, "sout_l": 0.6}
    stuck = {"bob": -0.4, "lean": -0.55, "lunge": 0.2, "sarm_r": 0.45, "sfore_r": -0.1, "spear": 2.75, "spear_yaw": -0.3, "stab": 0.55,
             "spear_up": -0.05, "nod": 0.5, "arm": 0.25, "arm_out": 0.3, "feeler": 0.5, "belly": -0.35, "wide_feet": 0.16,
             "wing": 0.5, "wide": 0.07, "tall": -0.07}
    off = POUNCE_AT - POUNCE_AIR
    pounce_keys = [(0.0, {}), (0.3, crouch), (off - 0.02, dict(crouch, bob=-0.36, belly=-0.3)),
                   (off + 0.14, dict(soar, tuck=0.7)), (off + 0.34, soar), (POUNCE_AT - 0.18, dict(soar, spear=2.6, stab=0.2)),
                   (POUNCE_AT, stuck), (POUNCE_AT + 0.35, dict(stuck, bob=-0.36, wing=0.2)),
                   (POUNCE_AT + 0.7, {"bob": -0.12, "lean": -0.2, "sarm_r": 0.3, "spear": 0.9, "stab": 0.2}),
                   (POUNCE_AT + 0.9, {})]

    def pounce(t):
        out = _keys(t, pounce_keys)
        if off < t < POUNCE_AT:
            u = (t - off) / POUNCE_AIR
            out["rise"] = POUNCE_HIGH * 4.0 * u * (1.0 - u)
        if 0.3 < t < off:
            out["belly_side"] = 0.16 * math.sin(t * 46.0)  # a shiver before it goes: watch for it
            out["feeler_l"] = 0.2 * math.sin(t * 30.0)
        return out

    # Bursts out of the furrow with its wings open, drops on bent legs, folds its arms.
    out_of = [(0.0, {"rise": -2.6, "tuck": 1.0, "wing": 0.2, "spear": 0.1}),
              (0.22, {"rise": -0.9, "tuck": 0.8, "wing": 0.9, "wing_up": 0.4, "tall": 0.12, "wide": -0.08}),
              (0.45, {"rise": 0.75, "tuck": 0.75, "wing": 1.25, "wing_up": 0.6, "arm_out": 0.7, "sarm_r": 1.2, "spear": 0.5,
                      "nod": -0.3, "feeler": -0.6, "sout_l": 0.7, "spin": 0.3}),
              (0.68, {"bob": -0.34, "lean": -0.3, "wing": 0.7, "arm": 0.2, "nod": 0.45, "wide": 0.1, "tall": -0.12,
                      "wide_feet": 0.12, "belly": -0.3, "feeler": 0.4}),
              (0.86, {"bob": 0.04, "wing": 0.15, "nod": -0.12, "tall": 0.04}),
              (1.05, idle(0.0))]

    socket = Vector((0.45, 1.25, 0.1))
    vat.bake_vat(obj, [
        vat.Clip("idle", 2.8, lambda t: apply(idle(t)), fps=IDLE_FPS),
        vat.Clip("move", CYCLE_L, lambda t: apply(walk(t)), speed=round(2.0 * STRIDE_L / CYCLE_L, 3)),
        vat.Clip("attack", 1.0, lambda t: apply(_keys(t, jab)), loop=False, fps=24.0),
        vat.Clip("pounce", pounce_keys[-1][0], lambda t: apply(pounce(t)), loop=False, fps=24.0),
        vat.Clip("appear", 1.05, lambda t: apply(_keys(t, out_of)), loop=False),
    ], out_dir, sockets=[
        vat.Socket("strike", "attack", 0.42, lambda: socket),
        vat.Socket("land", "pounce", POUNCE_AT, lambda: socket),
    ], fps=20.0, drop_bits=(2, 2))


# ---------------------------------------------------------------- the cockerel

STRIDE_C, CYCLE_C = 0.92, 0.62
## The crow takes hold CROW_AT seconds after it begins (mods/core/fields_fauna.gd).
CROW_AT = 1.45


def cockerel(obj, out_dir):
    """Stands with jerks of its head, stalks behind its wheel, kicks with its claws, throws its head back to crow."""
    joints, put = _rig(obj)
    joints["foot_y"] = 0.04

    def apply(p):
        hips = joints["hips"]
        lean = p.get("lean", 0.0)
        body = _move(p.get("sway_x", 0.0), p.get("lunge", 0.0), p.get("bob", 0.0)) \
            @ _turn(hips, lean, p.get("roll", 0.0), p.get("twist", 0.0))
        pelvis = _move(p.get("sway_x", 0.0), p.get("lunge", 0.0) * 0.8, p.get("bob", 0.0)) \
            @ _turn(hips, lean * 0.4, p.get("roll", 0.0) * 0.6, p.get("twist", 0.0) * 0.5)
        chest = body
        swell = 1.0 + p.get("puff", 0.0)
        put("torso", chest, p)
        put("pelvis", pelvis, p)
        put("flap", pelvis @ _turn(joints["flap"], p.get("flap", 0.0)), p)
        tail = pelvis @ _turn(joints["tail"], -p.get("tail", 0.0), 0.0, p.get("tail_side", 0.0))
        if p.get("fan", 0.0):
            tail = tail @ Matrix.Translation(joints["tail"]) @ Matrix.Diagonal((1.0, 1.0, 1.0 + p["fan"], 1.0)) \
                @ Matrix.Translation(-joints["tail"])
        put("tail", tail, p)
        base = joints["neck"]
        neck = chest @ _move(y=p.get("poke", 0.0), z=p.get("rear", 0.0)) \
            @ _turn(base, p.get("neck", 0.0), 0.0, p.get("look", 0.0) * 0.4)
        if swell != 1.0:  # the throat swells
            neck = neck @ Matrix.Translation(base) @ Matrix.Diagonal((swell, swell, 1.0 + p.get("puff", 0.0) * 0.4, 1.0)) \
                @ Matrix.Translation(-base)
        put("neck", neck, p)
        head = neck @ _turn(joints["head"], p.get("nod", 0.0), p.get("tip", 0.0), p.get("look", 0.0) * 0.6)
        put("head", head, p)
        put("jaw", head @ _turn(joints["jaw"], -p.get("gape", 0.0)), p)
        put("comb", head @ _turn(joints["comb"], p.get("comb", 0.0), p.get("comb_side", 0.0)), p)
        for side, s in (("l", -1.0), ("r", 1.0)):
            upper = chest @ _turn(joints["shoulder_" + side], p.get("arm_" + side, 0.0), s * p.get("out_" + side, 0.0),
                                  s * p.get("in_" + side, 0.0))
            put("arm_" + side, upper, p)
            low = upper @ _turn(joints["elbow_" + side], p.get("fore_" + side, 0.0), 0.0, s * p.get("bend_" + side, 0.0))
            put("fore_" + side, low, p)
            if side == "r":
                put("hook", low @ _turn(joints["hook"], p.get("hook", 0.0), 0.0, p.get("hook_yaw", 0.0)), p)
                put("pauldron", upper, p)
            else:
                # The wheel stays square to the front whatever the arm does: it is what hits are stopped by.
                held = low @ joints["shield"]
                put("shield", _move(*(held - joints["shield"]))
                    @ _turn(joints["shield"], p.get("shield", 0.0), 0.0, p.get("shield_yaw", 0.0)), p)
            step, pitch = p.get("step_" + side, (Vector(), 0.0))
            kick = p.get("kick_" + side, 0.0)
            tuck = p.get("tuck", 0.0)
            offset = step + Vector((s * p.get("wide_feet", 0.0), p.get("foot_" + side, 0.0) + 0.85 * kick - 0.1 * tuck,
                                    1.0 * kick + 0.5 * tuck))
            _leg(joints, put, p, side, pelvis, offset, pitch + 1.0 * kick - 0.8 * tuck)

    def jerk(t, period, points):
        """A bird's head: still, then somewhere else at once."""
        u = (t / period) % 1.0 * len(points)
        i = int(u)
        f = _smooth(min(1.0, (u - i) / 0.16))
        return points[i - 1] + (points[i] - points[i - 1]) * f

    def idle(t):
        w = math.tau * t / 3.2
        return {"bob": -0.016 * (1 - math.cos(2 * w)), "lean": -0.015 * (1 - math.cos(2 * w)),
                # turned some twenty degrees all the while, so that one mad round eye is always on the one before it
                "look": 0.38 + jerk(t, 3.2, [0.0, 0.2, 0.14, -0.06, -0.14]), "tip": jerk(t, 3.2, [0.0, 0.0, 0.28, -0.05, -0.22]),
                "nod": jerk(t, 3.2, [0.0, -0.05, 0.1, 0.0, 0.08]), "tail": 0.06 * math.sin(w),
                "arm_r": 0.05 * math.sin(2 * w), "hook": 0.08 * math.sin(2 * w + 1.0), "arm_l": 0.03 * math.sin(2 * w),
                "puff": 0.03 * (1 - math.cos(3 * w)), "comb_side": 0.05 * math.sin(4 * w)}

    def walk(t):
        u = (t / CYCLE_C) % 1.0
        w = math.tau * u
        # The head stays where it was while the body goes on under it, then darts forward: twice a cycle.
        dart = (2.0 * u) % 1.0
        hold = 0.11 * (0.5 - dart / 0.7) if dart < 0.7 else 0.11 * (-0.5 + _smooth((dart - 0.7) / 0.3))
        return {"step_l": _step(u, STRIDE_C, 0.27), "step_r": _step(u + 0.5, STRIDE_C, 0.27),
                "bob": -0.1 + 0.05 * abs(math.sin(w)), "lean": -0.2, "twist": 0.1 * math.sin(w),
                "roll": 0.045 * math.cos(w), "poke": hold, "neck": 0.04, "look": 0.24, "nod": 0.16, "tail": 0.12 + 0.07 * math.sin(2 * w),
                "tail_side": 0.1 * math.sin(w), "arm_l": 0.22, "fore_l": 0.18, "shield_yaw": 0.12,
                "arm_r": -0.3 * math.sin(w), "hook": 0.15, "comb": 0.07 * math.sin(2 * w), "flap": 0.25 * math.sin(2 * w)}

    kick = [(0.0, {}),
            (0.22, {"bob": -0.12, "lean": 0.05, "arm_r": -0.6, "fore_r": 0.5, "kick_r": 0.14, "sway_x": -0.12,
                    "arm_l": 0.2, "nod": 0.1, "look": 0.2, "hook": -0.4, "tail": 0.2}),
            (0.42, {"bob": 0.06, "lean": 0.34, "lunge": 0.12, "kick_r": 0.95, "sway_x": -0.16, "arm_r": -1.0, "out_r": 0.4,
                    "arm_l": 0.45, "out_l": 0.3, "neck": -0.2, "nod": -0.3, "gape": 0.45, "tail": 0.5, "fan": 0.2,
                    "comb": -0.2}),
            (0.55, {"bob": 0.04, "lean": 0.24, "lunge": 0.14, "kick_r": 0.8, "sway_x": -0.14, "arm_r": -0.8, "out_r": 0.3,
                    "arm_l": 0.35, "gape": 0.35, "nod": -0.2}),
            (0.75, {"bob": -0.14, "lean": -0.22, "lunge": 0.16, "foot_r": 0.25, "arm_r": 0.6, "fore_r": 0.5, "hook": 0.6,
                    "nod": 0.2, "twist": 0.35}),
            (1.1, {})]

    # Its chest fills and it rises on its claws; then the head goes back and the beak opens: that is the time to stop it.
    drawn = {"bob": 0.09, "lean": 0.16, "rear": 0.04, "neck": 0.2, "nod": -0.3, "puff": 0.28, "out_r": 0.7, "arm_r": -0.35,
             "out_l": 0.5, "arm_l": -0.1, "shield_yaw": 0.7, "tail": 0.5, "fan": 0.4, "comb": 0.1, "hook": -0.3}
    call = {"bob": 0.12, "lean": 0.3, "rear": 0.1, "neck": 0.55, "nod": 0.6, "gape": 0.85, "puff": 0.34, "out_r": 1.15,
            "arm_r": -0.5, "fore_r": 0.4, "out_l": 0.85, "arm_l": -0.2, "shield_yaw": 1.0, "tail": 0.8, "fan": 0.55,
            "comb": -0.25, "hook": -0.5}
    crow_keys = [(0.0, {}), (0.25, {"bob": -0.14, "lean": -0.24, "neck": -0.3, "nod": -0.2, "arm_l": 0.3, "arm_r": 0.3}),
                 (0.7, drawn), (1.0, call), (CROW_AT, dict(call, gape=1.0, puff=0.12, neck=0.4, nod=0.45)),
                 (CROW_AT + 0.25, {"lean": -0.14, "neck": -0.15, "nod": -0.15, "gape": 0.2, "tail": 0.3, "out_r": 0.3}),
                 (CROW_AT + 0.6, {})]

    def crow(t):
        out = _keys(t, crow_keys)
        if 0.95 < t < CROW_AT:
            out["comb_side"] = 0.2 * math.sin(t * 55.0)
            out["tip"] = 0.07 * math.sin(t * 40.0)
            out["gape"] += 0.12 * math.sin(t * 34.0)
        return out

    reel = [(0.0, {}),
            (0.12, {"lean": 0.42, "lunge": -0.2, "bob": -0.08, "neck": 0.3, "nod": 0.45, "tip": 0.35, "gape": 0.6, "arm_r": 0.8,
                    "out_r": 0.8, "arm_l": 0.3, "out_l": 0.6, "foot_r": -0.25, "tail": -0.3, "comb": -0.3}),
            (0.34, {"lean": -0.38, "bob": -0.34, "neck": -0.42, "nod": -0.5, "tip": -0.3, "look": 0.5, "arm_r": 0.2,
                    "out_r": 0.3, "out_l": 0.2, "foot_r": -0.25, "comb": 0.3}),
            (0.55, {"lean": -0.28, "bob": -0.24, "neck": -0.2, "nod": -0.2, "tip": 0.25, "look": -0.4, "foot_r": -0.15}),
            (0.9, {})]

    # Comes up out of the furrow crouched, leaps clear, shakes itself and lifts its head.
    out_of = [(0.0, {"rise": -2.9, "tuck": 1.0, "lean": -0.3, "neck": -0.4, "arm_l": 0.3}),
              (0.24, {"rise": -1.0, "tuck": 0.9, "lean": -0.15, "tall": 0.1, "wide": -0.06, "out_r": 0.4, "out_l": 0.3}),
              (0.48, {"rise": 0.6, "tuck": 0.6, "out_r": 1.3, "arm_r": -0.4, "out_l": 1.0, "shield_yaw": 0.8, "tail": 0.7,
                      "fan": 0.4, "neck": 0.3, "nod": 0.3, "gape": 0.6, "spin": -0.35}),
              (0.7, {"bob": -0.3, "lean": -0.3, "neck": -0.35, "nod": -0.2, "out_r": 0.5, "out_l": 0.3, "wide": 0.08,
                     "tall": -0.1, "wide_feet": 0.1, "comb": 0.35, "tail": -0.2}),
              (0.88, {"bob": 0.02, "nod": 0.1, "tip": 0.4, "comb_side": -0.3, "look": 0.3, "neck": 0.1}),
              (1.0, {"tip": -0.3, "comb_side": 0.25, "look": -0.2}),
              (1.15, idle(0.0))]

    socket = Vector((0.36, 1.15, 0.95))
    mouth = Vector((0.0, 0.6, 2.35))
    vat.bake_vat(obj, [
        vat.Clip("idle", 3.2, lambda t: apply(idle(t)), fps=IDLE_FPS),
        vat.Clip("move", CYCLE_C, lambda t: apply(walk(t)), speed=round(2.0 * STRIDE_C / CYCLE_C, 3)),
        vat.Clip("attack", 1.1, lambda t: apply(_keys(t, kick)), loop=False, fps=24.0),
        vat.Clip("crow", crow_keys[-1][0], lambda t: apply(crow(t)), loop=False, fps=20.0),
        vat.Clip("stagger", 0.9, lambda t: apply(_keys(t, reel)), loop=False),
        vat.Clip("appear", 1.15, lambda t: apply(_keys(t, out_of)), loop=False),
    ], out_dir, sockets=[
        vat.Socket("strike", "attack", 0.42, lambda: socket),
        vat.Socket("crow", "crow", CROW_AT, lambda: mouth),
    ], fps=20.0, drop_bits=(2, 2))
