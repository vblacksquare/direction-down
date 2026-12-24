class_name GrabVines
extends Node3D
## Client: the vines of a "vines" attack (EnemyAttackDef). Out of the ground by the caster's hands one runs to every enemy it
## has seized, winds round it, and lifts it up; when the enemy is thrown the vine lets go and sinks back. Where the
## enemies are is what EnemyView draws: nothing of it is sent.

const COLOR := Color(0.17, 0.11, 0.068)
## The thorns along it, pale as torn wood; and the earth it throws up as it breaks out.
const THORN := Color(0.4, 0.3, 0.17)
const DUST := Color(0.3, 0.27, 0.23, 0.5)
## Every how many rings a thorn stands out, and how far, as shares of the vine's thickness.
const THORNS := 3
const THORN_LONG := 2.6
## Seconds a vine takes to reach its enemy, and to sink back into the ground.
const GROW := 0.45
const SINK := 0.5
const RINGS := 44
const SIDES := 5
## Of the caster's height: how thick a vine is at the ground, and where it comes out, to the side and ahead.
const THICK := 0.026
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
var _thorn_look: Material
var _thorns := PackedVector3Array()
var _thorn_normals := PackedVector3Array()
# What is being drawn this frame, all vines in one surface.
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _corners := PackedInt32Array()
var _tall := 1.0
var _time := 0.0


func setup(world: World, data: Dictionary) -> void:
	_world = world
	_look = Palette.solid(COLOR)
	_thorn_look = Palette.solid(THORN)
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
		_break_out(v.root + Vector3(0.0, 0.3, 0.0))


## Earth and dust where a vine comes out of the ground.
func _break_out(at: Vector3) -> void:
	var motes := FxMotes.of(_world.fx_root())
	for i in FxMotes.some(14.0, at):
		var out := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
		motes.puff(at, out * 3.0 + Vector3(0.0, randf_range(0.5, 3.0), 0.0), DUST, randf_range(0.9, 1.6), 0.7, 2.4, 2.6, 0.3)
		# torn splinters, long and thin: a cube in the air reads as a die
		motes.bit(at, out * 4.0 + Vector3(0.0, randf_range(3.0, 9.0), 0.0), Color(COLOR, 0.0),
			Vector3(randf_range(0.04, 0.09), randf_range(0.03, 0.06), randf_range(0.2, 0.55)), 1.8, at.y - 0.3)


## The enemy in `slot` was thrown.
func let_go(slot: int) -> void:
	for v in vines:
		if v.slot == slot and v.freed < 0.0:
			v.freed = _time


## A scrap of what the vines are made of (BossView.sample).
static func sample() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var mesh := ArrayMesh.new()
	for color: Color in [COLOR, THORN]:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, Palette.solid(color))
	return mesh


func draw(time: float) -> void:
	_time = time
	_mesh.clear_surfaces()
	_points.clear()
	_normals.clear()
	_corners.clear()
	_thorns.clear()
	_thorn_normals.clear()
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
	if _thorns.is_empty():
		return
	var spikes := []
	spikes.resize(Mesh.ARRAY_MAX)
	spikes[Mesh.ARRAY_VERTEX] = _thorns
	spikes[Mesh.ARRAY_NORMAL] = _thorn_normals
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, spikes)
	_mesh.surface_set_material(1, _thorn_look)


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
			# Once it has it, it tightens again and again.
			var squeeze := pow(maxf(0.0, sin((_time - GROW) * 8.0 + v.slot)), 4.0) if _time > GROW else 0.0
			p += Vector3(sin(a), 0.0, cos(a)) * v.hold * (1.15 - 0.3 * squeeze) * reach * reach
			p.y += (round_it - 0.5) * v.tall * 0.6 * reach
		out.append(p)
	return out


## Adds two strands twisted round each other along the path, thinner towards its end: a root rope, not a plank.
func _tube(path: PackedVector3Array, thick: float) -> void:
	for strand in 2:
		var side := Vector3.RIGHT
		for i in path.size():
			var along := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			side = (side - along * side.dot(along)).normalized()  # carried along, so that it does not twist
			var up := side.cross(along)
			var r := thick * lerpf(1.0, 0.3, float(i) / (path.size() - 1))
			var turn := i * 0.5 + strand * PI
			var middle := path[i] + (side * cos(turn) + up * sin(turn)) * r * 0.72
			r *= 0.68
			var first := _points.size()
			if i % (THORNS * 2) == 1 + strand * THORNS:
				_thorn(middle, (side * cos(i * 2.4) + up * sin(i * 2.4)).normalized(), along, r)
			for s in SIDES:
				var a := TAU * s / SIDES
				var n := side * cos(a) + up * sin(a)
				_points.append(middle + n * r)
				_normals.append(n)
				if i > 0:
					var next := (s + 1) % SIDES
					_corners.append_array([first - SIDES + s, first - SIDES + next, first + next,
						first - SIDES + s, first + next, first + s])


## A thorn standing out of the vine at `at`, hooked back along it.
func _thorn(at: Vector3, out: Vector3, along: Vector3, r: float) -> void:
	var tip := at + out * r * THORN_LONG - along * r * 1.4
	var side := along.cross(out).normalized()
	var base: Array[Vector3] = [at + along * r * 0.8, at - along * r * 0.4 + side * r * 0.7, at - along * r * 0.4 - side * r * 0.7]
	for k in 3:
		var a := base[k]
		var b := base[(k + 1) % 3]
		var normal := (b - a).cross(tip - a).normalized()
		if normal.dot((a + b) * 0.5 - at) < 0.0:
			normal = -normal
		# (Godot's front faces wind the other way round from their normal)
		var turned := (tip - a).cross(b - a).dot(normal) > 0.0
		for v: Vector3 in [a, b, tip] if turned else [a, tip, b]:
			_thorns.append(v)
			_thorn_normals.append(normal)
