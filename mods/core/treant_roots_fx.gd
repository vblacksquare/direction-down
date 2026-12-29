extends RefCounted
## Client: what the Rotten Tree's roots look like (boss.gd): the ring that closes, its signature, the lanes that run in
## and the marked root. Built of what treant_fx.gd has. Looks only.

const Base := preload("treant_fx.gd")


## The ring of roots comes up: the earth breaks all round, but for the gap ahead of the telegraph's yaw.
static func thicket(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius: float = data.radius
	var half := deg_to_rad(float((data.values as Dictionary).get("gap", 75.0))) * 0.5
	var spikes := Base.Spikes.new()
	world.fx_root().add_child(spikes)
	var motes := FxMotes.of(world.fx_root())
	var clods := Base.Clods.of(world.fx_root()) as Base.Clods
	for i in 56:
		var a := float(data.yaw) + lerpf(half, TAU - half, (i + randf()) / 56.0)
		var out := Base._way(a)
		var p := Base._floor(world, at + out * (radius + randf_range(-0.5, 0.5)))
		spikes.add(p, out, randf_range(0.1, 0.4), randf_range(1.0, 1.8), randf_range(0.8, 1.3), randf() * 0.1, 0.09,
			randf_range(0.15, 0.3), 0.2)
		if i % 2 == 0:
			clods.fling(p + Vector3(0.0, 0.2, 0.0), Vector3(randf_range(-2.0, 2.0), randf_range(4.0, 9.0), randf_range(-2.0, 2.0)),
				Base.EARTH if i % 4 else Base.STONE, Base._chunk(randf_range(0.1, 0.32)), randf_range(1.2, 2.2), p.y)
		if i % 3 == 0:
			motes.puff(p + Vector3(0.0, 0.5, 0.0), out * 1.5 + Vector3(0.0, randf_range(0.6, 2.0), 0.0), Base.DUST,
				randf_range(1.0, 2.0), 0.6, 2.6, 2.0, 0.3)
	Base._shake(world, at, 0.6, radius + 14.0)


## The ring on its way in: a wall of roots that closes as the server has it.
static func closing(world: World, data: Dictionary, node: Node3D) -> void:
	var wall := RingWall.new()
	wall.setup(world, data)
	node.add_child(wall)


## Its arms are about to go into the earth: it bellows, the sky darkens, and cracks run in at it from all round.
static func grove(world: World, data: Dictionary, node: Node3D) -> void:
	Base.gather(world, data, node)
	var caster := Base._caster(world, data)
	var at: Vector3 = caster[0]
	var dim := Base.Dim.new()
	dim.seconds = float(data.windup) + 3.0
	node.add_child(dim)
	Base._play(world, "treant_roar", {"position": at, "radius": 30.0})
	Base._play(world, "treant_shafts", {"position": at, "radius": 22.0, "count": 22, "height": 9.0, "seconds": float(data.windup) + 1.5})
	Base._play(world, "treant_cracks", {"position": at, "radius": 14.0, "grow": float(data.windup), "hold": 2.0})
	Rumble.play("roar")
	Base._shake(world, at, 0.8, Base.FELT)


## A lane of roots is about to run through: the ground stirs along it.
static func lane_coming(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var length := float((data.values as Dictionary).get("length", 20.0))
	var later := Base.Later.new()
	node.add_child(later)
	var way := Base._way(float(data.yaw))
	for i in 6:
		var p := Base._floor(world, at + way * length * (i + 0.5) / 6.0)
		later.after(float(data.windup) * i / 8.0, func() -> void:
			Base._play(world, "treant_tremor", {"position": p, "radius": 1.4, "count": 5.0}))
	Sfx.play_at("treant_ridge", at + way * length * 0.5)


## The roots run along the lane, from its far end in at the tree.
static func lane(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var length := float((data.values as Dictionary).get("length", 20.0))
	var way := Base._way(float(data.yaw))
	var side := way.cross(Vector3.UP)
	var spikes := Base.Spikes.new()
	world.fx_root().add_child(spikes)
	var motes := FxMotes.of(world.fx_root())
	var rows := int(length / 0.8)
	for row in rows:
		var along := (row + 0.5) * length / rows
		for i in 3:
			var across := (i - 1) * 0.85 + randf_range(-0.25, 0.25)
			var p := Base._floor(world, at + way * along + side * across)
			spikes.add(p, way, randf_range(0.3, 0.8), randf_range(1.2, 2.4), randf_range(0.8, 1.4), along * 0.004, 0.07,
				randf_range(0.2, 0.4), 0.25)
		if row % 3 == 0:
			motes.puff(Base._floor(world, at + way * along) + Vector3(0.0, 0.5, 0.0), Vector3(0.0, randf_range(0.6, 2.0), 0.0),
				Base.DUST, 1.2, 0.5, 2.2, 2.0, 0.25)
	Base._shake(world, at + way * length * 0.5, 0.5, 20.0)


## A marked root swells before it bursts.
static func swelling(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var glow := Swell.new()
	glow.seconds = float(data.windup)
	node.add_child(glow)
	glow.position = at + Vector3(0.0, 1.2, 0.0)
	Base._play(world, "treant_cracks", {"position": at, "radius": float(data.radius), "grow": float(data.windup), "hold": 0.2})


static func burst(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	Base._play(world, "treant_eruption", {"position": at, "radius": float(data.radius), "force": 0.7})
	Sfx.play_at("treant_erupt", at, -2.0)
	Base._shake(world, at, 0.8, 18.0)


## A marked root (EnemyDef.view). `world` is null where only its likeness is drawn (the journal).
static func root(world: World, _info: Dictionary) -> Node3D:
	var out := Root.new()
	out.world = world
	return out


## It is cut down, or has burst: it falls to pieces (EnemyDef.death_view).
static func root_cut(world: World, death: Dictionary) -> bool:
	var at: Vector3 = death.position
	var clods := Base.Clods.of(world.fx_root()) as Base.Clods
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(26.0, at):
		var a := randf() * TAU
		var p := at + Vector3(sin(a) * 0.4, randf_range(0.3, 2.0), cos(a) * 0.4)
		var splinter := i % 3 != 0
		clods.fling(p, Vector3(sin(a) * randf_range(1.0, 4.0), randf_range(2.0, 7.0), cos(a) * randf_range(1.0, 4.0)),
			(Base.WOOD.darkened(0.3) if i % 2 else Base.BARK) if splinter else Base.EARTH,
			Vector3(0.16, 0.14, randf_range(0.5, 1.0)) if splinter else Base._chunk(randf_range(0.12, 0.3)), randf_range(1.4, 2.6),
			at.y)
		if i % 4 == 0:
			motes.spark(p, Vector3(randf_range(-2.0, 2.0), randf_range(2.0, 6.0), randf_range(-2.0, 2.0)), Base.LIGHT, 0.8, 0.09,
				0.07, -0.5, 0.6)
	motes.lamp(at + Vector3(0.0, 1.2, 0.0), Base.LIGHT, 4.0, 8.0, 0.35)
	Sfx.play_at("treant_vines", at)
	return true


## The ring of roots as it closes: two rows of them round the middle but for the gap, and a thin line in the danger colour
## at their inner foot, so that how close it has come is seen at a glance. Radius and times come with the telegraph, so
## it closes as the server's does, for one who joins in the middle of it too.
class RingWall extends Node3D:
	const APART := 0.62
	const ROWS := 2

	var world: World
	var data: Dictionary
	var _age := 0.0
	var _roots := MultiMeshInstance3D.new()
	var _line := MeshInstance3D.new()
	var _mesh := ImmediateMesh.new()
	var _angles := PackedFloat32Array()
	var _shapes: Array[Basis] = []
	var _dust := 0.0

	func setup(p_world: World, p_data: Dictionary) -> void:
		world = p_world
		data = p_data
		var values: Dictionary = data.values
		_age = float(values.get("age", 0.0))
		var half := deg_to_rad(float(values.get("gap", 75.0))) * 0.5
		var count := int((TAU - half * 2.0) * float(values.get("from", 10.0)) / APART)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Base._spike()
		mm.instance_count = count * ROWS
		for i in mm.instance_count:
			var row := i % ROWS
			# (the ends of the gap stand exactly where the gap begins)
			var share := float(i / ROWS) / maxf(count - 1, 1.0)
			_angles.append(float(data.yaw) + lerpf(half + 0.02, TAU - half - 0.02, share))
			var tall := randf_range(1.5, 2.6) if row == 0 else randf_range(1.0, 2.0)
			_shapes.append(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(randf_range(1.1, 1.7), tall, randf_range(1.1, 1.7))))
		_roots.multimesh = mm
		var middle: Vector3 = data.points[0]
		var wide := float(values.get("from", 10.0)) + 3.0
		_roots.custom_aabb = AABB(middle - Vector3(wide, 8.0, wide), Vector3(wide * 2.0, 20.0, wide * 2.0))
		add_child(_roots)
		_line.mesh = _mesh
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.albedo_color = Color(Palette.DANGER, 0.85)
		_line.material_override = look
		add_child(_line)

	func _ready() -> void:
		_stand(0.0)

	func _process(delta: float) -> void:
		if world.paused or world.run_over:
			return
		var step := delta * Dials.of("enemy_time")
		_age += step
		_stand(step)

	func _stand(step: float) -> void:
		var values: Dictionary = data.values
		var time := maxf(float(values.get("time", 5.0)), 0.01)
		var radius := lerpf(float(values.get("from", 10.0)), float(values.get("to", 3.0)), clampf(_age / time, 0.0, 1.0))
		var half := float(values.get("half", 0.7))
		var middle: Vector3 = data.points[0]
		var up := clampf(_age / 0.2, 0.15, 1.0)
		# As it draws tight the roots crowd each other: every so many stand, and they stay below the eye.
		var each := maxi(int(float(values.get("from", 10.0)) * 0.45 / radius), 1)
		var low := clampf(radius / 4.5, 0.5, 1.0)
		var camera := get_viewport().get_camera_3d()
		for i in _angles.size():
			if (i / ROWS) % each != 0:
				_roots.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), middle))
				continue
			var out := Base._way(_angles[i])
			var p: Vector3 = Base._floor(world, middle + out * (radius + (-0.3 if i % ROWS == 0 else 0.35)))
			var lean := Basis(Vector3.UP.cross(-out).normalized(), 0.3 + 0.1 * sin(_age * 6.0 + i * 1.7))
			var basis := lean * _shapes[i]
			# those by the camera crouch, so that they never fill the view
			var near := 1.0
			if camera:
				near = clampf((Vector2(p.x - camera.global_position.x, p.z - camera.global_position.z).length() - 1.5) / 4.0,
					0.18, 1.0)
			basis = Basis.from_scale(Vector3(lerpf(0.6, 1.0, near), low * near, lerpf(0.6, 1.0, near))) * basis
			_roots.multimesh.set_instance_transform(i, Transform3D(basis, p - basis.y * (1.0 - up)))
		_mesh.clear_surfaces()
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var from := _angles[0]
		var to := _angles[_angles.size() - 1]
		for k in 65:
			var out := Base._way(lerpf(from, to, k / 64.0))
			for r: float in [radius - half, radius - half + 0.22]:
				_mesh.surface_add_vertex(Base._floor(world, middle + out * r) + Vector3(0.0, 0.12, 0.0))
		_mesh.surface_end()
		# the earth it ploughs up
		_dust += step * 30.0
		var motes := FxMotes.of(world.fx_root())
		while _dust >= 1.0:
			_dust -= 1.0
			var out := Base._way(_angles[randi() % _angles.size()])
			var p: Vector3 = Base._floor(world, middle + out * radius)
			motes.puff(p + Vector3(0.0, 0.3, 0.0), -out * 1.2 + Vector3(0.0, randf_range(0.4, 1.4), 0.0), Base.DUST,
				randf_range(0.7, 1.4), 0.5, 1.8, 2.0, 0.2)


## The light that swells in a marked root before it bursts.
class Swell extends OmniLight3D:
	var seconds := 1.0
	var _time := 0.0

	func _ready() -> void:
		light_color = Base.LIGHT
		omni_range = 7.0
		light_energy = 0.0

	func _process(delta: float) -> void:
		_time += delta * Dials.of("enemy_time")
		var k := clampf(_time / maxf(seconds, 0.01), 0.0, 1.0)
		light_energy = 7.0 * k * k * Access.flash() * (1.0 if _time < seconds else 0.0)


## A marked root: a knot of roots that writhes as it crawls, a heart of cold light in it, and a thin shaft of that light
## standing up from it, so that it is found from far off.
class Root extends Node3D:
	const LIMBS := 9

	var world: World
	var _limbs: Array[MeshInstance3D] = []
	var _rest: Array[Basis] = []
	var _heart := MeshInstance3D.new()
	var _time := 0.0
	var _was := Vector3.INF
	var _dust := 0.0

	func _init() -> void:
		for i in LIMBS:
			var limb := MeshInstance3D.new()
			limb.mesh = Base._spike()
			var a := TAU * i / LIMBS + randf() * 0.4
			var out := Vector3(sin(a), 0.0, cos(a))
			# three stand tall in the middle, the rest claw at the ground round them
			var tall := i % 3 == 0
			var size := Vector3(2.2, randf_range(2.0, 2.6), 2.2) if tall else Vector3(1.5, randf_range(1.0, 1.5), 1.5)
			var basis := Basis(Vector3.UP.cross(out).normalized(), 0.25 if tall else 1.05) * Basis.from_scale(size)
			limb.position = out * (0.2 if tall else 0.45)
			limb.basis = basis
			add_child(limb)
			_limbs.append(limb)
			_rest.append(basis)
		var ball := SphereMesh.new()
		ball.radius = 0.34
		ball.height = 0.68
		_heart.mesh = ball
		_heart.position = Vector3(0.0, 0.9, 0.0)
		var lit := StandardMaterial3D.new()
		lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lit.albedo_color = Base.LIGHT
		_heart.material_override = lit
		add_child(_heart)
		var shaft := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.45, 7.0)
		shaft.mesh = quad
		shaft.position = Vector3(0.0, 4.5, 0.0)
		var fade := Gradient.new()
		fade.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
		fade.set_color(1, Color(1.0, 1.0, 1.0, 0.7))
		var texture := GradientTexture2D.new()
		texture.gradient = fade
		texture.fill_from = Vector2(0.0, 0.0)
		texture.fill_to = Vector2(0.0, 1.0)
		var beam := StandardMaterial3D.new()
		beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		beam.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		beam.albedo_color = Color(Base.LIGHT, 0.5)
		beam.albedo_texture = texture
		shaft.material_override = beam
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shaft)

	func _process(delta: float) -> void:
		_time += delta
		for i in _limbs.size():
			var wave := sin(_time * (7.0 if i % 3 else 3.5) + i * 2.1)
			_limbs[i].basis = Basis(Vector3.RIGHT.rotated(Vector3.UP, i * 1.3), wave * 0.22) * _rest[i]
		_heart.scale = Vector3.ONE * (1.0 + 0.18 * sin(_time * 8.0))
		if world == null or not is_inside_tree():
			return
		var moved := _was.distance_to(global_position) if _was != Vector3.INF else 0.0
		_was = global_position
		_dust += moved
		if _dust > 0.7:
			_dust = 0.0
			FxMotes.of(world.fx_root()).puff(global_position + Vector3(0.0, 0.2, 0.0), Vector3(0.0, randf_range(0.3, 1.0), 0.0),
				Base.DUST, 0.9, 0.4, 1.6, 1.8, 0.1)
			(Base.Clods.of(world.fx_root()) as Base.Clods).fling(global_position + Vector3(0.0, 0.2, 0.0),
				Vector3(randf_range(-1.5, 1.5), randf_range(2.0, 4.0), randf_range(-1.5, 1.5)), Base.EARTH,
				Base._chunk(randf_range(0.08, 0.18)), 1.0, global_position.y)
