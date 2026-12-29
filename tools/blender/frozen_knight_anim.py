"""Animations of the Rime Knight (frozen_knight.py), baked by vat.py as bones.

Every part moves as a rigid piece; legs and arms are solved from where the foot and the fist should be, and the blade is
aimed on its own from the fist. A pose is a plain dictionary; the clips blend between a few of them. Blender space:
front +Y, up +Z, its right is +X; a positive turn about X lifts what points forwards.

The clips of the telegraphed attacks are named after the "anim" of the attack definitions (mods/core/frozen_knight.gd),
their windup matching the attack's, with a socket where it strikes. Each has its own stance, held a clear moment.
"""

import math

from mathutils import Matrix, Vector

import army
import vat
from frozen_fauna_anim import Rig, keys, place, step, turn
from frozen_knight import GRIP, TIP

IDLE_TIME = 4.8
WALK_TIME = 1.8
WALK_DUTY = 0.62
WALK_STRIDE = 2.7
ROAR = 2.1
DEATH = 4.2
# [windup, recovery] of the attacks in mods/core/frozen_knight.gd.
ARRIVAL = (3.6, 1.0)
THRUST = (1.1, 0.8)
SWEEP = (1.0, 0.7)
STEP = (1.4, 0.9)
THORNS = (1.4, 0.7)
VOLLEY = (1.2, 0.6)
ATTACK = (0.6, 0.9)
HOLD = (0.4, 0.0)
CLEAVE = (0.75, 2.0)
GUARD = (0.45, 0.05)
# Seconds of the loops of the held blade and of the guard, and of the guard let down.
HOLD_LOOP = 1.2
GUARD_LOOP = 2.0
GUARD_END = 1.6
# Under the ground with all of it.
BURIED = -10.2

BLADE_WAY = (TIP - GRIP).normalized()


