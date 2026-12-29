extends RefCounted
## The great stalactites of the Hollow (planet_hollow.gd). Heavy teeth of stone hang over the halls and passages, each
## with its shadow on the floor under it. A shot that meets one, a hero's or an enemy's, brings it down: it strikes
## whoever stands beneath, heroes and enemies alike, and what is left of it stays as cover until the party moves on.
##
## A tooth is a map object, so the server alone says when it falls, everybody is told and a late joiner sees which are
## gone; the fallen stone is a solid of the level (`world.solids`), told the same way.

const OBJECT := "hw_fang"
const COUNT := 30
## From its tip to the vault it hangs from, metres.
const LENGTH := 6.0
## A tooth hangs only where floor and vault are this far apart, low enough to be seen, and no nearer the landing than
## that.
const CLEAR := 10.0
const TALL := 16.0
const FROM_LANDING := 30.0
## How near a shot passes to strike it, and how far from where it lands it strikes.
const HIT := 1.5
const REACH := 4.2
const FALL_SPEEDUP := 24.0
## What it takes from a hero, as a share of the whole health, and from an enemy: so much and a share of its own.
const HERO_SHARE := 0.35
const ENEMY_DAMAGE := 200.0
const ENEMY_SHARE := 0.4
## Cells of the grid that says which teeth a shot may meet, metres.
const CELL := 8.0
## Its root is this wide, half of it, and goes this far into the rock: where the vault climbs faster beside it, one side
## of the root would hang in the air.
const ROOT := 2.0
const ROOT_DEEP := 0.8


static func register(api: ModApi, planet: String) -> void:
	var teeth := _Teeth.new()
	teeth.planet = planet
	teeth.dir = api.mod.dir + "/level/hollow/"
	# Lambdas, not the methods themselves: a method's callable would not keep the object alive.
	api.map_object({"id": OBJECT, "name_key": "OBJECT_HW_FANG_NAME", "planets": [planet], "count": COUNT,
		"placement": func(level: Level, rng: RandomNumberGenerator) -> Variant: return teeth.spot(level, rng),
		"breakable": true, "hit_radius": HIT, "reach": 0.01, "body_size": Vector3.ZERO, "mark": "", "bot": false,
		"safe_inside": 0.0, "safe_after": 0.0,
		"look": func(_def: MapObjectDef) -> Node3D: return teeth.look(),
		"update": func(node: Node3D, object: Dictionary) -> void: teeth.show_state(node, object)})
	# A hero's blow or shot "uses" it: that only brings it down, and counts as no use of an object.
	api.on("object.use", func(ctx: Dictionary) -> void:
		if ctx.def_id == OBJECT:
			ctx.cancel = true
			teeth.drop(ctx.world, ctx.world.objects.list[ctx.id]))
	api.on("run.tick", func(ctx: Dictionary) -> void: teeth.tick(ctx.world))


