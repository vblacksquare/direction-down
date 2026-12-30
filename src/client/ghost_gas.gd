class_name GhostGas
extends Node3D
## The gas the hero's ghostly parts are made of, let loose: the cloud he comes into being from (gather()), his last
## breath, when it leaves the body and drifts up to the sky (leave()), and what a push off the ghost leg blows out (kick()). It lives in the world, lights what is round it and frees itself once it is gone.

const COLOR := Color(0.3, 0.88, 1.0)

## The process material of an emitter as _puffs() first makes it, held for as long as the game runs. The engine wants
## its shader as soon as it is assigned, before the caller shapes it further, and lets a shader go with the last
## material that has it: without this one, the first emitter of a frame has it written and compiled anew, milliseconds.
static var _base: ParticleProcessMaterial

## Puff size -> its quad, the same for every emitter of that size.
static var _quads: Dictionary = {}

var _light: OmniLight3D
var _age := 0.0
var _lasts := 0.0
## When the light is brightest, seconds, and how bright.
var _peak := 0.0
var _energy := 0.0
var _emitters: Array = []  # [the particles, when they start, when they stop], seconds
## What the gas comes out of; null: it stays where it was made.
var _source: Callable
var _burst_at := INF


## The gas leaves a body for this many seconds. from() says where it comes out, in global space, or null once there is
## nothing to come out of. whole: the body itself, hanging upright with its chest there, turns into it from head to foot.
static func leave(parent: Node, from: Callable, seconds: float, whole: bool = false) -> GhostGas:
	var gas := GhostGas.new()
	gas._source = from
	var soul := _puffs(72 if whole else 56, 2.1, 0.62)
	var up := soul.process_material as ParticleProcessMaterial
	up.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	up.emission_sphere_radius = 0.12
	up.direction = Vector3.UP
	up.spread = 9.0
	up.initial_velocity_min = 0.7
	up.initial_velocity_max = 1.5
	up.gravity = Vector3(0.0, 0.9, 0.0)
	up.damping_min = 0.0
	up.damping_max = 0.2
	_swirl(up, 0.7, 0.03)
	var motes := _puffs(90 if whole else 26, 2.2, 0.075)
	var spark := motes.process_material as ParticleProcessMaterial
	spark.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spark.emission_sphere_radius = 0.3
	spark.direction = Vector3.UP
	spark.spread = 40.0
	spark.initial_velocity_min = 0.4
	spark.initial_velocity_max = 1.5
	spark.gravity = Vector3(0.0, 0.5, 0.0)
	spark.damping_max = 0.2
	_swirl(spark, 1.6, 0.05)
	if whole:
		for process: ParticleProcessMaterial in [up, spark]:
			process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
			process.emission_box_extents = Vector3(0.24, 0.72, 0.24)
			process.emission_shape_offset = Vector3(0.0, -0.4, 0.0)
	gas._emit(soul, 0.0, seconds)
	gas._emit(motes, 0.0, seconds)
	gas._shine(seconds * 0.45, 2.2, seconds + 2.3)
	parent.add_child(gas)
	return gas


## A cloud gathers round a point, drawn into it from all sides, and `seconds` later is blown away: whoever was coming
## into being in it is there. from() as in leave(). small: a lesser one, for getting up from the dead.
static func gather(parent: Node, from: Callable, seconds: float, small: bool = false) -> GhostGas:
	var gas := GhostGas.new()
	gas._source = from
	var share := 0.55 if small else 1.0
	var inward := _puffs(roundi(64 * share), 0.9, 0.95)
	_draw_in(inward.process_material, 1.25, 3.4, 3.0)
	var motes := _puffs(roundi(44 * share), 0.8, 0.07)
	_draw_in(motes.process_material, 1.7, 5.5, 3.4)
	var cloud := _puffs(roundi(46 * share), 0.8, 1.0)
	var thick := cloud.process_material as ParticleProcessMaterial
	thick.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	thick.emission_box_extents = Vector3(0.3, 0.6, 0.3)
	thick.initial_velocity_max = 0.25
	thick.spread = 180.0
	thick.gravity = Vector3.ZERO
	_swirl(thick, 0.8, 0.05)
	var burst := _puffs(roundi(60 * share), 1.1, 0.85)
	burst.one_shot = true
	burst.explosiveness = 1.0
	var out := burst.process_material as ParticleProcessMaterial
	out.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	out.emission_sphere_radius = 0.4
	out.spread = 180.0
	out.initial_velocity_max = 0.3
	out.radial_velocity_min = 1.6
	out.radial_velocity_max = 3.4
	out.damping_min = 2.0
	out.damping_max = 3.5
	out.gravity = Vector3(0.0, 0.25, 0.0)
	gas._emit(inward, 0.0, seconds * 0.7)
	gas._emit(motes, 0.0, seconds * 0.75)
	gas._emit(cloud, 0.05, seconds * 0.8)
	gas._emit(burst, seconds, seconds + 0.1)
	gas._burst_at = seconds
	gas._shine(seconds, 3.4 * share, seconds + 1.4)
	parent.add_child(gas)
	return gas


