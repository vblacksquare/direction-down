class_name GroundRibbon
extends MeshInstance3D
## A ribbon of ghostly liquid lying on the ground behind something that slides over it (BladeCut, GhostSlick). It
## follows the ground under it; its outline and look are made by the shader. UV: metres along the way (fixed to the
## ground) and metres across from the middle; UV2: age, 0 fresh to 1 gone, and metres behind the newest point.

## Metres between the ribbon's points.
const STEP := 0.12
## Above the ground, metres.
const LIFT := 0.03
## The steepest way up or down that is followed where no ground is found (metres per metre).
const MAX_RISE := 1.0
## A step longer than this is a teleport, not a slide.
const JUMP := 3.0
const COLOR := Color(0.3, 0.85, 1.0)

## Oldest first: [middle, left edge, metres along the way, age 0 to 1, right edge], in world space.
var _samples: Array[Array] = []
var _half: float  # half the ribbon's width, metres
var _columns: int  # quads across it
var _last := Vector3.ZERO
var _rise := 0.0  # metres up per metre of the way


func _init(shader: Shader, half: float, columns: int) -> void:
	_half = half
	_columns = columns
	mesh = ImmediateMesh.new()
	var look := ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("color", COLOR)
	material_override = look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	visible = false


## How many points make the ribbon now (for tests).
func sample_count() -> int:
	return _samples.size()


## Follows the ground's slope, from how the hero moves over it.
func _follow_slope(delta: float, pos: Vector3) -> void:
	var way := Vector2(pos.x - _last.x, pos.z - _last.z).length()
	if way > 0.01:
		var rise := clampf((pos.y - _last.y) / way, -MAX_RISE, MAX_RISE)
		_rise = lerpf(_rise, rise, minf(1.0, delta * 15.0))
	_last = pos


func _laid(at: Vector3) -> Vector3:
	return GroundMarks.on_ground(self, at) + Vector3.UP * LIFT


func _sample(on: Vector3, forward: Vector3, along: float, age: float) -> Array:
	var side := forward.cross(Vector3.UP).normalized() * _half
	return [_laid(on), _laid(on - side), along, age, _laid(on + side)]


## The ribbon's end is over `on` now. The newest point rides with it; it is left behind once it is a STEP away from
## the one before.
func _extend(on: Vector3, forward: Vector3) -> void:
	if _samples.size() < 2:
		_samples = [_sample(on, forward, 0.0, 0.0), _sample(on, forward, 0.0, 0.0)]
		return
	var fixed: Array = _samples[-2]
	var newest := _sample(on, forward, 0.0, 0.0)
	var gone := (newest[0] as Vector3).distance_to(fixed[0])
	newest[2] = float(fixed[2]) + gone
	_samples[-1] = newest
	if gone >= STEP:
		_samples.append(newest.duplicate())


func _drop_dried() -> void:
	while not _samples.is_empty() and _samples[0][3] >= 1.0:
		_samples.pop_front()


func _throw(drops: GPUParticles3D, at: Vector3) -> void:
	drops.amount_ratio = float(Settings.values.effects_intensity) * float(Settings.values.particle_amount) \
			* EffectLoad.level
	if drops.is_inside_tree():
		drops.global_position = at


func _draw() -> void:
	var im := mesh as ImmediateMesh
	im.clear_surfaces()
	var n := _samples.size()
	visible = n >= 2
	if n < 2:
		return
	global_transform = Transform3D.IDENTITY
	var head: float = _samples[-1][2]
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n - 1:
		for c in _columns:
			_vertex(im, _samples[i], c, head)
			_vertex(im, _samples[i], c + 1, head)
			_vertex(im, _samples[i + 1], c, head)
			_vertex(im, _samples[i], c + 1, head)
			_vertex(im, _samples[i + 1], c + 1, head)
			_vertex(im, _samples[i + 1], c, head)
	im.surface_end()


func _vertex(im: ImmediateMesh, s: Array, column: int, head: float) -> void:
	var across := 2.0 * column / _columns - 1.0  # -1 the left edge, 1 the right one
	var middle: Vector3 = s[0]
	im.surface_set_uv(Vector2(s[2], across * _half))
	im.surface_set_uv2(Vector2(s[3], head - float(s[2])))
	im.surface_add_vertex(middle.lerp(s[1] if across < 0.0 else s[4], absf(across)))


## Drops of the liquid thrown up from the ground, carried along with the hero a little.
func _drops(count: int, life: float, power: float, radius: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.emitting = false
	p.amount = count
	p.lifetime = life
	p.local_coords = false
	p.top_level = true
	p.visibility_aabb = AABB(Vector3(-8.0, -2.0, -8.0), Vector3(16.0, 6.0, 16.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = radius
	process.direction = Vector3.UP
	process.spread = 50.0
	process.initial_velocity_min = 1.6 * power
	process.initial_velocity_max = 4.2 * power
	process.inherit_velocity_ratio = 0.4
	process.gravity = Vector3(0.0, -14.0, 0.0)
	process.scale_min = 0.5
	process.scale_max = 1.3
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	process.scale_curve = shrink_tex
	p.process_material = process
	var drop := SphereMesh.new()
	drop.radius = 0.022
	drop.height = 0.044
	drop.radial_segments = 8
	drop.rings = 4
	drop.material = Palette.unshaded(COLOR)
	p.draw_pass_1 = drop
	add_child(p)
	return p
