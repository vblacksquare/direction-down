extends RefCounted
## What the clients see of the Hermit of the Mire's blows (mire_hermit.gd): the thrown log, the mud that bursts up, the
## wandering lights and the splinters of its house. Looks only.

const MUD := Color(0.2, 0.14, 0.07)
const MUD_PALE := Color(0.34, 0.26, 0.13)
const WOOD := Color(0.42, 0.27, 0.13)
const PITH := Color(0.66, 0.5, 0.28)
const TILE := Color(0.32, 0.13, 0.07)
const LIGHT := Color(1.0, 0.68, 0.2)


## A log of its wall, tumbling end over end.
static func log_view(_world: World, _info: Dictionary) -> Node3D:
	var root := Node3D.new()
	var piece := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.34
	mesh.bottom_radius = 0.36
	mesh.height = 2.6
	mesh.radial_segments = 7
	mesh.rings = 1
	piece.mesh = mesh
	piece.material_override = Palette.toon(WOOD)
	piece.material_overlay = Palette.outline(false) if Settings.values.outlines else null
	piece.rotation.z = PI * 0.5
	root.add_child(piece)
	for end: float in [-1.0, 1.0]:  # its pale cut ends
		var cut := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.26
		disc.bottom_radius = 0.26
		disc.height = 0.08
		disc.radial_segments = 7
		disc.rings = 0
		cut.mesh = disc
		cut.material_override = Palette.toon(PITH)
		cut.position.y = end * 1.32
		piece.add_child(cut)
	root.tree_entered.connect(func() -> void:
		piece.create_tween().set_loops().tween_property(piece, "rotation:x", TAU, 0.55).from(0.0))
	return root


## Chunks thrown up from a place, falling back.
static func _chunks(root: Node3D, at: Vector3, color: Color, amount: int, size: float, speed: float, wide: float) -> void:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, size * 0.7, size * 1.3)
	mesh.material = Palette.toon(color)
	p.mesh = mesh
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = wide
	p.direction = Vector3.UP
	p.spread = 38.0
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -18.0, 0.0)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.position = at
	p.finished.connect(p.queue_free)
	p.emitting = true


static func _cloud(root: Node3D, at: Vector3, color: Color, radius: float, count: float) -> void:
	for i in FxMotes.some(count, at):
		var away := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * radius * randf_range(0.1, 0.7)
		FxMotes.of(root).puff(at + away + Vector3.UP * randf_range(0.2, 1.4), away * 1.6 + Vector3.UP * randf_range(1.0, 3.0),
			color, randf_range(0.7, 1.3), radius * 0.35, radius * 1.0, 2.5, -0.4, 0.0, 0.05)


## The bog bursting up under every place of the telegraph.
static func mud(world: World, telegraph: Dictionary) -> void:
	var root := world.fx_root()
	var radius := float(telegraph.values.radius)
	for at: Vector3 in telegraph.points:
		_chunks(root, at, MUD, 26, 0.34, 13.0, radius * 0.45)
		_chunks(root, at, MUD_PALE, 10, 0.2, 9.0, radius * 0.6)
		_cloud(root, at, Color(MUD_PALE, 0.8), radius, 7.0)
		Fx.shockwave(root, at, radius, EffectLoad.shine([at]))


## Pieces of its house flung off as it tears it apart.
static func splinters(world: World, telegraph: Dictionary) -> void:
	var root := world.fx_root()
	var size := float(telegraph.size)
	var at: Vector3 = telegraph.points[0] + Vector3.UP * 7.0 * size
	_chunks(root, at, WOOD, 34, 0.5, 11.0, 1.8 * size)
	_chunks(root, at, TILE, 30, 0.38, 9.0, 1.6 * size)
	_cloud(root, at, Color(0.3, 0.24, 0.16, 0.7), 2.4 * size, 9.0)


## Its lights leave the lantern and wander each to its place, where it bursts as the telegraph ends.
static func wisps(_world: World, telegraph: Dictionary, node: Node3D) -> void:
	var from: Vector3 = telegraph.values.get("from", telegraph.points[0])
	var time := maxf(float(telegraph.windup), 0.1)
	var ball := SphereMesh.new()
	ball.radius = 0.32
	ball.height = 0.64
	ball.radial_segments = 8
	ball.rings = 4
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = LIGHT
	look.emission_enabled = true
	look.emission = LIGHT
	look.emission_energy_multiplier = 3.0
	ball.material = look
	var halo := SphereMesh.new()
	halo.radius = 0.8
	halo.height = 1.6
	halo.radial_segments = 10
	halo.rings = 5
	var haze := StandardMaterial3D.new()
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	haze.albedo_color = Color(LIGHT, 0.22)
	halo.material = haze
	for i in (telegraph.points as Array).size():
		var to: Vector3 = telegraph.points[i] + Vector3.UP * 1.0
		var orb := MeshInstance3D.new()
		orb.mesh = ball
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(orb)
		orb.position = from
		var around := MeshInstance3D.new()
		around.mesh = halo
		around.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orb.add_child(around)
		var glow := OmniLight3D.new()
		glow.light_color = LIGHT
		glow.light_energy = 2.0
		glow.omni_range = 4.0
		glow.shadow_enabled = false
		orb.add_child(glow)
		var side := (to - from).cross(Vector3.UP).normalized()
		var sway := (2.6 if i % 2 else -2.6) * (0.6 + 0.4 * fmod(i * 0.37, 1.0))
		orb.create_tween().tween_method(func(u: float) -> void:
			orb.position = from.lerp(to, u) + side * sin(u * TAU) * sway * (1.0 - u) \
				+ Vector3.UP * (sin(u * PI) * 3.0 + sin(u * 17.0 + i) * 0.35)
			orb.scale = Vector3.ONE * (0.7 + 0.6 * u + 0.15 * sin(u * 31.0 + i)), 0.0, 1.0, time)


static func flashes(world: World, telegraph: Dictionary) -> void:
	var root := world.fx_root()
	for at: Vector3 in telegraph.points:
		Fx.show("burst", root, {"position": at + Vector3.UP, "color": LIGHT, "size": float(telegraph.values.radius) * 0.8})
		_cloud(root, at, Color(LIGHT, 0.6), float(telegraph.values.radius) * 0.6, 4.0)
