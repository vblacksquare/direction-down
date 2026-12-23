"""Animations of the coast's fauna (coast_fauna.py), baked by vat.py. coast_<name>_anim.py call these.

Every part moves as a rigid piece about its joint. Blender space: front +Y, up +Z. A positive turn about X lifts what
points forwards.

`appear` is how each one comes into the world, out of the sand; it ends in the first pose of `idle`.
"""

import math

from mathutils import Matrix, Vector

import army
import vat
from army_anim import IDLE_FPS, _keys, _move, _point, _root, _turn, _weights

# How far the grabber sinks when it lies in wait, metres of the model: the lid's crown and the lure stay above ground.
SUNK = 0.86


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


def hopper(obj, out_dir):
    """Twitches where it stands, goes in hops, and throws itself forward to nip."""
    joints, put = _rig(obj)

    def apply(p):
        body = _move(y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) @ _turn(joints["core"], p.get("pitch", 0.0),
                                                                          p.get("roll", 0.0))
        put("body", body, p)
        put("head", body @ _turn(joints["neck"], p.get("nod", 0.0), 0.0, p.get("look", 0.0)), p)
        put("tail", body @ _turn(joints["tail"], p.get("tail", 0.0)), p)
        for side, s in (("l", -1.0), ("r", 1.0)):
            for n in range(2):
                leg = "leg%d_%s" % (n, side)
                put(leg, body @ _turn(joints[leg], p.get("leg%d" % n, 0.0)), p)
            put("hind_" + side, body @ _turn(joints["hind_" + side], p.get("hind", 0.0)), p)

    def idle(t):
        w = math.tau * t / 1.6
        return {"bob": -0.012 * (1 - math.cos(w)), "look": 0.22 * math.sin(w), "nod": 0.1 * math.sin(3 * w),
                "tail": 0.14 * math.sin(2 * w), "leg0": 0.12 * math.sin(4 * w)}

    def hop(t):
        u = (t / 0.55) % 1.0
        up = math.sin(math.pi * u)
        return {"bob": 0.24 * up - 0.02, "pitch": 0.28 * math.sin(math.tau * u + 0.6), "hind": -0.7 * up,
                "tail": -0.5 * up + 0.3 * (1 - up), "leg0": 0.6 * up, "leg1": 0.45 * up, "nod": -0.12 * up}

    nip = [(0.0, {}),
           (0.18, {"pitch": -0.18, "lunge": -0.14, "bob": -0.05, "hind": 0.3, "tail": 0.5}),
           (0.32, {"pitch": 0.45, "lunge": 0.3, "bob": 0.14, "hind": -0.8, "nod": -0.3, "leg0": 0.9, "tail": -0.5}),
           (0.45, {"pitch": -0.15, "lunge": 0.26, "bob": 0.02, "nod": 0.35}),
           (0.8, {})]
    # Scrabbles up out of the sand, shakes it off and springs.
    dig = [(0.0, {"rise": -0.85, "pitch": 0.7, "hind": 0.4, "leg0": 0.6, "spin": 0.5}),
           (0.16, {"rise": -0.4, "pitch": 0.55, "roll": 0.35, "leg0": -0.4, "leg1": 0.5, "spin": -0.3}),
           (0.28, {"rise": -0.42, "pitch": 0.55, "roll": -0.35, "leg0": 0.5, "leg1": -0.4, "spin": 0.25}),
           (0.48, {"rise": 0.45, "pitch": -0.1, "hind": -0.85, "tail": -0.5, "leg0": 0.7, "leg1": 0.5}),
           (0.66, {"tall": -0.22, "wide": 0.14, "tail": 0.35, "nod": 0.25, "hind": 0.2}),
           (0.85, idle(0.0))]
    socket = _point(obj, 0.7655, (0.0, 0.5, 0.35))
    vat.bake_vat(obj, [
        vat.Clip("idle", 1.6, lambda t: apply(idle(t)), fps=IDLE_FPS),
        vat.Clip("move", 0.55, lambda t: apply(hop(t)), speed=2.6),
        vat.Clip("attack", 0.8, lambda t: apply(_keys(t, nip)), loop=False),
        vat.Clip("appear", 0.85, lambda t: apply(_keys(t, dig)), loop=False),
    ], out_dir, sockets=[vat.Socket("strike", "attack", 0.34, lambda: socket)], fps=20.0)


