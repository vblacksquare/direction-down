class_name GhostGas
extends Node3D
## The gas the hero's ghostly parts are made of, let loose: his last breath, when it leaves the body and drifts up
## to the sky (leave()). It lives in the world, lights what is round it and frees itself once it is gone.

const COLOR := Color(0.3, 0.88, 1.0)

var _light: OmniLight3D
var _age := 0.0
var _lasts := 0.0
## When the light is brightest, seconds, and how bright.
var _peak := 0.0
var _energy := 0.0
var _emitters: Array = []  # [the particles, when they start, when they stop], seconds
## What the gas comes out of; null: it stays where it was made.
var _source: Callable


## The gas leaves a body for this many seconds. from() says where it comes out, in global space, or null once there is
## nothing to come out of.
static func leave(parent: Node, from: Callable, seconds: float) -> GhostGas:
	var gas := GhostGas.new()
	gas._source = from
	var soul := _puffs(44, 2.1, 0.42)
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
	var motes := _puffs(26, 2.2, 0.075)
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
	gas._emit(soul, 0.0, seconds)
	gas._emit(motes, 0.0, seconds)
	gas._shine(seconds * 0.45, 2.2, seconds + 2.3)
	parent.add_child(gas)
	return gas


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
	_light.light_energy = _energy * rise * (1.0 - smoothstep(_peak, _lasts * 0.8, _age))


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
	out.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = Palette.ghost_gas()
	out.draw_pass_1 = quad
	return out


static func _swirl(process: ParticleProcessMaterial, strength: float, influence: float) -> void:
	process.turbulence_enabled = true
	process.turbulence_noise_strength = strength
	process.turbulence_noise_scale = 2.2
	process.turbulence_influence_min = influence
	process.turbulence_influence_max = influence * 2.0
