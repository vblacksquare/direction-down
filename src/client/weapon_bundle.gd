class_name WeaponBundle
extends Node3D
## The throwing weapons a hero has in store: a bundle at the left side of his waist, blades down behind him, tied round
## the middle with a rope that hangs on the belt. A child of the skeleton, put in its place by ThrowLayer, which also
## says how many there are. The one in the hand is not among them.

## No more than this many are drawn, however many there are.
const MAX_SHOWN := 5
## The middle of the polearm, where the rope goes round, on its own Y from the left hand's grip, metres.
const MIDDLE := 0.3
## From the hips' bone to the middle of the bundle, in the hero's space (-X left, -Z forward).
const AT := Vector3(-0.235, 0.05, 0.02)
## Which way the blades point: back and down, a little out.
const BLADES := Vector3(-0.1, -0.4, 0.91)
## The blades never come nearer to the ground than this, metres: crouched and sliding the bundle lies flatter.
const CLEAR := 0.1
## Where each lies across the bundle (in SPACING), how far it is pushed along it (metres) and rolled (degrees).
const PLACES := [
	[Vector2(0.0, 0.0), 0.0, 0.0], [Vector2(0.98, 0.2), 0.05, 65.0], [Vector2(-0.2, 0.98), -0.04, -50.0],
	[Vector2(-0.98, -0.2), 0.03, 140.0], [Vector2(0.2, -0.98), -0.06, 205.0],
]
const SPACING := 0.036
## The outer ones open out from the rope by this much, radians.
const SPLAY := 0.022
const SHAFT := 0.018
const ROPE := 0.0065
const TURNS := 5
const ROPE_COLOR := Color(0.46, 0.4, 0.3)

static var _ropes: Dictionary = {}  # weapons tied -> Mesh

var _frame := Transform3D()  # the middle of the bundle, Y toward the blades, in the skeleton's space
var _ahead := Vector3.FORWARD  # which way the hips face
var _weapons: Array[Node3D] = []
var _rope: MeshInstance3D
var _shown := -1


func _init() -> void:
	visible = false
	_rope = MeshInstance3D.new()
	_rope.mesh = _rope_round(1)
	_rope.material_override = Palette.solid(ROPE_COLOR)
	_rope.set_meta("worn", true)
	add_child(_rope)


## How many are in it; below 0: the hero throws nothing, there is no bundle. An empty one is a loop of rope.
## model: makes one weapon, its shaft along Y (Models.polearm).
func show_count(count: int, model: Callable) -> void:
	count = clampi(count, -1, MAX_SHOWN)
	if count == _shown:
		return
	_shown = count
	visible = count >= 0
	while _weapons.size() < count:
		var weapon: Node3D = model.call()
		if weapon == null:
			break
		for mi: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false):
			mi.set_meta("worn", true)
		weapon.transform = _place(_weapons.size())
		add_child(weapon)
		_weapons.append(weapon)
	for i in _weapons.size():
		_weapons[i].visible = i < count
	if count >= 0:
		_rope.mesh = _rope_round(maxi(count, 1))


func count() -> int:
	return maxi(_shown, 0)


## Where the i-th weapon lies, in the skeleton's space: the polearm's own transform.
func slot(i: int) -> Transform3D:
	return _frame * _place(clampi(i, 0, MAX_SHOWN - 1))


## Follows the hips.
func place(sk: Skeleton3D, hips: int) -> void:
	var pose := sk.get_bone_global_pose(hips)
	var turned := pose.basis.orthonormalized() * sk.get_bone_global_rest(hips).basis.inverse()
	var ahead := turned * Vector3.FORWARD
	ahead.y = 0.0
	if ahead.length() > 0.3:  # else he lies on his back or face: as before
		_ahead = ahead.normalized()
	var yaw := Basis.looking_at(_ahead)
	var at := pose.origin + yaw * AT
	var blades := BLADES.normalized()
	var reach := ThrownView.TIP - MIDDLE
	blades.y = -clampf((at.y - CLEAR) / reach, 0.0, -blades.y)
	var flat := Vector2(blades.x, blades.z).normalized() * sqrt(1.0 - blades.y * blades.y)
	_frame = Transform3D(ThrownView.facing(yaw * Vector3(flat.x, blades.y, flat.y)), at)
	transform = _frame


static func _place(i: int) -> Transform3D:
	var p: Array = PLACES[i]
	var across: Vector2 = p[0] * SPACING
	var splay := Basis(Vector3(p[0].y, 0.0, -p[0].x).normalized(), SPLAY) if i > 0 else Basis()
	var turn := splay * Basis(Vector3.UP, deg_to_rad(p[2]))
	return Transform3D(turn, Vector3(across.x, p[1], across.y) - turn.y * MIDDLE)


## A few turns of rope round so many shafts, a knot with two loose ends, and the loop that goes to the belt.
static func _rope_round(tied: int) -> Mesh:
	if _ropes.has(tied):
		return _ropes[tied]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coil := PackedVector3Array()
	var steps := TURNS * 20
	for i in steps + 1:
		var a := TAU * TURNS * i / steps
		var y := (float(i) / steps - 0.5) * TURNS * ROPE * 2.0
		var way := Vector2.from_angle(a)
		coil.append(Vector3(way.x, 0.0, way.y) * _girth(way, tied) + Vector3.UP * y)
	_tube(st, coil, ROPE)
	# The bundle's own axes (ThrownView.facing): X is the hero's left, Z is up; the belt is on the other side.
	var side := -_girth(Vector2.LEFT, tied)
	_tube(st, PackedVector3Array([Vector3(side, -0.02, 0.0), Vector3(side - 0.03, -0.025, 0.005),
		Vector3(side - 0.055, -0.005, 0.0), Vector3(side - 0.05, 0.02, -0.005), Vector3(side, 0.02, 0.0)]), ROPE)
	var knot := Vector3(_girth(Vector2.RIGHT, tied) + ROPE, 0.0, 0.0)
	_tube(st, PackedVector3Array([knot + Vector3(0.0, -0.016, -0.012), knot + Vector3(0.01, 0.0, 0.0),
		knot + Vector3(0.0, 0.016, 0.012)]), ROPE * 1.7)
	for end: Vector3 in [Vector3(0.02, 0.035, -0.12), Vector3(0.012, -0.03, -0.155)]:
		_tube(st, PackedVector3Array([knot, knot + end * 0.35 + Vector3(0.012, 0.0, 0.0), knot + end * 0.7, knot + end]),
			ROPE * 0.8)
	st.generate_normals()
	_ropes[tied] = st.commit()
	return _ropes[tied]


## How far from the middle the rope runs in this direction: over the outermost shafts.
static func _girth(way: Vector2, tied: int) -> float:
	var most := 0.0
	for i in tied:
		most = maxf(most, (PLACES[i][0] as Vector2).dot(way) * SPACING)
	return most + SHAFT + ROPE


static func _tube(st: SurfaceTool, path: PackedVector3Array, radius: float) -> void:
	const SIDES := 6
	var rings: Array[PackedVector3Array] = []
	for i in path.size():
		var along := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var x := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(along)
		var ring := PackedVector3Array()
		for s in SIDES:
			var a := TAU * s / SIDES
			ring.append(path[i] + (x * cos(a) + z * sin(a)) * radius)
		rings.append(ring)
	for i in rings.size() - 1:
		for s in SIDES:
			var n := (s + 1) % SIDES
			for v: Vector3 in [rings[i][s], rings[i + 1][s], rings[i + 1][n], rings[i][s], rings[i + 1][n], rings[i][n]]:
				st.add_vertex(v)
