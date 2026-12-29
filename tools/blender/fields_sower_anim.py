"""Animations of the Last Sower (fields_sower.py), baked by vat.py as bones (vat.bake_bones).

The pose is a few numbers: how the spine bends and turns, where the hands and the feet are to be. Arms and legs are
solved for those places, so that the beam goes exactly where each blow needs it and the feet stay on the ground. The
hair hangs: it is turned back by as much as the head is bowed. Blender space: front +Y, up +Z; a positive turn about X
lifts what points forwards, a positive one about Z turns to its left.

The clips of its blows are named after the "anim" of the attack definitions (mods/core/fields_sower.gd), their windup
matching the attack's, with a socket where it strikes.
"""

import math

from mathutils import Euler, Matrix, Vector

import army
import fields_sower as model
import vat
from army_anim import _move, _root, _smooth, _turn, _weights

## The windups of the attacks in mods/core/fields_sower.gd and their recoveries, seconds.
SWEEP, SWEEP_END = 1.5, 1.0
FURROW, FURROW_END = 1.4, 1.0
ROWS, ROWS_END = 1.8, 1.1
SEED, SEED_LOOP, SEED_END = 1.3, 0.5, 0.7
MARCH, MARCH_LOOP, MARCH_END = 3.0, 1.2, 1.0
HARVEST, HARVEST_END = 1.4, 3.0
ARRIVAL, ARRIVAL_END = 3.6, 1.2
ROAR = 2.4
DEATH = 4.6
## The walk: its stride and the seconds of a cycle, so the planted foot holds still at this speed.
WALK_STRIDE, WALK_CYCLE = 2.3, 2.4
MARCH_STRIDE = 2.9
## Where the seed leaves its hand (mods/core/fields_sower.gd, "muzzle").
SEED_FROM = Vector((1.7, 3.1, 7.9))


def _between(a, b, at_a, at_b):
    turn = (b - a).rotation_difference(at_b - at_a).to_matrix().to_4x4()
    return Matrix.Translation(at_a) @ turn @ Matrix.Translation(-a)


def _solve(shoulder, target, a, b, pole):
    """The elbow (or knee) and the end of a two-bone limb from `shoulder` to `target`, bent towards `pole`."""
    way = target - shoulder
    far = min(max(way.length, abs(a - b) + 0.02), (a + b) * 0.997)
    u = way.normalized()
    side = pole - u * pole.dot(u)
    side.normalize()
    cos_a = max(-1.0, min(1.0, (a * a + far * far - b * b) / (2.0 * a * far)))
    return shoulder + u * (a * cos_a) + side * (a * math.sqrt(1.0 - cos_a * cos_a)), shoulder + u * far


