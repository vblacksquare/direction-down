extends RefCounted
## What is seen of the Pillar's attacks (hollow_pillar.gd): the stones of the ceiling as they fall and lie, the dust of
## its blows, the air it draws in, the vault as it sinks and the places it does not reach, and the light that comes
## through where the vault gives way. Looks only.

const TreantFx := preload("treant_fx.gd")
const Look := preload("hollow_look.gd")

const STONE := Color(0.2, 0.215, 0.23)
## The hanging ones are paler: seen from below they are all shadow, and on the dark vault they would be holes.
const HANGING := Color(0.46, 0.43, 0.42)
const DUST := Color(0.36, 0.37, 0.38, 0.55)
## The pale light of the sky through a hole in the vault, the only time it is seen down here.
const DAY := Color(0.72, 0.8, 0.9, 0.045)
## The ring round a place the sinking vault does not reach.
const SAFE := Color(0.7, 0.86, 1.0, 0.8)
## How high the ceiling is for what falls from it, metres.
const HIGH := 28.0
## The sinking vault: how high its rocks start and how low they hang before they drop, over the floor.
const VAULT_FROM := 30.0
const VAULT_TO := 13.0
## Its mouth as it draws, metres from its feet: up and ahead, at its full size.
const MOUTH_UP := 8.2
const MOUTH_AHEAD := 5.4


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


## Dust runs along the floor into its mouth.
static func drawing(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var yaw: float = data.yaw
	var half := deg_to_rad(float(data.angle))
	var reach: float = data.reach
	var later := _later(node)
	var each := func() -> void:
		var motes := FxMotes.of(world.fx_root())
		for k in FxMotes.some(14.0, at):
			var angle := yaw + randf_range(-half, half)
			var from := at + Vector3(-sin(angle), 0.0, -cos(angle)) * randf_range(reach * 0.3, reach)
			from.y += randf_range(0.2, 2.5)
			var mouth := _mouth(at, yaw)
			motes.spark(from, (mouth - from) * 1.6, Color(DUST, 0.8), 0.6, 0.16, 0.09, 0.0, 0.0)
	for i in int(float(data.windup) / 0.1):
		later.after(0.1 * i, each)


static func _mouth(at: Vector3, yaw: float) -> Vector3:
	return at + Vector3(-sin(yaw) * MOUTH_AHEAD, MOUTH_UP, -cos(yaw) * MOUTH_AHEAD)


## A stone in its throat: what it drew flies into its mouth, and it coughs up grit.
static func choking(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var mouth := _mouth(at, data.yaw)
	var index := 0
	for from: Vector3 in data.values.get("stones", []):
		var stone := _stone(1.6, index * 7 + 3)
		world.fx_root().add_child(stone)
		stone.position = from
		var tween := stone.create_tween()
		tween.tween_property(stone, "position", mouth, 0.3).set_ease(Tween.EASE_IN)
		tween.tween_callback(stone.queue_free)
		index += 1
	var later := _later(node)
	for i in 7:
		later.after(0.3 + 0.35 * i, func() -> void:
			_dust(world, mouth, 1.6, 8)
			Sfx.play_at("pillar_fall", mouth, -6.0)
			TreantFx._shake(world, at, 0.3, 40.0))


## A crack runs over the floor from its hand to the stone it means to burst.
static func cracking(world: World, data: Dictionary, node: Node3D) -> void:
	var from: Vector3 = data.values.from
	var to: Vector3 = data.points[0]
	var later := _later(node)
	var steps := maxi(ceili(from.distance_to(to) / 1.6), 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = data.id
	for k in range(1, steps + 1):
		var p := TreantFx._floor(world, from.lerp(to, float(k) / steps))
		p += Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5))
		var lump := _stone(rng.randf_range(0.5, 0.9), data.id * 31 + k)
		lump.position = p + Vector3(0.0, -0.6, 0.0)
		lump.rotation = Vector3(PI + rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))
		node.add_child(lump)
		lump.visible = false
		later.after(float(data.windup) * 0.8 * k / steps, func() -> void:
			if is_instance_valid(lump):
				lump.visible = true
				lump.create_tween().tween_property(lump, "position:y", p.y + 0.15, 0.12)
				_dust(world, p, 0.8, 4))