class Body:
    def __init__(self, obj):
        self.rig = Rig(obj)
        self.j = army.RIGS[obj.name]["joints"]

    def rest(self):
        j = self.j
        return {"bob": 0.0, "lunge": 0.0, "lean": 0.0, "roll": 0.0, "twist": 0.0, "nod": 0.0, "look": 0.0, "tip": 0.0,
                "hand_r": j["wrist_r"].copy(), "blade": BLADE_WAY.copy(), "hand_l": j["wrist_l"].copy(), "curl_l": 0.0,
                "foot_r": Vector(), "foot_l": Vector(), "pitch_r": 0.0, "pitch_l": 0.0,
                "lift": 0.0, "lift2": 0.0, "spread": 0.0, "rise": 0.0, "fall": 0.0}

    def pose(self, base=None, **changes):
        out = dict(base or self.rest())
        for name, value in changes.items():
            out[name] = Vector(value) if isinstance(value, tuple) else value
        return out

    def apply(self, q):
        rig, j = self.rig, self.j
        rig.root = Matrix.Translation((0.0, 0.0, q["rise"])) @ turn((0.0, 0.9, 0.0), q["fall"])
        move = Matrix.Translation((0.0, q["lunge"], q["bob"]))
        hips = move @ turn(j["hips"], q["lean"] * 0.25, q["roll"] * 0.5, q["twist"] * 0.45)
        chest = move @ turn(j["chest"], q["lean"], q["roll"], q["twist"])
        rig.put("hips", hips)
        rig.put("chest", chest)
        rig.put("head", chest @ turn(j["neck"], q["nod"], q["tip"], q["look"]))
        _, hand = rig.arm("r", chest, q["hand_r"])
        rig.arm("l", chest, q["hand_l"], curl=q["curl_l"])
        # The shortest turn from where the blade hangs, so that it never rolls over between two frames.
        turned = BLADE_WAY.rotation_difference(q["blade"].normalized()).to_matrix()
        rig.put("blade", place(hand, turned, j["wrist_r"]))
        for side, s in (("r", 1.0), ("l", -1.0)):
            rig.leg(side, hips, hips.to_3x3(), q["foot_" + side], q["pitch_" + side])
            # Stiff with frost, it lifts only a little, and never into two flat wings.
            upper = chest @ turn(j["cape_%s1" % side], -q["lift"] * 0.28, -s * q["spread"] * 0.65, 0.0)
            rig.put("cape_%s1" % side, upper)
            rig.put("cape_%s2" % side,
                    upper @ turn(j["cape_%s2" % side], -q["lift2"] * 0.2, -s * q["spread"] * 0.35, 0.0))

    # ------------------------------------------------------------ standing and walking

    def stance(self, worn):
        """How it stands: whole, straight as a duellist; worn down (1, 2), stooped and the point on the ground."""
        j = self.j
        return self.pose(
            lean=(0.0, -0.13, -0.26)[worn], nod=(0.0, 0.05, 0.14)[worn], bob=(0.0, -0.16, -0.36)[worn],
            hand_r=tuple(j["wrist_r"] + Vector(((0.0, 0.0, 0.0), (0.12, 0.3, -0.35), (0.25, 0.55, -0.7))[worn])),
            blade=tuple(Vector((BLADE_WAY, (0.42, 0.55, -0.72), (0.5, 0.68, -0.52))[worn])),
            hand_l=tuple(j["wrist_l"] + Vector(((0.0, 0.0, 0.0), (0.1, 0.45, -0.1), (0.22, 0.85, -0.25))[worn])),
            tip=(0.0, 0.04, 0.12)[worn], roll=(0.0, 0.02, 0.05)[worn])

    def idle(self, t, worn=0):
        time = (IDLE_TIME, 3.6, 2.6)[worn]
        a = math.tau * t / time
        q = self.stance(worn)
        breath = math.sin(a)
        q["bob"] += 0.045 * breath * (1.0 + worn * 0.6)
        q["lean"] += 0.018 * breath * (1.0 + worn)
        q["look"] = 0.14 * math.sin(a) * (0.0 if worn == 2 else 1.0)
        # a head that will not keep still once the harness is split
        q["tip"] += 0.1 * max(0.0, math.sin(a * 3.0)) ** 6 if worn == 2 else 0.0
        q["hand_r"] = q["hand_r"] + Vector((0.0, 0.03 * math.sin(a - 0.7), 0.05 * math.sin(a - 0.7)))
        q["hand_l"] = q["hand_l"] + Vector((0.0, 0.05 * math.sin(a - 1.2), 0.06 * math.sin(a - 1.2)))
        q["lift"] = 0.03 * math.sin(a - 1.0)
        q["lift2"] = 0.06 * math.sin(a - 1.9)
        q["spread"] = 0.015 * math.sin(a - 0.4)
        return q

    def walk(self, t, worn=0):
        time = (WALK_TIME, 1.6, 1.38)[worn]
        u = t / time
        a = math.tau * u
        q = self.stance(worn)
        q["lean"] += -0.07
        q["bob"] += -0.3 + 0.1 * math.cos(2.0 * a)
        q["twist"] = 0.09 * math.sin(a)
        q["roll"] += 0.03 * math.cos(a)
        for side, phase, s in (("r", 0.0, 1.0), ("l", 0.5, -1.0)):
            y, z = step(u + phase, WALK_DUTY, WALK_STRIDE, 0.55)
            rest = self.j["ankle_" + side]
            q["foot_" + side] = Vector((-s * 0.22, -0.1 - rest.y + y, z))
            q["pitch_" + side] = -0.3 * z
        q["hand_l"] = q["hand_l"] + Vector((0.0, 0.45 * math.sin(a), 0.08 * abs(math.sin(a))))
        q["hand_r"] = q["hand_r"] + Vector((0.0, -0.14 * math.sin(a), 0.0))
        q["lift"] = 0.14 + 0.05 * math.sin(2.0 * a)
        q["lift2"] = 0.2 + 0.1 * math.sin(2.0 * a - 1.1)
        q["spread"] = 0.03 + 0.025 * math.sin(2.0 * a - 0.5)
        return q

    # ------------------------------------------------------------ blows

    def sweep(self):
        """The blade drawn far out behind its right side, then carried across everything before it."""
        p, base = self.pose, self.stance(0)
        drawn = p(twist=-0.95, lean=0.06, bob=-0.45, hand_r=(2.55, -1.15, 5.45), blade=(0.85, -0.75, 0.22),
                  hand_l=(-0.9, 1.35, 5.3), look=0.6, foot_r=(0.25, -0.95, 0.0), foot_l=(-0.1, 0.55, 0.0),
                  lift=0.12, spread=0.1)
        cut = p(twist=0.15, lean=-0.3, bob=-0.75, lunge=0.5, hand_r=(0.9, 2.35, 4.35), blade=(0.0, 1.0, -0.18),
                hand_l=(-2.0, -0.4, 4.9), look=0.0, foot_r=(0.0, 0.55, 0.0), foot_l=(-0.2, -0.4, 0.0), lift=0.3,
                lift2=0.3, spread=0.22)
        through = p(cut, twist=1.05, hand_r=(-1.15, 1.35, 4.5), blade=(-1.0, -0.1, -0.05), look=-0.45, lift=0.42,
                    lift2=0.5, spread=0.3)
        w, r = SWEEP
        return [(0.0, base, "line"), (w * 0.45, drawn, "smooth"), (w * 0.84, p(drawn, twist=-1.08), "line"),
                (w - 0.08, p(drawn, twist=-0.45, hand_r=(2.55, 0.9, 4.9), blade=(0.95, 0.45, 0.04), bob=-0.6), "in"),
                (w, cut, "line"), (w + 0.16, through, "out"), (w + 0.42, p(through, bob=-0.6), "smooth"),
                (w + r, base, "smooth")]

    def thrust(self):
        """Low and drawn back, the point level and the free hand laid along it; then all of it goes down the line."""
        p, base = self.pose, self.stance(0)
        coiled = p(bob=-0.85, lunge=-0.45, lean=-0.16, twist=-0.6, hand_r=(1.75, -1.05, 4.75), blade=(-0.03, 1.0, 0.03),
                   hand_l=(-0.35, 1.75, 5.05), look=0.52, nod=0.05, foot_r=(0.1, 0.35, 0.0), foot_l=(-0.15, -0.55, 0.0),
                   lift=0.05, spread=0.06)
        lunged = p(bob=-1.3, lunge=1.7, lean=-0.5, twist=0.45, hand_r=(0.75, 4.55, 4.6), blade=(-0.02, 1.0, -0.06),
                   hand_l=(-2.3, -0.1, 4.3), look=-0.3, nod=0.38, foot_r=(-0.2, 2.1, 0.0), foot_l=(-0.1, -0.5, 0.0),
                   lift=0.75, lift2=0.65, spread=0.16)
        w, r = THRUST
        return [(0.0, base, "line"), (w * 0.5, coiled, "smooth"), (w * 0.86, p(coiled, bob=-0.98, lunge=-0.55), "smooth"),
                (w, lunged, "in"), (w + 0.34, p(lunged, lift=0.35, lift2=0.3, hand_r=(0.75, 4.45, 4.5)), "out"),
                (w + r, base, "smooth")]

    def step_through(self):
        """The blade held upright before its face, it goes down into the ice; it comes up where the ring is."""
        p, base = self.pose, self.stance(0)
        salute = p(hand_r=(0.35, 1.3, 5.3), blade=(0.0, 0.06, 1.0), hand_l=(-0.25, 1.15, 4.95), nod=-0.2, bob=-0.1,
                   foot_r=(-0.45, -0.3, 0.0), foot_l=(0.45, 0.5, 0.0), spread=-0.05)
        gone = p(salute, rise=BURIED, lift=-0.1, spread=-0.12)
        under = p(rise=-3.4, hand_r=(1.15, 0.7, 7.3), blade=(0.15, 0.25, 1.0), hand_l=(-1.9, 0.6, 5.6), nod=0.15,
                  lift=-0.15, lift2=-0.3)
        burst = p(under, rise=0.55, hand_r=(1.3, 0.5, 7.75), lean=0.12, lift=0.55, lift2=0.85, spread=0.3)
        down = p(bob=-1.55, lean=-0.55, hand_r=(1.0, 2.55, 3.55), blade=(0.05, 0.75, -0.65), hand_l=(-2.2, -0.2, 3.9),
                 nod=0.4, foot_r=(0.15, 0.6, 0.0), foot_l=(-0.2, -0.5, 0.0), lift=0.8, lift2=0.5, spread=0.3)
        w, r = STEP
        return [(0.0, base, "line"), (0.42, salute, "smooth"), (0.6, salute, "line"), (w - 0.18, gone, "in"),
                (w - 0.08, p(gone, rise=BURIED), "line"), (w, under, "line"), (w + 0.16, burst, "out"),
                (w + 0.34, down, "in"), (w + 0.6, p(down, lift=0.3, lift2=0.2, spread=0.08), "out"),
                (w + r, base, "smooth")]

    def thorns(self):
        """Both fists on the grip, the point down, raised over its head; driven into the ground as it kneels."""
        p, base = self.pose, self.stance(0)
        raised = p(bob=0.12, lean=0.14, nod=0.2, hand_r=(0.3, 1.25, 7.65), blade=(0.0, 0.22, -1.0),
                   hand_l=(-0.1, 1.2, 7.45), foot_r=(0.2, -0.2, 0.0), foot_l=(-0.2, 0.3, 0.0), lift=0.2, lift2=0.3,
                   spread=0.2)
        driven = p(bob=-1.75, lean=-0.48, nod=0.32, hand_r=(0.3, 2.2, 3.55), blade=(0.0, 0.05, -1.0),
                   hand_l=(0.0, 2.15, 3.75), foot_r=(0.0, 0.75, 0.0), foot_l=(-0.1, -0.85, 0.0), lift=0.7, lift2=0.45,
                   spread=0.34)
        w, r = THORNS
        return [(0.0, base, "line"), (w * 0.5, raised, "smooth"), (w * 0.86, p(raised, hand_r=(0.3, 1.2, 7.85),
                                                                                lean=0.2), "smooth"),
                (w, driven, "in"), (w + 0.36, p(driven, lift=0.25, lift2=0.15, spread=0.16), "out"),
                (w + r, base, "smooth")]

    def volley(self):
        """Bent over until the thorns of its back stand to the sky, then flung open."""
        p, base = self.pose, self.stance(0)
        bent = p(bob=-0.85, lean=-0.85, nod=0.55, hand_r=(1.2, 1.65, 3.7), blade=(0.5, 0.45, -0.75),
                 hand_l=(-0.9, 1.75, 3.6), foot_r=(0.15, 0.3, 0.0), foot_l=(-0.15, -0.35, 0.0), lift=-0.2, lift2=-0.25,
                 spread=-0.1)
        flung = p(bob=0.1, lean=0.3, nod=-0.1, hand_r=(3.2, 0.5, 6.1), blade=(1.0, 0.15, 0.3),
                  hand_l=(-3.2, 0.5, 6.0), foot_r=(0.15, 0.1, 0.0), foot_l=(-0.15, -0.3, 0.0), lift=0.65, lift2=0.7,
                  spread=0.42)
        w, r = VOLLEY
        return [(0.0, base, "line"), (w * 0.55, bent, "smooth"), (w * 0.86, p(bent, lean=-0.95, bob=-0.95), "smooth"),
                (w, flung, "in"), (w + 0.25, p(flung, lift=0.45, lift2=0.4), "out"), (w + r, base, "smooth")]

    def attack(self):
        """Its plain blow: a short backhand, down and across."""
        p, base = self.pose, self.stance(0)
        up = p(twist=-0.5, hand_r=(2.3, -0.2, 6.9), blade=(0.55, -0.35, 0.8), hand_l=(-1.3, 1.1, 4.8), bob=-0.2,
               look=0.3, lift=0.08)
        down = p(twist=0.55, lean=-0.35, bob=-0.7, lunge=0.4, hand_r=(-0.25, 2.25, 3.9), blade=(-0.62, 0.62, -0.48),
                 hand_l=(-2.0, -0.4, 4.4), foot_r=(0.0, 0.7, 0.0), look=-0.25, lift=0.35, lift2=0.3, spread=0.12)
        w, r = ATTACK
        return [(0.0, base, "line"), (w * 0.55, up, "smooth"), (w * 0.72, p(up, twist=-0.62), "line"),
                (w - 0.08, p(up, twist=-0.05, hand_r=(1.7, 1.75, 6.0), blade=(0.15, 0.85, 0.5), bob=-0.45), "in"),
                (w, down, "line"),
                (w + 0.3, p(down, twist=0.7, hand_r=(-0.55, 2.0, 3.6)), "out"), (w + r, base, "smooth")]

    # ------------------------------------------------------------ the held blade and the guard

    def raised(self):
        """Both fists on the grip over its head, the blade back and up: what every held blow waits in."""
        return self.pose(self.stance(0), bob=0.1, lean=0.16, twist=-0.2, nod=-0.05, hand_r=(0.75, 0.15, 8.15),
                         blade=(0.18, -0.55, 0.82), hand_l=(0.2, 0.3, 7.9), foot_r=(0.2, 0.45, 0.0),
                         foot_l=(-0.2, -0.5, 0.0), lift=0.25, lift2=0.3, spread=0.16)

    def hold(self):
        p, base, up = self.pose, self.stance(0), self.raised()
        w, _ = HOLD
        return [(0.0, base, "line"), (w * 0.45, p(up, hand_r=(2.0, 0.6, 6.6), blade=(0.6, -0.2, 0.75)), "smooth"),
                (w, up, "out")]

    def hold_loop(self, t):
        """Held still, but for a tremble of the point: it can come down at any moment."""
        q = dict(self.raised())
        a = math.tau * t / HOLD_LOOP
        q["blade"] = q["blade"] + Vector((0.025 * math.sin(a * 7.0), 0.015 * math.sin(a * 5.0), 0.0))
        q["bob"] += 0.035 * math.sin(a)
        q["lift2"] += 0.05 * math.sin(a - 1.0)
        return q

    def cleave(self):
        """From over its head straight down ahead of it; bent over the blade it stays, open, before it gets up."""
        p, base, up = self.pose, self.stance(0), self.raised()
        high = p(up, lean=0.26, hand_r=(0.7, -0.05, 8.3), blade=(0.15, -0.7, 0.72), bob=0.18)
        down = p(bob=-1.55, lunge=0.9, lean=-0.6, nod=0.35, hand_r=(0.5, 3.4, 3.2), blade=(0.0, 0.82, -0.56),
                 hand_l=(-0.05, 3.15, 3.35), foot_r=(0.1, 1.25, 0.0), foot_l=(-0.2, -0.75, 0.0), lift=0.7, lift2=0.55,
                 spread=0.24)
        spent = p(down, bob=-1.75, nod=0.55, lift=0.15, lift2=0.1, spread=0.05)
        w, r = CLEAVE
        return [(0.0, up, "line"), (w * 0.6, high, "smooth"), (w - 0.1, p(high, hand_r=(0.65, 0.8, 8.05),
                blade=(0.1, 0.1, 0.98)), "in"), (w, down, "line"), (w + 0.3, spent, "out"),
                (w + r * 0.7, p(spent, bob=-1.6), "smooth"), (w + r, base, "smooth")]

    def guarding(self):
        """Side on behind its blade: held upright across its front, the free hand open against its back."""
        return self.pose(self.stance(0), bob=-0.75, lean=-0.08, twist=0.3, nod=0.1, look=-0.2,
                         hand_r=(-0.55, 2.35, 4.75), blade=(0.34, 0.12, 0.93), hand_l=(-0.35, 2.1, 6.3),
                         foot_r=(0.25, 0.65, 0.0), foot_l=(-0.3, -0.65, 0.0), lift=0.12, lift2=0.15, spread=0.3)

    def guard(self):
        base, on = self.stance(0), self.guarding()
        w, r = GUARD
        return [(0.0, base, "line"), (w, on, "out"), (w + r, on, "line")]

    def guard_loop(self, t):
        q = dict(self.guarding())
        a = math.tau * t / GUARD_LOOP
        q["bob"] += 0.05 * math.sin(a * 2.0)
        q["twist"] += 0.05 * math.sin(a)
        q["spread"] += 0.02 * math.sin(a * 2.0 - 0.6)
        return q

    def guard_end(self):
        """Nothing came: the blade sinks to the ground and it stands open over it, before it takes its stance again."""
        p, base, on = self.pose, self.stance(0), self.guarding()
        sunk = p(bob=-1.0, lean=-0.42, nod=0.5, hand_r=(1.9, 1.9, 4.0), blade=(0.35, 0.55, -0.75),
                 hand_l=(-2.3, 0.6, 3.6), foot_r=(0.2, 0.35, 0.0), foot_l=(-0.2, -0.4, 0.0), spread=-0.06)
        return [(0.0, on, "line"), (0.3, sunk, "in"), (GUARD_END - 0.35, p(sunk, bob=-0.9, nod=0.4), "smooth"),
                (GUARD_END, base, "smooth")]

    # ------------------------------------------------------------ coming, roaring, dying

    def arrival(self):
        """Out of the ice it comes: crown first, on one knee with both fists on the blade; it rises and flings it out."""
        p, base = self.pose, self.stance(0)
        knelt = p(bob=-1.85, lean=-0.3, nod=0.55, hand_r=(0.3, 2.0, 3.9), blade=(0.0, 0.05, -1.0),
                  hand_l=(0.0, 1.95, 4.1), foot_r=(0.0, 0.75, 0.0), foot_l=(-0.1, -0.85, 0.0), lift=0.3, lift2=0.25,
                  spread=0.1)
        looks = p(knelt, nod=-0.05)
        stands = p(bob=0.05, lean=0.08, hand_r=(1.0, 1.45, 5.0), blade=(0.0, 0.2, 1.0), hand_l=(-1.7, 0.2, 4.2),
                   nod=-0.1, spread=0.05)
        flung = p(bob=-0.55, lean=-0.18, twist=0.35, hand_r=(3.1, 1.1, 4.4), blade=(0.85, 0.35, -0.4),
                  hand_l=(-2.8, -0.2, 4.7), nod=0.1, lift=0.75, lift2=0.85, spread=0.4, foot_r=(0.25, 0.4, 0.0),
                  foot_l=(-0.25, -0.4, 0.0))
        w, r = ARRIVAL
        return [(0.0, p(knelt, rise=BURIED), "line"), (0.5, p(knelt, rise=-6.5), "out"),
                (0.9, p(knelt, rise=-6.2), "line"), (2.0, knelt, "smooth"), (2.45, looks, "smooth"),
                (3.15, stands, "smooth"), (w - 0.14, p(stands, lean=0.14), "line"), (w, flung, "in"),
                (w + 0.45, p(flung, lift=0.4, lift2=0.35, spread=0.2), "out"), (w + r, base, "smooth")]

    def roar(self):
        p, base = self.pose, self.stance(0)
        curled = p(bob=-0.75, lean=-0.5, nod=0.5, hand_r=(0.9, 1.7, 4.6), blade=(-0.35, 0.3, -0.88),
                   hand_l=(-0.4, 1.6, 5.1), foot_r=(0.2, 0.15, 0.0), foot_l=(-0.2, -0.2, 0.0), spread=-0.08)
        open_ = p(bob=0.05, lean=0.32, nod=0.45, hand_r=(3.15, 0.55, 5.5), blade=(0.8, 0.15, -0.6),
                  hand_l=(-3.1, 0.55, 5.4), foot_r=(0.3, 0.2, 0.0), foot_l=(-0.3, -0.2, 0.0), lift=0.6, lift2=0.75,
                  spread=0.45)
        return [(0.0, base, "line"), (0.5, curled, "smooth"), (0.72, p(curled, lean=-0.56), "line"),
                (0.92, open_, "in"), (1.5, p(open_, lean=0.36, lift2=0.6), "smooth"), (ROAR, base, "smooth")]

    def death(self):
        """It falls to a knee on its blade, holds there, and goes over onto its face."""
        p, worn = self.pose, self.stance(2)
        reel = p(worn, lean=0.16, nod=0.3, lunge=-0.3, hand_l=(-2.0, 0.3, 5.6), lift=0.2)
        knee = p(bob=-1.9, lean=-0.25, nod=0.5, hand_r=(0.75, 2.1, 4.2), blade=(0.0, 0.1, -1.0),
                 hand_l=(-1.2, 1.1, 2.6), foot_r=(0.0, 0.8, 0.0), foot_l=(-0.1, -0.85, 0.0), lift=0.25, lift2=0.2,
                 spread=0.12)
        sag = p(knee, lean=-0.42, nod=0.75, roll=0.05)
        over = p(knee, fall=-1.45, bob=-0.25, lean=0.0, nod=0.1, hand_r=(2.7, 0.3, 5.2), blade=(1.0, 0.0, 0.3),
                 hand_l=(-2.7, 0.3, 5.2), foot_r=(0.15, -0.55, 0.2), foot_l=(-0.15, 0.55, 0.1), pitch_r=-1.35, pitch_l=-1.35, lift=-1.0, lift2=-0.9, spread=0.2, rise=-0.6)
        return [(0.0, worn, "line"), (0.45, reel, "out"), (1.3, knee, "in"), (1.55, p(knee, bob=-2.0), "out"),
                (2.5, sag, "smooth"), (3.35, over, "in"), (3.55, p(over, rise=-0.35, lift=-0.8), "out"),
                (DEATH, p(over, lift=-0.95, lift2=-0.85), "in")]


