class_name GhostTrail
extends MeshInstance3D
## The ghostly liquid a thrown weapon tears along behind it: strands wound round its way
## (ghost_trail.gdshader), which open out and are gone almost at once, and a few drops. Wound, not one straight
## ribbon: the thrower looks along the flight and would see that one end on. follow() the weapon every frame it flies,
## advance() the trail every frame until it says it is over.

## Seconds a piece of the trail lasts.
const LIFE := 0.22
const DROPS_LIFE := 0.25
const STRANDS := 3
## Half the width of a strand, metres, and how far behind the blade's point it is that wide.
const HALF_WIDTH := 0.13
const SWELL := 1.1
## The strands wind round the flight at this distance, metres, fresh and at the end of their life, turning this many
## radians a metre.
const WOUND := Vector2(0.05, 0.3)
const TURN := 0.9
## Metres between its points at most, and more of them than this are never added at once.
const STEP := 0.35
const MAX_STEPS := 12

## How thick it is: 1 for an ordinary throw.
var power := 1.0
var _points: Array[Array] = []  # [where, metres flown, age], the newest last
var _im := ImmediateMesh.new()
var _drops: CPUParticles3D
var _follows := false
var _idle := 0.0


func _init() -> void:
	top_level = true
	mesh = _im
	var look := ShaderMaterial.new()
	look.shader = preload("res://src/client/ghost_trail.gdshader")
	look.set_shader_parameter("seed", randf() * 50.0)
	material_override = look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 0.5  # the shader widens the ribbon
	_drops = GhostLightning.drop_burst(self, 14, Vector3.UP, 180.0, Vector2(0.3, 1.4))
	_drops.one_shot = false
	_drops.explosiveness = 0.0
	_drops.lifetime = DROPS_LIFE
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_drops.emission_box_extents = Vector3(0.05, 1.0, 0.05)


## The weapon is here now, its point `tip` metres along its Y.
func follow(weapon: Transform3D, tip: float) -> void:
	_follows = true
	_drops.global_transform = weapon
	_drops.emitting = _drops.visible
	var at := weapon * Vector3(0.0, tip, 0.0)
	if _points.is_empty():
		_points.append([at, 0.0, 0.0])
		return
	var last: Array = _points[-1]
	var from: Vector3 = last[0]
	var way := from.distance_to(at)
	if way < 0.01:
		return
	var steps := clampi(ceili(way / STEP), 1, MAX_STEPS)
	for i in range(1, steps + 1):
		var t := float(i) / steps
		_points.append([from.lerp(at, t), float(last[1]) + way * t, float(last[2]) * (1.0 - t)])


## True once nothing is left of it.
func advance(delta: float) -> bool:
	for p in _points:
		p[2] += delta / LIFE
	while not _points.is_empty() and _points[0][2] >= 1.0:
		_points.pop_front()
	_idle = 0.0 if _follows else _idle + delta
	_drops.emitting = _drops.visible and _follows
	_follows = false
	_draw()
	return _idle > maxf(LIFE, DROPS_LIFE)


func _draw() -> void:
	_im.clear_surfaces()
	var last := _points.size() - 1
	if last < 1:
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in STRANDS:
		var rows: Array[Array] = []  # [where, the way it runs, metres flown, half the width, age]
		for i in last + 1:
			rows.append(_on_strand(strand, i))
		for i in last:
			var way := (rows[i][0] as Vector3).direction_to(rows[i + 1][0])
			rows[i][1] = way
			rows[i + 1][1] = way
		for i in last:
			for c: Array in [[i, -1.0], [i, 1.0], [i + 1, 1.0], [i, -1.0], [i + 1, 1.0], [i + 1, -1.0]]:
				var v: Array = rows[c[0]]
				_im.surface_set_normal(v[1])
				# Each strand a part of the noise of its own.
				_im.surface_set_uv(Vector2(float(v[2]) + strand * 37.0, c[1]))
				_im.surface_set_uv2(Vector2(v[3], v[4]))
				_im.surface_add_vertex(v[0])
	_im.surface_end()


func _on_strand(strand: int, i: int) -> Array:
	var p := _points[i]
	var last := _points.size() - 1
	var dir := (_points[maxi(i - 1, 0)][0] as Vector3).direction_to(_points[mini(i + 1, last)][0])
	var grown := smoothstep(0.0, SWELL, float(_points[last][1]) - float(p[1]))
	var aside := GhostLightning.across(dir).rotated(dir, float(p[1]) * TURN + strand * TAU / STRANDS)
	return [(p[0] as Vector3) + aside * lerpf(WOUND.x, WOUND.y, p[2]) * grown * power, dir, p[1], HALF_WIDTH * grown * power, p[2]]