def animate(obj, out_dir):
    armature = vat.rig(obj, _weights(obj, obj.name))
    joints = army.RIGS[obj.name]["joints"]
    bones = set(army.RIGS[obj.name]["bones"])

    def put(bone, matrix):
        if bone in bones:
            vat.set_bone(armature, bone, matrix)

    def apply(p):
        g = p.get
        root = _root(p)
        hips = root @ _move(g("sx", 0.0), g("sy", 0.0), g("bob", 0.0)) @ _turn(joints["hips"], 0.0, g("lean_side", 0.0),
                                                                             g("hips_yaw", 0.0))
        waist = hips @ _turn(joints["waist"], g("waist", 0.0), g("waist_r", 0.0), g("yaw", 0.0) * 0.5)
        chest = waist @ _turn(joints["chest"], g("chest", 0.0), g("chest_r", 0.0), g("yaw", 0.0) * 0.5)
        neck = chest @ _turn(joints["neck"], g("neck", 0.0), 0.0, g("look", 0.0) * 0.5)
        head = neck @ _turn(joints["head"], g("head", 0.0), g("tilt", 0.0), g("look", 0.0) * 0.5)
        put("hips", hips)
        put("waist", waist)
        put("chest", chest)
        put("neck", neck)
        put("head", head)
        bowed = g("waist", 0.0) + g("chest", 0.0) + g("neck", 0.0) + g("head", 0.0)
        for i in range(model.LOCKS):
            s = 1.0 if i % 2 == 0 else -1.0
            swing = g("hair", 0.0) + g("stir", 0.0) * math.sin(g("wave", 0.0) + i * 1.7)
            # The locks stream forward, after whom it faces; the two across its face part instead, to leave the eyes.
            reach = g("reach", 0.0) * (0.35 if i < 2 else 1.0)
            spread = g("flare", 0.0) + (g("reach", 0.0) * 0.7 if i < 2 else 0.0)
            upper = head @ _turn(joints["hair%d" % i], -bowed * 0.85 + swing + reach, -s * spread)
            put("hair%d" % i, upper)
            put("tress%d" % i, upper @ _turn(joints["tress%d" % i], g("trail", 0.0) + reach * 0.8
                                             + g("stir", 0.0) * math.sin(g("wave", 0.0) + i * 1.7 - 1.2),
                                             -s * g("flare", 0.0) * 0.5))

        # The arms: each hand goes where it is asked, or hangs where the body has carried its shoulder.
        turned = Euler((0.0, 0.0, g("yaw", 0.0) + g("hips_yaw", 0.0) + g("spin", 0.0))).to_matrix()
        for side, s in (("r", 1.0), ("l", -1.0)):
            shoulder, elbow, hand = joints["shoulder_" + side], joints["elbow_" + side], joints["hand_" + side]
            at_shoulder = chest @ shoulder
            hangs = at_shoulder + turned @ (hand - shoulder) \
                + Vector((g("arm_x_" + side, 0.0), g("arm_y_" + side, 0.0), g("arm_z_" + side, 0.0)))
            if side == "r":  # its fingers trail on the ground, not through it
                hangs.z = max(hangs.z, 2.25 + g("rise", 0.0))
            want = hangs.lerp(root @ Vector((g("x_" + side, 0.0), g("y_" + side, 0.0), g("z_" + side, 0.0))),
                              g("grip_" + side, 0.0))
            pole = turned @ Vector((s, -0.9, -0.1))
            at_elbow, at_hand = _solve(at_shoulder, want, (elbow - shoulder).length, (hand - elbow).length, pole)
            put("arm_" + side, _between(shoulder, elbow, at_shoulder, at_elbow))
            fore = _between(elbow, hand, at_elbow, at_hand)
            put("fore_" + side, fore)
            if side == "r":
                put("hand_r", fore @ _turn(hand, g("curl", 0.0)))
            else:
                way = turned @ model.STAFF_WAY
                w = g("aim", 0.0)
                if w:
                    own = root.to_3x3() @ Vector((g("way_x", 0.0), g("way_y", 0.0), g("way_z", 0.0))).normalized()
                    way = way.slerp(own, w) if way.angle(own) < 3.1 else own
                held = Matrix.Translation(at_hand) @ model.STAFF_WAY.rotation_difference(way).to_matrix().to_4x4() \
                    @ Matrix.Translation(-hand)
                drop = g("drop", 0.0)
                if drop:  # the beam leaves the hand and lies down
                    lies = Matrix.Translation(Vector((-3.0, 0.8, 0.45))) @ model.STAFF_WAY.rotation_difference(
                        Vector((-0.45, 0.88, -0.02)).normalized()).to_matrix().to_4x4() @ Matrix.Translation(-hand)
                    a, b = held.decompose(), lies.decompose()
                    held = Matrix.LocRotScale(a[0].lerp(b[0], drop), a[1].slerp(b[1], drop), a[2])
                put("staff", held)
                put("hand_l", held if not drop else fore)

        # The legs: the feet are put where they stand.
        for side, s in (("l", -1.0), ("r", 1.0)):
            hip, knee, ankle = joints["hip_" + side], joints["knee_" + side], joints["ankle_" + side]
            at_hip = hips @ hip
            want = root @ (ankle + Vector((s * g("wide_feet", 0.0) + g("foot_x_" + side, 0.0), g("foot_y_" + side, 0.0),
                                           g("foot_z_" + side, 0.0))))
            at_knee, at_ankle = _solve(at_hip, want, (knee - hip).length, (ankle - knee).length, Vector((s * 0.15, 1.0, 0.0)))
            put("thigh_" + side, _between(hip, knee, at_hip, at_knee))
            put("shin_" + side, _between(knee, ankle, at_knee, at_ankle))
            put("foot_" + side, _move(*(at_ankle - ankle)) @ _turn(ankle, g("toe_" + side, 0.0)))

    def keys(frames):
        """frames = [(time, pose)]: the numbers eased from key to key; a name a key lacks is 0."""
        names = {n for _, k in frames for n in k}

        def at(t):
            for (t0, a), (t1, b) in zip(frames, frames[1:]):
                if t <= t1:
                    f = _smooth((t - t0) / (t1 - t0))
                    return {n: a.get(n, 0.0) + (b.get(n, 0.0) - a.get(n, 0.0)) * f for n in names}
            return {n: frames[-1][1].get(n, 0.0) for n in names}

        return at

    def hand(side, x, y, z):
        return {"grip_" + side: 1.0, "x_" + side: x, "y_" + side: y, "z_" + side: z}

    def aim(x, y, z):
        return {"aim": 1.0, "way_x": x, "way_y": y, "way_z": z}

    # How it carries itself as it wears down: lower, its head hung further.
    worn = [{}, {"waist": -0.14, "bob": -0.35, "head": -0.1, "arm_z_r": -0.2},
            {"waist": -0.26, "chest": -0.1, "bob": -0.75, "head": -0.22, "tilt": 0.16, "lean_side": 0.07}]

    def with_worn(pose, base):
        out = dict(pose)
        for n, v in base.items():
            out[n] = out.get(n, 0.0) + v
        return out

    def idle(t):
        w = math.tau * t / 6.0
        return {"bob": -0.08 * (1 - math.cos(w)), "waist": -0.025 * (1 - math.cos(w)), "chest": 0.035 * math.sin(2 * w),
                "look": 0.5 * math.sin(w) ** 3, "tilt": 0.1 * math.sin(2 * w + 1.0), "head": 0.04 * math.sin(2 * w),
                "stir": 0.06, "wave": w * 2, "arm_y_r": 0.12 * math.sin(w), "curl": 0.14 * math.sin(2 * w),
                "hair": 0.03, "reach": 0.3 + 0.07 * math.sin(2 * w)}

    def foot(u, stride, lift, drag):
        """A foot at `u` of its cycle: back along the ground for the first half, forward again in the second."""
        u %= 1.0
        if u < 0.5:
            return stride * (0.5 - u / 0.5), 0.0, 0.0
        v = (u - 0.5) / 0.5
        arc = math.sin(math.pi * v)
        return stride * (-0.5 + _smooth(v)), lift * arc, -(0.75 if drag else 0.35) * arc

    def walk(t):
        u = (t / WALK_CYCLE) % 1.0
        w = math.tau * u
        ly, lz, lp = foot(u, WALK_STRIDE, 0.75, False)
        ry, rz, rp = foot(u + 0.5, WALK_STRIDE, 0.16, True)  # the right one drags
        return {"foot_y_l": ly, "foot_z_l": lz, "toe_l": lp, "foot_y_r": ry, "foot_z_r": rz, "toe_r": rp,
                "bob": -0.28 - 0.14 * math.cos(2 * w) + 0.1 * math.sin(w), "lean_side": 0.05 * math.sin(w),
                "sx": -0.14 * math.sin(w), "yaw": 0.08 * math.cos(w), "waist": -0.06, "head": 0.05 * math.sin(2 * w),
                "trail": -0.1, "stir": 0.07, "wave": w * 2, "arm_y_r": 0.7 * math.sin(w), "arm_y_l": -0.25 * math.sin(w),
                "reach": 0.26}

    # ------------------------------------------------------------ the blows

    # The beam drawn back to its right, low, then swept across everything in front of it.
    drawn = dict({"yaw": -0.85, "waist": -0.2, "bob": -0.7, "look": 0.55, "head": 0.1, "hair": -0.1, "foot_y_l": 0.3,
                  "arm_y_r": -1.0, "arm_z_r": 0.4},
                 **hand("l", 1.0, -1.9, 4.2), **aim(0.9, -0.42, -0.08))
    ahead = dict({"yaw": 0.1, "waist": -0.42, "chest": -0.12, "bob": -1.35, "trail": -0.4, "foot_y_l": 0.9,
                  "arm_y_r": -0.6, "arm_x_r": 0.6},
                 **hand("l", -0.3, 2.7, 2.7), **aim(0.12, 0.98, -0.15))
    past = dict({"yaw": 0.8, "waist": -0.34, "bob": -1.1, "trail": 0.25, "look": -0.4, "foot_y_l": 0.9,
                 "arm_y_r": 0.5, "arm_x_r": 0.8},
                **hand("l", -3.6, 0.4, 3.0), **aim(-0.93, 0.32, -0.14))
    sweep = keys([(0.0, {}), (0.9, drawn), (SWEEP - 0.2, dict(drawn, yaw=-0.95, bob=-0.8)), (SWEEP, ahead),
                  (SWEEP + 0.2, past), (SWEEP + 0.55, dict(past, yaw=0.9)), (SWEEP + SWEEP_END, {})])

    # The beam lifted over its head and driven into the ground ahead, then dragged back.
    lifted = dict({"waist": 0.2, "chest": 0.16, "bob": 0.1, "head": 0.22, "hair": -0.05, "arm_x_r": 0.9, "arm_y_r": 0.4,
                   "arm_z_r": 1.0},
                  **hand("l", -1.0, 1.2, 9.6), **aim(0.05, 0.25, 0.97))
    driven = dict({"waist": -0.55, "chest": -0.2, "bob": -1.5, "foot_y_l": 1.0, "foot_y_r": -0.5, "trail": -0.35,
                   "head": 0.3, "arm_y_r": -0.6},
                  **hand("l", -0.7, 2.9, 3.0), **aim(0.02, 0.86, -0.52))
    furrow = keys([(0.0, {}), (0.85, lifted), (FURROW - 0.16, dict(lifted, waist=0.24)), (FURROW, driven),
                   (FURROW + 0.35, dict(driven, bob=-1.6)),
                   (FURROW + 0.65, dict(driven, waist=-0.3, **hand("l", -1.1, 0.8, 3.2))), (FURROW + FURROW_END, {})])

    # The one time it stands up straight: that is the warning. Then everything comes down.
    tall = dict({"waist": 0.55, "chest": 0.45, "neck": -0.25, "head": -0.1, "bob": 0.25, "flare": 0.3, "arm_x_r": 2.0,
                 "arm_z_r": 2.4, "curl": -0.4},
                **hand("l", -2.2, 0.0, 10.6), **aim(0.0, 0.1, 1.0))
    down = dict({"waist": -0.65, "chest": -0.25, "bob": -2.0, "wide_feet": 0.3, "flare": 0.55, "trail": -0.3, "head": 0.35,
                 **hand("r", 2.3, 3.4, 2.1)}, **hand("l", -1.3, 2.6, 2.4), **aim(0.0, 0.8, -0.6))
    rows = keys([(0.0, {}), (1.2, tall), (ROWS - 0.18, dict(tall, waist=0.62)), (ROWS, down),
                 (ROWS + 0.45, dict(down, bob=-2.1)), (ROWS + ROWS_END, {})])

    # Seed out of its own ribs, flung high.
    inside = dict({"waist": -0.1, "head": -0.3, "look": 0.3, "chest_r": -0.08}, **hand("r", 0.35, 1.0, 7.0))
    back = dict({"yaw": -0.45, "waist": 0.14, "chest": 0.12, "head": 0.18, "curl": 0.7, "hair": -0.08},
                **hand("r", 3.6, -1.6, 7.6))
    flung = dict({"yaw": 0.25, "waist": -0.2, "bob": -0.45, "curl": -0.6, "trail": -0.2, "foot_y_l": 0.6},
                 **hand("r", SEED_FROM.x, SEED_FROM.y, SEED_FROM.z))
    seed = keys([(0.0, {}), (0.45, inside), (0.65, dict(inside, chest=0.05)), (1.08, back), (SEED, flung)])

    def seed_loop(t):
        u = t / SEED_LOOP
        swing = keys([(0.0, flung), (0.45, back), (0.75, dict(back, waist=0.18)), (1.0, flung)])
        return swing(u)

    seed_end = keys([(0.0, flung), (0.25, dict(flung, waist=-0.28)), (SEED_END, {})])

    # It sets the share to the ground, slowly, bows over it, and then it is not slow.
    set_down = dict({"waist": -0.3, "bob": -0.9, "head": 0.3, "foot_y_l": 0.7, "arm_y_r": 0.2},
                    **hand("l", -0.5, 2.7, 3.4), **aim(0.0, 0.84, -0.54))
    bowed = dict(set_down, waist=-0.42, chest=-0.1, bob=-0.85, head=0.55, neck=0.2, arm_x_r=0.7, arm_y_r=-0.9, arm_z_r=0.5)
    # The long creak first: the beam raised high over the field, so that it is seen coming from anywhere.
    raised = dict({"waist": 0.3, "chest": 0.25, "bob": 0.15, "head": 0.15, "flare": 0.45, "arm_x_r": 1.6,
                   "arm_z_r": 1.6, "curl": -0.3},
                  **hand("l", -1.6, 0.6, 10.4), **aim(-0.2, 0.2, 0.96))
    march = keys([(0.0, {}), (0.9, raised), (1.6, dict(raised, waist=0.36, tilt=0.12)), (2.3, set_down),
                  (MARCH - 0.35, dict(set_down, waist=-0.36)), (MARCH, bowed)])

    def march_loop(t):
        u = (t / MARCH_LOOP) % 1.0
        w = math.tau * u
        ly, lz, lp = foot(u, MARCH_STRIDE, 1.2, False)
        ry, rz, rp = foot(u + 0.5, MARCH_STRIDE, 0.7, False)
        out = dict(bowed, foot_y_l=ly, foot_z_l=lz, toe_l=lp, foot_y_r=ry, foot_z_r=rz, toe_r=rp, trail=-0.7, stir=0.16,
                   wave=w * 3, flare=0.22, yaw=0.14 * math.sin(w), lean_side=0.07 * math.sin(w))
        out["bob"] = -0.8 - 0.3 * math.cos(2 * w)
        out["arm_y_r"] = -0.3 + 1.6 * math.sin(w)  # its free arm swings wide
        out["z_l"] = bowed["z_l"] + 0.18 * math.sin(2 * w)
        return out

    march_end = keys([(0.0, march_loop(0.0)), (0.35, dict(bowed, waist=-0.2, head=0.1)), (MARCH_END, {})])

    # The last cut of the reaping: the beam drawn back low, then the whole of it goes once round. Then it stands spent,
    # hung over its beam, a long while.
    wound = dict({"spin": -1.1, "waist": -0.25, "bob": -1.1, "head": 0.2, "arm_y_r": -0.8, "arm_z_r": 0.6},
                 **hand("l", 0.6, -1.8, 3.6), **aim(0.9, -0.4, -0.1))
    cutting = dict({"waist": -0.45, "chest": -0.15, "bob": -1.6, "flare": 0.5, "trail": -0.45, "wide_feet": 0.25,
                    "arm_y_r": 0.6, "arm_x_r": 1.4, "arm_z_r": 0.8},
                   **hand("l", -3.4, 1.6, 2.6), **aim(-0.8, 0.6, -0.12))
    spent = dict({"waist": -0.6, "chest": -0.25, "bob": -1.9, "head": -0.35, "tilt": 0.18, "arm_y_r": -0.2},
                 **hand("l", -1.6, 2.2, 2.6), **aim(0.0, 0.75, -0.66))
    harvest_keys = keys([(0.0, {}), (0.95, wound), (HARVEST - 0.25, dict(wound, spin=-1.35, bob=-1.25)),
                         (HARVEST, cutting), (HARVEST + 0.35, cutting), (HARVEST + 0.9, spent),
                         (HARVEST + 2.3, dict(spent, bob=-2.05, head=-0.45)), (HARVEST + HARVEST_END, {})])

    def harvest(t):
        out = harvest_keys(t)
        # Once round, most of it just as it strikes. A whole turn is the pose it started from.
        out["spin"] = out.get("spin", 0.0) + math.tau * _smooth((t - HARVEST + 0.22) / 0.55)
        if t > HARVEST + 0.33:
            out["spin"] = out["spin"] - math.tau
        return out

    # It comes up out of the furrows folded double, unbends without any hurry, and only then stands up and strikes.
    under = dict({"rise": -10.5, "waist": -1.1, "chest": -0.5, "bob": -2.6, "head": -0.6, "wide_feet": 0.2},
                 **hand("l", -1.4, 2.0, 2.0), **aim(0.0, 0.2, -0.98))
    out_back = dict(under, rise=-5.6)
    folded = dict(under, rise=-0.4, bob=-2.8)
    looking = dict(folded, waist=-0.9, head=0.55, neck=0.4, look=0.45, **hand("r", 1.9, 3.0, 1.9))
    arrival = keys([(0.0, under), (1.0, out_back), (1.8, folded), (2.3, looking), (2.7, dict(looking, look=-0.4)),
                    (3.35, tall), (ARRIVAL, down), (ARRIVAL + 0.5, dict(down, bob=-2.1)), (ARRIVAL + ARRIVAL_END, {})])

    roaring = dict({"waist": 0.5, "chest": 0.4, "neck": 0.1, "head": 0.3, "bob": 0.2, "flare": 0.85, "hair": 0.15,
                    "arm_x_r": 2.6, "arm_z_r": 1.8, "curl": -0.6}, **hand("l", -4.3, 0.2, 7.2), **aim(-0.55, 0.2, 0.8))
    roar_keys = keys([(0.0, {}), (0.5, dict({"waist": -0.35, "bob": -0.8, "head": -0.35})), (1.0, roaring),
                      (1.8, dict(roaring, waist=0.56)), (ROAR, {})])

    def roar(t):
        out = roar_keys(t)
        shake = _smooth((t - 0.8) / 0.3) * (1.0 - _smooth((t - 1.6) / 0.35))
        out["tilt"] = out.get("tilt", 0.0) + 0.1 * shake * math.sin(t * 30.0)
        out["stir"] = 0.22 * shake
        out["wave"] = t * 24.0
        return out

    # Its knees give, it goes down on its hand, the beam falls from it, and it lies down in the furrow like cut stalks.
    reel = {"waist": 0.3, "chest": 0.2, "head": 0.4, "bob": -0.2, "flare": 0.4, "arm_z_r": 1.4, "arm_x_r": 1.0,
            "foot_y_r": -0.6}
    knees = dict({"waist": -0.4, "bob": -2.3, "head": -0.3, "lean_side": 0.1, "drop": 0.35, "foot_y_r": -0.8,
                  "tilt": 0.25}, **hand("r", 2.2, 2.9, 1.7))
    heap = dict({"waist": -1.05, "chest": -0.55, "neck": -0.1, "bob": -4.1, "head": 0.55, "tilt": 0.5, "lean_side": 0.2,
                 "wide_feet": 0.5, "drop": 1.0, "foot_y_r": -1.0, "foot_y_l": 0.5, "flare": 0.3, "hair": 0.2},
                **hand("r", 2.6, 3.4, 0.9), **hand("l", -2.8, 2.4, 0.7))
    death = keys([(0.0, {}), (0.6, reel), (1.1, dict(reel, waist=0.36, head=0.5)), (2.0, knees),
                  (2.6, dict(knees, waist=-0.5, head=-0.45)), (3.6, heap), (3.85, dict(heap, bob=-3.9)),
                  (4.1, heap), (DEATH, heap)])

    clips, sockets = [], []

    def clip(name, seconds, pose, loop=False, speed=0.0, fps=16.0):
        clips.append(vat.Clip(name, seconds, lambda t: apply(pose(t)), loop=loop, speed=speed, fps=fps))

    speed = round(2.0 * WALK_STRIDE / WALK_CYCLE, 3)
    for n, base in enumerate(worn):
        suffix = "" if n == 0 else "@%d" % (n + 1)
        clip("idle" + suffix, 6.0, lambda t, b=base: with_worn(idle(t), b), loop=True, fps=8.0)
        clip("walk" + suffix, WALK_CYCLE, lambda t, b=base: with_worn(walk(t), b), loop=True, speed=speed, fps=14.0)
    clip("sweep", SWEEP + SWEEP_END, sweep, fps=20.0)
    clip("attack", SWEEP + SWEEP_END, sweep, fps=20.0)
    clip("furrow", FURROW + FURROW_END, furrow, fps=20.0)
    clip("rows", ROWS + ROWS_END, rows, fps=20.0)
    clip("seed", SEED, seed)
    clip("seed_loop", SEED_LOOP, seed_loop, loop=True, fps=24.0)
    clip("seed_end", SEED_END, seed_end)
    clip("harvest", HARVEST + HARVEST_END, harvest, fps=20.0)
    clip("march", MARCH, march, fps=12.0)
    clip("march_loop", MARCH_LOOP, march_loop, loop=True, fps=20.0)
    clip("march_end", MARCH_END, march_end)
    clip("arrival", ARRIVAL + ARRIVAL_END, arrival, fps=14.0)
    clip("roar", ROAR, roar, fps=16.0)
    clip("death", DEATH, death, fps=14.0)
    for name, at, point in (("sweep", SWEEP, (0.0, 7.0, 1.2)), ("attack", SWEEP, (0.0, 7.0, 1.2)),
                            ("furrow", FURROW, (-0.6, 7.0, 0.2)), ("rows", ROWS, (0.0, 6.0, 0.2)),
                            ("seed", SEED, tuple(SEED_FROM)), ("march", MARCH, (-0.5, 6.0, 0.2)),
                            ("arrival", ARRIVAL, (0.0, 5.0, 0.2)), ("harvest", HARVEST, (0.0, 7.0, 1.2))):
        sockets.append(vat.Socket(name, name, at, lambda p=point: Vector(p)))
    vat.bake_bones(obj, armature, clips, out_dir, sockets=sockets)