## The stone bursts: its pieces fly on beyond it.
static func shards(world: World, data: Dictionary) -> void:
	var at: Vector3 = data.points[0]
	var yaw: float = data.yaw
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var side := Vector3(-ahead.z, 0.0, ahead.x)
	_burst(world, at, 3.0, 16)
	for i in 14:
		var piece := _stone(randf_range(0.45, 1.0), i * 13 + data.id)
		world.fx_root().add_child(piece)
		piece.position = at + Vector3(0.0, randf_range(0.6, 2.2), 0.0)
		var end := TreantFx._floor(world, at + ahead * randf_range(3.0, 11.0) + side * randf_range(-4.0, 4.0))
		var tween := piece.create_tween()
		tween.set_parallel()
		tween.tween_property(piece, "position", end, 0.45)
		tween.tween_property(piece, "rotation", Vector3(randf() * 8.0, randf() * 8.0, randf() * 8.0), 0.45)
		tween.chain().tween_interval(1.5)
		tween.chain().tween_property(piece, "scale", Vector3.ZERO, 0.6)
		tween.chain().tween_callback(piece.queue_free)
	TreantFx._shake(world, at, 0.6, 40.0)


## It takes its hand from the slab: grit pours from everywhere above.
static func letting_go(world: World, data: Dictionary, node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	var later := _later(node)
	for i in 8:
		later.after(0.18 * i, func() -> void:
			var motes := FxMotes.of(world.fx_root())
			for k in FxMotes.some(16.0, at):
				var from := at + Vector3(randf_range(-22.0, 22.0), randf_range(14.0, 24.0), randf_range(-22.0, 22.0))
				motes.puff(from, Vector3(0.0, -9.0, 0.0), DUST, 1.4, 0.4, 2.2, 0.4, 0.0)
			TreantFx._shake(world, at, 0.3 + 0.05 * i, 80.0))


## The vault comes down, slowly: the rocks of the ceiling over everybody, and a ring round each place it will not reach.
## While it does, the Pillar walks and stands on both its hands.
static func sinking(world: World, data: Dictionary, node: Node3D) -> void:
	var vault := SinkingVault.new()
	vault.setup(world, data)
	node.add_child(vault)
	TreantFx._shake(world, data.points[0], 0.5, 120.0)


## It is down: rock strikes the floor everywhere but over the sheltered places.
static func crushed(world: World, data: Dictionary) -> void:
	var eye: Vector3 = world.local_player.position if world.local_player else data.points[0]
	var safe := _havens(world, data)
	var rng := RandomNumberGenerator.new()
	rng.seed = data.id
	for i in 70:
		var at := eye + Vector3(rng.randf_range(-34.0, 34.0), 0.0, rng.randf_range(-34.0, 34.0))
		at = TreantFx._floor(world, at)
		if safe.any(func(s: Array) -> bool:
				return Vector2(at.x - s[0].x, at.z - s[0].z).length() < float(s[1]) + 1.5):
			continue
		_dust(world, at, 3.0, 6)
		if i % 3 == 0:
			_rubble(world, at, 2.6, i)
		if i % 9 == 0:
			Sfx.play_at("pillar_fall", at)
	Sfx.play("pillar_crack", -2.0)
	TreantFx._shake(world, eye, 1.0, TreantFx.FELT)


## [[middle, radius], ...] of what the sinking vault does not reach now: under the Pillar, and by the fallen stones.
static func _havens(world: World, data: Dictionary) -> Array:
	var out: Array = []
	var slot := int(data.values.slot)
	var c: Variant = world.enemy_view.cur.get(slot) if world.enemy_view else null
	out.append([c[2] if c != null else data.points[0], float(data.values.under)])
	if world.solids:
		for s: Dictionary in world.solids.list.values():
			if (s.data as Dictionary).has("pillar_stone"):
				out.append([s.center, float(data.values.shelter)])
	return out


## It has the vault on its back again: the rocks go back up where they came from.
static func taken_up(world: World, data: Dictionary, _node: Node3D) -> void:
	var at: Vector3 = data.points[0]
	for i in 36:
		var rock := _stone(randf_range(1.4, 3.0), i * 17 + 5)
		rock.rotation.x = 0.0
		world.fx_root().add_child(rock)
		rock.position = at + Vector3(randf_range(-28.0, 28.0), randf_range(VAULT_TO, VAULT_TO + 8.0),
			randf_range(-28.0, 28.0))
		var tween := rock.create_tween()
		tween.tween_property(rock, "position:y", rock.position.y + 22.0, randf_range(0.6, 1.0)) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(rock.queue_free)
	Sfx.play_at("pillar_crack", at + Vector3(0.0, 8.0, 0.0), 2.0)
	_burst(world, at, 8.0, 24)
	TreantFx._shake(world, at, 0.8, TreantFx.FELT)


## A fallen stone (a solid with "pillar_stone"): the great stalactite of the hall lying broken, instead of a box.
static func draw_stone(ctx: Dictionary, mod_dir: String) -> void:
	var solid: Dictionary = ctx.solid
	if not (solid.data as Dictionary).has("pillar_stone"):
		return
	var scene := ModFiles.scene(mod_dir + "/level/hollow/hw_fallen.glb")
	if scene == null:
		return
	var model := scene.instantiate() as Node3D
	# Its own box is 2.4 by 1.6 by 2.4 with its origin on the floor; the node is at the middle of the solid's.
	var size: Vector3 = solid.size
	model.scale = Vector3(size.x / 2.4, size.y / 1.6, size.z / 2.4)
	model.position.y = -size.y * 0.5
	RelicMaterials.dress(model)
	Look.clad(model, mod_dir, true)
	(ctx.node as Node3D).add_child(model)
	ctx.cancel = true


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


## The vault as it sinks, for as long as its telegraph lasts: hanging rocks all round whoever looks, coming lower; a
## ring of pale light round each place it will not reach; and the Pillar's stance on both hands in place of the one that
## holds the slab (its clips "idle@3" and "walk@3").
class SinkingVault extends Node3D:
	const Fx := preload("hollow_pillar_fx.gd")
	const ROCKS := 90
	## The rocks hang in a square this wide, which goes with whoever looks.
	const WIDE := 100.0
	## Its last seconds: the rocks drop.
	const DROPS := 0.55

	## How many sinking vaults hold the clips swapped.
	static var _swapped := 0
	static var _held: Dictionary = {}

	var world: World
	var data: Dictionary
	var _time := 0.0
	var _rocks: Array[MeshInstance3D] = []
	var _spots: Array[Vector2] = []
	## Rings, as many as there are havens: under the Pillar first.
	var _rings: Array[MeshInstance3D] = []
	var _ring_at: Array = []  # [middle, radius] the ring was last drawn for
	var _grit := 0.0

	func setup(p_world: World, p_data: Dictionary) -> void:
		world = p_world
		data = p_data
		var rng := RandomNumberGenerator.new()
		rng.seed = data.id
		var side := int(ceil(sqrt(float(ROCKS))))
		for i in ROCKS:
			var rock := Fx._stone(rng.randf_range(1.6, 4.2), data.id * 97 + i)
			rock.material_override = Palette.toon(Fx.HANGING)
			rock.rotation.x = 0.0
			rock.set_meta("lift", rng.randf_range(0.0, 7.0))
			add_child(rock)
			_rocks.append(rock)
			# Spread evenly, shaken: none straight over another.
			_spots.append(Vector2((i % side + rng.randf_range(0.1, 0.9)) / side, (i / side + rng.randf_range(0.1, 0.9))
				/ side) * WIDE)

	func _enter_tree() -> void:
		var anim := _pillar_anim()
		if anim == null:
			return
		_swapped += 1
		if _swapped == 1:
			for state: String in ["idle", "walk"]:
				if anim.clips.has(state + "@3"):
					_held[state] = anim.clips[state]
					anim.clips[state] = anim.clips[state + "@3"]

	func _exit_tree() -> void:
		var anim := _pillar_anim()
		if anim == null:
			return
		_swapped -= 1
		if _swapped == 0:
			for state: String in _held:
				anim.clips[state] = _held[state]
			_held.clear()

	static func _pillar_anim() -> EnemyAnim:
		var def: EnemyDef = Content.enemies.get("hollow_pillar")
		return EnemyAnim.of(def.model) if def else null

	func _process(delta: float) -> void:
		if world.paused:
			return
		_time += delta
		var windup: float = maxf(float(data.windup), 0.1)
		var origin: Vector3 = data.points[0]
		var eye: Vector3 = world.local_player.position if world.local_player else origin
		var down := clampf(_time / maxf(windup - DROPS, 0.1), 0.0, 1.0)
		var drop := clampf((_time - (windup - DROPS)) / DROPS, 0.0, 1.0)
		var havens := Fx._havens(world, data)
		for i in _rocks.size():
			var rock := _rocks[i]
			var spot := _spots[i]
			var x := eye.x + fposmod(spot.x - eye.x + WIDE * 0.5, WIDE) - WIDE * 0.5
			var z := eye.z + fposmod(spot.y - eye.z + WIDE * 0.5, WIDE) - WIDE * 0.5
			var floor_y := world.level.height_at(x, z)
			var y := origin.y + lerpf(Fx.VAULT_FROM, Fx.VAULT_TO, down) + float(rock.get_meta("lift"))
			if drop > 0.0:
				# Over a haven it stops short.
				var rest := floor_y
				for s: Array in havens:
					if Vector2(x - s[0].x, z - s[0].z).length() < float(s[1]) + 1.5:
						rest = origin.y + Fx.VAULT_TO
				y = lerpf(y, rest, drop * drop)
			rock.position = Vector3(x, y + (rock.mesh as CylinderMesh).height * 0.5, z)
		_draw_rings(havens)
		_grit -= delta
		if _grit <= 0.0:
			_grit = lerpf(0.2, 0.05, down)
			var motes := FxMotes.of(world.fx_root())
			for k in 6:
				motes.puff(eye + Vector3(randf_range(-24.0, 24.0), randf_range(8.0, 16.0), randf_range(-24.0, 24.0)),
					Vector3(0.0, -7.0, 0.0), Fx.DUST, 1.2, 0.2, 1.1, 0.3, 0.0)
			if randf() < 0.12:
				Sfx.play_at("pillar_groan", origin + Vector3(randf_range(-10.0, 10.0), 14.0, randf_range(-10.0, 10.0)), -4.0)
			TreantFx._shake(world, eye, 0.08 + 0.2 * down, 100.0)

	func _draw_rings(havens: Array) -> void:
		while _rings.size() < havens.size():
			var ring := MeshInstance3D.new()
			ring.mesh = ImmediateMesh.new()
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			material.vertex_color_use_as_albedo = true
			material.albedo_color = Fx.SAFE
			ring.material_override = material
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ring)
			_rings.append(ring)
			_ring_at.append([])
		for i in _rings.size():
			var ring := _rings[i]
			ring.visible = i < havens.size()
			if not ring.visible:
				_ring_at[i] = []
				continue
			# Drawn anew only when it has moved: it follows the ground under it.
			if not (_ring_at[i] as Array).is_empty() and (_ring_at[i][0] as Vector3).distance_to(havens[i][0]) < 0.15:
				continue
			_ring_at[i] = havens[i]
			_lay(ring.mesh as ImmediateMesh, havens[i][0], float(havens[i][1]))
		var pulse := 0.62 + 0.3 * sin(_time * (3.0 + 6.0 * _time / maxf(float(data.windup), 0.1)))
		for ring in _rings:
			(ring.material_override as StandardMaterial3D).albedo_color.a = pulse

	## A band on the floor, and a faint low curtain of light standing on it, so that it is seen from far off and still
	## seen through.
	func _lay(mesh: ImmediateMesh, middle: Vector3, radius: float) -> void:
		var parts := 48
		var at := func(k: int, r: float, up: float) -> Vector3:
			var a := TAU * k / parts
			var p := middle + Vector3(sin(a), 0.0, cos(a)) * r
			return Vector3(p.x, world.level.height_at(p.x, p.z) + up, p.z)
		mesh.clear_surfaces()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in parts + 1:
			mesh.surface_set_color(Color.WHITE)
			mesh.surface_add_vertex(at.call(k, radius, 0.15))
			mesh.surface_set_color(Color.WHITE)
			mesh.surface_add_vertex(at.call(k, radius - 0.45, 0.15))
		mesh.surface_end()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in parts + 1:
			mesh.surface_set_color(Color(1.0, 1.0, 1.0, 0.3))
			mesh.surface_add_vertex(at.call(k, radius, 0.15))
			mesh.surface_set_color(Color(1.0, 1.0, 1.0, 0.0))
			mesh.surface_add_vertex(at.call(k, radius, 0.8))
		mesh.surface_end()