def grabber(obj, out_dir):
    """Lies buried with its lure up (idle), scuttles (move), and bursts up to seize (attack)."""
    joints, put = _rig(obj)

    def apply(p):
        body = _move(y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) @ _turn(joints["core"], p.get("pitch", 0.0),
                                                                          p.get("roll", 0.0))
        put("body", body, p)
        lid = body @ _turn(joints["hinge"], p.get("lid", 0.0))
        put("lid", lid, p)
        put("lure", lid @ _turn(joints["lure"], p.get("lure", 0.0), p.get("lure_side", 0.0)), p)
        for side, s in (("l", -1.0), ("r", 1.0)):
            upper = body @ _turn(joints["shoulder_" + side], p.get("arm", 0.0), 0.0, -s * p.get("spread", 0.0))
            put("arm_" + side, upper, p)
            put("fore_" + side, upper @ _turn(joints["elbow_" + side], p.get("fore", 0.0), 0.0,
                                              s * p.get("close", 0.0)), p)
            for n in range(2):
                leg = "leg%d_%s" % (n, side)
                put(leg, body @ _turn(joints[leg], p.get("lift_%d_%s" % (n, side), 0.0) * 0.4, -s * p.get(
                    "lift_%d_%s" % (n, side), 0.0), s * p.get("swing_%d_%s" % (n, side), 0.0)), p)

    def idle(t):
        w = math.tau * t / 3.2
        # sunk, the arms folded down out of sight, the lure swaying
        return {"bob": -SUNK + 0.015 * math.sin(2 * w), "arm": -0.9, "fore": -0.5, "lure": 0.14 * math.sin(w),
                "lure_side": 0.22 * math.sin(w * 2 + 1.0)}

    def walk(t):
        u = (t / 0.9) % 1.0
        out = {"bob": 0.05 * abs(math.sin(math.tau * u)), "roll": 0.06 * math.sin(math.tau * u), "lid": 0.05 *
               abs(math.sin(math.tau * u)), "lure": 0.1 * math.sin(2 * math.tau * u), "arm": -0.1 + 0.12 *
               math.sin(math.tau * u)}
        for side, shift in (("l", 0.0), ("r", 0.5)):
            for n in range(2):
                v = math.tau * (u + shift + n * 0.5)
                out["lift_%d_%s" % (n, side)] = 0.35 * max(0.0, math.sin(v))
                out["swing_%d_%s" % (n, side)] = 0.3 * math.cos(v)
        return out

    seize = [(0.0, {"bob": -SUNK * 0.7, "arm": -0.6, "fore": -0.3}),
             (0.55, {"bob": -SUNK * 0.45, "arm": -0.2, "lid": 0.15, "spread": 0.3}),
             (0.9, {"bob": 0.3, "pitch": 0.3, "lid": 0.85, "arm": 0.95, "fore": 0.5, "spread": 0.55, "lure": -0.5}),
             (1.05, {"bob": 0.2, "pitch": -0.18, "lid": 0.25, "arm": 0.2, "fore": -0.35, "spread": -0.25,
                     "close": 0.5, "lunge": 0.2, "lure": 0.4}),
             (1.35, {"bob": 0.04, "lid": 0.1, "arm": 0.05, "close": 0.3}),
             (1.9, {})]
    # The lure comes up through the sand first, then the whole of it heaves out, yawns, snaps and settles back in.
    surface = [(0.0, {"rise": -1.55, "bob": -SUNK, "arm": -0.9, "fore": -0.5}),
               (0.22, {"rise": -0.5, "bob": -SUNK, "arm": -0.9, "fore": -0.5, "lure": 0.35, "lure_side": 0.3}),
               (0.4, {"rise": -0.55, "bob": -SUNK, "arm": -0.9, "fore": -0.5, "lure": -0.2, "lure_side": -0.3,
                      "roll": 0.08}),
               (0.64, {"bob": 0.24, "pitch": 0.2, "lid": 0.7, "arm": 0.75, "fore": 0.45, "spread": 0.45, "lure": -0.4}),
               (0.84, {"bob": 0.16, "pitch": 0.16, "lid": 0.66, "arm": 0.65, "fore": 0.4, "spread": 0.5, "lure": -0.3,
                       "roll": -0.06}),
               (0.98, {"bob": -0.06, "pitch": -0.1, "arm": -0.1, "fore": -0.2, "close": 0.45, "lure": 0.35,
                       "wide": 0.05, "tall": -0.08}),
               (1.2, idle(0.0))]
    socket = _point(obj, 2.0876, (0.0, 1.0, 0.5))
    vat.bake_vat(obj, [
        vat.Clip("idle", 3.2, lambda t: apply(idle(t)), fps=IDLE_FPS),
        vat.Clip("move", 0.9, lambda t: apply(walk(t)), speed=1.6),
        vat.Clip("attack", 1.9, lambda t: apply(_keys(t, seize)), loop=False),
        vat.Clip("appear", 1.2, lambda t: apply(_keys(t, surface)), loop=False),
    ], out_dir, sockets=[vat.Socket("strike", "attack", 1.0, lambda: socket)], fps=20.0)


