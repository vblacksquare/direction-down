class_name GrabVines
extends Node3D
## Client: the vines of a "vines" attack (EnemyAttackDef). Out of the ground by the caster's hands one runs to every enemy it
## has seized, winds round it, and lifts it up; when the enemy is thrown the vine lets go and sinks back. Where the
## enemies are is what EnemyView draws: nothing of it is sent.

const COLOR := Color(0.085, 0.075, 0.055)
## Seconds a vine takes to reach its enemy, and to sink back into the ground.
const GROW := 0.45
const SINK := 0.5
const RINGS := 44
const SIDES := 5
## Of the caster's height: how thick a vine is at the ground, and where it comes out, to the side and ahead.
const THICK := 0.03
const SIDE := 0.34
const AHEAD := 0.29
## How often it winds round what it holds, and how much of its length does.
const TURNS := 2.2
const COIL := 0.35


class Vine:
	var slot := -1
	var gen := -1
	var root := Vector3.ZERO
	var tip := Vector3.INF  # the middle of the enemy, where it last was
	var hold := 0.5  # how wide and how high the enemy is
	var tall := 1.0
	var freed := -1.0  # when it let go


var vines: Array[Vine] = []
var _world: World
var _mesh := ArrayMesh.new()
var _look: Material
# What is being drawn this frame, all vines in one surface.
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _corners := PackedInt32Array()
var _tall := 1.0
var _time := 0.0


func setup(world: World, data: Dictionary) -> void:
	_world = world
	_look = Palette.solid(COLOR)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	add_child(mi)
	var origin: Vector3 = data.points[0]
	var c: Variant = world.enemy_view.cur.get(int(data.enemy)) if world.enemy_view else null
	if c != null:
		_tall = EnemyWorld.type_table()[c[1]].height * EnemyView._size(c)
	var turn := Basis(Vector3.UP, data.yaw)
	for k: int in (data.held as Array).size():
		var v := Vine.new()
		v.slot = data.held[k][0]
		v.gen = data.held[k][1]
		# As the server hangs them: by turns on its right and on its left.
		v.root = origin + turn * Vector3((1.0 if k % 2 == 0 else -1.0) * SIDE + 0.03 * (k >> 1), 0.0, -AHEAD) * _tall
		v.root.y = world.level.height_at(v.root.x, v.root.z) - 0.2
		vines.append(v)


## The enemy in `slot` was thrown.
func let_go(slot: int) -> void:
	for v in vines:
		if v.slot == slot and v.freed < 0.0:
			v.freed = _time


func draw(time: float) -> void:
	_time = time
	_mesh.clear_surfaces()
	_points.clear()
	_normals.clear()
	_corners.clear()
	for v in vines:
		_follow(v)
		if v.tip == Vector3.INF:
			continue
		var grown := clampf(time / GROW, 0.0, 1.0)
		if v.freed >= 0.0:
			grown = 1.0 - (time - v.freed) / SINK
		if grown <= 0.01:
			continue
		_tube(_path(v, grown), THICK * _tall)
	if _points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_INDEX] = _corners
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.surface_set_material(0, _look)


## Where the enemy is drawn now. One that is gone frees its vine.
func _follow(v: Vine) -> void:
	if v.freed >= 0.0:
		return
	var view := _world.enemy_view
	var c: Variant = view.cur.get(v.slot) if view else null
	if c == null or int(c[0]) != v.gen:
		if v.tip != Vector3.INF:
			v.freed = _time
		return
	var def := EnemyWorld.type_table()[c[1]]
	var size := EnemyView._size(c)
	v.hold = def.radius * size
	v.tall = def.height * size
	v.tip = view.centre_of(v.slot)


## From the ground in a bow up to the enemy and round it, as far as it has grown (0..1).
func _path(v: Vine, grown: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var way := v.tip - v.root
	var flat := Vector3(way.x, 0.0, way.z)
	var from := atan2(flat.x, flat.z) + PI
	var coils := v.freed < 0.0
	for i in RINGS + 1:
		var k := grown * i / RINGS
		var reach := minf(k / (1.0 - COIL), 1.0) if coils else k
		# Straight up first, then over to it.
		var p := v.root + flat * pow(reach, 1.6) + Vector3(0.0, way.y * (1.0 - (1.0 - reach) * (1.0 - reach)), 0.0)
		p += Vector3(sin(reach * 9.0 + _time * 2.0 + v.slot), 0.0, cos(reach * 7.0 + _time * 1.6)) * 0.12 * sin(reach * PI)
		if coils:
			var round_it := clampf((k - 1.0 + COIL) / COIL, 0.0, 1.0)
			var a := from + TAU * TURNS * round_it
			p += Vector3(sin(a), 0.0, cos(a)) * v.hold * 1.15 * reach * reach
			p.y += (round_it - 0.5) * v.tall * 0.6 * reach
		out.append(p)
	return out


## Adds a tube along the path, thinner towards its end.
func _tube(path: PackedVector3Array, thick: float) -> void:
	var side := Vector3.RIGHT
	for i in path.size():
		var along := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side = (side - along * side.dot(along)).normalized()  # carried along, so that it does not twist
		var up := side.cross(along)
		var r := thick * lerpf(1.0, 0.3, float(i) / (path.size() - 1))
		var first := _points.size()
		for s in SIDES:
			var a := TAU * s / SIDES
			var n := side * cos(a) + up * sin(a)
			_points.append(path[i] + n * r)
			_normals.append(n)
			if i > 0:
				var next := (s + 1) % SIDES
				_corners.append_array([first - SIDES + s, first - SIDES + next, first + next,
					first - SIDES + s, first + next, first + s])
