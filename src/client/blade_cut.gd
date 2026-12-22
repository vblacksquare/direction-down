class_name BladeCut
extends MeshInstance3D
## The gash the dragged blade leaves in the ground while its hero slides, and the ghostly liquid welling up in
## it. One ribbon laid where the blade's point has been; the outline and the look are the shader's
## (blade_cut.gdshader). advance() it every frame, sliding or not.

## Seconds a stretch of the cut lasts: torn, filled, dried up. Shorter than PlayerMotor.SLIDE_REST, so the last
## cut is gone before the next one starts.
const LIFE := 1.3
## Half the ribbon's width, metres: room for the cracks and what spills over.
const HALF := 0.3
## Metres between the ribbon's points.
const STEP := 0.12
## Above the ground, metres.
const LIFT := 0.03
## The grass is pressed down this far round the blade, metres.
const PRESS := 0.6
## The blade cuts from the moment its point is this near the height of the hero's feet, metres. (Not the ground's
## height under it: the hero does not tilt with a slope, so going up it the point hangs above the ground.)
const BITE := 0.05
## The steepest way up or down the cut follows (metres per metre).
const MAX_RISE := 1.0
## A step longer than this is a teleport, not a slide.
const JUMP := 3.0
const COLOR := Color(0.3, 0.85, 1.0)
const SHADER := preload("res://src/client/blade_cut.gdshader")

## Oldest first: [middle, left edge, metres along the cut, age 0 to 1, right edge], in world space.
var _samples: Array[Array] = []
var _sliding := false
var _cutting := false  # the blade has bitten in this slide
var _last := Vector3.ZERO
var _rise := 0.0  # metres up per metre of the way
var _spray: GPUParticles3D
var _splash: GPUParticles3D


func _init() -> void:
	mesh = ImmediateMesh.new()
	var look := ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("color", COLOR)
	material_override = look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	visible = false
	_spray = _drops(26, 0.4, 0.8)
	_splash = _drops(26, 0.45, 1.1)
	_splash.one_shot = true
	_splash.explosiveness = 1.0


## sliding: the hero slides now; pos: where he is drawn (his feet); forward: the way he slides; tip: the blade's
## point, in world space.
func advance(delta: float, sliding: bool, pos: Vector3, forward: Vector3, tip: Vector3) -> void:
	if sliding and not _sliding:
		_rise = 0.0
		_last = pos
	_sliding = sliding
	_cutting = _cutting and sliding
	for s in _samples:
		s[3] += delta / LIFE
	if sliding:
		if pos.distance_to(_last) > JUMP:
			_samples.clear()
			_cutting = false
		_lean(delta, pos)
		var ground := pos.y + _rise * (tip - pos).dot(forward)
		if not _cutting and tip.y - pos.y < BITE:
			_cutting = true
			_samples.clear()
			_throw(_splash, _laid(Vector3(tip.x, ground, tip.z)))
			_splash.restart()
		if _cutting:
			_cut(Vector3(tip.x, ground, tip.z), forward)
	_spray.emitting = _cutting
	while not _samples.is_empty() and _samples[0][3] >= 1.0:
		_samples.pop_front()
	_draw()


## How many points make the ribbon now (for tests).
func sample_count() -> int:
	return _samples.size()


## Follows the ground's slope, from how the hero moves over it.
func _lean(delta: float, pos: Vector3) -> void:
	var way := Vector2(pos.x - _last.x, pos.z - _last.z).length()
	if way > 0.01:
		var rise := clampf((pos.y - _last.y) / way, -MAX_RISE, MAX_RISE)
		_rise = lerpf(_rise, rise, minf(1.0, delta * 15.0))
	_last = pos


func _laid(at: Vector3) -> Vector3:
	return GroundMarks.on_ground(self, at) + Vector3.UP * LIFT


## The blade is over `on` now. The newest point rides with it; it is left behind once it is a STEP away from the
## one before.
func _cut(on: Vector3, forward: Vector3) -> void:
	var side := forward.cross(Vector3.UP).normalized() * HALF
	var at := _laid(on)
	var left := _laid(on - side)
	var right := _laid(on + side)
	GroundMarks.press(at, PRESS)
	_throw(_spray, at)
	if _samples.is_empty():
		for i in 2:
			_samples.append([at, left, 0.0, 0.0, right])
		return
	if _samples.size() < 2:
		_samples.append(_samples[-1].duplicate())
	var fixed: Array = _samples[-2]
	var gone := at.distance_to(fixed[0])
	_samples[-1] = [at, left, float(fixed[2]) + gone, 0.0, right]
	if gone >= STEP:
		_samples.append(_samples[-1].duplicate())


func _throw(drops: GPUParticles3D, at: Vector3) -> void:
	drops.amount_ratio = float(Settings.values.effects_intensity)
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
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for s in _samples:
		var along: float = s[2]
		for across: float in [-HALF, HALF]:
			im.surface_set_uv(Vector2(along, across))
			im.surface_set_uv2(Vector2(s[3], head - along))
			im.surface_add_vertex(s[1] if across < 0.0 else s[4])
	im.surface_end()


## Drops of the liquid thrown up from the ground, carried along with the hero a little.
func _drops(count: int, life: float, power: float) -> GPUParticles3D:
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
	process.emission_sphere_radius = 0.05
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
