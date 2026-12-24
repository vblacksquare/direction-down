class_name GroundWave
extends Node3D
## Client: the ring of a "wave" attack (EnemyAttackDef). While the blow is on its way a thin line shows how far it will
## run; after it the ring runs out over the ground: a low rim, as high as a body has to jump, with its glow lying
## behind it. Where the server's wave does not reach (EnemyAttacks.wave_reaches) nothing is drawn.

const SEGMENTS := 96
## The glow the ring drags behind it, metres.
const TAIL := 2.4
const LIFT := 0.12

var _level: Level
var _data: Dictionary
var _mesh := ImmediateMesh.new()
var _look := StandardMaterial3D.new()


## A scrap of what a wave is drawn with (BossView.sample).
static func sample() -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _dress(StandardMaterial3D.new()))
	for p: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.UP]:
		mesh.surface_set_color(Palette.DANGER)
		mesh.surface_add_vertex(p)
	mesh.surface_end()
	return mesh


static func _dress(look: StandardMaterial3D) -> StandardMaterial3D:
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.vertex_color_use_as_albedo = true
	return look


func setup(level: Level, data: Dictionary) -> void:
	_level = level
	_data = data
	_dress(_look)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var reach: float = maxf(data.length, data.from)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _look)
	_band(reach - 0.15, reach, 0.0, 0.0, 0.35, 0.35)
	_end()


## The ring as it is `seconds` after the blow.
func run(seconds: float) -> void:
	var r := EnemyAttacks.wave_radius(_data, seconds)
	var half := float(_data.width) * 0.5
	var top: float = _data.height if float(_data.height) > 0.0 else 1.0
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _look)
	_band(maxf(r - half - TAIL, 0.0), r - half, 0.0, 0.0, 0.0, 0.3)
	_band(r - half, r, 0.0, top, 0.45, 0.9)
	_band(r, r + half, top, 0.0, 0.9, 0.45)
	_end()


## A ring from `inner` to `outer`, its edges so high above the ground and so opaque.
func _band(inner: float, outer: float, low: float, high: float, alpha_in: float, alpha_out: float) -> void:
	var before: Array = []
	for i in SEGMENTS + 1:
		var a := TAU * i / SEGMENTS
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		var now: Array = [_at(dir * inner, low), _at(dir * outer, high)]
		if not before.is_empty() and Vector3.INF not in before and Vector3.INF not in now:
			for part: Array in [[before[0], alpha_in], [before[1], alpha_out], [now[1], alpha_out],
					[before[0], alpha_in], [now[1], alpha_out], [now[0], alpha_in]]:
				_mesh.surface_set_color(Color(Palette.DANGER, part[1]))
				_mesh.surface_add_vertex(part[0])
		before = now


## The point of the ground at `offset` from the blow, or INF where the wave does not get.
func _at(offset: Vector3, above: float) -> Vector3:
	var p: Vector3 = (_data.points[0] as Vector3) + offset
	p.y = _level.height_at(p.x, p.z)
	return p + Vector3(0.0, LIFT + above, 0.0) if EnemyAttacks.wave_reaches(_data, p.y) else Vector3.INF


func _end() -> void:
	# Nothing of it on ground it can reach: a surface may not be empty.
	for i in 3:
		_mesh.surface_set_color(Color.TRANSPARENT)
		_mesh.surface_add_vertex(_data.points[0])
	_mesh.surface_end()