## A low plume blown out from under a foot that pushes off, along `way`, with a flash.
static func kick(parent: Node, at: Vector3, way: Vector3) -> GhostGas:
	var gas := GhostGas.new()
	gas._source = func() -> Variant: return at
	var plume := _puffs(18, 0.6, 0.55)
	plume.one_shot = true
	plume.explosiveness = 0.9
	var out := plume.process_material as ParticleProcessMaterial
	out.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	out.emission_sphere_radius = 0.1
	out.direction = (way + Vector3.UP * 0.22).normalized()
	out.spread = 24.0
	out.initial_velocity_min = 1.5
	out.initial_velocity_max = 6.5
	out.damping_min = 7.0
	out.damping_max = 11.0
	out.gravity = Vector3(0.0, 0.5, 0.0)
	gas._emit(plume, 0.0, 0.1)
	gas._shine(0.04, 2.6, 0.75)
	parent.add_child(gas)
	return gas


## What gathers is blown away now, not later.
func burst() -> void:
	if _age >= _burst_at:
		return
	for e: Array in _emitters:
		if e[1] >= _burst_at:
			e[1] = _age
			e[2] = _age + 0.1
		else:
			e[2] = minf(e[2], _age)
	_burst_at = _age
	_shine(_age, _energy, _age + 1.4)


func _init() -> void:
	top_level = true
	_light = OmniLight3D.new()
	_light.light_color = COLOR
	_light.light_energy = 0.0
	_light.omni_range = 5.0
	_light.shadow_enabled = false
	add_child(_light)


func _ready() -> void:
	_follow()


func _process(delta: float) -> void:
	_age += delta
	if _age >= _lasts:
		queue_free()
		return
	_follow()
	for e: Array in _emitters:
		(e[0] as GPUParticles3D).emitting = _age >= e[1] and _age < e[2]
	var rise := smoothstep(0.0, _peak, _age)
	_light.light_energy = _energy * rise * (1.0 - smoothstep(_peak, _lasts * 0.8, _age)) * Access.flash()


func _follow() -> void:
	if not _source.is_valid():
		return
	var at: Variant = _source.call()
	if at != null:
		global_position = at


func _emit(puffs: GPUParticles3D, from: float, to: float) -> void:
	puffs.emitting = from <= 0.0
	puffs.amount_ratio = clampf(float(Settings.values.particle_amount), 0.0, 1.0)
	_emitters.append([puffs, from, to])
	add_child(puffs)


func _shine(peak: float, energy: float, lasts: float) -> void:
	_peak = maxf(peak, 0.01)
	_energy = energy
	_lasts = lasts


## count puffs that live this long (s), size metres across when they are born; they grow and fade.
static func _puffs(count: int, life: float, size: float) -> GPUParticles3D:
	var out := GPUParticles3D.new()
	out.amount = count
	out.lifetime = life
	out.local_coords = false
	out.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	out.visibility_aabb = AABB(Vector3(-4.0, -2.0, -4.0), Vector3(8.0, 9.0, 8.0))
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.damping_min = 0.2
	process.damping_max = 0.5
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -35.0
	process.angular_velocity_max = 35.0
	process.scale_min = 0.7
	process.scale_max = 1.2
	process.lifetime_randomness = 0.3
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.7))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	process.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.55, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	process.color_ramp = fade_tex
	if _base == null:
		_base = process.duplicate()
		_base.get_rid()
	out.process_material = process
	var quad: QuadMesh = _quads.get(size)
	if quad == null:
		quad = QuadMesh.new()
		quad.size = Vector2(size, size)
		quad.material = Palette.ghost_gas()
		_quads[size] = quad
	out.draw_pass_1 = quad
	return out


## Puffs born round about, radius metres away, and drawn in on a spiral.
static func _draw_in(process: ParticleProcessMaterial, radius: float, pull: float, turn: float) -> void:
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	process.emission_sphere_radius = radius
	process.spread = 180.0
	process.initial_velocity_max = 0.2
	process.gravity = Vector3.ZERO
	process.radial_accel_min = -pull * 1.15
	process.radial_accel_max = -pull * 0.85
	process.tangential_accel_min = turn * 0.6
	process.tangential_accel_max = turn


static func _swirl(process: ParticleProcessMaterial, strength: float, influence: float) -> void:
	process.turbulence_enabled = true
	process.turbulence_noise_strength = strength
	process.turbulence_noise_scale = 2.2
	process.turbulence_influence_min = influence
	process.turbulence_influence_max = influence * 2.0
