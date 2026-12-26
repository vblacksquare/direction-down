extends RefCounted
## What is seen of the Pillar's attacks (hollow_pillar.gd): the stones of the ceiling as they fall and lie, the dust of
## its blows, the air it draws in, and the light that comes through where the vault gives way. Looks only.

const TreantFx := preload("treant_fx.gd")

const STONE := Color(0.2, 0.215, 0.23)
const DUST := Color(0.36, 0.37, 0.38, 0.55)
## The pale light of the sky through a hole in the vault, the only time it is seen down here.
const DAY := Color(0.72, 0.8, 0.9, 0.045)
## How high the ceiling is for what falls from it, metres.
const HIGH := 28.0


static func heaving(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var later := _later(node)
	# the floor shudders and dust comes down before it is up
	for i in 9:
		later.after(0.3 * i, func() -> void:
			_dust(world, at, 4.0 + i * 0.4, 10)
			TreantFx._shake(world, at, 0.25 + i * 0.06, 60.0))


static func arrival(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius: float = data.radius
	_burst(world, at, radius, 36)
	TreantFx._shake(world, at, 1.0, TreantFx.FELT)


static func slam(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var radius: float = data.radius
	_burst(world, at, radius, 24)
	Sfx.play_at("pillar_fall", at)
	TreantFx._shake(world, at, 1.0, 45.0)


## A stone over each circle, out of sight at first, then down faster and faster.
static func falling(world: World, data: Dictionary, node: Node3D) -> void:
	var radius: float = data.values.radius
	for i in (data.points as Array).size():
		var stone := Falling.new()
		stone.setup(world, data.points[i], float(data.windup), radius, i)
		node.add_child(stone)
	TreantFx._shake(world, data.points[0], 0.35, 60.0)


static func fallen(world: World, data: Dictionary) -> void:
	var radius: float = data.values.radius
	for i in (data.points as Array).size():
		var at: Vector3 = data.points[i]
		_burst(world, at, radius, 9)
		_rubble(world, at, radius, i)
		if i < 4:
			Sfx.play_at("pillar_fall", at)
	TreantFx._shake(world, data.points[0], 0.8, 45.0)


## As fallen(), with the light that comes in where the ceiling went.
static func opened(world: World, data: Dictionary) -> void:
	fallen(world, data)
	for i in (data.points as Array).size():
		if i % 2 == 0:
			_shaft(world, data.points[i], 0.8, 2.0)


## Dust runs along the floor into its mouth.
static func drawing(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var yaw: float = data.yaw
	var half := deg_to_rad(float(data.angle))
	var reach: float = data.reach
	var later := _later(node)
	var each := func() -> void:
		var motes := FxMotes.of(world.fx_root())
		for k in FxMotes.some(10.0, at):
			var angle := yaw + randf_range(-half, half)
			var from := at + Vector3(-sin(angle), 0.0, -cos(angle)) * randf_range(reach * 0.35, reach)
			from.y += randf_range(0.2, 2.5)
			var mouth := at + Vector3(0.0, 5.5, 0.0)
			motes.spark(from, (mouth - from) * 1.6, DUST, 0.6, 0.12, 0.05, 0.0, 0.0)
	for i in int(float(data.windup) / 0.1):
		later.after(0.1 * i, each)


## The vault comes down with it, and the sky opens over where it lies.
static func dies(world: World, death: Dictionary) -> bool:
	var at: Vector3 = death.position
	var size := float(death.get("scale", Dials.of("enemy_size")))
	var later := _later(world.fx_root())
	TreantFx._shake(world, at, 0.8, TreantFx.FELT)
	Sfx.play_at("pillar_crack", at + Vector3(0.0, 8.0, 0.0), 3.0)
	# [seconds, to the side, ahead]: stones of the ceiling coming down round it as it sinks (its death clip)
	for part: Array in [[0.9, -5.0, 2.0], [1.5, 6.0, -1.0], [2.0, -3.0, -5.0], [2.4, 4.0, 5.0], [2.9, -7.0, -2.0],
			[3.3, 1.0, -7.0]]:
		later.after(part[0], func() -> void:
			var p := TreantFx._floor(world, at + Vector3(part[1], 0.0, part[2]) * size)
			_burst(world, p, 3.0 * size, 12)
			_rubble(world, p, 2.4 * size, int(part[0] * 10.0))
			Sfx.play_at("pillar_fall", p)
			TreantFx._shake(world, p, 0.6, 50.0))
	later.after(3.0, func() -> void:
		Sfx.play("pillar_crack", -4.0)
		_shaft(world, at, 4.5 * size, 7.0)
		_shaft(world, at, 1.1 * size, 7.0)
		_burst(world, at, 8.0 * size, 40)
		TreantFx._shake(world, at, 1.0, TreantFx.FELT))
	return false


static func _later(parent: Node) -> TreantFx.Later:
	var later := TreantFx.Later.new()
	parent.add_child(later)
	return later


static func _dust(world: World, at: Vector3, radius: float, count: int) -> void:
	var motes := FxMotes.of(world.fx_root())
	for i in FxMotes.some(float(count), at):
		var out := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).limit_length(1.0)
		motes.puff(at + out * radius + Vector3(0.0, 0.3, 0.0), out * 2.0 + Vector3(0.0, randf_range(0.5, 2.0), 0.0), DUST,
			randf_range(0.8, 1.6), 0.6, 2.6, 1.0, 0.3)


static func _burst(world: World, at: Vector3, radius: float, count: int) -> void:
	_dust(world, at, radius * 0.8, count)
	world.leave_mark("crater", TreantFx._floor(world, at), Vector2.ONE * radius * 1.4, randf() * TAU)
	GroundMarks.press(at, radius * 0.8)


## A broken stalactite, its point at the bottom.
static func _stone(radius: float, seed: int) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * rng.randf_range(0.34, 0.44)
	mesh.bottom_radius = 0.04
	mesh.height = radius * rng.randf_range(1.5, 2.1)
	mesh.radial_segments = 5
	mesh.rings = 1
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.material_override = Palette.toon(STONE, true)
	out.rotation.y = rng.randf() * TAU
	return out


## What is left of a stone where it struck: lumps of it, which sink away.
static func _rubble(world: World, at: Vector3, radius: float, seed: int) -> void:
	var heap := Node3D.new()
	world.fx_root().add_child(heap)
	heap.position = TreantFx._floor(world, at)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 733 + int(at.x * 17.0)
	for i in 4:
		var lump := _stone(radius * rng.randf_range(0.35, 0.6), seed + i)
		var way := rng.randf() * TAU
		lump.position = Vector3(sin(way), 0.0, cos(way)) * radius * rng.randf_range(0.1, 0.65) + Vector3(0.0, 0.25, 0.0)
		lump.rotation = Vector3(rng.randf_range(-1.6, 1.6), way, rng.randf_range(1.0, 2.2))
		heap.add_child(lump)
	var tween := heap.create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(heap, "position:y", heap.position.y - radius, 1.6).set_ease(Tween.EASE_IN)
	tween.tween_callback(heap.queue_free)


## A faint column of daylight, which fades.
static func _shaft(world: World, at: Vector3, radius: float, seconds: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.8
	mesh.bottom_radius = radius
	mesh.height = HIGH * 1.6
	mesh.radial_segments = 14
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(DAY, 0.0)
	var shaft := MeshInstance3D.new()
	shaft.mesh = mesh
	shaft.material_override = material
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.fx_root().add_child(shaft)
	shaft.position = TreantFx._floor(world, at) + Vector3(0.0, mesh.height * 0.5, 0.0)
	var tween := shaft.create_tween()
	tween.tween_property(material, "albedo_color:a", DAY.a, 0.35)
	tween.tween_interval(seconds)
	tween.tween_property(material, "albedo_color:a", 0.0, 1.4)
	tween.tween_callback(shaft.queue_free)


class Falling extends Node3D:
	var world: World
	var _to := Vector3.ZERO
	var _seconds := 1.0
	var _time := 0.0
	var _stone: MeshInstance3D

	func setup(p_world: World, to: Vector3, seconds: float, radius: float, index: int) -> void:
		world = p_world
		_to = to
		_seconds = seconds
		_stone = load("res://mods/core/hollow_pillar_fx.gd")._stone(radius * 0.85, index * 31 + int(to.z * 13.0))
		add_child(_stone)
		_place(0.0)

	func _place(share: float) -> void:
		var fall := clampf((share - 0.2) / 0.8, 0.0, 1.0)
		_stone.visible = share > 0.2 and share < 1.0
		_stone.position = _to + Vector3(0.0, HIGH * (1.0 - fall * fall) + (_stone.mesh as CylinderMesh).height * 0.5, 0.0)

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		_place(_time / _seconds)
		# grit sifting down from where it is coming from
		if _time < _seconds * 0.6 and randf() < delta * 5.0:
			FxMotes.of(world.fx_root()).puff(_to + Vector3(randf_range(-1.0, 1.0), 9.0, randf_range(-1.0, 1.0)),
				Vector3(0.0, -6.0, 0.0), Color(0.36, 0.37, 0.38, 0.55), 0.25, 0.9, 0.5, 1.0, 0.0)