class _Teeth:
	extends RefCounted
	const Teeth := preload("hollow_teeth.gd")
	const Look := preload("hollow_look.gd")
	var planet := ""
	var dir := ""
	## Server: what is falling, [where it lands, when, the level it is on].
	var _falling: Array = []
	## Server: the grid of the teeth still hanging (cell -> object ids) and the level and second it was made for.
	var _grid: Dictionary = {}
	var _made := Vector2i(-1, -1)
	var _shadow: ImageTexture

	func spot(level: Level, rng: RandomNumberGenerator) -> Variant:
		var spots := level.open_spots()
		if spots.is_empty():
			return null
		var from := level.spawn_rect.get_center()
		for attempt in 300:
			var at := spots[rng.randi() % spots.size()]
			var room := level.room(at.x, at.z)
			if room >= Teeth.CLEAR and room <= Teeth.TALL and Vector2(at.x, at.z).distance_to(from) >= Teeth.FROM_LANDING \
					and _rooted(level.layout, Vector2(at.x, at.z)):
				return Vector3(at.x, level.height_at(at.x, at.z) + room - Teeth.LENGTH, at.z)
		return null

	func _rooted(layout: LevelGenerator.Layout, at: Vector2) -> bool:
		var middle := layout.vault_at(at.x, at.y)
		for k in 8:
			var rim := at + Vector2.from_angle(TAU * k / 8.0) * Teeth.ROOT
			if layout.vault_at(rim.x, rim.y) - middle > Teeth.ROOT_DEEP:
				return false
		return true

	func tick(world: World) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet or world.level == null:
			return
		var level := world.level.get_instance_id()
		var i := 0
		while i < _falling.size():
			if _falling[i][2] != level:
				_falling.remove_at(i)
			elif world.run_time >= _falling[i][1]:
				var at: Vector3 = _falling[i][0]
				_falling.remove_at(i)
				_land(world, at)
			else:
				i += 1
		var now := Vector2i(int(world.run_time), level % 1000000)
		if now != _made:
			_made = now
			_index(world)
		var shots := world.projectiles
		for k in shots.count:
			# Only the party's own shots: a tooth that falls to a stray shot of an enemy looks like it fell by itself.
			if shots.by_player[k] == 0:
				continue
			var p := shots.pos[k]
			var near: Variant = _grid.get(Vector2i(floori(p.x / Teeth.CELL), floori(p.z / Teeth.CELL)))
			if near == null:
				continue
			for id: int in near:
				var object: Dictionary = world.objects.list.get(id, {})
				if object.is_empty() or object.used:
					continue
				var tip: Vector3 = object.pos
				if p.y > tip.y - Teeth.HIT and p.y < tip.y + Teeth.LENGTH \
						and Vector2(p.x - tip.x, p.z - tip.z).length() < Teeth.HIT:
					drop(world, object)

	## The teeth still hanging, by the cells a shot striking them may be in. A tooth not yet told how far below it the
	## floor lies (its shadow is drawn there) is told now.
	func _index(world: World) -> void:
		_grid.clear()
		for object: Dictionary in world.objects.list.values():
			if object.kind != Teeth.OBJECT or object.used:
				continue
			if not object.state.has("floor"):
				object.state = {"floor": world.level.height_at(object.pos.x, object.pos.z)}
				world.objects.refresh(object)
			var p: Vector3 = object.pos
			for x in range(floori((p.x - Teeth.HIT) / Teeth.CELL), floori((p.x + Teeth.HIT) / Teeth.CELL) + 1):
				for z in range(floori((p.z - Teeth.HIT) / Teeth.CELL), floori((p.z + Teeth.HIT) / Teeth.CELL) + 1):
					var cell := Vector2i(x, z)
					if not _grid.has(cell):
						_grid[cell] = []
					_grid[cell].append(object.id)

	## Server: a tooth lets go.
	func drop(world: World, object: Dictionary) -> void:
		if object.state.get("fell", false):
			return
		var floor_y := world.level.height_at(object.pos.x, object.pos.z)
		object.used = true
		object.state = {"floor": floor_y, "fell": true}
		world.objects.refresh(object)
		var time := sqrt(2.0 * maxf(object.pos.y - floor_y, 0.1) / Teeth.FALL_SPEEDUP)
		_falling.append([Vector3(object.pos.x, floor_y, object.pos.z), world.run_time + time,
			world.level.get_instance_id()])

	func _land(world: World, at: Vector3) -> void:
		for peer: int in world.players:
			var p: Player = world.players[peer]
			if p.alive and _under(at, p.position):
				Combat.deal(world, {"kind": "none"}, {"kind": "player", "id": peer},
					float(p.stats["max_health"]) * Teeth.HERO_SHARE, "physical", 0.0, {"explosion": true})
		var e := world.enemies
		for i in e.size:
			if e.alive[i] == 1 and _under(at, e.pos[i]):
				var share: float = e.max_hp[i] * Teeth.ENEMY_SHARE if e.defs[e.etype[i]].boss.is_empty() else 0.0
				Combat.deal(world, {"kind": "none"}, {"kind": "enemy", "id": i}, Teeth.ENEMY_DAMAGE + share, "physical",
					0.0, {"explosion": true})
		world.push_event(["burst", at + Vector3.UP, Teeth.REACH, Color(0.45, 0.5, 0.62)])
		world.solids.add({"center": at + Vector3(0.0, 0.8, 0.0), "size": Vector3(2.4, 1.6, 2.4),
			"model": dir + "hw_fallen.glb"})

	func _under(at: Vector3, p: Vector3) -> bool:
		return Vector2(p.x - at.x, p.z - at.z).length() < Teeth.REACH and p.y > at.y - 2.0 and p.y < at.y + 4.0

	## Client: the tooth and the shadow under it.
	func look() -> Node3D:
		var root := Node3D.new()
		var scene := ModFiles.scene(dir + "hw_fang.glb")
		if scene:
			var model := scene.instantiate() as Node3D
			model.name = "Tooth"
			# The model hangs below its origin; the object is at its tip.
			model.position.y = Teeth.LENGTH
			RelicMaterials.dress(model)
			Look.clad(model, dir.trim_suffix("/level/hollow/"), true)
			root.add_child(model)
		if _shadow == null:
			_shadow = _grit()
		var shadow := Decal.new()
		shadow.name = "Shadow"
		shadow.texture_albedo = _shadow
		shadow.size = Vector3(Teeth.REACH * 1.5, 3.0, Teeth.REACH * 1.5)
		shadow.cull_mask = TerrainView.DECAL_LAYER
		shadow.visible = false
		root.add_child(shadow)
		root.add_child(_trickle())
		return root

	## What lies under a tooth about to fall: its own dark and a broken ring of the grit it has shed. Black alone is
	## lost on a floor this dark.
	static func _grit() -> ImageTexture:
		const SIDE := 128
		var image := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
		for y in SIDE:
			for x in SIDE:
				var off := Vector2(x + 0.5, y + 0.5) / SIDE * 2.0 - Vector2.ONE
				var r := off.length() * (1.0 + (LevelNoise.value(x * 0.07, y * 0.07, 91) - 0.5) * 0.5)
				var dark := 0.8 * (1.0 - LevelNoise.smooth(0.3, 0.6, r))
				var ring := LevelNoise.smooth(0.42, 0.6, r) * (1.0 - LevelNoise.smooth(0.68, 0.95, r))
				var speck := LevelNoise.smooth(0.45, 0.72, LevelNoise.value(x * 0.33, y * 0.33, 92))
				var pale := ring * (0.18 + 0.7 * speck)
				var alpha := maxf(dark, pale)
				var light := 0.66 * (pale / maxf(alpha, 0.001))
				image.set_pixel(x, y, Color(light, light, light * 1.04, alpha))
		image.generate_mipmaps()
		return ImageTexture.create_from_image(image)

	## Dust running from the split root: the sign that it may come down.
	func _trickle() -> CPUParticles3D:
		var dust := CPUParticles3D.new()
		dust.name = "Dust"
		dust.position.y = Teeth.LENGTH - 0.3
		dust.amount = 22
		dust.lifetime = 1.6
		dust.preprocess = 1.6
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		dust.emission_sphere_radius = 0.16
		dust.direction = Vector3.DOWN
		dust.spread = 7.0
		dust.gravity = Vector3(0.0, -2.6, 0.0)
		dust.initial_velocity_min = 0.2
		dust.initial_velocity_max = 0.6
		dust.visibility_range_end = 70.0
		# One side of the tooth, where it has split.
		dust.position.x = 1.15
		var speck := QuadMesh.new()
		speck.size = Vector2(0.055, 0.2)
		var pale := StandardMaterial3D.new()
		pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pale.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		pale.albedo_color = Color(0.72, 0.7, 0.68, 0.5)
		speck.material = pale
		dust.mesh = speck
		return dust

	func show_state(node: Node3D, object: Dictionary) -> void:
		var tooth := node.find_child("Tooth", true, false) as Node3D
		var shadow := node.find_child("Shadow", true, false) as Decal
		if tooth == null or shadow == null:
			return
		if object.state.has("floor"):
			shadow.position.y = float(object.state.floor) - object.pos.y + 0.2
			shadow.visible = true
		if not object.used and not object.state.get("fell", false):
			node.set_meta("hung", true)
			return
		if node.has_meta("falling"):
			return
		node.set_meta("falling", true)
		var dust := node.find_child("Dust", true, false) as CPUParticles3D
		if dust:
			dust.emitting = false
		# Seen hanging a moment ago: it falls. A player who joins later finds it gone.
		if not node.has_meta("hung") or not node.is_inside_tree():
			tooth.visible = false
			shadow.visible = false
			return
		var down: float = float(object.state.get("floor", object.pos.y)) - object.pos.y
		var time := sqrt(2.0 * maxf(-down, 0.1) / Teeth.FALL_SPEEDUP)
		var fall := node.create_tween()
		fall.tween_property(tooth, "position:y", Teeth.LENGTH + down, time).set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_IN)
		fall.tween_callback(func() -> void:
			tooth.visible = false
			shadow.visible = false)