def spitter(obj, out_dir):
    """Sways on its legs, picks its way, and rears back while the sac swells before it spits."""
    joints, put = _rig(obj)
    mouth = joints["mouth"]

    def apply(p):
        body = _move(y=p.get("lunge", 0.0), z=p.get("bob", 0.0)) @ _turn(joints["core"], p.get("pitch", 0.0),
                                                                          p.get("roll", 0.0))
        put("body", body, p)
        put("mouth", body @ _turn(mouth, p.get("gape", 0.0)), p)
        swell = 1.0 + p.get("swell", 0.0)
        sac = joints["sac"]
        put("sac", body @ Matrix.Translation(sac) @ Matrix.Diagonal((swell, swell, swell, 1.0))
            @ Matrix.Translation(-sac), p)
        for side, s in (("l", -1.0), ("r", 1.0)):
            for n in range(2):
                leg = "leg%d_%s" % (n, side)
                lift = p.get("lift_%d_%s" % (n, side), 0.0)
                # the feet stay where they stand while the body moves over them
                put(leg, _move(z=p.get("bob", 0.0) * 0.35) @ _turn(joints[leg], 0.0, -s * lift,
                                                                   s * p.get("swing_%d_%s" % (n, side), 0.0)), p)

    def idle(t):
        w = math.tau * t / 2.8
        return {"bob": 0.025 * math.sin(w), "roll": 0.04 * math.sin(w), "swell": 0.07 * (1 - math.cos(2 * w)),
                "gape": 0.08 * math.sin(w)}

    def walk(t):
        u = (t / 0.9) % 1.0
        out = {"bob": 0.05 * abs(math.sin(math.tau * u)) - 0.02, "roll": 0.08 * math.sin(math.tau * u),
               "pitch": -0.05, "swell": 0.06 * math.sin(2 * math.tau * u)}
        for n, side, shift in ((0, "l", 0.0), (1, "r", 0.0), (0, "r", 0.5), (1, "l", 0.5)):
            v = math.tau * (u + shift)
            out["lift_%d_%s" % (n, side)] = 0.3 * max(0.0, math.sin(v))
            out["swing_%d_%s" % (n, side)] = 0.24 * math.cos(v)
        return out

    spit = [(0.0, {}),
            (0.45, {"pitch": 0.38, "bob": 0.08, "swell": 0.75, "gape": 0.1, "lunge": -0.08}),
            (0.62, {"pitch": 0.45, "bob": 0.1, "swell": 0.9, "gape": 0.15, "lunge": -0.1}),
            (0.72, {"pitch": -0.5, "bob": -0.08, "swell": -0.25, "gape": -0.2, "lunge": 0.16}),
            (0.95, {"pitch": -0.2, "swell": -0.15, "lunge": 0.06}),
            (1.4, {})]
    # Screws itself up out of the sand, finds its feet and hiccups.
    folded = {"lift_%d_%s" % (n, side): 0.55 for n in range(2) for side in "lr"}
    heave = [(0.0, dict(folded, rise=-2.25, spin=2.2)),
             (0.24, dict(folded, rise=-1.45, spin=1.2, roll=0.18)),
             (0.42, dict(folded, rise=-0.85, spin=0.4, roll=-0.18)),
             (0.6, {"bob": 0.14, "roll": 0.07}),
             (0.74, {"bob": 0.04, "swell": 0.75, "pitch": 0.32, "gape": 0.18}),
             (0.9, {"bob": -0.08, "swell": -0.25, "pitch": -0.35, "gape": -0.22, "lunge": 0.08}),
             (1.1, idle(0.0))]
    socket = _point(obj, 2.05, (0.0, 0.45, 1.8))
    vat.bake_vat(obj, [
        vat.Clip("idle", 2.8, lambda t: apply(idle(t)), fps=IDLE_FPS),
        vat.Clip("move", 0.9, lambda t: apply(walk(t)), speed=1.8),
        vat.Clip("attack", 1.4, lambda t: apply(_keys(t, spit)), loop=False),
        vat.Clip("appear", 1.1, lambda t: apply(_keys(t, heave)), loop=False),
    ], out_dir, sockets=[vat.Socket("strike", "attack", 0.72, lambda: socket)], fps=20.0)
