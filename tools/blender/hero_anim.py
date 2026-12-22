"""The hero as a skinned model with its animations (used by hero.py).

skinned() turns the built hero (many objects on one skeleton, the polearm parented to the left hand, the hair
on its own bone chains) into one mesh skinned to one skeleton, in the rest pose. author() writes the
animations as NLA tracks on that skeleton, one per animation; the glTF export turns each track into one
animation.

The animations are posed procedurally, with no constraints: every frame says what the body does (hips,
spine, head), where the feet stand, and where the polearm is (the left hand's grip, the way the blade
points, the way its edge faces). Poser solves the bones from that: the legs and arms by two-bone IK with
an explicit direction for each knee and elbow, the left hand carrying the polearm, the right one taking the
shaft at whatever turn of the fist is easiest on its wrist. Each frame is keyed as plain bone transforms.

Rig space: the hero faces +Y, up is +Z, the hero's right is +X (".L" bones are on -X).
"""
import math

import bpy
from mathutils import Matrix, Quaternion, Vector

FPS = 30
SPINE = ("spine", "chest", "neck", "head")
SIDES = (("L", -1), ("R", 1))
UP = Vector((0.0, 0.0, 1.0))
FWD = Vector((0.0, 1.0, 0.0))


def _ss(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- one skinned mesh

def _polearm_bone(rig, hero):
    """Where the polearm's own bone goes, in rest space: at the left hand's grip, along the shaft."""
    left, right = hero._fist_frame(rig, "L")[0], hero._fist_frame(rig, "R")[0]
    undo = hero._bone_deform(rig, "hand.L").inverted()
    return undo @ left, undo @ (left + (left - right).normalized() * 0.1)


def _add_hair_bones(rig, hero):
    """The hair's chains (rest space, see hero.hair) and the spheres that keep it off the head and
    shoulders become bones of the hero's skeleton, under the head; the polearm gets a bone under the left
    hand."""
    hair = bpy.data.objects["hair"]
    flat = list(hair["hair_chains"])
    chains = [[Vector(flat[(k * 4 + j) * 3:(k * 4 + j) * 3 + 3]) for j in range(4)] for k in range(len(flat) // 12)]
    view_layer = hero._view_layer()
    flat = list(bpy.data.objects["jeans"]["rag_chains"])
    rags = [[Vector(flat[(k * 3 + j) * 3:(k * 3 + j) * 3 + 3]) for j in range(3)] for k in range(len(flat) // 9)]
    head, tail = _polearm_bone(rig, hero)
    for o in view_layer.objects:
        o.select_set(o == rig)
    view_layer.objects.active = rig
    with bpy.context.temp_override(active_object=rig, object=rig, selected_objects=[rig], view_layer=view_layer):
        bpy.ops.object.mode_set(mode="EDIT")
        _hair_edit_bones(rig, hero, chains)
        _rag_edit_bones(rig, hero, rags)
        b = rig.data.edit_bones.new("polearm")
        b.head, b.tail = head, tail
        b.parent = rig.data.edit_bones["hand.L"]
        bpy.ops.object.mode_set(mode="OBJECT")
    for b in rig.pose.bones:
        b.rotation_mode = "XYZ"
    return len(chains)


def _hair_edit_bones(rig, hero, chains):
    eb = rig.data.edit_bones
    root = eb.new("hair_root")
    root.head, root.tail = hero.HEAD_C, hero.HEAD_C + Vector((0.0, 0.0, 0.06))
    root.parent = eb["head"]
    for k, joints in enumerate(chains):
        parent = root
        for j in range(3):
            b = eb.new("hair_%d_%d" % (k, j))
            b.head, b.tail = joints[j], joints[j + 1]
            b.parent = parent
            b.use_connect = j > 0
            parent = b
    for name, bone, centre in hero.HAIR_COLLIDERS:
        b = eb.new(name)
        b.head, b.tail = centre, centre + Vector((0.0, 0.0, 0.04))
        b.parent = eb[bone]


def _rag_edit_bones(rig, hero, chains):
    """The bones of the torn strips of the jeans, and the spheres in the shin they swing against."""
    eb = rig.data.edit_bones
    for k, joints in enumerate(chains):
        parent = eb["shin.R"]
        for j in range(2):
            b = eb.new("rag_%d_%d" % (k, j))
            b.head, b.tail = joints[j], joints[j + 1]
            b.parent = parent
            b.use_connect = j > 0
            parent = b
    for i, z in enumerate(hero.RAG_COLLIDERS):
        b = eb.new("rag_col_%d" % i)
        b.head = hero._leg_axis(z)
        b.tail = b.head + Vector((0.0, 0.0, 0.04))
        b.parent = eb["shin.R"]


def skinned(rig, hero, name="player"):
    """Joins every mesh of the hero into one, in the rest pose, skinned to rig (the pose it stands in is
    kept as the rig's pose). Their modifiers other than the skeleton's (thickness, bevels) are applied; the
    polearm, parented to the left hand, is moved to rest space and bound wholly to its own bone under that
    hand; the hair and the jeans' torn strips get their chains. Returns the mesh object."""
    _add_hair_bones(rig, hero)
    view_layer = hero._view_layer()
    coll = rig.users_collection[0]
    sources = []
    for o in [o for o in view_layer.objects if o.type == "MESH"]:
        if o.parent == rig and o.parent_type == "BONE":
            sources.append((o, hero._bone_deform(rig, o.parent_bone).inverted() @ o.matrix_world, o.parent_bone))
        else:
            arm = [m for m in o.modifiers if m.type == "ARMATURE"]
            if not arm:
                print("[hero] %s is not skinned: left out" % o.name)
                continue
            for m in arm:
                m.show_viewport = False
            sources.append((o, o.matrix_world.copy(), None))
    view_layer.update()
    dg = view_layer.depsgraph
    pieces = []
    for o, m, bone in sources:
        groups = [g.name for g in o.vertex_groups]
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(m)
        p = bpy.data.objects.new(o.name + "_rest", me)
        coll.objects.link(p)
        if len(p.vertex_groups) == 0:
            for g in groups:
                p.vertex_groups.new(name=g)
        if bone:
            own = "polearm" if o.name.startswith("pole_") else bone
            p.vertex_groups.new(name=own).add(list(range(len(me.vertices))), 1.0, "REPLACE")
        if o.name == "hair" and "head" in p.vertex_groups:  # the hair hangs on its own chains
            p.vertex_groups.remove(p.vertex_groups["head"])
        pieces.append(p)
    for o, _m, _b in sources:
        bpy.data.objects.remove(o, do_unlink=True)
    view_layer.update()
    for o in pieces:
        o.select_set(True)
    view_layer.objects.active = pieces[0]
    with bpy.context.temp_override(active_object=pieces[0], object=pieces[0], selected_objects=pieces,
                                   selected_editable_objects=pieces, view_layer=view_layer):
        bpy.ops.object.join()
    obj = pieces[0]
    obj.name = name
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    mod = obj.modifiers.new("rig", "ARMATURE")
    mod.object = rig
    return obj


# ---------------------------------------------------------------- posing one frame

def _rot(axis, degrees):
    return Matrix.Rotation(math.radians(degrees), 3, axis)


def _basis_of(x, y):
    """A rotation whose second axis is y and whose first is as close to x as that allows."""
    y = y.normalized()
    x = (x - y * x.dot(y)).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


def _frame_at(point, aim, edge):
    """The polearm's frame at a grip: the shaft along Y (toward the blade), the edge along X."""
    m = _basis_of(edge, aim).to_4x4()
    m.translation = point
    return m


def _at(rotation, point):
    m = rotation.to_4x4()
    m.translation = point
    return m


class Stance:
    """The fighting stance the hero was built in, as far as posing needs it: every bone's own transform
    (the fists among them) and how each hand sits on the shaft."""

    def __init__(self, rig, hero):
        pb = rig.pose.bones
        self.basis = {b.name: b.matrix_basis.copy() for b in pb}
        self.hips = pb["hips"].location.copy()
        left, right = hero._fist_frame(rig, "L")[0], hero._fist_frame(rig, "R")[0]
        d = (left - right).normalized()  # up the shaft
        edge = -(UP - d * UP.dot(d)).normalized()
        self.gap = (left - right).length  # between the two grips
        self.polearm = _frame_at(left, d, edge).inverted() @ pb["polearm"].matrix
        self.grip = {"L": _frame_at(left, d, edge).inverted() @ pb["hand.L"].matrix,
                     "R": _frame_at(right, d, edge).inverted() @ pb["hand.R"].matrix}
        self.stance = hero.STANCE
        self.hand = {}  # which way each side's fingers and palm face in the rest pose
        for side, s in SIDES:
            _wrist, down, _across, palm = hero._hand_frame(s)
            self.hand[side] = (down, palm)
        self.butt_to_grip = hero.BUTT + self.gap  # along the shaft to the left hand's grip
        self.fingers = ("thumb",) + tuple(hero.FINGERS)


class Poser:
    """Solves the skeleton for one frame's parameters (see neutral())."""

    def __init__(self, rig, hero):
        self.stance = Stance(rig, hero)
        bones = rig.data.bones
        self.order = [b.name for b in bones]  # parents come first
        self.parent = {b.name: b.parent.name if b.parent else None for b in bones}
        self.rest = {b.name: b.matrix_local.copy() for b in bones}
        self.length = {b.name: b.length for b in bones}
        self.prev = {}  # the last frame's choices, so fists don't flip between frames

    def _place(self, mats, name, basis=None):
        """Where a bone is, given its parent: its rest offset, then its own transform."""
        parent = self.parent[name]
        if basis is None:
            basis = self.stance.basis[name]
        if parent is None:
            return self.rest[name] @ basis
        return mats[parent] @ self.rest[parent].inverted() @ self.rest[name] @ basis

    def _rest_head(self, name):
        return self.rest[name].translation

    def _bend(self, upper, lower, end, s, target, pole, slack=0.002):
        """Two-bone IK: where the middle joint and the end are for a limb starting at s, reaching for
        target, bent toward the direction pole. A limb asked for more than it reaches stops `slack` short
        of straight. Returns (joint, end, hinge axis)."""
        a, b = self.length[upper], self.length[lower]
        n = target - s
        dist = max(abs(a - b) + 0.01, min(a + b - slack, n.length))
        n.normalize()
        p = (pole - n * pole.dot(n)).normalized()
        x = (a * a - b * b + dist * dist) / (2 * dist)
        y = math.sqrt(max(0.0, a * a - x * x))
        return s + n * x + p * y, s + n * dist, p.cross(n).normalized()

    def _limb_rotation(self, bone, child, direction, hinge, rest_pole):
        """The world rotation of a limb bone pointing along direction and bending about hinge."""
        rest_dir = self._rest_head(child) - self._rest_head(bone)
        rest_hinge = rest_pole.cross(rest_dir).normalized()
        turn = _basis_of(hinge, direction) @ _basis_of(rest_hinge, rest_dir).transposed()
        return turn @ self.rest[bone].to_3x3()

    def _shoulder(self, mats, side, target):
        """The collarbone, raised and pushed toward a target the arm has to stretch for."""
        name, upper = "shoulder." + side, "upper_arm." + side
        m = self._place(mats, name)
        mats[name] = m
        joint = self._place(mats, upper).translation
        reach = self.length[upper] + self.length["forearm." + side]
        k = _ss(0.75, 1.1, (target - joint).length / reach)
        if k > 0.0:
            here = (joint - m.translation).normalized()
            turn = here.rotation_difference((target - m.translation).normalized())
            angle = min(turn.angle * 0.6 * k, math.radians(28))
            r = Matrix.Rotation(angle, 3, turn.axis) if angle > 1e-4 else Matrix.Identity(3)
            mats[name] = _at(r @ m.to_3x3(), m.translation)

    def _arm_joints(self, mats, side, wrist, pole, slack=0.002):
        s = self._place(mats, "upper_arm." + side).translation
        return (s,) + self._bend("upper_arm." + side, "forearm." + side, "hand." + side, s, wrist, pole, slack)

    def _set_arm(self, mats, side, s, elbow, wrist, hinge, hand_rot):
        """Poses upper arm, forearm and hand; the forearm takes half of the hand's twist, so the wrist
        does not wring."""
        upper, lower, hand = "upper_arm." + side, "forearm." + side, "hand." + side
        back = -FWD
        mats[upper] = _at(self._limb_rotation(upper, lower, elbow - s, hinge, back), s)
        rot = self._limb_rotation(lower, hand, wrist - elbow, hinge, back)
        if hand_rot is not None:
            neutral_hand = rot @ self.rest[lower].to_3x3().inverted() @ self.rest[hand].to_3x3()
            q = (neutral_hand.inverted() @ hand_rot).to_quaternion()
            twist = 2 * math.atan2(q.y, q.w)
            twist = math.atan2(math.sin(twist), math.cos(twist))
            # Counted on from the last frame: wrapping from 180 to -180 degrees would flip the forearm between two
            # keys, and the polearm in the hand would loop over the hero's head on its way from one to the other.
            last = self.prev.get("twist." + side, 0.0)
            twist += 2 * math.pi * round((last - twist) / (2 * math.pi))
            self.prev["twist." + side] = twist
            axis = (wrist - elbow).normalized()
            rot = Matrix.Rotation(twist * 0.5, 3, axis) @ rot
        else:
            hand_rot = rot @ self.rest[lower].to_3x3().inverted() @ self.rest[hand].to_3x3()
        mats[lower] = _at(rot, elbow)
        mats[hand] = _at(hand_rot, wrist)

    def _discomfort(self, side, elbow, wrist, hinge, hand_rot):
        """How bent and wrung a wrist is (0: easy)."""
        lower, hand = "forearm." + side, "hand." + side
        rot = self._limb_rotation(lower, hand, wrist - elbow, hinge, -FWD)
        neutral_hand = rot @ self.rest[lower].to_3x3().inverted() @ self.rest[hand].to_3x3()
        q = (neutral_hand.inverted() @ hand_rot).to_quaternion()
        twist = 2 * math.atan2(q.y, q.w)
        twist = abs(math.atan2(math.sin(twist), math.cos(twist)))
        bend = (wrist - elbow).angle(hand_rot @ Vector((0.0, 1.0, 0.0)))
        return max(0.0, bend - 0.35) ** 2 * 2.0 + max(0.0, twist - 1.2) ** 2 * 0.5 + bend * 0.15 + twist * 0.05

    def solve(self, p):
        """Every bone's matrix (rig space) for the frame p."""
        st = self.stance
        mats = {}
        hips_rest = self.rest["hips"].to_3x3()
        basis = st.basis["hips"].copy()
        lean, twist, tilt = p["hip_rot"]
        basis = Matrix.Rotation(math.radians(twist), 4, "Y") @ Matrix.Rotation(math.radians(lean), 4, "X") \
            @ Matrix.Rotation(math.radians(tilt), 4, "Z")
        basis.translation = st.hips + hips_rest.inverted() @ p["hip"]
        mats["hips"] = self._place(mats, "hips", basis)
        for n in SPINE:
            lean, twist, tilt = p[n]
            basis = Matrix.Rotation(math.radians(twist), 4, "Y") @ Matrix.Rotation(math.radians(lean), 4, "X") \
                @ Matrix.Rotation(math.radians(tilt), 4, "Z")
            mats[n] = self._place(mats, n, basis)

        self._left_arm(mats, p)
        if p.get("cast.R"):
            self._reach(mats, p, "R")
        elif p["hold.R"]:
            release = p.get("release", 0.0)
            if release <= 0.0:
                self._rear_hand(mats, p)
            elif release >= 1.0:
                self._free_arm(mats, p)
            else:  # letting go: from the hand on the shaft to the arm swinging free
                held, free = dict(mats), dict(mats)
                self._rear_hand(held, p)
                self._free_arm(free, p)
                for n in ("shoulder.R", "upper_arm.R", "forearm.R", "hand.R"):
                    a, b = held[n], free[n]
                    mats[n] = Matrix.LocRotScale(a.translation.lerp(b.translation, release),
                                                 a.to_quaternion().slerp(b.to_quaternion(), release), None)
        else:
            self._free_arm(mats, p)
        if p.get("ghost.on", 0.0) > 0.0:
            p = self._ghost_hand(mats, p)
        for side in ("L", "R"):
            if p.get("brace." + side, 0.0) > 0.5:
                p = self._on_chest(mats, p, side)
        for side in ("L", "R"):  # an arm made to reach while the polearm is somewhere else
            k = p.get("point." + side, 0.0)
            if k > 0.0 and not (side == "R" and p.get("cast.R")):
                self._point(mats, p, side, k)
        free = p.get("free", 0.0)
        if free > 0.0:  # thrown: the polearm leaves the hands and flies its own way
            aim = p["free.aim"].normalized()
            flying = _frame_at(p["free.grip"], aim, _basis_of(p["free.edge"], aim).col[0]) @ self.stance.polearm
            held = mats["polearm"]
            mats["polearm"] = Matrix.LocRotScale(held.translation.lerp(flying.translation, free),
                                                 held.to_quaternion().slerp(flying.to_quaternion(), free), None)
        for side, s in SIDES:
            self._leg(mats, p, side, s)
        for name in self.order:
            if name not in mats:
                mats[name] = self._place(mats, name)
        return mats

    def _left_arm(self, mats, p):
        """The left hand carries the polearm: its place and turn are the polearm's. Held in reverse (the
        thumb toward the butt), the hand faces the other way along the shaft, as a lowered arm carries a
        polearm with its blade behind."""
        st = self.stance
        aim = p["aim"].normalized()
        edge = _basis_of(p["edge"], aim).col[0]
        held = -aim if p.get("reverse") else aim  # where the thumb points
        hang = p.get("hang")  # the arm let down from the shoulder, the polearm going where the hand is
        swap = 0.0 if hang is not None else p.get("swap", 0.0)
        back = aim * ((st.gap - p["slide"]) * swap)  # swapped: the left hand drops back along the shaft
        if hang is None:
            grip = p["grip"] + p["hip"] - back
            self._shoulder(mats, "L", (_frame_at(grip, held, edge) @ st.grip["L"]).translation)
        else:
            mats["shoulder.L"] = self._place(mats, "shoulder.L")
            reach = self.length["upper_arm.L"] + self.length["forearm.L"]
            wrist_at = self._place(mats, "upper_arm.L").translation + hang.normalized() * reach * p["straight"]
        free = p["roll_free"]
        best = None
        for k in range(-12, 13):
            roll = free * k / 12
            turned = Matrix.Rotation(math.radians(roll), 3, aim) @ edge
            if hang is None:
                hand = _frame_at(grip, held, turned) @ st.grip["L"]
            else:
                hand = _frame_at(Vector(), held, turned) @ st.grip["L"]
                hand.translation = wrist_at
            s, elbow, wrist, hinge = self._arm_joints(mats, "L", hand.translation, p["elbow.L"])
            cost = self._discomfort("L", elbow, wrist, hinge, hand.to_3x3())
            cost += (roll / 90.0) ** 2 * 0.15 + ((roll - self.prev.get("roll.L", roll)) / 40.0) ** 2
            if best is None or cost < best[0]:
                best = (cost, roll, s, elbow, wrist, hinge, hand)
            if free == 0.0:
                break
        _cost, roll, s, elbow, wrist, hinge, hand = best
        self.prev["roll.L"] = roll
        self._set_arm(mats, "L", s, elbow, wrist, hinge, hand.to_3x3())
        # where the polearm really is (the arm may fall short of what was asked)
        self.pole = hand.copy()
        self.pole.translation = wrist
        self.pole = self.pole @ st.grip["L"].inverted()
        if p.get("reverse"):  # the hand's frame looks down the shaft: the polearm's own looks up it
            self.pole = _frame_at(self.pole.translation, aim, edge)
        choke = 0.0 if hang is not None else p.get("choke", 0.0)
        # the polearm sits by the leading hand; the hands taken toward the butt, it comes out the other way
        self.pole.translation = self.pole.translation + back + aim * choke
        mats["polearm"] = self.pole @ st.polearm

    def _rear_hand(self, mats, p):
        """The right hand takes the shaft behind the left one: the fist turns about the shaft, and slides
        a little, to where its wrist is easiest and the arm reaches."""
        st = self.stance
        aim = self.pole.col[1].xyz.normalized()
        edge = self.pole.col[0].xyz.normalized()
        left = self.pole.translation - aim * p.get("choke", 0.0)  # the leading hand's grip
        wanted = st.gap - p["slide"]
        swap = p.get("swap", 0.0)
        behind = wanted * (1.0 - swap)  # swapped, the right hand is the leading one
        over = UP - aim * UP.dot(aim)  # passing the other hand, it goes over the shaft
        over = over.normalized() * (0.1 * math.sin(math.pi * swap)) if over.length > 1e-3 else Vector()
        self._shoulder(mats, "R", (_frame_at(left - aim * behind + over, aim, edge) @ st.grip["R"]).translation)
        reach = self.length["upper_arm.R"] + self.length["forearm.R"]
        best = None
        for slip in (0.0, -0.03, 0.03, -0.06, 0.06, -0.09, -0.12):
            gap = behind + slip
            for k in range(36):
                roll = k * 10.0
                hand = _frame_at(left - aim * gap + over, aim, Matrix.Rotation(math.radians(roll), 3, aim) @ edge) \
                    @ st.grip["R"]
                s, elbow, wrist, hinge = self._arm_joints(mats, "R", hand.translation, p["elbow.R"])
                short = max(0.0, (hand.translation - s).length - reach + 0.004)
                cost = self._discomfort("R", elbow, wrist, hinge, hand.to_3x3()) + short * 60 + (slip / 0.08) ** 2 * 0.3
                if "roll.R" in self.prev:
                    turned = math.radians(roll - self.prev["roll.R"])
                    cost += math.atan2(math.sin(turned), math.cos(turned)) ** 2 * 2.0
                    cost += ((slip - self.prev["slip.R"]) / 0.05) ** 2 * 0.4
                if best is None or cost < best[0]:
                    best = (cost, roll, slip, s, elbow, wrist, hinge, hand)
        _cost, roll, slip, s, elbow, wrist, hinge, hand = best
        self.prev["roll.R"], self.prev["slip.R"] = roll, slip
        self._set_arm(mats, "R", s, elbow, wrist, hinge, hand.to_3x3())

    def _free_arm(self, mats, p):
        """The right arm off the polearm: swung from the shoulder (forward +), held out, the elbow bent."""
        swing, out, bend = p["arm.R"]
        m = self._place(mats, "shoulder.R")
        mats["shoulder.R"] = m
        s = self._place(mats, "upper_arm.R").translation
        chest = mats["chest"].to_3x3() @ self.rest["chest"].to_3x3().inverted()
        upper = chest @ _rot("X", swing) @ _rot("Y", -out) @ -UP
        fore = chest @ _rot("X", swing + bend) @ _rot("Y", -out * 0.3) @ -UP
        elbow = s + upper * self.length["upper_arm.R"]
        wrist = elbow + fore * self.length["forearm.R"]
        hinge = upper.cross(fore).normalized()
        self._set_arm(mats, "R", s, elbow, wrist, hinge, None)

    def _on_chest(self, mats, p, side):
        """The frame with the reach of `side`'s arm (wrist, fingers, palm) taken as given in the rest pose and
        carried along with the chest, so a fist held at the hip stays there as the torso twists and leans."""
        chest = mats["chest"]
        turn = chest.to_3x3() @ self.rest["chest"].to_3x3().inverted()
        pivot = self.rest["chest"].translation
        return dict(p, **{"wrist." + side: chest.translation + turn @ (p["wrist." + side] - pivot),
                          "fingers." + side: turn @ p["fingers." + side], "palm." + side: turn @ p["palm." + side]})

    def _ghost_hand(self, mats, p):
        """The ghost hand out on the line of the right arm: `ghost` says where, as (yaw degrees to the left
        of forward, elevation, metres from the real shoulder). The real arm is held out along that line as
        far as it goes, so it is straight (the hand pulled in closer than the arm reaches bends it), the
        palm to the ghost hand as when the bolt is thrown; the polearm's rear-hand point is the ghost hand.
        Taken from where the torso is, not from where the hero stood in the rest pose. `ghost.on` blends
        what this decides with what the frame itself says (wrist.R, fingers.R, palm.R, free.grip). Returns
        the frame with those replaced."""
        on = min(1.0, p["ghost.on"])
        yaw, elev, dist = math.radians(p["ghost"][0]), math.radians(p["ghost"][1]), p["ghost"][2]
        toward = Vector((-math.sin(yaw) * math.cos(elev), math.cos(yaw) * math.cos(elev), math.sin(elev)))
        reach = self.length["upper_arm.R"] + self.length["forearm.R"]
        stretch = min(reach + 0.01, dist - 0.15)  # a little more than it reaches: straight, not just near
        scratch = dict(mats)
        scratch["shoulder.R"] = self._place(scratch, "shoulder.R")
        for _ in range(4):  # the collarbone lifts toward what the arm stretches for: that moves the shoulder
            s = self._place(scratch, "upper_arm.R").translation
            self._shoulder(scratch, "R", s + toward * stretch)
        s = self._place(scratch, "upper_arm.R").translation
        hand = s + toward * dist
        fingers = (toward + Vector((0.0, 0.0, 0.6))).normalized()
        palm = (toward - fingers * toward.dot(fingers)).normalized()
        aim = p["free.aim"].normalized()
        return dict(p, **{"wrist.R": p["wrist.R"].lerp(s + toward * stretch, on),
                          "fingers.R": p["fingers.R"].lerp(fingers, on), "palm.R": p["palm.R"].lerp(palm, on),
                          "open.R": p["open.R"] + (0.8 - p["open.R"]) * on,
                          "free.grip": p["free.grip"].lerp(hand + aim * self.stance.gap, on)})

    def _point(self, mats, p, side, k):
        """The arm `k` of the way from what it was doing (on the shaft, or swinging free) to reaching as
        _reach says; the fingers open by k of what the reach asks."""
        reaching = dict(mats)
        self._reach(reaching, p, side)
        for n in ("shoulder.", "upper_arm.", "forearm.", "hand."):
            a, b = mats[n + side], reaching[n + side]
            mats[n + side] = Matrix.LocRotScale(a.translation.lerp(b.translation, k),
                                                a.to_quaternion().slerp(b.to_quaternion(), k), None)
        for name in self.order:
            if name.endswith("." + side) and name.split(".")[0] in self.stance.fingers:
                loc, rot, _scale = self.stance.basis[name].decompose()
                opened = rot.slerp(Quaternion(), p["open." + side] * k)
                mats[name] = self._place(mats, name, Matrix.LocRotScale(loc, opened, None))

    def _reach(self, mats, p, side):
        """An arm off the polearm: the wrist put where asked (wrist.L/R), the fingers and palm turned as
        asked, the fist opening (open.L/R 1: the fingers straight)."""
        down, palm = self.stance.hand[side]
        self._shoulder(mats, side, p["wrist." + side])
        slack = 0.000001 if p.get("ghost.on", 0.0) > 0.0 and side == "R" else 0.002  # dead straight for the ghost hand
        s, elbow, wrist, hinge = self._arm_joints(mats, side, p["wrist." + side], p["elbow." + side], slack)
        turn = _basis_of(p["palm." + side], p["fingers." + side]) @ _basis_of(palm, down).transposed()
        self._set_arm(mats, side, s, elbow, wrist, hinge, turn @ self.rest["hand." + side].to_3x3())
        for name in self.order:
            if name.endswith("." + side) and name.split(".")[0] in self.stance.fingers:
                loc, rot, _scale = self.stance.basis[name].decompose()
                opened = rot.slerp(Quaternion(), p["open." + side])
                mats[name] = self._place(mats, name, Matrix.LocRotScale(loc, opened, None))

    def _leg(self, mats, p, side, sign):
        ankle, pitch, turn = p["foot." + side]
        thigh, shin, foot, toe = ("%s.%s" % (n, side) for n in ("thigh", "shin", "foot", "toe"))
        s = self._place(mats, thigh).translation
        yaw = _rot("Z", -sign * turn)
        knee, end, hinge = self._bend(thigh, shin, foot, s, ankle, yaw @ p["knee." + side])
        mats[thigh] = _at(self._limb_rotation(thigh, shin, knee - s, hinge, FWD), s)
        mats[shin] = _at(self._limb_rotation(shin, foot, end - knee, hinge, FWD), knee)
        mats[foot] = _at(yaw @ _rot("X", pitch) @ self.rest[foot].to_3x3(), end)
        mats[toe] = self._place(mats, toe)
        flat = p["flat." + side]
        if flat > 0.0:  # on the ground with the heel up: the toes stay down
            down = _at(yaw @ self.rest[toe].to_3x3(), mats[toe].translation)
            q = mats[toe].to_quaternion().slerp(down.to_quaternion(), flat)
            mats[toe] = _at(q.to_matrix(), mats[toe].translation)


# ---------------------------------------------------------------- frames and keys

def neutral(stance):
    """The parameters of the guard: the frame animations start from and change."""
    st = stance.stance
    return {
        "hip": Vector(), "hip_rot": (0.0, 0.0, 0.0),  # world offset; lean, twist (+ to the left), tilt
        "spine": (8.0, -9.0, 0.0), "chest": (9.0, -11.0, 0.0),  # degrees: lean, twist, tilt
        "neck": (-5.0, 7.0, 0.0), "head": (-7.0, 11.0, 0.0),
        "foot.L": (Vector(st["ankle.L"]), 0.0, st["turn.L"]),  # ankle, toe pitch (up +), turn out
        "foot.R": (Vector(st["ankle.R"]), 0.0, st["turn.R"]),
        "flat.L": 0.0, "flat.R": 0.0,  # toes kept on the ground
        "knee.L": FWD.copy(), "knee.R": FWD.copy(),  # the way each knee points (before the foot's turn out)
        "grip": Vector((0.05, 0.37, 1.14)),  # the left hand's grip (moves with the hips)
        "aim": Vector((-0.48, 0.70, 0.52)),  # up the shaft, toward the blade
        "edge": Vector((0.0, 0.6, -0.8)),  # where the blade's edge faces
        "roll_free": 40.0,  # how far the edge may turn from that for the wrist's sake (degrees)
        "slide": 0.0,  # the rear hand along the shaft, toward the blade +
        "choke": 0.0,  # the hands slid this far (metres) toward the polearm's butt end
        "free": 0.0,  # 1: the polearm flies by itself, as free.grip/aim/edge say (the frame at its grip point)
        "free.grip": Vector(), "free.aim": Vector((0.0, 1.0, 0.0)), "free.edge": Vector((1.0, 0.0, 0.0)),
        "swap": 0.0,  # 1: the hands have changed places, the right one leading (toward the blade)
        "release": 0.0,  # 1: the right arm has let go of the shaft and swings free
        "point.L": 0.0, "point.R": 0.0,  # 1: that arm reaches as wrist/fingers/palm/open say, off the shaft
        "wrist.L": Vector((-0.2, 0.15, 1.0)), "fingers.L": Vector((0.0, 0.6, -0.8)), "palm.L": Vector((1.0, 0.0, 0.0)),
        "open.L": 0.0,
        "wrist.R": Vector((0.3, 0.2, 1.2)), "fingers.R": Vector((0.0, 0.6, 0.8)), "palm.R": Vector((-1.0, 0.0, 0.0)),
        "open.R": 0.0,
        "brace.L": 0.0,  # 1: wrist.L, fingers.L and palm.L are in the rest pose's space, carried by the chest
        "brace.R": 0.0,
        "ghost.on": 0.0,  # 1: the ghost hand holds the polearm out on the line of the straight right arm:
        "ghost": (0.0, 0.0, 1.0),  # (yaw to the left, elevation, metres from the shoulder), see _ghost_hand
        "hold.R": True,  # the rear hand on the shaft; else it swings free:
        "arm.R": (0.0, 10.0, 60.0),  # swing (forward +), held out, elbow bend
        "elbow.L": Vector((-1.0, -0.25, -0.65)),  # the way each elbow points
        "elbow.R": Vector((0.75, -1.0, -0.35)),
    }


def mix(a, b, t):
    """Blends two frames' parameters."""
    out = {}
    for k, va in a.items():
        vb = b[k]
        if isinstance(va, bool):
            out[k] = va if t < 0.5 else vb
        elif isinstance(va, tuple):
            out[k] = tuple(_lerp(x, y, t) for x, y in zip(va, vb))
        else:
            out[k] = _lerp(va, vb, t)
    # the blade and its edge turn, rather than cutting across
    qa = _basis_of(a["edge"], a["aim"]).to_quaternion()
    qb = _basis_of(b["edge"], b["aim"]).to_quaternion()
    m = qa.slerp(qb, t).to_matrix()
    out["edge"], out["aim"] = m.col[0].copy(), m.col[1].copy()
    qa = _basis_of(a["free.edge"], a["free.aim"]).to_quaternion()
    qb = _basis_of(b["free.edge"], b["free.aim"]).to_quaternion()
    m = qa.slerp(qb, t).to_matrix()
    out["free.edge"], out["free.aim"] = m.col[0].copy(), m.col[1].copy()
    return out


def _lerp(x, y, t):
    if isinstance(x, Vector):
        return x.lerp(y, t)
    return x + (y - x) * t


EASE = {
    "both": lambda u: u * u * (3 - 2 * u),
    "in": lambda u: u * u,  # gathering speed: the strike
    "out": lambda u: 1 - (1 - u) * (1 - u),  # running out of speed: the follow-through
    "line": lambda u: u,
}


def keyed(keys, t, base):
    """Parameters at time t (seconds) between keys [(time, {changes}, ease)]: each key changes some
    parameters of base; ease (see EASE) is how the way to that key goes."""
    frames = [(k[0], dict(base, **k[1]), k[2] if len(k) > 2 else "both") for k in keys]
    if t <= frames[0][0]:
        return frames[0][1]
    for (t0, a, _e), (t1, b, ease) in zip(frames, frames[1:]):
        if t <= t1:
            return mix(a, b, EASE[ease]((t - t0) / (t1 - t0)))
    return frames[-1][1]


FLOW_ORIENTED = ("aim", "edge", "free.aim", "free.edge")
FLOW_UNIT = ("free", "point.L", "point.R", "ghost.on", "brace.L", "release", "open.L", "open.R", "flat.L", "flat.R")


def _hermite(v0, v1, m0, m1, u, h):
    u2, u3 = u * u, u * u * u
    return ((2 * u3 - 3 * u2 + 1) * v0 + (u3 - 2 * u2 + u) * h * m0 +
            (-2 * u3 + 3 * u2) * v1 + (u3 - u2) * h * m1)


def _comb(fn, *vals):
    """fn applied to the numbers inside parameter values of one shape (a number, or a tuple or vector of them,
    nested)."""
    first = vals[0]
    if isinstance(first, tuple):
        return tuple(_comb(fn, *xs) for xs in zip(*vals))
    if isinstance(first, Vector):
        return Vector(tuple(_comb(fn, *xs) for xs in zip(*vals)))
    return fn(*vals)


def flowing(keys, t, base):
    """Like keyed(), but one smooth curve through the keys instead of an ease between each pair: the speed
    carries over a key (so nothing stops and starts at every key, as a thrown or swung weight does not),
    except at a key marked "stop", and at the first and last, where it is zero. keys: [(time, {changes}) or
    (time, {changes}, "stop")]."""
    frames = [(k[0], dict(base, **k[1]), len(k) > 2 and k[2] == "stop") for k in keys]
    if t <= frames[0][0]:
        return frames[0][1]
    if t >= frames[-1][0]:
        return frames[-1][1]
    i = next(j for j in range(len(frames) - 1) if t <= frames[j + 1][0])
    (t0, a, _), (t1, b, _) = frames[i], frames[i + 1]
    h = t1 - t0
    u = (t - t0) / h

    def slope(j, name):
        """The curve's slope through key j (zero at a stop and at the ends)."""
        if j <= 0 or j >= len(frames) - 1 or frames[j][2]:
            return _comb(lambda x: 0.0, frames[j][1][name])
        (ta, fa), (tb, fb) = frames[j - 1][:2], frames[j + 1][:2]
        return _comb(lambda x, y: (y - x) / (tb - ta), fa[name], fb[name])

    out = {}
    for k, va in a.items():
        if isinstance(va, bool):
            out[k] = va if u < 0.5 else b[k]
        else:
            m0, m1 = slope(i, k), slope(i + 1, k)
            out[k] = _comb(lambda v0, v1, s0, s1: _hermite(v0, v1, s0, s1, u, h), va, b[k], m0, m1)
    for k in FLOW_UNIT:
        out[k] = max(0.0, min(1.0, out[k]))
    for aim, edge in (("aim", "edge"), ("free.aim", "free.edge")):  # turned vectors stay a frame
        out[aim] = out[aim].normalized()
        out[edge] = _basis_of(out[edge], out[aim]).col[0].copy()
    return out


# ---------------------------------------------------------------- steps

BALL = Vector((0.0, 0.13, -0.075))  # from the ankle to the ball of the foot
BALL_Z = 0.025  # how high the ball of a foot standing flat is


def _ankle_on_ball(x, ball_y, pitch):
    """The ankle of a foot standing on its ball at ball_y, pitched (heel up: negative)."""
    return Vector((x, ball_y, BALL_Z)) - _rot("X", pitch) @ BALL


def _spline(keys, t):
    """A smooth curve through keys [(t, value, slope or None)]: a missing slope is taken from the
    neighbours."""
    for i in range(len(keys) - 1):
        (t0, v0, m0), (t1, v1, m1) = keys[i], keys[i + 1]
        if t <= t1:
            if m0 is None:
                m0 = (v1 - keys[i - 1][1]) / (t1 - keys[i - 1][0])
            if m1 is None:
                m1 = (keys[i + 2][1] - v0) / (keys[i + 2][0] - t0)
            h = t1 - t0
            u = (t - t0) / h
            u2, u3 = u * u, u * u * u
            return ((2 * u3 - 3 * u2 + 1) * v0 + (u3 - 2 * u2 + u) * h * m0 +
                    (-2 * u3 + 3 * u2) * v1 + (u3 - u2) * h * m1)
    return keys[-1][1]


def _step(phase, x, gait):
    """One foot through a step cycle (phase 0..1, contact at 0): on the ground for `duty` of it, going
    back at the ground's speed; then swung forward through the gait's `swing` points (phase, forward,
    height of the ankle, toe pitch). Returns (ankle, toe pitch, how flat the toes stay)."""
    duty, travel, front = gait["duty"], gait["travel"], gait["front"]
    strike, push = gait["pitch"]
    if phase < duty:
        u = phase / duty
        pitch = strike * (1 - _ss(0.0, 0.3, u)) + push * _ss(0.55, 1.0, u)
        ankle = _ankle_on_ball(x, front - travel * u, min(0.0, pitch))
        return ankle, pitch, 1.0
    off = _ankle_on_ball(x, front - travel, push)
    land = _ankle_on_ball(x, front, min(0.0, strike))
    ground = -travel / duty  # the slope of a foot moving with the ground, per cycle
    ys = [(duty, off.y, ground)] + [(k[0], k[1], None) for k in gait["swing"]] + [(1.0, land.y, ground)]
    zs = [(duty, off.z, 0.6)] + [(k[0], k[2], None) for k in gait["swing"]] + [(1.0, land.z, -0.3)]
    ps = [(duty, push, -60.0)] + [(k[0], k[3], None) for k in gait["swing"]] + [(1.0, strike, 0.0)]
    return Vector((x, _spline(ys, phase), _spline(zs, phase))), _spline(ps, phase), _ss(duty + 0.08, duty, phase)


# How fast (m/s) the hero moves over the ground in the walk and run cycles: the game plays them faster or
# slower to match the real speed (PlayerAnimator has the same numbers).
WALK_SPEED = 1.0
RUN_SPEED = 5.0
WALK_LENGTH = 1.0
RUN_LENGTH = 0.6

WALK = {"duty": 0.62, "travel": WALK_SPEED * WALK_LENGTH * 0.62, "front": 0.4, "pitch": (12.0, -30.0),
        "swing": ((0.73, -0.19, 0.19, -28.0), (0.85, 0.07, 0.17, -6.0), (0.94, 0.25, 0.14, 8.0))}
RUN = {"duty": 0.23, "travel": RUN_SPEED * RUN_LENGTH * 0.23, "front": 0.34, "pitch": (4.0, -50.0),
       "swing": ((0.38, -0.50, 0.42, -72.0), (0.55, -0.16, 0.46, -48.0), (0.72, 0.24, 0.33, -14.0),
                 (0.88, 0.33, 0.19, 8.0))}
# The crouched walk: the game's walking speed times PlayerMotor.CROUCH_MULT (PlayerAnimator.CROUCH_WALK_SPEED).
CROUCH_WALK_SPEED = 2.5
CROUCH_WALK_LENGTH = 0.6
CROUCH_WALK = {"duty": 0.52, "travel": CROUCH_WALK_SPEED * CROUCH_WALK_LENGTH * 0.52, "front": 0.4,
               "pitch": (10.0, -34.0),
               "swing": ((0.63, -0.2, 0.19, -34.0), (0.77, 0.1, 0.2, -10.0), (0.9, 0.33, 0.15, 4.0))}


# ---------------------------------------------------------------- the animations

def idle(stance, t, length):
    """Breathing in the guard, the weight shifting, the blade swaying a little."""
    a = 2 * math.pi * t / length
    breath = (1 - math.cos(a)) / 2
    p = neutral(stance)
    p["hip"] = Vector((0.012 * math.sin(a), 0.006 * math.sin(a), -0.02 * breath))
    p["chest"] = (9.0 - 3.0 * breath, -11.0, 0.0)
    p["neck"] = (-5.0 + 1.5 * breath, 7.0, 0.0)
    p["head"] = (-7.0 + 1.5 * breath, 11.0 + 2.0 * math.sin(a), 0.0)
    p["grip"] = p["grip"] + Vector((0.0, 0.006 * math.sin(a), 0.014 * breath))
    p["aim"] = _rot("Z", 2.0 * math.sin(a + 0.6)) @ _rot("X", 2.5 * math.sin(a - 0.5)) @ p["aim"]
    return p


def walk(stance, t, length):
    """A guarded advance: the feet stay apart as in the stance, the blade held up and forward."""
    phase = t / length
    p = neutral(stance)
    for (side, sign), offset in zip(SIDES, (0.0, 0.5)):
        ankle, pitch, flat = _step((phase + offset) % 1.0, 0.17 * sign, WALK)
        p["foot." + side] = (ankle, pitch, 10.0 if sign < 0 else 20.0)
        p["flat." + side] = flat
    swing = math.cos(2 * math.pi * phase)  # +1: the left foot is forward
    lift = -math.cos(4 * math.pi * (phase - WALK["duty"] / 2))
    p["hip"] = Vector((-0.02 * math.sin(2 * math.pi * (phase - 0.05)), 0.0, 0.01 + 0.018 * lift))
    p["hip_rot"] = (2.0, -5.0 * swing, 0.0)
    p["spine"] = (6.0, -7.0 + 3.0 * swing, 0.0)
    p["chest"] = (7.0 + 1.0 * lift, -9.0 + 3.0 * swing, 0.0)
    p["neck"] = (-5.0, 6.0 - 1.5 * swing, 0.0)
    p["head"] = (-7.0, 9.0 - 1.5 * swing, 0.0)
    p["grip"] = p["grip"] + Vector((-0.008 * swing, 0.008 * swing, 0.0))
    p["aim"] = _rot("Z", 2.5 * swing) @ _rot("X", 2.0 * lift) @ p["aim"]
    return p


def run(stance, t, length):
    """A run: leaning in, the right arm pumping, the polearm trailing from the left hand, blade behind."""
    phase = t / length
    p = neutral(stance)
    for (side, sign), offset in zip(SIDES, (0.0, 0.5)):
        ankle, pitch, flat = _step((phase + offset) % 1.0, 0.085 * sign, RUN)
        p["foot." + side] = (ankle, pitch, 4.0)
        p["flat." + side] = flat
    swing = math.cos(2 * math.pi * (phase - 0.03))  # +1: the left leg is forward
    lift = -math.cos(4 * math.pi * (phase - RUN["duty"] / 2))  # low as a foot takes the weight
    p["hip"] = Vector((-0.012 * math.sin(2 * math.pi * phase), 0.0, 0.055 + 0.038 * lift))
    p["hip_rot"] = (8.0, -9.0 * swing, -2.5 * math.sin(2 * math.pi * phase))
    p["spine"] = (9.0 - 1.5 * lift, 5.0 * swing, 0.0)
    p["chest"] = (7.0 - 1.5 * lift, 10.0 * swing, 0.0)
    p["neck"] = (-7.0 + 1.0 * lift, -3.0 * swing, 0.0)
    p["head"] = (-9.0 + 1.5 * lift, -4.0 * swing, 0.0)
    p["hold.R"] = False
    p["arm.R"] = (-4.0 + 48.0 * swing, 14.0, 84.0 + 16.0 * swing)
    p["hang"] = Vector((-0.07, -0.02 - 0.1 * swing, -1.0))  # let down close to the side, swaying a little
    p["straight"] = 0.985  # of the arm's full reach
    p["aim"] = _rot("X", 3.0 * lift) @ _rot("Z", -3.0 * swing) @ Vector((-0.17, -0.98, 0.1))
    p["edge"] = Vector((0.0, 0.0, -1.0))
    p["roll_free"] = 180.0
    p["reverse"] = True
    p["elbow.L"] = Vector((-0.1, -1.0, 0.0))
    return p


def _crouched(stance):
    """Low on bent knees, the body leaning in, the head up; the polearm carried as in the run (the left
    hand at the side, the blade behind, tipped up so its butt stays clear of the knee), the ghost arm
    hanging loose. No attacks are made from here."""
    p = neutral(stance)
    p["hip"] = Vector((0.0, -0.06, -0.3))
    p["hip_rot"] = (22.0, -6.0, 0.0)
    p["spine"] = (14.0, 3.0, 0.0)
    p["chest"] = (10.0, 4.0, 0.0)
    p["neck"] = (-18.0, -1.0, 0.0)
    p["head"] = (-22.0, -2.0, 0.0)
    p["foot.L"] = (Vector((-0.19, 0.2, 0.1)), 0.0, 6.0)  # the knee forward, not out: clear of the shaft
    p["foot.R"] = (_ankle_on_ball(0.2, -0.18, -38.0), -38.0, 24.0)  # on the ball of the foot, the knee low
    p["flat.R"] = 1.0
    p["hold.R"] = False
    p["arm.R"] = (14.0, 16.0, 38.0)
    p["hang"] = Vector((-0.36, 0.1, -1.0))  # let down beside the thigh, out from the knee and a little forward
    p["straight"] = 0.9  # the elbow a little bent: the butt stays off the ground
    p["aim"] = Vector((-0.1, -0.93, 0.3))
    p["edge"] = Vector((0.0, 0.0, -1.0))
    p["roll_free"] = 180.0
    p["reverse"] = True
    p["elbow.L"] = Vector((-0.1, -1.0, 0.0))
    return p


def crouch(stance, t, length):
    """Crouched and still: slow breathing, the weight rocking a little between the feet."""
    a = 2 * math.pi * t / length
    breath = (1 - math.cos(a)) / 2
    p = _crouched(stance)
    p["hip"] = p["hip"] + Vector((0.01 * math.sin(a), 0.0, -0.012 * breath))
    p["chest"] = (p["chest"][0] - 2.5 * breath, p["chest"][1], 0.0)
    p["neck"] = (p["neck"][0] + 1.2 * breath, p["neck"][1], 0.0)
    p["head"] = (p["head"][0] + 1.2 * breath, p["head"][1] + 3.0 * math.sin(a), 0.0)
    p["arm.R"] = (14.0 + 3.0 * math.sin(a), 16.0, 38.0 + 4.0 * breath)
    p["aim"] = _rot("X", 1.5 * math.sin(a - 0.5)) @ p["aim"]
    return p


def crouch_walk(stance, t, length):
    """Moving on crouched: long low steps, the feet skimming the ground, the polearm carried at the side
    with the blade behind, swaying with the steps; the ghost arm swings a little."""
    phase = t / length
    p = _crouched(stance)
    for (side, sign), offset in zip(SIDES, (0.0, 0.5)):
        ankle, pitch, flat = _step((phase + offset) % 1.0, 0.16 * sign, CROUCH_WALK)
        p["foot." + side] = (ankle, pitch, 4.0 if sign < 0 else 16.0)
        p["flat." + side] = flat
    swing = math.cos(2 * math.pi * (phase - 0.03))  # +1: the left leg is forward
    lift = -math.cos(4 * math.pi * (phase - CROUCH_WALK["duty"] / 2))  # low as a foot takes the weight
    p["hip"] = Vector((-0.015 * math.sin(2 * math.pi * phase), -0.04, -0.27 + 0.02 * lift))
    p["hip_rot"] = (24.0, -7.0 * swing, -2.0 * math.sin(2 * math.pi * phase))
    p["spine"] = (12.0 - 1.0 * lift, 4.0 * swing, 0.0)
    p["chest"] = (9.0 - 1.0 * lift, 7.0 * swing, 0.0)
    p["neck"] = (-18.0 + 1.0 * lift, -3.0 * swing, 0.0)
    p["head"] = (-21.0 + 1.0 * lift, -3.0 * swing, 0.0)
    p["arm.R"] = (8.0 + 24.0 * swing, 16.0, 44.0 + 10.0 * swing)
    p["hang"] = Vector((-0.36, 0.1 - 0.06 * swing, -1.0))
    p["aim"] = _rot("X", 2.0 * lift) @ _rot("Z", -2.5 * swing) @ p["aim"]
    return p


def _air(stance, tuck):
    """In the air: tuck 0 hangs the legs, 1 draws the knees up; the blade lifted."""
    p = neutral(stance)
    p["foot.L"] = (Vector((-0.17, 0.08 + 0.14 * tuck, 0.16 + 0.24 * tuck)), -28.0 + 14.0 * tuck, 8.0)
    p["foot.R"] = (Vector((0.19, -0.18 - 0.1 * tuck, 0.19 + 0.2 * tuck)), -45.0, 16.0)
    p["hip"] = Vector((0.0, 0.0, 0.06 - 0.02 * tuck))
    p["spine"] = (6.0 + 5.0 * tuck, -8.0, 0.0)
    p["chest"] = (3.0 + 8.0 * tuck, -10.0, 0.0)
    p["neck"] = (-4.0 - 4.0 * tuck, 6.0, 0.0)
    p["head"] = (-5.0 - 6.0 * tuck, 9.0, 0.0)
    p["grip"] = Vector((0.01, 0.35, 1.2))
    p["aim"] = Vector((-0.55, 0.55, 0.63))
    return p


def jump(stance, t, length):
    """Leaving the ground: the legs push straight, then the knees come up."""
    push = neutral(stance)
    push["foot.L"] = (Vector((-0.22, 0.14, 0.14)), -35.0, 10.0)
    push["foot.R"] = (Vector((0.22, -0.26, 0.17)), -55.0, 20.0)
    push["hip"] = Vector((0.0, 0.02, 0.09))
    push["spine"], push["chest"] = (3.0, -8.0, 0.0), (-2.0, -10.0, 0.0)
    push["neck"], push["head"] = (-2.0, 6.0, 0.0), (-2.0, 9.0, 0.0)
    push["grip"] = Vector((0.05, 0.36, 1.1))
    push["aim"] = Vector((-0.46, 0.74, 0.46))
    return mix(push, _air(stance, 1.0), _ss(0.0, length, t))


def fall(stance, t, length):
    """Falling: the legs reach down for the ground, the blade held up, a slight flutter."""
    a = 2 * math.pi * t / length
    p = _air(stance, 0.3 + 0.1 * math.sin(a))
    p["grip"] = p["grip"] + Vector((0.0, 0.0, 0.03 * math.sin(a)))
    p["aim"] = _rot("X", -6.0 * math.sin(a)) @ p["aim"]
    p["chest"] = (p["chest"][0] + 3.0 * math.sin(a + 1.0), p["chest"][1], 0.0)
    p["head"] = (p["head"][0] - 2.0 * math.sin(a + 1.0), p["head"][1], 0.0)
    for side, s in SIDES:
        ankle, pitch, turn = p["foot." + side]
        p["foot." + side] = (ankle + Vector((0.0, 0.07 * s * math.sin(a), 0.045 * s * math.sin(a))), pitch, turn)
    return p


SWING_TIME = 19 / FPS  # one blow: the light attack's cooldown in the game (mods/core/main.gd)
SWING_HIT = 7.5 / FPS  # when the blade crosses in front of the hero (SwingLayer.HITS in the game)
TOSS_TIME = 0.36  # the polearm thrown back to the carry when the combo ends
SWING_CHOKE = 0.5  # both hands at the very end of the handle: nothing of it is left behind them
SWING_SLIDE = 0.2  # the hands close together there


def _sweep(twist, heading, elev, reach, height, lean=8.0, slide=SWING_SLIDE, moving=1.0, swap=0.0, roll=0.0,
           choke=SWING_CHOKE):
    """The polearm swept round the hero in a wide arc: the chest turned `twist` degrees (+ to the left), the
    shaft pointing `heading` degrees off forward (+ to the left) and `elev` up, the leading hand `reach` in
    front of the chest at `height`; the blade's edge leads toward where it moves (moving: +1 to the left),
    turned about the shaft by `roll` degrees."""
    tw, psi, e = math.radians(twist), math.radians(heading), math.radians(elev)
    aim = Vector((-math.sin(psi) * math.cos(e), math.cos(psi) * math.cos(e), math.sin(e)))
    edge = _basis_of(Vector((-math.cos(psi), -math.sin(psi), 0.0)) * moving, aim).col[0].copy()
    if roll:
        edge = Matrix.Rotation(math.radians(roll), 3, aim) @ edge
    return {"grip": Vector((-reach * math.sin(tw), reach * math.cos(tw), height)),
            "aim": aim, "edge": edge, "slide": slide, "swap": swap, "choke": choke,
            "spine": (lean * 0.5, 0.4 * twist, 0.0), "chest": (lean * 0.5, 0.6 * twist, 0.0),
            "neck": (-4.0, -0.4 * twist, 0.0), "head": (-6.0, -0.6 * twist, 0.0),
            "elbow.R": Vector((0.75, -1.0, -0.35))}


def _low(side, moving):
    """The low ready position on a side (+1 left): both hands low at the hip, at the end of the handle, the
    polearm trailing behind and pointing down at the ground."""
    return _sweep(side * 60.0, side * 140.0, -16.0, 0.36, 0.8, lean=12.0, moving=moving)


def _flying(pose, lift=Vector(), pitch=0.0, roll=0.0):
    """The parameters of the polearm flying free, starting from where `pose` holds it: lifted, pitched about
    the hero's side-to-side axis and rolled about its own shaft."""
    aim = pose["aim"].normalized()
    spun = Matrix.Rotation(math.radians(pitch), 3, "X") @ aim
    edge = Matrix.Rotation(math.radians(roll), 3, spun) @ _basis_of(pose["edge"], spun).col[0]
    return {"free.grip": pose["grip"] + aim * pose["choke"] + lift, "free.aim": spun, "free.edge": edge}


def _body(pose, stance, hip=(0.0, 0.0, 0.0), turn=0.0, heel=0.0, front=(0.0, 0.0), toe=0.0):
    """`pose` with the hips and legs in it: the hips moved by `hip` and turned `turn` degrees to the left (the
    spine makes up the rest, so the chest stays where the pose has it), the rear heel up by `heel` degrees with
    the ball of the foot planted, the front foot moved by `front` (forward, up), its toes up by `toe` degrees."""
    st = stance.stance
    out = dict(pose)
    out["hip"], out["hip_rot"] = Vector(hip), (0.0, turn, 0.0)
    for name, share in (("spine", 0.4), ("chest", 0.6)):
        lean, twist, tilt = out[name]
        out[name] = (lean, twist - turn * share, tilt)
    left, right = Vector(st["ankle.L"]), Vector(st["ankle.R"])
    out["foot.L"] = (left + Vector((0.0, front[0], front[1])), toe, st["turn.L"])
    if heel > 0.0:
        planted = _ankle_on_ball(right.x, right.y + BALL.y, -heel)
        out["foot.R"] = (planted, -heel, st["turn.R"])
        out["flat.R"] = 1.0
    return out


# The first two blows swing a weight. The hips start, the chest follows and the blade comes last: it trails
# behind the turning body, then whips past it, fastest as it crosses the front. Nothing stops it there: it
# carries on round the hero, pulls the torso after it past the end of the blow and only then sinks back.
# One smooth curve through the keys (flowing), so no speed is lost at a key.

def swing_a(stance, t, length):
    """The first blow: wound up low at the left, a level sweep round the front to the right. The weight runs on
    behind the hero, where the blade is turned over in the hands as it falls, and lands low at the right."""
    m = -1.0  # the edge leads to the right

    def at(frame, twist, heading, elev, reach, height, lean, hip=(0.0, 0.0, 0.0), turn=0.0, heel=0.0, roll=0.0,
           slide=SWING_SLIDE, *flags):
        pose = _sweep(twist, heading, elev, reach, height, lean=lean, slide=slide, moving=m, roll=roll)
        return (frame / FPS, _body(pose, stance, hip, turn, heel), *flags)

    keys = [(0.0, _low(1, m)),
            at(3.5, 80.0, 164.0, -18.0, 0.30, 0.86, 10.0, (-0.05, -0.08, -0.05), 26.0),  # loaded
            at(5.0, 72.0, 158.0, -17.5, 0.33, 0.86, 13.0, (-0.03, -0.02, -0.09), 10.0, 6.0),  # the hips go first
            at(6.0, 46.0, 122.0, -14.0, 0.44, 0.88, 18.0, (0.0, 0.07, -0.11), -8.0, 16.0),
            at(7.0, 14.0, 44.0, -4.0, 0.58, 0.95, 25.0, (0.03, 0.13, -0.12), -20.0, 24.0, slide=0.1),
            at(8.0, -14.0, -36.0, 4.0, 0.62, 1.0, 29.0, (0.05, 0.15, -0.11), -28.0, 28.0, slide=0.06),
            at(9.0, -42.0, -88.0, 14.0, 0.52, 1.06, 25.0, (0.06, 0.13, -0.09), -32.0, 28.0, 20.0, 0.12),
            at(10.5, -72.0, -134.0, 20.0, 0.42, 1.12, 17.0, (0.07, 0.09, -0.05), -34.0, 24.0, 80.0),
            at(12.5, -82.0, -160.0, 6.0, 0.36, 1.0, 14.0, (0.06, 0.04, -0.04), -30.0, 16.0, 150.0),  # its farthest
            at(15.0, -70.0, -149.0, -16.0, 0.35, 0.77, 17.0, (0.04, 0.0, -0.09), -14.0, 6.0, 180.0),  # it lands
            (length, _low(-1, 1.0))]
    return flowing(keys, t, neutral(stance))


def swing_b(stance, t, length):
    """The blow back: wound up low at the right, the blade heaved up across the front to high at the left. Its
    weight lifts the hero out of his crouch and draws him after it; the end is held for the next blow (the
    polearm goes to the ghost hand) or the toss."""
    m = 1.0

    def at(frame, twist, heading, elev, reach, height, lean, hip=(0.0, 0.0, 0.0), turn=0.0, heel=0.0,
           slide=SWING_SLIDE):
        pose = _sweep(twist, heading, elev, reach, height, lean=lean, slide=slide, moving=m)
        return (frame / FPS, _body(pose, stance, hip, turn, heel))

    keys = [(0.0, _low(-1, m)),
            at(3.5, -80.0, -164.0, -15.5, 0.30, 0.80, 16.0, (0.06, -0.07, -0.11), -26.0),  # loaded, crouched under it
            at(5.0, -72.0, -158.0, -15.0, 0.33, 0.80, 19.0, (0.05, -0.02, -0.13), -10.0, 4.0),
            at(6.0, -46.0, -122.0, -12.0, 0.44, 0.86, 22.0, (0.03, 0.05, -0.12), 6.0, 12.0),
            at(7.0, -14.0, -44.0, 4.0, 0.58, 1.0, 25.0, (0.0, 0.11, -0.09), 18.0, 20.0, 0.1),
            at(8.0, 14.0, 34.0, 22.0, 0.62, 1.16, 22.0, (-0.03, 0.13, -0.05), 26.0, 26.0, 0.06),
            at(9.0, 40.0, 82.0, 40.0, 0.52, 1.32, 14.0, (-0.04, 0.10, -0.01), 30.0, 28.0, 0.12),
            at(10.5, 66.0, 122.0, 58.0, 0.42, 1.48, 6.0, (-0.05, 0.05, 0.01), 30.0, 24.0),
            at(12.5, 80.0, 146.0, 62.0, 0.38, 1.54, 1.0, (-0.05, 0.0, 0.01), 26.0, 14.0),  # its farthest
            at(15.5, 70.0, 132.0, 56.0, 0.39, 1.46, 11.0, (-0.03, -0.01, -0.05), 10.0, 4.0),  # the weight comes down
            (length, _sweep(68.0, 128.0, 60.0, 0.40, 1.5, lean=9.0, moving=m))]
    return flowing(keys, t, neutral(stance))


SWING_C_TIME = 21 / FPS  # the third blow, 0.7 s: played at its own pace (SwingLayer does not speed it up)
SWING_C_HIT = 9.5 / FPS  # when its blade crosses in front of the hero
GHOST_FAR = 1.5  # the ghost hand's farthest from the real shoulder, metres: well over a metre ahead of the chest


def _across(yaw, elev=0.0, roll=0.0):
    """The polearm flying free, lying `yaw` degrees to the left of forward and `elev` up, the edge leading
    toward where it is swept (to the right, forward while it still points left), turned about the shaft by
    `roll` degrees: 180 is the edge where strike 2 leaves it, and it comes round as the polearm flies out.
    Where it is held is the ghost hand's business (see Poser._ghost_hand)."""
    psi, e = math.radians(yaw), math.radians(elev)
    aim = Vector((-math.sin(psi) * math.cos(e), math.cos(psi) * math.cos(e), math.sin(e)))
    edge = Matrix.Rotation(math.radians(roll), 3, aim) @ Vector((math.cos(psi), math.sin(psi), 0.0))
    return {"free": 1.0, "free.aim": aim, "free.edge": edge}


# The left hand's part in the third blow: a fist at the hip, held to the chest (it goes where the torso goes),
# hauling against the ghost hand as on a rope: drawn back as the blow lands, then forward again to take the
# polearm when it comes home. Given as where the wrist is in the rest pose.
def _fist(x, y, z, point=1.0):
    return {"point.L": point, "brace.L": 1.0, "wrist.L": Vector((x, y, z)), "fingers.L": Vector((0.0, 0.6, -0.8)),
            "palm.L": Vector((1.0, 0.0, 0.0)), "open.L": 0.0}


FIST_HIP = (-0.20, 0.12, 1.08)
FIST_HAULED = (-0.27, 0.0, 1.02)
FIST_READY = (-0.03, 0.30, 1.13)  # just short of where the left hand holds the polearm in the guard


def swing_c(stance, t, length):
    """The third blow: the polearm leaves the hands high at the left, as strike 2 ends, and the ghost hand, a
    copy of the right one, takes it out in front of the hero, held on the line of his right arm, which stays
    straight as when the bolt is thrown. Leaving the hands, turning to lie across (15 degrees to the right of
    square) and the sweep from the left to the right (about 110 degrees) all begin at once, in one movement.
    The weight is in the coil of the torso before the blow, the acceleration of the whole body into it over four
    frames, the front foot raised in the wind-up and stamped down with it, the blade stopped as it lands, a hold,
    the way it is hauled back. The same hand brings it home to the guard, where the right hand takes it up again.
    The left fist is braced at the hip."""
    base = neutral(stance)
    start = _sweep(68.0, 128.0, 60.0, 0.40, 1.5, lean=9.0, moving=1.0)

    def at(twist, lean, ghost, yaw, elev=0.0, roll=0.0, fist=FIST_HIP, point=1.0, **legs):
        """The torso `twist` degrees to the left and leaning forward `lean`; the ghost hand (yaw, elevation,
        metres from the shoulder) holding the polearm turned to `yaw`, `elev`; the hips and legs as `legs` say
        (see _body)."""
        body = _sweep(twist, 0.0, 0.0, 0.46, 1.25, lean=lean, slide=0.0, choke=0.0, moving=1.0)
        for k in ("grip", "aim", "edge"):  # the polearm in the hands stays where strike 2 left it until it flies
            body[k] = start[k]
        # free.grip: what the hand-over to the guard blends from
        body = _body(body, stance, **legs)
        return dict(body, release=1.0, ghost=ghost, **{"ghost.on": 1.0, "point.R": 1.0, "free.grip": base["grip"]},
                    **_across(yaw, elev, roll), **_fist(*fist, point))

    def n(frame):
        return frame / FPS

    far = GHOST_FAR
    # What the eye needs for a weight: a slow gathering (the polearm leaves the hands and turns across while the
    # torso winds further left and back), a stillness at the top of the wind-up, then everything unwinding into
    # the blow, the blade fastest as it crosses the front and stopped a few frames later, held, and hauled home.
    # One smooth curve through the keys (flowing): the speeds carry over, nothing jerks or stops except where
    # it should.
    launch = at(78.0, 2.0, (50.0, 6.0, far * 0.6), 105.0, 35.0, -90.0, point=0.6, hip=(-0.02, -0.04, -0.03),
                turn=12.0)
    cocked = at(80.0, -4.0, (55.0, 4.0, far * 0.88), 75.0, hip=(-0.03, -0.09, -0.05), turn=22.0,
                front=(0.04, 0.12), toe=10.0)  # across, 15 degrees short of square
    held = at(84.0, -6.0, (56.0, 3.0, far * 0.92), 75.0, hip=(-0.03, -0.10, -0.05), turn=24.0,
              front=(0.08, 0.17), toe=14.0)  # the front foot up; the top of the wind-up: still for two frames
    swing1 = at(62.0, 8.0, (47.0, 2.0, far * 0.96), 60.0, fist=(-0.21, 0.10, 1.07), hip=(-0.02, 0.03, -0.06),
                turn=8.0, heel=10.0, front=(0.18, 0.09), toe=8.0)
    swing2 = at(-27.0, 30.0, (-21.0, -1.0, far), -31.0, fist=FIST_HAULED, hip=(0.03, 0.17, -0.14),
                turn=-16.0, heel=26.0, front=(0.22, 0.0))  # the blade at its fastest
    land = at(-33.0, 31.0, (-28.0, -2.0, far), -36.0, fist=FIST_HAULED, hip=(0.03, 0.20, -0.18),
              turn=-18.0, heel=30.0, front=(0.22, 0.0))  # stopped, the foot stamped down with it
    recoil = at(-30.0, 31.0, (-28.0, -2.0, far - 0.04), -38.0, fist=FIST_HAULED, hip=(0.03, 0.19, -0.15),
                turn=-17.0, heel=29.0, front=(0.22, 0.0))
    stay = at(-30.0, 30.0, (-28.0, -2.0, far), -36.0, fist=FIST_HAULED, hip=(0.03, 0.18, -0.15), turn=-17.0,
              heel=28.0, front=(0.22, 0.0))
    pull = at(-12.0, 10.0, (-12.0, -10.0, 0.62), 30.0, 25.0, fist=FIST_READY, hip=(0.01, 0.06, -0.05), turn=-5.0,
              heel=8.0, front=(0.11, 0.05))
    home = {**_fist(*FIST_READY, 0.0), "release": 0.35, "free": 1.0, "free.grip": base["grip"],
            "free.aim": base["aim"], "free.edge": base["edge"]}
    # brace.L is on from the first key: the solver switches the left fist to riding the chest at 0.5, so a blend
    # through it would make the hand jump
    keys = [(0.0, dict(start, **_flying(start), **{"brace.L": 1.0})),
            (n(2.5), launch),
            (n(6), cocked),
            (n(8), held, "stop"),
            (n(9), swing1),
            (n(10), swing2),
            (n(10.8), land, "stop"),
            (n(12), recoil),
            (n(14), stay, "stop"),
            (n(17), pull),
            (n(19), home),
            (length, dict(home, release=0.0, free=0.0), "stop")]  # the polearm stays where it is: no dip
    return flowing(keys, t, base)


def _toss(start, side):
    """The end of the combo: from the end of a blow, on `side`, the polearm is thrown back across the front
    to the carry, sliding through the hands (the right one lets go) to the carry's grip."""
    keep = dict(moving=1.0)
    lift = _sweep(side * 40.0, side * 90.0, 34.0, 0.36, 1.2, lean=10.0, slide=0.15, choke=SWING_CHOKE * 0.8, **keep)
    throw = _sweep(side * 8.0, side * 15.0, 44.0, 0.44, 1.3, lean=6.0, slide=0.1, choke=SWING_CHOKE * 0.4, **keep)
    throw["release"] = 0.7
    catch = _sweep(0.0, 25.0, 36.0, 0.4, 1.2, lean=8.0, slide=0.0, choke=0.0, **keep)
    catch["release"] = 1.0
    return [(0.0, start), (0.1, lift, "both"), (0.17, throw, "in"), (0.26, catch, "out"),
            (TOSS_TIME, {"release": 1.0}, "both")]


def toss_a(stance, t, length):
    """After swing_a: from low at the right."""
    return keyed(_toss(_low(-1, 1.0), -1.0), t, neutral(stance))


def toss_b(stance, t, length):
    """After swing_b: from high at the left."""
    return keyed(_toss(_sweep(68.0, 128.0, 60.0, 0.40, 1.5, lean=9.0, moving=1.0), 1.0), t, neutral(stance))


def attack_heavy(stance, t, length):
    """A two-handed cleave: the blade drawn up and back over the right shoulder, a lunge on the front
    foot as it comes down through the target, a held follow-through, back to guard."""
    st = stance.stance
    base = neutral(stance)
    lunge = (Vector(st["ankle.L"]) + Vector((0.0, 0.22, 0.0)), 0.0, st["turn.L"])
    rear = (_ankle_on_ball(0.3, -0.21, -28.0), -28.0, st["turn.R"])
    raised = {"grip": Vector((0.2, 0.24, 1.27)), "aim": Vector((0.35, -0.3, 0.89)), "slide": 0.18,
              "edge": Vector((-0.2, 0.85, 0.49)), "hip": Vector((0.02, -0.07, 0.02)),
              "spine": (-2.0, -16.0, 0.0), "chest": (-6.0, -20.0, 0.0), "neck": (0.0, 14.0, 0.0),
              "head": (2.0, 20.0, 0.0), "elbow.L": Vector((-0.3, 0.3, -1.0)),
              "elbow.R": Vector((1.0, -0.2, -0.6))}
    top = dict(raised, grip=Vector((0.22, 0.21, 1.28)), aim=Vector((0.4, -0.55, 0.73)), slide=0.2,
               hip=Vector((0.02, -0.08, 0.02)))
    over = {"grip": Vector((0.04, 0.46, 1.24)), "aim": Vector((-0.40, 0.54, 0.74)), "slide": 0.18,
            "edge": Vector((-0.2, 0.87, -0.5)), "hip": Vector((0.0, 0.06, 0.0)), "spine": (8.0, -10.0, 0.0),
            "chest": (8.0, -12.0, 0.0), "foot.L": (lunge[0] + Vector((0.0, -0.08, 0.08)), -5.0, lunge[2])}
    hit = {"grip": Vector((-0.03, 0.54, 0.97)), "aim": Vector((-0.36, 0.88, -0.31)),
           "edge": Vector((-0.2, -0.35, -0.92)), "hip": Vector((-0.02, 0.2, -0.11)),
           "spine": (19.0, 2.0, 0.0), "chest": (20.0, 3.0, 0.0), "neck": (-13.0, -1.0, 0.0),
           "head": (-17.0, -2.0, 0.0), "foot.L": lunge, "foot.R": rear, "flat.R": 1.0, "slide": 0.1}
    held = dict(hit, grip=Vector((-0.1, 0.51, 0.9)), aim=Vector((-0.42, 0.82, -0.39)),
                hip=Vector((-0.02, 0.21, -0.13)), chest=(22.0, 6.0, 0.0))
    keys = [(0.0, {}), (0.30, raised, "both"), (0.42, top, "out"), (0.49, over, "in"), (0.55, hit, "line"),
            (0.70, held, "out"), (length, {})]
    return keyed(keys, t, base)


CAST_RELEASE = 0.22  # the moment the bolt leaves the hand (PlayerAnimator.CAST_RELEASE in the game)


def cast(stance, t, length):
    """A bolt thrown from the right hand: drawn back to the shoulder as the torso winds up, thrust out
    with the palm forward and the fingers straight, a short recoil, back. In the game only the torso, head
    and right arm of it are used (see CastLayer), laid over whatever the legs and the polearm arm are
    doing."""
    base = neutral(stance)
    base.update({"hold.R": False, "cast.R": True, "wrist.R": Vector((0.30, 0.13, 1.14)),
                 "fingers.R": Vector((-0.1, 0.9, 0.4)), "palm.R": Vector((-1.0, 0.0, 0.0)), "open.R": 0.2,
                 "elbow.R": Vector((0.7, -1.0, -0.35))})
    drawn = {"wrist.R": Vector((0.36, -0.06, 1.30)), "fingers.R": Vector((0.1, 0.35, 0.93)),
             "palm.R": Vector((-0.5, 0.82, -0.28)), "open.R": 0.45, "elbow.R": Vector((0.55, -1.0, -0.4)),
             "spine": (6.0, -17.0, 0.0), "chest": (5.0, -24.0, 0.0), "neck": (-4.0, 14.0, 0.0),
             "head": (-6.0, 21.0, 0.0)}
    thrust = {"wrist.R": Vector((0.15, 0.56, 1.30)), "fingers.R": Vector((0.0, 0.5, 0.87)),
              "palm.R": Vector((0.0, 0.87, -0.5)), "open.R": 1.0, "elbow.R": Vector((1.0, -0.3, -0.6)),
              "spine": (10.0, 4.0, 0.0), "chest": (11.0, 10.0, 0.0), "neck": (-6.0, -4.0, 0.0),
              "head": (-8.0, -6.0, 0.0)}
    recoil = dict(thrust, **{"wrist.R": Vector((0.17, 0.48, 1.38)), "fingers.R": Vector((0.0, 0.25, 0.97)),
                             "palm.R": Vector((0.0, 0.97, -0.25)), "spine": (7.0, 1.0, 0.0),
                             "chest": (6.0, 5.0, 0.0)})
    held = dict(recoil, **{"wrist.R": Vector((0.16, 0.52, 1.32)), "fingers.R": Vector((0.0, 0.4, 0.92)),
                           "palm.R": Vector((0.0, 0.92, -0.4)), "open.R": 0.8})
    keys = [(0.0, {}), (0.12, drawn, "out"), (CAST_RELEASE, thrust, "in"), (0.29, recoil, "out"),
            (0.40, held, "both"), (length, {})]
    return keyed(keys, t, base)


DASH_WINDUP = 0.12  # the game's dash: a push off the right leg (mods/core/main.gd), then the burst
DASH_TIME = 0.18
DASH_LANDS = DASH_WINDUP + DASH_TIME  # the left foot is down again: PlayerAnimator.DASH_LANDS in the game
DASH_LENGTH = DASH_LANDS + RUN_LENGTH / 2  # half a run cycle more: the game goes on with the run from its middle
WINDUP_SPEED = 4.0  # how fast the hero keeps going during the push (src/shared/player_motor.gd)


def dash(stance, t, length):
    """A shot off the right (ghost) leg. He slams it down ahead and folds over it like a spring, the ghost arm
    wound up in front, the blade rising behind; the leg snaps straight and fires him off, low and stretched out in
    one line from the trailing foot to the head, the arm thrown back, the polearm streaming after him; the left
    foot catches him, he sinks into it under his own weight, the blade swings up behind, and he runs on out of it."""
    base = run(stance, 0.0, RUN_LENGTH)

    def planted(time, pitch):
        """The right foot staying where it landed while the body passes over it."""
        return (_ankle_on_ball(0.11, 0.3 - WINDUP_SPEED * time, pitch), pitch, 8.0)

    def body(hips, spine, chest, twist=0.0, tilt=0.0):
        head = hips + spine + chest  # the face keeps looking ahead however far the body leans
        return {"hip_rot": (hips, -twist, tilt), "spine": (spine, 0.6 * twist, 0.0), "chest": (chest, 0.9 * twist, 0.0),
                "neck": (-0.32 * head, -0.2 * twist, 0.0), "head": (-0.5 * head, -0.3 * twist, 0.0)}

    def pole(hang, aim):
        """The left arm and the shaft it carries."""
        return {"hang": Vector(hang), "aim": Vector(aim).normalized()}

    slam = dict(body(12.0, 12.0, 8.0, 6.0), **pole((-0.28, -0.05, -1.0), (-0.17, -0.96, 0.2)), **{
        "foot.R": planted(0.0, 10.0), "flat.R": 1.0,
        "foot.L": (Vector((-0.07, -0.22, 0.42)), -40.0, 5.0), "flat.L": 0.0,
        "hip": Vector((0.02, -0.02, -0.05)), "arm.R": (22.0, 20.0, 70.0)})
    coil = dict(body(26.0, 24.0, 18.0, 14.0), **pole((-0.34, -0.25, -1.0), (-0.24, -0.86, 0.45)), **{
        "foot.R": planted(0.067, 0.0), "flat.R": 1.0,
        "foot.L": (Vector((-0.07, -0.06, 0.44)), -30.0, 5.0), "flat.L": 0.0,
        "hip": Vector((0.03, 0.0, -0.23)), "arm.R": (46.0, 16.0, 84.0)})
    fire = dict(body(40.0, 14.0, 6.0, -6.0), **pole((-0.3, -0.2, -1.0), (-0.2, -0.95, 0.22)), **{
        "foot.R": planted(DASH_WINDUP, -48.0), "flat.R": 1.0,  # the leg all but straight, the whole force in it
        "foot.L": (Vector((-0.06, 0.4, 0.6)), -16.0, 5.0), "flat.L": 0.0,
        "hip": Vector((0.02, 0.17, 0.0)), "arm.R": (-14.0, 22.0, 44.0)})
    shot = dict(body(54.0, 12.0, 4.0, -14.0, 5.0), **pole((-0.3, -0.62, -0.8), (-0.16, -0.99, 0.05)), **{
        "foot.R": (Vector((0.1, -0.78, 0.36)), -88.0, 6.0), "flat.R": 0.0,
        "foot.L": (Vector((-0.07, 0.34, 0.54)), -26.0, 4.0), "flat.L": 0.0,
        "hip": Vector((0.0, 0.12, -0.1)), "arm.R": (-40.0, 24.0, 12.0)})
    glide = dict(body(58.0, 10.0, 2.0, -17.0, 7.0), **pole((-0.3, -0.7, -0.75), (-0.15, -0.98, 0.12)), **{
        "foot.R": (Vector((0.1, -0.84, 0.52)), -98.0, 6.0), "flat.R": 0.0,
        "foot.L": (Vector((-0.08, 0.46, 0.42)), -8.0, 4.0), "flat.L": 0.0,
        "hip": Vector((0.0, 0.1, -0.13)), "arm.R": (-28.0, 27.0, 8.0)})
    catch = dict(body(30.0, 16.0, 10.0, -8.0, 3.0), **pole((-0.3, -0.4, -1.0), (-0.16, -0.95, 0.2)), **{
        "foot.L": (Vector((-0.09, 0.42, 0.11)), 8.0, 5.0), "flat.L": 0.0,
        "foot.R": (Vector((0.11, -0.56, 0.46)), -76.0, 6.0), "flat.R": 0.0,
        "hip": Vector((0.0, -0.02, -0.17)), "arm.R": (-40.0, 28.0, 26.0)})
    sink = dict(body(28.0, 22.0, 16.0, 6.0), **pole((-0.3, -0.12, -1.0), (-0.2, -0.88, 0.42)), **{
        "foot.L": (Vector((-0.09, 0.13, 0.1)), 0.0, 5.0), "flat.L": 1.0,
        "foot.R": (Vector((0.11, -0.3, 0.36)), -64.0, 6.0), "flat.R": 0.0,
        "hip": Vector((0.0, 0.0, -0.25)), "arm.R": (-16.0, 24.0, 58.0)})
    off, down = DASH_WINDUP, DASH_LANDS
    keys = [(0.0, slam), (0.067, coil, "out"), (off, fire, "in"), (off + 0.045, shot, "out"),
            (down - 0.045, glide, "line"), (down, catch, "in"), (down + 0.06, sink, "out")]
    p = keyed(keys, t, base)
    since = t - down - 0.06
    if since > 0.0:  # up and away: the run is already going under him, the legs join it first
        going = run(stance, t - down, RUN_LENGTH)
        up = mix(p, going, _ss(0.0, length - down - 0.06, since))
        legs = mix(p, going, _ss(0.0, 0.09, since))
        p = dict(up, **{k: legs[k] for k in ("foot.L", "foot.R", "flat.L", "flat.R", "knee.L", "knee.R")})
    return p


SLIDE_LENGTH = 1.2
SLIDE_HIT = 0.18  # the blade bites into the ground
BLADE_TIP = Vector((0.087, 1.537, 0.002))  # the blade's point, in the polearm bone's own space
CUT_DEPTH = 0.04  # how deep the point runs in the ground


def _tip_at(stance, p, height):
    """The way the polearm must point for the blade's point to be at that height: p["aim"] tipped up or down."""
    flat = Vector((p["aim"].x, p["aim"].y, 0.0)).normalized()
    low, high = -89.0, 45.0
    for _ in range(24):
        mid = math.radians((low + high) / 2)
        aim = flat * math.cos(mid) + UP * math.sin(mid)
        tip = _frame_at(p["grip"] + p["hip"], aim, p["edge"]) @ stance.polearm @ BLADE_TIP
        if tip.z > height:
            high = (low + high) / 2
        else:
            low = (low + high) / 2
    return aim


def _dragging(stance, t, length, turn):
    """A low lunge, side on, the blade dragged behind in the ground as a brake and a rudder, both hands on the
    shaft (the ghost hand leads). turn: -1 turning left, 1 right: the body leans into it and the blade swings out."""
    a = 2 * math.pi * t / length
    sway, jolt = math.sin(a), math.sin(3 * a)
    p = neutral(stance)
    p.update({
        "hip": Vector((0.05 + 0.1 * turn, -0.06, -0.33 - 0.05 * abs(turn) + 0.008 * jolt)),
        "hip_rot": (12.0 + 1.0 * sway, -42.0, 9.0 * turn),
        "spine": (18.0, -8.0 + 1.5 * sway, 7.0 * turn), "chest": (14.0, -8.0 + 1.5 * sway, 6.0 * turn),
        "neck": (-14.0, 24.0, -6.0 * turn), "head": (-18.0, 32.0 - 2.0 * sway, -8.0 * turn),
        "foot.L": (Vector((-0.12, 0.52, 0.1)), 0.0, -30.0), "foot.R": (Vector((0.14, -0.42, 0.1)), 0.0, 74.0),
        "swap": 1.0, "grip": Vector((0.34, -0.12, 0.98)), "edge": Vector((0.0, 0.0, -1.0)), "roll_free": 0.0,
        "aim": Vector((0.3 + 0.15 * turn + 0.012 * sway + 0.006 * jolt, -0.88, 0.0))})
    p["aim"] = _tip_at(stance, p, -CUT_DEPTH)
    return p


def slide(stance, t, length):
    return _dragging(stance, t, length, 0.0)


def slide_left(stance, t, length):
    """The slide while it turns left; the game blends it in by how hard it turns (SlideLean)."""
    return _dragging(stance, t, length, -1.0)


def slide_right(stance, t, length):
    return _dragging(stance, t, length, 1.0)


def slide_in(stance, t, length):
    """Into the slide, out of a landing: the blade goes up over the right shoulder, the hands changing places on
    the shaft, and is driven into the ground behind as the body drops into the lunge. Ends where slide begins."""
    base = slide(stance, 0.0, SLIDE_LENGTH)
    ready = {"hip": Vector((0.0, 0.0, -0.14)), "hip_rot": (4.0, -10.0, 0.0), "spine": (10.0, -9.0, 0.0),
             "chest": (10.0, -11.0, 0.0), "neck": (-6.0, 9.0, 0.0), "head": (-8.0, 14.0, 0.0),
             "foot.L": (Vector((-0.16, 0.3, 0.1)), 0.0, 5.0), "foot.R": (Vector((0.18, -0.26, 0.1)), 0.0, 40.0),
             "grip": Vector((0.08, 0.34, 1.16)), "aim": Vector((-0.2, 0.5, 0.84)), "edge": Vector((0.0, 0.84, -0.5)),
             "swap": 0.0}
    raised = {"hip": Vector((0.02, 0.0, -0.17)), "hip_rot": (2.0, -26.0, 0.0), "spine": (6.0, -12.0, 0.0),
              "chest": (4.0, -14.0, 0.0), "neck": (-4.0, 20.0, 0.0), "head": (-6.0, 26.0, 0.0),
              "foot.L": (Vector((-0.14, 0.42, 0.1)), 0.0, -12.0), "foot.R": (Vector((0.16, -0.34, 0.1)), 0.0, 58.0),
              "grip": Vector((0.3, 0.12, 1.24)), "aim": Vector((0.45, -0.3, 0.84)), "edge": Vector((0.3, -0.8, -0.4)),
              "swap": 0.6}
    bite = {"hip": base["hip"] + Vector((0.0, 0.0, -0.05)), "spine": (24.0, -10.0, 0.0), "chest": (19.0, -10.0, 0.0),
            "neck": (-19.0, 26.0, 0.0), "head": (-23.0, 33.0, 0.0)}
    bite["aim"] = _tip_at(stance, dict(base, **bite), -CUT_DEPTH)
    keys = [(0.0, ready), (0.09, raised, "out"), (SLIDE_HIT, bite, "in"), (length, {}, "both")]
    return keyed(keys, t, base)


def land(stance, t, length):
    """Taking a landing from a fall: the knees give under the body's weight, the torso folds forward and
    the polearm dips with the hands, then the body comes back up to the guard. The feet stay where the
    stance has them. In the game it plays when the hero lands without running on."""
    base = neutral(stance)
    low = {"hip": Vector((0.0, 0.05, -0.21)), "hip_rot": (6.0, -3.0, 0.0), "spine": (22.0, -9.0, 0.0),
           "chest": (19.0, -11.0, 0.0), "neck": (-12.0, 7.0, 0.0), "head": (-15.0, 11.0, 0.0),
           "grip": Vector((0.05, 0.42, 1.0)), "aim": Vector((-0.5, 0.78, 0.38)), "elbow.L": Vector((-1.0, -0.4, -0.7)),
           "arm.R": (0.0, 10.0, 60.0)}
    keys = [(0.0, dict(low, hip=Vector((0.0, 0.04, -0.16)))), (0.09, low, "out"), (length, {}, "both")]
    return keyed(keys, t, base)


# ---------------------------------------------------------------- flying

def _carried(p, side=-0.17, tip=0.1):
    """The polearm let down at the left side with the blade behind, as in the run; the right arm free."""
    p["hold.R"] = False
    p["hang"] = Vector((-0.2, -0.04, -1.0))
    p["straight"] = 0.96
    p["aim"] = Vector((side, -0.95, tip))
    p["edge"] = Vector((0.0, 0.0, -1.0))
    p["roll_free"] = 180.0
    p["reverse"] = True
    p["elbow.L"] = Vector((-0.3, -1.0, 0.0))
    return p


def hover(stance, t, length):
    """Holding still in the air: upright, the legs hanging, the ghost knee drawn up a little, a slow bob."""
    a = 2 * math.pi * t / length
    bob = math.sin(a)
    p = _carried(neutral(stance), tip=0.16)
    p["hip"] = Vector((0.012 * math.sin(a + 0.8), 0.0, 0.12 + 0.03 * bob))
    p["hip_rot"] = (4.0, -4.0, 1.5 * math.sin(a + 0.8))
    p["spine"], p["chest"] = (3.0, -2.0, 0.0), (1.0 - 2.0 * bob, -3.0, 0.0)
    p["neck"], p["head"] = (-2.0, 3.0, 0.0), (-3.0 + 1.5 * bob, 4.0, 0.0)
    p["foot.L"] = (Vector((-0.12, -0.05, 0.19 + 0.05 * math.sin(a - 0.7))), -42.0 - 5.0 * bob, 8.0)
    p["foot.R"] = (Vector((0.13, -0.2 - 0.03 * bob, 0.36 + 0.05 * math.sin(a - 1.0))), -56.0 - 5.0 * bob, 14.0)
    p["arm.R"] = (6.0 + 4.0 * math.sin(a - 0.5), 30.0 + 4.0 * bob, 34.0)
    return p


def fly_up(stance, t, length):
    """Climbing: the body stretched out along the way up, the face to the sky, the legs trailing together."""
    a = 2 * math.pi * t / length
    p = _carried(neutral(stance), side=-0.12, tip=-0.3)
    p["hip"] = Vector((0.0, 0.0, 0.14 + 0.01 * math.sin(a)))
    p["hip_rot"] = (12.0, -3.0, 0.0)
    p["spine"], p["chest"] = (-1.0, -2.0, 0.0), (-6.0 + 1.0 * math.sin(a), -3.0, 0.0)
    p["neck"], p["head"] = (-8.0, 2.0, 0.0), (-14.0, 3.0, 0.0)
    p["foot.L"] = (Vector((-0.09, -0.2, 0.19 + 0.025 * math.sin(a))), -62.0, 4.0)
    p["foot.R"] = (Vector((0.1, -0.3, 0.27 - 0.025 * math.sin(a))), -68.0, 6.0)
    p["arm.R"] = (-24.0 + 3.0 * math.sin(a), 20.0, 14.0)
    return p


def fly_down(stance, t, length):
    """Sinking: leaning over what is below, the knees bent and apart, the ghost arm held out for balance."""
    a = 2 * math.pi * t / length
    p = _carried(neutral(stance), side=-0.3, tip=0.45)
    p["hang"] = Vector((-0.5, 0.0, -1.0))
    p["hip"] = Vector((0.0, 0.0, 0.08 + 0.012 * math.sin(a)))
    p["hip_rot"] = (14.0, -3.0, 2.0 * math.sin(a))
    p["spine"], p["chest"] = (8.0, -2.0, 0.0), (6.0 + 2.0 * math.sin(a + 1.0), -3.0, 0.0)
    p["neck"], p["head"] = (2.0, 2.0, 0.0), (4.0, 3.0, 0.0)
    p["foot.L"] = (Vector((-0.17, 0.12, 0.3 + 0.03 * math.sin(a))), -20.0, 10.0)
    p["foot.R"] = (Vector((0.18, -0.16, 0.36 - 0.03 * math.sin(a))), -46.0, 18.0)
    p["arm.R"] = (4.0, 62.0 + 5.0 * math.sin(a + 0.6), 24.0)
    return p


FLY_LENGTH = 1.0


def takeoff(stance, t, length):
    """Starting to fly: down on bent knees, a push off the ghost leg, and out into the climb."""
    base = fly_up(stance, 0.0, FLY_LENGTH)
    st = stance.stance
    down = {"hip": Vector((0.0, -0.02, -0.24)), "hip_rot": (16.0, -5.0, 0.0), "spine": (14.0, -3.0, 0.0),
            "chest": (10.0, -4.0, 0.0), "neck": (-10.0, 4.0, 0.0), "head": (-16.0, 5.0, 0.0),
            "foot.L": (Vector((-0.17, 0.14, 0.1)), 0.0, st["turn.L"]), "foot.R": (Vector((0.18, -0.14, 0.1)), 0.0, 18.0),
            "arm.R": (-46.0, 22.0, 30.0), "hang": Vector((-0.42, 0.06, -1.0)), "aim": Vector((-0.12, -0.93, 0.3))}
    push = {"hip": Vector((0.0, 0.03, 0.12)), "hip_rot": (4.0, -3.0, 0.0), "spine": (0.0, -2.0, 0.0),
            "chest": (-8.0, -3.0, 0.0), "foot.L": (Vector((-0.12, 0.2, 0.46)), -14.0, 6.0),
            "foot.R": (Vector((0.11, -0.12, 0.21)), -58.0, 8.0), "arm.R": (62.0, 18.0, 40.0)}
    keys = [(0.0, dict(down, hip=Vector((0.0, -0.01, -0.12)))), (0.1, down, "out"), (0.2, push, "in"),
            (length, {}, "both")]
    return keyed(keys, t, base)


def air_jump(stance, t, length):
    """A jump off nothing: the ghost leg stamps down on the air with the left knee thrown up, then the knees
    come up. Ends as the jump does."""
    base = _air(stance, 1.0)
    coil = {"hip": Vector((0.0, 0.0, -0.02)), "spine": (16.0, -8.0, 0.0), "chest": (15.0, -10.0, 0.0),
            "neck": (-8.0, 6.0, 0.0), "head": (-12.0, 9.0, 0.0),
            "foot.L": (Vector((-0.16, 0.16, 0.42)), -18.0, 8.0), "foot.R": (Vector((0.16, 0.02, 0.5)), -20.0, 12.0)}
    stamp = {"hip": Vector((0.0, 0.03, 0.12)), "spine": (-2.0, -8.0, 0.0), "chest": (-8.0, -10.0, 0.0),
             "neck": (-3.0, 6.0, 0.0), "head": (-3.0, 9.0, 0.0),
             "foot.L": (Vector((-0.13, 0.3, 0.6)), -8.0, 6.0), "foot.R": (Vector((0.13, -0.14, 0.19)), -34.0, 12.0),
             "grip": Vector((0.0, 0.33, 1.26)), "aim": Vector((-0.6, 0.4, 0.69))}
    keys = [(0.0, coil), (0.1, stamp, "in"), (0.17, stamp, "line"), (length, {}, "both")]
    return keyed(keys, t, base)


# ---------------------------------------------------------------- hurt, worn out, stunned

HURT_TIME = 0.4


def _flinch(stance, t, length, spine, chest, neck, head):
    """A blow taken: the torso thrown by it, the head a moment later, then back. In the game only the torso, neck
    and head of it are used, as a difference from its first frame, over whatever the hero is doing (FlinchLayer)."""
    base = neutral(stance)

    def off(k, k_head):
        out = {}
        for name, by, share in (("spine", spine, k), ("chest", chest, k), ("neck", neck, k_head), ("head", head, k_head)):
            out[name] = tuple(x + y * share for x, y in zip(base[name], by))
        return out

    keys = [(0.0, {}), (0.07, off(1.0, 0.55), "out"), (0.13, off(0.8, 1.0), "both"), (0.24, off(0.2, 0.3), "both"),
            (length, {}, "both")]
    return keyed(keys, t, base)


def hurt(stance, t, length):
    """Hit in the chest: thrown back, the chin going down."""
    return _flinch(stance, t, length, (-9.0, 3.0, 0.0), (-15.0, 5.0, 2.0), (8.0, -2.0, 0.0), (15.0, -4.0, 3.0))


def hurt_2(stance, t, length):
    """Hit on the right: the shoulder knocked back, the head turned after it."""
    return _flinch(stance, t, length, (-2.0, -9.0, 5.0), (-4.0, -17.0, 7.0), (2.0, 5.0, 4.0), (5.0, 11.0, 9.0))


def hurt_3(stance, t, length):
    """Hit in the belly: doubled over to the left."""
    return _flinch(stance, t, length, (13.0, 6.0, -4.0), (12.0, 9.0, -6.0), (-3.0, -3.0, -3.0), (-9.0, -5.0, -5.0))


def _clutching(p):
    """The right hand pressed to the belly, going where the torso goes."""
    p.update({"point.R": 1.0, "brace.R": 1.0, "hold.R": False, "wrist.R": Vector((0.12, 0.17, 1.13)),
              "fingers.R": Vector((-1.0, 0.1, -0.12)), "palm.R": Vector((0.0, -1.0, 0.0)), "open.R": 0.55,
              "elbow.R": Vector((1.0, -0.55, -0.5))})
    return p


BUTT_END = 0.912  # along the shaft from the left hand's grip in the guard to the very end of the butt


def _on_staff(p, foot, height, lean=Vector()):
    """The polearm stood on its butt at `foot` (x, y on the ground), the left hand holding it at `height`, its top
    leaning by `lean`."""
    aim = (UP + lean).normalized()
    along = height / aim.z
    p["aim"] = aim
    p["edge"] = Vector((0.0, 1.0, 0.0))
    p["roll_free"] = 90.0
    p["choke"] = BUTT_END - along
    p["grip"] = Vector((foot[0], foot[1], 0.0)) + aim * along - p["hip"]
    p["elbow.L"] = Vector((-1.0, -0.4, -0.6))
    return p


def weak_idle(stance, t, length):
    """Nearly dead: leaning on the polearm stood on the ground, the hand on the wound, breathing hard."""
    a = 2 * math.pi * t / length
    breath = (1 - math.cos(a)) / 2
    p = _clutching(neutral(stance))
    p["hip"] = Vector((-0.045 + 0.008 * math.sin(a), 0.02, -0.07 - 0.022 * breath))
    p["hip_rot"] = (12.0, -4.0, 3.0)
    p["spine"] = (15.0 - 2.0 * breath, -2.0, 0.0)
    p["chest"] = (17.0 - 7.0 * breath, 0.0, 2.0)
    p["neck"] = (2.0 + 2.0 * breath, 1.0, 0.0)
    p["head"] = (3.0 - 5.0 * breath, 3.0, -4.0)
    p["foot.L"] = (Vector((-0.2, 0.16, 0.1)), 0.0, 10.0)
    p["foot.R"] = (Vector((0.19, -0.2, 0.1)), 0.0, 28.0)
    return _on_staff(p, (-0.3, 0.42), 1.13, Vector((0.05, -0.12, 0.0)))


# Worn out he still moves as fast as ever (the clips cover the same ground as walk and run); he limps on the left leg.
WEAK_WALK_LENGTH = 1.1
WEAK_WALK = {"duty": 0.66, "travel": WALK_SPEED * WEAK_WALK_LENGTH * 0.66, "front": 0.36, "pitch": (8.0, -24.0),
             "swing": ((0.76, -0.2, 0.15, -24.0), (0.87, 0.06, 0.135, -6.0), (0.95, 0.24, 0.125, 5.0))}


def _limp(phase, duty):
    """1 as the left foot takes the weight, 0 through the right one's step."""
    return max(0.0, math.cos(2 * math.pi * (phase - duty / 2))) ** 1.5


def weak_walk(stance, t, length):
    """Nearly dead, walking: bent over the hand on the wound, sinking onto the left leg at every step."""
    phase = t / length
    p = _clutching(_carried(neutral(stance), side=-0.17, tip=0.14))
    for (side, sign), offset in zip(SIDES, (0.0, 0.5)):
        ankle, pitch, flat = _step((phase + offset) % 1.0, 0.13 * sign, WEAK_WALK)
        p["foot." + side] = (ankle, pitch, 8.0 if sign < 0 else 18.0)
        p["flat." + side] = flat
    swing = math.cos(2 * math.pi * phase)
    lift = -math.cos(4 * math.pi * (phase - WEAK_WALK["duty"] / 2))
    limp = _limp(phase, WEAK_WALK["duty"])
    p["hip"] = Vector((-0.03 * math.sin(2 * math.pi * (phase - 0.05)), 0.0, -0.03 + 0.012 * lift - 0.05 * limp))
    p["hip_rot"] = (11.0 + 3.0 * limp, -5.0 * swing, 4.0 * limp)
    p["spine"] = (15.0 + 3.0 * limp, 3.0 * swing, -3.0 * limp)
    p["chest"] = (14.0 + 3.0 * limp, 4.0 * swing, -3.0 * limp)
    p["neck"] = (-4.0 + 2.0 * limp, -1.0 * swing, 0.0)
    p["head"] = (-8.0 + 5.0 * limp, -2.0 * swing, 3.0 * limp)
    p["hang"] = Vector((-0.2, 0.04 - 0.05 * swing, -1.0))
    p["aim"] = _rot("X", 2.0 * lift) @ p["aim"]
    return p


def weak_run(stance, t, length):
    """Nearly dead, running: the run bent low over the hand on the wound, heavy on the left leg."""
    phase = t / length
    p = run(stance, t, length)
    swing = math.cos(2 * math.pi * (phase - 0.03))
    lift = -math.cos(4 * math.pi * (phase - RUN["duty"] / 2))
    limp = _limp(phase, RUN["duty"])
    p["hip"] = p["hip"] + Vector((-0.015 * limp, 0.0, -0.035 - 0.045 * limp))
    p["hip_rot"] = (15.0 + 3.0 * limp, -8.0 * swing, 4.0 * limp - 2.0)
    p["spine"] = (15.0 - 1.5 * lift + 3.0 * limp, 3.0 * swing, -3.0 * limp)
    p["chest"] = (12.0 - 1.5 * lift + 3.0 * limp, 6.0 * swing, -3.0 * limp)
    p["neck"] = (-10.0 + 2.0 * limp, -2.0 * swing, 0.0)
    p["head"] = (-14.0 + 6.0 * limp, -3.0 * swing, 4.0 * limp)
    p["hang"] = Vector((-0.16, 0.06 - 0.08 * swing, -1.0))
    p["aim"] = _rot("X", 3.0 * lift) @ _rot("Z", -3.0 * swing) @ Vector((-0.17, -0.95, 0.2))
    return _clutching(p)


def stunned(stance, t, length):
    """Stunned: swaying on soft knees, the head rolling, the blade sunk toward the ground."""
    a = 2 * math.pi * t / length
    p = neutral(stance)
    p["hip"] = Vector((0.045 * math.sin(a), 0.025 * math.cos(a), -0.1 + 0.015 * math.cos(2 * a)))
    p["hip_rot"] = (5.0, -5.0, -3.0 * math.sin(a))
    p["spine"] = (11.0 + 4.0 * math.cos(a - 0.5), -7.0, 4.0 * math.sin(a - 0.5))
    p["chest"] = (13.0 + 4.0 * math.cos(a - 0.9), -8.0, 5.0 * math.sin(a - 0.9))
    p["neck"] = (5.0 + 6.0 * math.cos(a - 1.5), 5.0, 6.0 * math.sin(a - 1.5))
    p["head"] = (8.0 + 9.0 * math.cos(a - 1.9), 7.0, 11.0 * math.sin(a - 1.9))
    p["grip"] = Vector((-0.12, 0.33, 0.98 + 0.015 * math.sin(a - 1.0)))
    p["release"] = 1.0  # the right arm hangs
    p["arm.R"] = (6.0 + 5.0 * math.sin(a - 1.4), 12.0 + 3.0 * math.sin(a - 0.9), 18.0)
    p["aim"] = Vector((-0.42 + 0.05 * math.sin(a - 1.2), 0.86, -0.22 + 0.03 * math.cos(a - 1.2)))
    p["edge"] = Vector((-0.1, -0.25, -0.95))
    return p


# ---------------------------------------------------------------- dying and getting up

DEATH_TIME = 3.1
DEATH_LETS_GO = 2.0  # the polearm slips out of the hand and topples
DEATH_BUTT = (-0.3, 0.42)  # where it stands on its butt until then
DEATH_LEAN = Vector((0.03, -0.1, 0.0))
DEATH_2_TIME = 2.7


def _toppling(p, t):
    """The polearm left standing on its butt falls over to the left, faster and faster, and knocks on the ground."""
    since = max(0.0, t - DEATH_LETS_GO)
    fall = min(1.0, (since / 0.5) ** 2.2)
    if since > 0.5:
        fall -= 0.035 * math.sin(math.pi * min(1.0, (since - 0.5) / 0.16))
    start = (UP + DEATH_LEAN).normalized()
    flat = Vector((-0.93, 0.36, 0.0)).normalized()
    aim = (start * math.cos(fall * math.pi / 2) + flat * math.sin(fall * math.pi / 2)).normalized()
    p["free"] = _ss(0.0, 0.1, since)
    p["free.aim"] = aim
    p["free.grip"] = Vector((DEATH_BUTT[0], DEATH_BUTT[1], 0.035 * fall)) + aim * BUTT_END
    p["free.edge"] = Vector((0.0, 1.0, 0.0)).lerp(Vector((0.36, 0.93, 0.0)), fall)
    return p


def death(stance, t, length):
    """He will not fall: struck, he reels, catches himself on the polearm, goes down on one knee and lifts his face to
    the sky for the last breath. Then everything goes out of him: both knees, the polearm topples, onto the face."""
    base = neutral(stance)
    st = stance.stance
    hit = {"hip": Vector((0.0, -0.07, -0.03)), "hip_rot": (-6.0, -3.0, 0.0), "spine": (-10.0, -10.0, 2.0),
           "chest": (-20.0, -13.0, 4.0), "neck": (12.0, 6.0, 0.0), "head": (24.0, 10.0, 4.0), "release": 0.7,
           "arm.R": (40.0, 46.0, 30.0)}
    reel = {"hip": Vector((-0.02, -0.16, -0.13)), "hip_rot": (14.0, -8.0, -5.0), "spine": (22.0, -6.0, -4.0),
            "chest": (22.0, -8.0, -5.0), "neck": (4.0, 4.0, -3.0), "head": (12.0, 6.0, -8.0),
            "foot.R": (Vector((0.22, -0.52, 0.12)), -12.0, 30.0), "release": 1.0, "arm.R": (30.0, 40.0, 30.0)}
    propped = dict(base, **{"hip": Vector((0.0, -0.06, -0.13)), "hip_rot": (16.0, -5.0, 4.0), "spine": (20.0, -2.0, 2.0),
                            "chest": (22.0, 0.0, 3.0), "neck": (4.0, 0.0, 0.0), "head": (14.0, 2.0, -6.0),
                            "foot.L": (Vector((-0.2, 0.18, 0.1)), 0.0, 10.0),
                            "foot.R": (Vector((0.2, -0.4, 0.12)), -14.0, 26.0)})
    propped = _clutching(_on_staff(propped, DEATH_BUTT, 1.16, DEATH_LEAN))
    sway = dict(propped, hip=Vector((-0.05, -0.05, -0.18)), hip_rot=(18.0, -3.0, -4.0), chest=(25.0, 3.0, -4.0),
                head=(20.0, 0.0, 7.0))
    sway = _on_staff(sway, DEATH_BUTT, 1.12, DEATH_LEAN)
    knee = dict(propped, **{"hip": Vector((0.0, -0.08, -0.37)), "hip_rot": (12.0, -4.0, 0.0), "spine": (22.0, -3.0, 0.0),
                            "chest": (24.0, -2.0, 0.0), "neck": (8.0, 1.0, 0.0), "head": (20.0, 2.0, 2.0),
                            "foot.R": (Vector((0.18, -0.46, 0.178)), -68.0, 8.0), "knee.R": Vector((0.1, 1.0, -0.4)),
                            "flat.R": 1.0})
    knee = _on_staff(knee, DEATH_BUTT, 0.99, DEATH_LEAN)
    # The last breath: the chest opens to the sky, the ghost arm falls away from the wound.
    opened = {"hip": Vector((0.0, -0.05, -0.345)), "hip_rot": (-2.0, -3.0, 0.0), "spine": (-3.0, -4.0, 0.0),
              "chest": (-16.0, -4.0, 0.0), "neck": (-18.0, 2.0, 0.0), "head": (-32.0, 3.0, 0.0),
              "brace.R": 0.0, "point.R": 1.0, "hold.R": False, "wrist.R": Vector((0.52, 0.12, 0.78)),
              "fingers.R": Vector((0.5, 0.25, -0.8)), "palm.R": Vector((-0.1, 1.0, 0.25)), "open.R": 0.9,
              "elbow.R": Vector((0.8, -0.7, -0.2))}
    sky = _on_staff(dict(knee, **opened), DEATH_BUTT, 0.95, DEATH_LEAN)
    held = _on_staff(dict(sky, chest=(-19.0, -4.0, 0.0), head=(-35.0, 3.0, 2.0)), DEATH_BUTT, 0.93, DEATH_LEAN)
    # Gone: from here on nothing in him holds.
    limp = {"release": 1.0, "arm.R": (6.0, 12.0, 14.0), "point.L": 1.0, "open.L": 0.7}
    empty = {"hip": Vector((0.0, -0.04, -0.36)), "hip_rot": (4.0, 0.0, 0.0), "spine": (16.0, 0.0, 0.0),
             "chest": (24.0, 0.0, 3.0), "neck": (16.0, 0.0, 0.0), "head": (30.0, 0.0, 8.0),
             "foot.L": (Vector((-0.17, -0.42, 0.125)), -140.0, 0.0), "foot.R": (Vector((0.17, -0.45, 0.125)), -140.0, 0.0),
             "knee.L": Vector((-0.1, 1.0, -0.35)), "knee.R": Vector((0.1, 1.0, -0.35)), **limp,
             "wrist.L": Vector((-0.34, 0.12, 0.44)), "fingers.L": Vector((-0.1, 0.2, -1.0)),
             "palm.L": Vector((1.0, 0.0, 0.0)), "open.R": 0.7}
    tipping = dict(empty, **{"hip": Vector((0.0, 0.14, -0.39)), "hip_rot": (40.0, 0.0, 3.0), "spine": (10.0, 0.0, 0.0),
                             "chest": (10.0, 0.0, 0.0), "neck": (6.0, 5.0, 0.0), "head": (12.0, 14.0, 4.0),
                             "point.R": 0.6, "wrist.R": Vector((0.36, 0.5, 0.3)), "wrist.L": Vector((-0.4, 0.42, 0.3)),
                             "fingers.R": Vector((0.1, 0.5, -0.8)), "palm.R": Vector((-0.6, -0.5, -0.5))})
    down = {"hip": Vector((0.0, 0.36, -0.63)), "hip_rot": (87.0, 0.0, 0.0), "spine": (2.0, 0.0, 0.0),
            "chest": (0.0, 4.0, 0.0), "neck": (-4.0, 18.0, 0.0), "head": (-8.0, 42.0, 0.0),
            "foot.L": (Vector((-0.17, -0.46, 0.105)), -140.0, 0.0), "foot.R": (Vector((0.2, -0.44, 0.105)), -140.0, 0.0),
            "knee.L": Vector((-0.4, 0.2, -1.0)), "knee.R": Vector((0.5, 0.2, -1.0)), **limp, "point.R": 1.0,
            "wrist.L": Vector((-0.46, 0.7, 0.07)), "fingers.L": Vector((-0.25, 1.0, 0.0)), "palm.L": Vector((0.0, 0.0, -1.0)),
            "wrist.R": Vector((0.34, 1.02, 0.05)), "fingers.R": Vector((-0.1, 1.0, 0.0)), "palm.R": Vector((0.0, 0.0, -1.0)),
            "elbow.L": Vector((-1.0, -0.2, 0.3)), "elbow.R": Vector((1.0, -0.2, 0.3)), "open.R": 0.7}
    bounce = dict(down, hip=Vector((0.0, 0.36, -0.6)), spine=(-4.0, 0.0, 0.0))
    keys = [(0.0, {}), (0.08, hit, "out"), (0.34, reel, "both"), (0.58, propped, "both"), (0.8, sway, "both"),
            (1.0, knee, "in"), (1.12, dict(knee, hip=Vector((0.0, -0.08, -0.355))), "out"), (1.5, sky, "both"),
            (1.9, held, "both"), (2.16, empty, "in"), (2.3, empty, "line"), (2.56, tipping, "in"), (2.72, down, "line"),
            (2.8, bounce, "out"), (2.93, down, "in"), (length, down)]
    p = keyed(keys, t, base)
    ankle, pitch, turn = p["foot.L"]  # the front foot is lifted on its way back under him
    p["foot.L"] = (ankle + UP * 0.13 * math.sin(math.pi * min(1.0, max(0.0, t - 1.9) / 0.26)), pitch, turn)
    return _toppling(p, t)


def death_2(stance, t, length):
    """Blown off the feet: through the air, onto the back and up off it again, the polearm spinning away. Lying there
    he reaches for the sky with the ghost hand, and it falls."""
    base = neutral(stance)
    limp = {"release": 1.0, "arm.R": (70.0, 40.0, 20.0), "point.L": 1.0, "point.R": 1.0, "open.L": 0.7, "open.R": 0.7}
    hit = {"hip": Vector((0.0, -0.12, 0.02)), "hip_rot": (4.0, -2.0, 0.0), "spine": (18.0, -4.0, 0.0),
           "chest": (20.0, -4.0, 0.0), "neck": (10.0, 3.0, 0.0), "head": (18.0, 4.0, 0.0), "release": 0.6}
    thrown = {"hip": Vector((0.0, -0.4, 0.2)), "hip_rot": (-34.0, 0.0, 6.0), "spine": (12.0, 0.0, 0.0),
              "chest": (14.0, 0.0, 0.0), "neck": (14.0, 0.0, 0.0), "head": (20.0, 0.0, 0.0),
              "foot.L": (Vector((-0.2, 0.32, 0.72)), 10.0, 8.0), "foot.R": (Vector((0.16, 0.2, 0.55)), 4.0, 16.0),
              "knee.L": Vector((-0.1, 0.7, 0.8)), "knee.R": Vector((0.1, 0.7, 0.8)), **limp,
              "wrist.L": Vector((-0.5, 0.22, 1.42)), "fingers.L": Vector((-0.4, 0.9, 0.2)), "palm.L": Vector((0.3, 0.2, -0.9)),
              "wrist.R": Vector((0.5, 0.2, 1.5)), "fingers.R": Vector((0.4, 0.9, 0.3)), "palm.R": Vector((-0.3, 0.2, -0.9)),
              "elbow.L": Vector((-1.0, -0.3, -0.5)), "elbow.R": Vector((1.0, -0.3, -0.5))}
    over = dict(thrown, **{"hip": Vector((0.0, -0.5, -0.12)), "hip_rot": (-70.0, 0.0, 3.0), "spine": (6.0, 0.0, 0.0),
                           "chest": (4.0, 0.0, 0.0), "head": (24.0, 0.0, 0.0),
                           "foot.L": (Vector((-0.19, 0.2, 0.86)), 40.0, 10.0), "foot.R": (Vector((0.17, 0.26, 0.7)), 36.0, 16.0),
                           "wrist.L": Vector((-0.62, -0.5, 1.0)), "wrist.R": Vector((0.62, -0.45, 1.05))})
    down = {"hip": Vector((0.0, -0.52, -0.69)), "hip_rot": (-88.0, 0.0, 0.0), "spine": (-1.0, 0.0, 0.0),
            "chest": (-1.0, 0.0, 0.0), "neck": (4.0, -8.0, 0.0), "head": (12.0, -24.0, 0.0),
            "foot.L": (Vector((-0.2, 0.17, 0.085)), 62.0, 30.0), "foot.R": (Vector((0.19, 0.24, 0.085)), 62.0, 34.0),
            "knee.L": Vector((-0.35, 0.2, 1.0)), "knee.R": Vector((0.3, 0.2, 1.0)), **limp,
            "wrist.L": Vector((-0.58, -1.12, 0.05)), "fingers.L": Vector((-0.8, -0.6, 0.0)), "palm.L": Vector((0.0, 0.0, 1.0)),
            "wrist.R": Vector((0.62, -0.78, 0.05)), "fingers.R": Vector((1.0, 0.2, 0.0)), "palm.R": Vector((0.0, 0.0, 1.0)),
            "elbow.L": Vector((-0.4, 1.0, 0.1)), "elbow.R": Vector((0.3, 1.0, 0.1))}
    slam = dict(down, **{"foot.L": (Vector((-0.18, 0.1, 0.5)), 50.0, 14.0), "foot.R": (Vector((0.18, 0.2, 0.4)), 52.0, 20.0),
                         "chest": (6.0, 0.0, 0.0), "head": (16.0, -4.0, 0.0)})
    bounce = dict(down, **{"hip": Vector((0.0, -0.54, -0.57)), "chest": (-10.0, 0.0, 0.0), "head": (-6.0, -4.0, 0.0),
                           "foot.L": (Vector((-0.19, 0.12, 0.26)), 55.0, 20.0), "foot.R": (Vector((0.18, 0.21, 0.2)), 56.0, 26.0)})
    # The ghost hand goes up, the head and the shoulders after it, one knee drawn up with the effort.
    reach = dict(down, **{"spine": (4.0, 2.0, 0.0), "chest": (10.0, 8.0, 0.0), "neck": (16.0, 0.0, 0.0), "head": (18.0, -2.0, 0.0),
                          "wrist.R": Vector((0.16, -0.86, 0.72)), "fingers.R": Vector((-0.05, 0.12, 1.0)),
                          "palm.R": Vector((-0.4, 0.9, 0.0)), "open.R": 1.0, "elbow.R": Vector((1.0, 0.3, -0.3)),
                          "foot.L": (Vector((-0.2, -0.02, 0.1)), 8.0, 14.0), "knee.L": Vector((-0.15, 0.3, 1.0))})
    strain = dict(reach, **{"wrist.R": Vector((0.12, -0.84, 0.77)), "chest": (13.0, 10.0, 0.0), "head": (21.0, -2.0, 0.0)})
    slack = dict(reach, **{"wrist.R": Vector((0.24, -0.84, 0.6)), "fingers.R": Vector((0.2, 0.7, 0.6)), "open.R": 0.5,
                           "chest": (6.0, 4.0, 0.0), "head": (15.0, -10.0, 0.0)})
    keys = [(0.0, {}), (0.08, hit, "out"), (0.26, thrown, "out"), (0.42, over, "line"), (0.54, slam, "in"),
            (0.66, bounce, "out"), (0.8, down, "in"), (1.05, down), (1.5, reach, "both"), (1.8, strain, "both"),
            (1.96, slack, "both"), (2.2, down, "in"), (length, down)]
    p = keyed(keys, t, base)
    # The polearm: torn out of the hands, a turn and a half through the air, flat on the stones.
    k = min(1.0, max(0.0, t - 0.1) / 0.72)
    turn = 1.5 * 2 * math.pi * k - 0.3
    height = 1.14 + (0.035 - 1.14) * k + 2.6 * k * (1.0 - k)
    p["free"] = _ss(0.06, 0.16, t)
    p["free.grip"] = Vector((0.05, 0.37, 0.0)).lerp(Vector((-1.15, -0.4, 0.0)), k ** 0.6) + UP * height
    level = _ss(0.75, 1.0, k)
    p["free.aim"] = Vector((-math.sin(turn), math.cos(turn), 0.5 * math.cos(turn * 0.7) * (1.0 - level))).normalized()
    p["free.edge"] = Vector((math.cos(turn), math.sin(turn), -0.6 * (1.0 - level)))
    return p


def revive(stance, t, length):
    """Back from the dead: on one knee, held up by the polearm, then the head comes up and he rises to the guard."""
    base = neutral(stance)
    st = stance.stance
    knee = {"hip": Vector((0.0, -0.08, -0.36)), "hip_rot": (10.0, -4.0, 0.0), "spine": (20.0, -3.0, 0.0),
            "chest": (20.0, -3.0, 0.0), "neck": (10.0, 1.0, 0.0), "head": (18.0, 2.0, 0.0),
            "foot.L": (Vector((-0.2, 0.2, 0.1)), 0.0, 8.0), "foot.R": (Vector((0.18, -0.46, 0.178)), -68.0, 8.0),
            "knee.R": Vector((0.1, 1.0, -0.4)), "flat.R": 1.0, "release": 1.0, "arm.R": (14.0, 14.0, 24.0)}
    knee = _on_staff(dict(base, **knee), (-0.28, 0.42), 0.98, Vector((0.03, -0.1, 0.0)))
    look = dict(knee, chest=(12.0, -4.0, 0.0), neck=(-6.0, 3.0, 0.0), head=(-14.0, 4.0, 0.0))
    rise = {"hip": Vector((0.0, 0.02, -0.12)), "hip_rot": (8.0, -4.0, 0.0), "spine": (16.0, -5.0, 0.0),
            "chest": (14.0, -6.0, 0.0), "neck": (-6.0, 5.0, 0.0), "head": (-10.0, 7.0, 0.0),
            "foot.L": (Vector((-0.22, 0.2, 0.1)), 0.0, 10.0),
            "foot.R": (_ankle_on_ball(0.25, -0.26, -34.0), -34.0, 20.0), "flat.R": 1.0, "release": 1.0,
            "arm.R": (16.0, 14.0, 40.0)}
    rise = _on_staff(dict(base, **rise), (-0.28, 0.42), 1.12, Vector((0.02, -0.06, 0.0)))
    keys = [(0.0, knee), (0.3, dict(knee, hip=Vector((0.0, -0.08, -0.37)))), (0.55, look, "both"), (0.95, rise, "both"),
            (length, {"foot.R": (Vector(st["ankle.R"]), 0.0, st["turn.R"])}, "both")]
    return keyed(keys, t, base)


APPEAR_TIME = 2.4
APPEAR_LANDS = 1.6  # his feet, and the butt of the polearm, meet the ground


def appear(stance, t, length):
    """Coming into being: curled up in the air, asleep, the polearm hanging beside him; then he is flung open, drops
    to the ground on bent knees with a hand on the polearm, and rises to the guard."""
    base = neutral(stance)
    st = stance.stance
    curl = {"hip": Vector((0.0, -0.02, 0.27)), "hip_rot": (24.0, 0.0, 0.0), "spine": (26.0, 0.0, 0.0),
            "chest": (22.0, 0.0, 0.0), "neck": (14.0, 0.0, 0.0), "head": (24.0, 0.0, 0.0),
            "foot.L": (Vector((-0.1, 0.02, 0.62)), -48.0, 4.0), "foot.R": (Vector((0.1, -0.1, 0.54)), -56.0, 6.0),
            "hold.R": False, "point.L": 1.0, "point.R": 1.0, "brace.L": 1.0, "brace.R": 1.0,
            "wrist.L": Vector((0.06, 0.25, 1.2)), "fingers.L": Vector((1.0, 0.0, 0.35)), "palm.L": Vector((0.0, -1.0, 0.0)),
            "wrist.R": Vector((-0.06, 0.2, 1.31)), "fingers.R": Vector((-1.0, 0.0, 0.35)), "palm.R": Vector((0.0, -1.0, 0.0)),
            "open.L": 0.5, "open.R": 0.5}
    stir = dict(curl, hip=Vector((0.0, -0.02, 0.33)), hip_rot=(27.0, 0.0, 0.0), chest=(26.0, 0.0, 0.0), head=(27.0, 0.0, 0.0))
    flung = {"hip": Vector((0.0, 0.02, 0.36)), "hip_rot": (-4.0, 0.0, 0.0), "spine": (-8.0, 0.0, 0.0),
             "chest": (-20.0, 0.0, 0.0), "neck": (-14.0, 0.0, 0.0), "head": (-26.0, 0.0, 0.0),
             "foot.L": (Vector((-0.15, -0.1, 0.42)), -52.0, 8.0), "foot.R": (Vector((0.15, -0.24, 0.46)), -58.0, 14.0),
             "hold.R": False, "point.L": 1.0, "point.R": 1.0,
             "wrist.L": Vector((-0.62, -0.02, 1.3)), "fingers.L": Vector((-0.7, 0.2, -0.6)), "palm.L": Vector((0.1, 1.0, 0.2)),
             "wrist.R": Vector((0.62, -0.02, 1.3)), "fingers.R": Vector((0.7, 0.2, -0.6)), "palm.R": Vector((-0.1, 1.0, 0.2)),
             "open.L": 1.0, "open.R": 1.0}
    landed = {"hip": Vector((0.0, -0.06, -0.3)), "hip_rot": (22.0, -5.0, 0.0), "spine": (18.0, -4.0, 0.0),
              "chest": (16.0, -4.0, 0.0), "neck": (2.0, 2.0, 0.0), "head": (10.0, 4.0, 0.0),
              "foot.L": (Vector((-0.2, 0.18, 0.1)), 0.0, 10.0), "foot.R": (Vector((0.2, -0.2, 0.1)), 0.0, 26.0),
              "release": 1.0, "arm.R": (-30.0, 48.0, 26.0)}
    touch = _on_staff(dict(base, **dict(landed, hip=Vector((0.0, -0.05, -0.16)))), DEATH_BUTT, 1.14, DEATH_LEAN)
    low = _on_staff(dict(base, **landed), DEATH_BUTT, 1.04, DEATH_LEAN)
    look = dict(low, hip=Vector((0.0, -0.05, -0.27)), neck=(-6.0, 3.0, 0.0), head=(-12.0, 5.0, 0.0))
    keys = [(0.0, curl), (0.6, stir, "both"), (1.05, curl, "both"), (1.26, flung, "in"),
            (1.38, dict(flung, hip=Vector((0.0, 0.02, 0.38)), chest=(-23.0, 0.0, 0.0)), "out"),
            (APPEAR_LANDS, touch, "in"), (1.7, low, "out"), (1.92, look, "both"),
            (length, {"foot.R": (Vector(st["ankle.R"]), 0.0, st["turn.R"])}, "both")]
    p = keyed(keys, t, base)
    # The polearm hangs in the air by itself, turning slowly, and comes down with him.
    drop = min(1.0, max(0.0, t - 1.3) / (APPEAR_LANDS - 1.3)) ** 2
    lean = DEATH_LEAN * drop
    aim = (UP + lean).normalized()
    hang = 0.3 + 0.03 * math.sin(2 * math.pi * t / 1.3)
    butt = Vector((-0.56, 0.46, hang)).lerp(Vector((DEATH_BUTT[0], DEATH_BUTT[1], 0.0)), drop)
    turn = math.radians(150.0) * (1.0 - _ss(0.0, 1.45, t))
    p["free"] = 1.0 - _ss(APPEAR_LANDS - 0.02, APPEAR_LANDS + 0.05, t)
    p["free.grip"] = butt + aim * BUTT_END
    p["free.aim"] = aim
    p["free.edge"] = Vector((-math.sin(turn), math.cos(turn), 0.0))
    return p


# name -> (length in seconds, loops, frame function)
ANIMS = {
    "idle": (2.0, True, idle),
    "walk": (WALK_LENGTH, True, walk),
    "run": (RUN_LENGTH, True, run),
    "jump": (0.35, False, jump),
    "fall": (0.8, True, fall),
    "swing_a": (SWING_TIME, False, swing_a),
    "swing_b": (SWING_TIME, False, swing_b),
    "swing_c": (SWING_C_TIME, False, swing_c),
    "toss_a": (TOSS_TIME, False, toss_a),
    "toss_b": (TOSS_TIME, False, toss_b),
    "attack_heavy": (0.95, False, attack_heavy),
    "cast": (0.6, False, cast),
    "dash": (DASH_LENGTH, False, dash),
    "slide_in": (0.36, False, slide_in),
    "slide": (SLIDE_LENGTH, True, slide),
    "slide_left": (SLIDE_LENGTH, True, slide_left),
    "slide_right": (SLIDE_LENGTH, True, slide_right),
    "land": (0.4, False, land),
    "crouch": (2.4, True, crouch),
    "crouch_walk": (CROUCH_WALK_LENGTH, True, crouch_walk),
    "air_jump": (0.4, False, air_jump),
    "takeoff": (0.44, False, takeoff),
    "fly_up": (FLY_LENGTH, True, fly_up),
    "fly_down": (FLY_LENGTH, True, fly_down),
    "hover": (2.4, True, hover),
    "hurt": (HURT_TIME, False, hurt),
    "hurt_2": (HURT_TIME, False, hurt_2),
    "hurt_3": (HURT_TIME, False, hurt_3),
    "weak_idle": (1.6, True, weak_idle),
    "weak_walk": (WEAK_WALK_LENGTH, True, weak_walk),
    "weak_run": (RUN_LENGTH, True, weak_run),
    "stunned": (2.0, True, stunned),
    "death": (DEATH_TIME, False, death),
    "death_2": (DEATH_2_TIME, False, death_2),
    "revive": (1.3, False, revive),
    "appear": (APPEAR_TIME, False, appear),
}


def _basis(rig, name, mats):
    """A bone's own transform (relative to its parent and rest) that puts it at mats[name]."""
    bone = rig.data.bones[name]
    if bone.parent:
        rest = bone.parent.matrix_local.inverted() @ bone.matrix_local
        return rest.inverted() @ mats[bone.parent.name].inverted() @ mats[name]
    return bone.matrix_local.inverted() @ mats[name]


def author(rig, hero, only=None):
    """Poses and keys every animation (or those named in only) as an NLA track of rig."""
    bpy.context.scene.render.fps = FPS
    bpy.context.view_layer.update()
    poser = Poser(rig, hero)
    names = [b.name for b in rig.pose.bones]
    for b in rig.pose.bones:
        b.rotation_mode = "QUATERNION"
    ad = rig.animation_data_create()
    for anim, (length, loops, fn) in ANIMS.items():
        if only and anim not in only:
            continue
        frames = round(length * FPS)
        poser.prev = {}
        if loops:  # a turn round the cycle first, so the fists' choices join up at the seam
            for f in range(frames):
                poser.solve(fn(poser.stance, f / FPS, length))
        posed = [poser.solve(fn(poser.stance, f / FPS, length)) for f in range(frames + 1)]
        if loops:
            posed[-1] = posed[0]
        action = bpy.data.actions.new(anim)
        ad.action = action
        prev = {}
        for f, mats in enumerate(posed):
            for n in names:
                if n.startswith(("hair_", "rag_")):  # these swing in the game: their bones stay at rest
                    continue
                loc, rot, _scale = _basis(rig, n, mats).decompose()
                if n in prev and prev[n].dot(rot) < 0:
                    rot.negate()
                prev[n] = rot
                pb = rig.pose.bones[n]
                pb.location, pb.rotation_quaternion, pb.scale = loc, rot, (1.0, 1.0, 1.0)
                pb.keyframe_insert("location", frame=f)
                pb.keyframe_insert("rotation_quaternion", frame=f)
        ad.action = None
        track = ad.nla_tracks.new()
        track.name = anim
        track.strips.new(anim, 0, action)
        print("[hero] animation %s: %d frames" % (anim, frames + 1))
