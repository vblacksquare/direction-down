extends RefCounted
## What the clients see of the Hermit of the Mire's blows (mire_hermit.gd): the thrown log, the mud that bursts up and
## lies in pools, the blazing window, the dark it goes into and the light that comes out of it, and the splinters of its
## house. Looks only.

const MUD := Color(0.2, 0.14, 0.07)
const MUD_PALE := Color(0.34, 0.26, 0.13)
## The sickly rim round a pool, and the froth on it.
const SCUM := Color(0.5, 0.42, 0.1)
const WOOD := Color(0.42, 0.27, 0.13)
const PITH := Color(0.66, 0.5, 0.28)
const TILE := Color(0.32, 0.13, 0.07)
const IRON := Color(0.16, 0.13, 0.1)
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


static func _ball(radius: float, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A light that shines of itself; `alpha` under 1 makes it a haze that adds to what is behind.
static func _shine(color: Color, energy: float, alpha: float = 1.0) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(color, alpha)
	if alpha < 1.0:
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		look.emission_enabled = true
		look.emission = color
		look.emission_energy_multiplier = energy
	return look


static func _lantern_light(energy: float, reach: float) -> OmniLight3D:
	var glow := OmniLight3D.new()
	glow.light_color = LIGHT
	glow.light_energy = energy
	glow.omni_range = reach
	glow.shadow_enabled = false
	return glow


## Bubbles of mud that swell and burst over a disc, again and again while `node` lasts.
static func _churn(node: Node3D, at: Vector3, radius: float, count: int, size: float) -> void:
	for i in count:
		var bubble := _ball(size * randf_range(0.6, 1.3), Palette.toon(SCUM if i % 3 == 0 else MUD_PALE))
		node.add_child(bubble)
		var away := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * radius * sqrt(randf()) * 0.9
		bubble.position = at + away + Vector3.UP * 0.05
		bubble.scale = Vector3.ZERO
		var tween := bubble.create_tween().set_loops()
		tween.tween_interval(randf_range(0.05, 0.9))
		tween.tween_property(bubble, "scale", Vector3(1.0, 0.8, 1.0), randf_range(0.3, 0.6))
		tween.tween_property(bubble, "scale", Vector3.ZERO, 0.08)


## The bog bursting up under every place of the telegraph.
static func mud(world: World, telegraph: Dictionary) -> void:
	var root := world.fx_root()
	var radius := float(telegraph.values.radius)
	for at: Vector3 in telegraph.points:
		_chunks(root, at, MUD, 26, 0.34, 13.0, radius * 0.45)
		_chunks(root, at, MUD_PALE, 10, 0.2, 9.0, radius * 0.6)
		_cloud(root, at, Color(MUD_PALE, 0.8), radius, 7.0)
		Fx.shockwave(root, at, radius, EffectLoad.shine([at]))


## A pool of bog that lies where the mud came up: its marks in the colour of mud, the mud itself and its bubbles.
static func pool(data: Dictionary, node: Node3D) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in (mi.mesh.get_surface_count() if mi.mesh else 0):
			var look := mi.get_active_material(i) as StandardMaterial3D
			if look:
				# The rim stays a sickly yellow to be seen by; what is inside it is mud.
				var a := look.albedo_color.a
				look.albedo_color = Color(SCUM, a) if a > 0.5 else Color(MUD, minf(a * 2.6, 0.8))
	var at: Vector3 = data.points[0]
	var radius := float(data.values.radius)
	var sheet := CylinderMesh.new()
	sheet.top_radius = radius * 0.85
	sheet.bottom_radius = radius * 0.95
	sheet.height = 0.3
	sheet.radial_segments = 14
	sheet.rings = 0
	var flat := MeshInstance3D.new()
	flat.mesh = sheet
	flat.material_override = Palette.toon(MUD)
	flat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(flat)
	flat.position = at
	_churn(node, at + Vector3.UP * 0.15, radius * 0.85, 14, 0.45)


## The window swells with light for `time` seconds. `where` says where it is now and, when the local player is caught
## looking at it, where they are: a thread of light runs between the two.
static func flare(node: Node3D, time: float, where: Callable) -> void:
	var core := _ball(0.7, _shine(LIGHT, 5.0))
	node.add_child(core)
	var halo := _ball(1.8, _shine(LIGHT, 1.0, 0.45))
	core.add_child(halo)
	var glow := _lantern_light(1.0, 18.0)
	core.add_child(glow)
	var thread := MeshInstance3D.new()
	var line := BoxMesh.new()
	line.size = Vector3(0.14, 0.14, 1.0)
	thread.mesh = line
	thread.material_override = _shine(LIGHT, 1.0, 0.45)
	thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(thread)
	var swell := func(u: float) -> void:
		var at: Array = where.call()
		var from: Vector3 = at[0]
		core.position = from
		core.scale = Vector3.ONE * (0.5 + 2.3 * u * u + 0.08 * sin(u * 40.0))
		glow.light_energy = 1.0 + 8.0 * u * u
		thread.visible = at[1] != null
		if thread.visible:
			var to: Vector3 = at[1]
			var way := to - from
			if way.length() > 0.5:
				thread.basis = Basis.looking_at(way.normalized()).scaled_local(Vector3(1.0, 1.0, way.length()))
				thread.position = from + way * 0.5
	swell.call(0.0)
	node.create_tween().tween_method(swell, 0.0, 1.0, maxf(time, 0.1))


static func blaze(world: World, telegraph: Dictionary) -> void:
	var from: Vector3 = telegraph.values.get("from", telegraph.points[0])
	Fx.show("burst", world.fx_root(), {"position": from, "color": LIGHT, "size": 7.0})


## The light in the window gutters and dies, and the bog begins to take it down.
static func gutter(world: World, data: Dictionary, node: Node3D) -> void:
	var from: Vector3 = data.values.get("from", data.points[0])
	var time := maxf(float(data.windup), 0.1)
	var core := _ball(0.8, _shine(LIGHT, 3.0))
	node.add_child(core)
	core.position = from
	var glow := _lantern_light(6.0, 14.0)
	core.add_child(glow)
	core.create_tween().tween_method(func(u: float) -> void:
		var flicker := 1.0 if sin(u * u * 90.0) > -0.3 else 0.2
		core.scale = Vector3.ONE * maxf((1.0 - u) * flicker * 1.6, 0.02)
		glow.light_energy = 6.0 * (1.0 - u) * flicker, 0.0, 1.0, time * 0.6)
	_churn(node, data.points[0], 5.0, 16, 0.5)
	_cloud(world.fx_root(), data.points[0], Color(MUD_PALE, 0.5), 4.0, 6.0)


## It has gone under: the water and mud close over it.
static func splash(world: World, data: Dictionary) -> void:
	var root := world.fx_root()
	var at: Vector3 = data.points[0]
	_chunks(root, at, MUD, 40, 0.45, 12.0, 3.0)
	_chunks(root, at, MUD_PALE, 20, 0.3, 9.0, 3.5)
	_cloud(root, at, Color(MUD_PALE, 0.8), 5.0, 14.0)
	Fx.shockwave(root, at, 6.0, EffectLoad.shine([at]))


## Something huge is on its way up under this disc.
static func rising(_world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var radius := float(data.radius)
	_churn(node, at, radius, 26, 0.45)
	var mound := _ball(radius * 0.5, Palette.toon(MUD))
	node.add_child(mound)
	mound.position = at
	mound.scale = Vector3(0.1, 0.02, 0.1)
	mound.create_tween().tween_property(mound, "scale", Vector3(1.0, 0.45, 1.0), maxf(float(data.windup), 0.1)) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


static func breach(world: World, data: Dictionary) -> void:
	var root := world.fx_root()
	var at: Vector3 = data.points[0]
	var radius := float(data.radius)
	_chunks(root, at, MUD, 60, 0.55, 18.0, radius * 0.5)
	_chunks(root, at, MUD_PALE, 28, 0.32, 13.0, radius * 0.6)
	_cloud(root, at, Color(MUD_PALE, 0.85), radius, 18.0)
	Fx.shockwave(root, at, radius, EffectLoad.shine([at]))


## Its light, out of the window: an iron lantern adrift, with nothing under it.
static func lamp(_world: World, _info: Dictionary) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.position.y = 0.75
	root.add_child(body)
	var core := _ball(0.42, _shine(LIGHT, 3.5))
	body.add_child(core)
	body.add_child(_ball(1.15, _shine(LIGHT, 1.0, 0.2)))
	body.add_child(_lantern_light(3.5, 11.0))
	var iron := Palette.toon(IRON)
	for i in 4:  # the posts of its cage
		var post := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.09, 1.0, 0.09)
		post.mesh = bar
		post.material_override = iron
		post.position = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 4.0 + PI * 0.25) * 0.5
		body.add_child(post)
	for end: float in [-0.55, 0.55]:
		var cap := MeshInstance3D.new()
		var lid := CylinderMesh.new()
		lid.top_radius = 0.2 if end > 0.0 else 0.55
		lid.bottom_radius = 0.6 if end > 0.0 else 0.2
		lid.height = 0.24
		lid.radial_segments = 8
		lid.rings = 0
		cap.mesh = lid
		cap.material_override = iron
		cap.position.y = end
		body.add_child(cap)
	root.tree_entered.connect(func() -> void:
		var bob := body.create_tween().set_loops()
		bob.tween_property(body, "position:y", 1.05, 0.7).set_trans(Tween.TRANS_SINE)
		bob.tween_property(body, "position:y", 0.75, 0.7).set_trans(Tween.TRANS_SINE))
	return root


## Pieces of its house flung off as it is worn down. args: position, size.
static func splinters(parent: Node3D, args: Dictionary) -> Node:
	var root := Node3D.new()
	parent.add_child(root)
	var size := float(args.get("size", 1.0))
	var at: Vector3 = args.get("position", Vector3.ZERO)
	_chunks(root, at, WOOD, 34, 0.5, 11.0, 1.8 * size)
	_chunks(root, at, TILE, 30, 0.38, 9.0, 1.6 * size)
	_cloud(parent, at, Color(0.3, 0.24, 0.16, 0.7), 2.4 * size, 9.0)
	root.get_tree().create_timer(2.0).timeout.connect(root.queue_free)
	return root