def animate(obj, out_dir):
    body = Body(obj)

    def clip(pose):
        return lambda t: body.apply(pose(t))

    def timed(frames):
        return lambda t: keys(t, frames)

    clips = [vat.Clip("idle", IDLE_TIME, clip(lambda t: body.idle(t)), fps=15.0)]
    for worn, suffix in ((0, ""), (1, "@2"), (2, "@3")):
        time = (WALK_TIME, 1.6, 1.38)[worn]
        if worn:
            clips.append(vat.Clip("idle" + suffix, (3.6, 2.6)[worn - 1],
                                  clip(lambda t, w=worn: body.idle(t, w)), fps=15.0))
        clips.append(vat.Clip("walk" + suffix, time, clip(lambda t, w=worn: body.walk(t, w)),
                              speed=round(WALK_STRIDE / (WALK_DUTY * time), 3), fps=20.0))
    sockets = []
    for name, (windup, recover), frames in (("arrival", ARRIVAL, body.arrival()), ("thrust", THRUST, body.thrust()),
                                             ("sweep", SWEEP, body.sweep()), ("step", STEP, body.step_through()),
                                             ("thorns", THORNS, body.thorns()), ("volley", VOLLEY, body.volley()),
                                             ("attack", ATTACK, body.attack()), ("hold", HOLD, body.hold()),
                                             ("cleave", CLEAVE, body.cleave()), ("guard", GUARD, body.guard())):
        clips.append(vat.Clip(name, windup + recover, clip(timed(frames)), loop=False, fps=24.0))
        point = Vector((0.0, -1.3, 6.7)) if name == "volley" else Vector((0.0, 3.5, 2.0))
        sockets.append(vat.Socket(name, name, windup, lambda p=point: p))
    clips.append(vat.Clip("hold_loop", HOLD_LOOP, clip(body.hold_loop), fps=24.0))
    clips.append(vat.Clip("guard_loop", GUARD_LOOP, clip(body.guard_loop), fps=15.0))
    clips.append(vat.Clip("guard_end", GUARD_END, clip(timed(body.guard_end())), loop=False, fps=20.0))
    clips.append(vat.Clip("roar", ROAR, clip(timed(body.roar())), loop=False, fps=20.0))
    clips.append(vat.Clip("death", DEATH, clip(timed(body.death())), loop=False, fps=20.0))
    vat.bake_bones(obj, body.rig.armature, clips, out_dir, sockets=sockets)
