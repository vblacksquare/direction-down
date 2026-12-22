class_name GhostSlick
extends MeshInstance3D
## The ghostly liquid a hero casts under his sneakers to slide on: a slick on the ground from the tip of the
## ghost leg's shoe to behind the body, and the trail it leaves, which dries up and breaks into drops. It is
## one ribbon laid along the way of the slide; the outline and the look are the shader's (ghost_slick.gdshader).
## advance() it every frame, sliding or not.

## The hand meets the ground this long after the slide begins (hero_anim.SLIDE_CAST): the slick is there.
const CAST := 0.1
## Seconds the slick takes to spread to its full width.
const SPREAD := 0.14
## How far ahead of the hero's origin the slick begins (past the front shoe) and how long it is, metres: this
## much of it stays fresh while the slide lasts.
const REACH := 1.0
const LENGTH := 1.4
## The end of a fresh slick runs out over this much of it, metres.
const TAIL := 0.5
## Seconds the trail takes to dry up.
const LIFE := 0.7
## Half the ribbon's width, metres: the slick at its widest, with room for its wobble.
const HALF := 0.48
## Metres between the ribbon's points.
const STEP := 0.12
## Above the ground, metres: clear of it, under the soles.
const LIFT := 0.02
## The steepest way up or down the slick follows (metres per metre).
const MAX_RISE := 1.0
## A step longer than this is a teleport, not a slide.
const JUMP := 3.0
const COLOR := Color(0.3, 0.85, 1.0)
const SHADER := preload("res://src/client/ghost_slick.gdshader")

## Oldest first: [middle, the way to the right, metres along the slide, dried up 0 to 1], in world space.
var _samples: Array[Array] = []
var _on := false
var _time := 0.0  # since the slide began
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
	_spray = _drops(18, 0.4, 0.6)
	_splash = _drops(22, 0.45, 0.9)
	_splash.one_shot = true
	_splash.explosiveness = 1.0


## sliding: the hero slides now; pos: where he is drawn (his feet); forward: the way he slides.
func advance(delta: float, sliding: bool, pos: Vector3, forward: Vector3) -> void:
	if sliding and not _on:
		_samples.clear()
		_time = 0.0
		_rise = 0.0
		_last = pos
	_on = sliding
	if _on:
		if pos.distance_to(_last) > JUMP:
			_samples.clear()
		_time += delta
		_lean(delta, pos)
		if _time >= CAST:
			_pour(pos, Vector3(forward.x, 0.0, forward.z).normalized())
	_spray.emitting = _on and not _samples.is_empty()
	if _samples.is_empty():
		visible = false
		return
	var head: float = _samples[-1][2]
	for s in _samples:
		if not _on or head - float(s[2]) > LENGTH:
			s[3] += delta / LIFE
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


## The slick is under the hero now: the first time all of it, then as far as he has moved on.
func _pour(pos: Vector3, forward: Vector3) -> void:
	var along := forward + Vector3.UP * _rise
	var side := forward.cross(Vector3.UP)
	var front := pos + along * REACH + Vector3.UP * LIFT
	if _samples.is_empty():
		var points := ceili(LENGTH / STEP)
		for i in points + 1:
			var back := LENGTH * (1.0 - float(i) / points)
			# Dried up toward its very end, so that it ends in a ragged tail, not a straight cut.
			_samples.append([front - along * back, side, -back, 0.95 * (1.0 - smoothstep(0.0, TAIL, LENGTH - back))])
		_burst_drops(pos + along * REACH * 0.4)
	else:
		# The newest point rides at the front; it is left behind once it is a STEP away from the one before.
		var fixed: Array = _samples[-2]
		var gone := front.distance_to(fixed[0])
		if (front - (fixed[0] as Vector3)).dot(forward) > 0.0:
			_samples[-1] = [front, side, float(fixed[2]) + gone, 0.0]
			if gone >= STEP:
				_samples.append(_samples[-1].duplicate())
	(material_override as ShaderMaterial).set_shader_parameter("grow", smoothstep(0.0, 1.0, (_time - CAST) / SPREAD))
	_spray.amount_ratio = float(Settings.values.effects_intensity)
	_spray.global_position = pos + along * REACH * 0.6 + Vector3.UP * LIFT


func _burst_drops(at: Vector3) -> void:
	if not is_inside_tree():
		return
	_splash.amount_ratio = float(Settings.values.effects_intensity)
	_splash.global_position = at + Vector3.UP * LIFT
	_splash.restart()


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
			im.surface_add_vertex((s[0] as Vector3) + (s[1] as Vector3) * across)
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
	process.emission_sphere_radius = 0.16
	process.direction = Vector3.UP
	process.spread = 62.0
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
