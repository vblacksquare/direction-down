class_name WeaponBundle
extends Node3D
## The throwing weapons a hero has in store: a bundle at the left side of his waist, blades down behind him, tied round
## the middle with a rope that hangs on the belt. A child of the skeleton, put in its place by ThrowLayer, which also
## says how many there are. The one in the hand is not among them. With none in it there is nothing to tie: the rope
## hangs down from the belt and swings as he moves.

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
## The loose rope: where it is tied to the belt, from the hips' bone in the hero's space, and how long it is, metres.
const TIED_AT := Vector3(-0.158, 0.045, 0.02)
const LENGTH := 0.42
const GRAVITY := 9.8
## How fast its swing dies down and how much the air holds it back, per second.
const SWING_DAMPING := 2.5
const AIR := 0.5
## It never swings further than this from straight down, radians: a stop at full speed does not throw it up.
const MOST_LEAN := 0.8
## A jump of the hero by more than this in a frame is no movement: the rope goes along, metres.
const TELEPORT := 1.0

static var _ropes: Dictionary = {}  # weapons tied -> Mesh

var _frame := Transform3D()  # the middle of the bundle, Y toward the blades, in the skeleton's space
var _ahead := Vector3.FORWARD  # which way the hips face
var _weapons: Array[Node3D] = []
var _rope: MeshInstance3D
var _loose: MeshInstance3D  # the rope with nothing in it
var _knot := Vector3.INF  # where the loose rope is tied, in global space; INF: not known yet
var _was_knot := Vector3.INF
var _end := Vector3.ZERO  # where it hangs to, in global space
var _end_speed := Vector3.ZERO
var _shown := -1


func _init() -> void:
	visible = false
	_rope = _piece(_rope_round(1))
	_loose = _piece(_rope_loose())


func _piece(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Palette.solid(ROPE_COLOR)
	mi.set_meta("worn", true)
	add_child(mi)
	return mi


## How many are in it; below 0: the hero throws nothing, there is no bundle. An empty one is a rope hanging down.
## model: makes one weapon, its shaft along Y (Models.polearm).
func show_count(count: int, model: Callable) -> void:
	count = clampi(count, -1, MAX_SHOWN)
	if count == _shown:
		return
	if count == 0 and _shown > 0 and _knot != Vector3.INF:  # untied: it falls from where the bundle was
		_end = _knot + global_basis.y.normalized() * LENGTH
		_end_speed = Vector3.ZERO
	_shown = count
	visible = count >= 0
	_rope.visible = count > 0
	_loose.visible = count == 0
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
	if count > 0:
		_rope.mesh = _rope_round(count)


func count() -> int:
	return maxi(_shown, 0)


## The loose rope swings: a weight on a string that the belt pulls along.
func swing(delta: float) -> void:
	if _knot == Vector3.INF or delta <= 0.0:
		return
	if _was_knot == Vector3.INF:
		_was_knot = _knot
		_end = _knot + Vector3.DOWN * LENGTH
	var moved := _knot - _was_knot
	_was_knot = _knot
	if moved.length() > TELEPORT:
		_end += moved
		return
	delta = minf(delta, 0.05)
	_end_speed = _end_speed.lerp(moved / delta, 1.0 - exp(-SWING_DAMPING * delta))
	_end_speed *= exp(-AIR * delta)
	_end_speed += Vector3.DOWN * GRAVITY * delta
	var before := _end
	_end += _end_speed * delta
	var way := (_end - _knot).normalized()
	var lean := Vector3.DOWN.angle_to(way)
	if lean > MOST_LEAN:
		way = Vector3.DOWN.slerp(way, MOST_LEAN / lean) if lean < PI - 0.01 else Vector3.DOWN
	_end = _knot + way * LENGTH
	_end_speed = (_end - before) / delta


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
	if sk.is_inside_tree():
		_hang(sk, pose.origin + yaw * TIED_AT, yaw)


## The loose rope goes from the belt toward its swinging end, never into the leg nor into the ground.
func _hang(sk: Skeleton3D, tied: Vector3, yaw: Basis) -> void:
	_knot = sk.global_transform * tied
	var way := Vector3.DOWN
	if _was_knot != Vector3.INF:
		way = yaw.inverse() * (sk.global_basis.inverse() * (_end - _was_knot)).normalized()
	way.x = minf(way.x, 0.0)
	way.y = -clampf((tied.y - CLEAR) / LENGTH, 0.05, maxf(-way.y, 0.05))
	var flat := Vector2(way.x, way.z)
	flat = (flat.normalized() if flat.length() > 0.01 else Vector2.DOWN) * sqrt(1.0 - way.y * way.y)
	var lean := Basis(Quaternion(Vector3.DOWN, Vector3(flat.x, way.y, flat.y)))
	_loose.transform = _frame.affine_inverse() * Transform3D(yaw * lean, tied)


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


## The rope with nothing in it, hanging from its knot at the origin down -Y (-X is out from the hip): a loop over the
## belt and two ends of different length, each knotted against fraying.
static func _rope_loose() -> Mesh:
	if _ropes.has(0):
		return _ropes[0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var loop := PackedVector3Array()
	for i in 17:
		var a := TAU * i / 16.0
		loop.append(Vector3(0.002 - 0.018 * cos(a), -0.004 + 0.026 * sin(a), 0.004 * cos(a)))
	_tube(st, loop, ROPE)
	_tube(st, PackedVector3Array([Vector3(-0.014, -0.028, -0.014), Vector3(-0.022, -0.034, 0.0),
		Vector3(-0.014, -0.04, 0.014)]), ROPE * 1.7)
	for end: Array in [[LENGTH, -0.022, 0.0], [LENGTH * 0.74, 0.026, 2.0]]:
		var path := PackedVector3Array()
		for i in 13:
			var t := i / 12.0
			# Out over the hip, then straight down, with the slack waves of a rope that was tied for long.
			path.append(Vector3(-0.014 - 0.04 * smoothstep(0.0, 0.6, t) + 0.005 * sin(t * 9.0 + end[2]) * t,
				lerpf(-0.034, -end[0], t), end[1] * smoothstep(0.0, 0.5, t) + 0.008 * sin(t * 7.0 + end[2]) * t))
		_tube(st, path, ROPE)
		var tip := path[-1]
		_tube(st, PackedVector3Array([tip + Vector3.UP * 0.022, tip + Vector3.UP * 0.008]), ROPE * 1.8)
	st.generate_normals()
	_ropes[0] = st.commit()
	return _ropes[0]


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
