"""What the animations of the Warm Mire's creatures share: rigid parts hung on joints, and two-bone legs and arms that
reach for where their hands and feet are to be, so that a planted foot stays planted."""

import math

from mathutils import Euler, Matrix, Vector

import army
import vat
from army_anim import _weights


def turn(pivot, pitch=0.0, roll=0.0, yaw=0.0):
    return Matrix.Translation(pivot) @ Euler((pitch, roll, yaw)).to_matrix().to_4x4() @ Matrix.Translation(-pivot)


def move(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(Vector((x, y, z)))


def scale(pivot, x, y=None, z=None):
    y = x if y is None else y
    z = x if z is None else z
    return Matrix.Translation(pivot) @ Matrix.Diagonal((x, y, z, 1.0)) @ Matrix.Translation(-pivot)


def carry(a, b, to_a, to_b):
    """Takes the segment a-b to to_a-to_b, without stretching it."""
    spin = (b - a).rotation_difference(to_b - to_a)
    return Matrix.Translation(to_a) @ spin.to_matrix().to_4x4() @ Matrix.Translation(-a)


def reach(root, end, upper, lower, pole):
    """Where the middle joint of a two-part limb goes, `upper` and `lower` long, from `root` to `end`, bent towards
    `pole`; and where the limb really ends when `end` is out of its reach."""
    d = end - root
    far = min(max(d.length, abs(upper - lower) + 0.01), upper + lower - 0.001)
    along = d.normalized()
    end = root + along * far
    side = pole - along * pole.dot(along)
    side = side.normalized() if side.length > 1e-4 else along.orthogonal().normalized()
    near = (upper * upper - lower * lower + far * far) / (2 * far)
    return root + along * near + side * math.sqrt(max(upper * upper - near * near, 0.0)), end


class Rig:
    """The armature of a model built with army.Kit: put("bone", matrix) poses a part, the whole body with it."""

    def __init__(self, obj):
        self.obj = obj
        self.joints = army.RIGS[obj.name]["joints"]
        self.bones = set(army.RIGS[obj.name]["bones"])
        self.armature = vat.rig(obj, _weights(obj, obj.name))
        self.root = Matrix.Identity(4)

    def put(self, bone, matrix):
        if bone in self.bones:
            vat.set_bone(self.armature, bone, self.root @ matrix)

    def limb(self, names, joints, base, end, pole, end_turn=None):
        """Poses a two-part limb: `names` = (upper, lower, tip) bones, `joints` = (root, middle, tip) names, `base`
        the matrix of the body it hangs from, `end` where its tip is to be, `end_turn` the tip's own rotation."""
        a, b, c = (self.joints[j] for j in joints)
        start = base @ a
        middle, tip = reach(start, end, (b - a).length, (c - b).length, pole)
        self.put(names[0], carry(a, b, start, middle))
        self.put(names[1], carry(b, c, middle, tip))
        if len(names) > 2:
            spin = end_turn if end_turn is not None else Matrix.Identity(4)
            self.put(names[2], Matrix.Translation(tip) @ spin @ Matrix.Translation(-c))
        return tip
