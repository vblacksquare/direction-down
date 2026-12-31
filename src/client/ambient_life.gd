class_name AmbientLife
extends Node3D
## Client: the harmless life round the player and the small motion of the place: creatures that keep away from
## trouble, motes among the plants, birds far off, flakes on the wind, and the plants that make way for bodies
## (PlantBend). Draws what LifeDefs say, a MultiMesh each; looks only, tells the server nothing. Fewer of them
## as the planet is spent. Off with the "ambient_life" setting and on the simplified (low-end) renderer.
##
## A mod changes what lives round the player with the hook "ambient_life.update".

const THINK_TIME := 0.25
## Crawlers and flyers appear this far from the player, and are forgotten past FORGET, metres.
const APPEAR_NEAR := 11.0
const APPEAR_FAR := 32.0
const FORGET := 46.0
## How often a being looks about for what frightens it, seconds.
const LOOK_TIME := 0.2
const APPEAR_TIME := 0.8
const BURROW_TIME := 0.45
const LEAVE_TIME := 3.0
## Enemies are looked at this far from the player.
const THREAT_REACH := 48.0
## This many enemies within FIGHT_REACH: nothing new comes out.
const FIGHT_COUNT := 3
const FIGHT_REACH := 18.0
## Plants make way for bodies this far from the player.
const BEND_REACH := 24.0
## ... and in a horde, only those this near: there are bodies enough for every place a plant can take.
const BEND_NEAR := 6.0
const PLAYER_BODY := 0.9
const MOTES_PER_HOME := 6
const HOME_REACH := 24.0
const FLOCK_NEAR := 80.0
const FLOCK_FAR := 140.0
const FLOCK_FORGET := 210.0
const DRIFT_BOX := Vector3(34.0, 10.0, 34.0)
const SHADER := preload("res://src/client/life.gdshader")
const FAR_SHADER := preload("res://src/client/life_far.gdshader")

enum State { REST, WALK, FLEE, BURROW, HOVER }


## One crawler or flyer.
class Being:
	var at: Vector3
	var home: Vector3
	var yaw := 0.0
	var state := State.REST
	var timer := 0.0
	var look := 0.0
	var age := 0.0
	var size := 1.0
	var phase := 0.0
	var vel := Vector3.ZERO


## Everything of one LifeDef.
class Herd:
	var def: LifeDef
	var node: MultiMeshInstance3D
	var multi: MultiMesh
	var material: ShaderMaterial
	var want := 0
	var beings: Array[Being] = []
	## Swarms: the plants the motes keep to; flocks: the middle of each one's circle. INF: none yet.
	var homes := PackedVector3Array()


## World; anything with the same few things will do (tests).
var world: Node
## LifeDef id -> Herd.
var herds: Dictionary = {}
## What the last look found (tests, mods).
var places: Dictionary = {}
var toll := 0.0
var fighting := false
var _rng := RandomNumberGenerator.new()
## Models that could not be read, warned of once.
var _broken: Dictionary = {}
var _level: Level
var _places: AmbiencePlaces
var _think := 0.0
var _run_time := 0.0
## Feet of the players, and of the enemies near the local one.
var _threats := PackedVector3Array()
var _bend_players: Array = []
var _bend_slots := PackedInt32Array()


func _init(p_world: Node, p_seed: int = 0) -> void:
	name = "AmbientLife"
	world = p_world
	_rng.seed = p_seed + 1


static func enabled() -> bool:
	return bool(Settings.values.ambient_life) and Graphics.full_renderer()


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	_follow_level()
	if float(world.run_time) < _run_time - 2.0:
		clear()  # a new run
	_run_time = world.run_time
	var player: Node3D = world.view_player()
	if not enabled() or _level == null or player == null or world.loading_level or world.in_flight():
		if not herds.is_empty() or PlantBend.count() > 0:
			clear()
		return
	if world.paused:
		return
	_think -= delta
	if _think <= 0.0:
		_think = THINK_TIME
		_look_around(player)
		_count_out(player.global_position)
	for id: String in herds:
		var herd: Herd = herds[id]
		match herd.def.kind:
			LifeDef.CRAWLER, LifeDef.FLYER:
				_move(herd, delta)
			LifeDef.DRIFT:
				herd.material.set_shader_parameter("focus", player.global_position)
	_send_bodies()


func clear() -> void:
	for id: String in herds:
		herds[id].node.queue_free()
	herds.clear()
	_threats.clear()
	_bend_players.clear()
	_bend_slots.clear()
	_think = 0.0
	PlantBend.set_bodies(PackedVector4Array())


func _exit_tree() -> void:
	PlantBend.set_bodies(PackedVector4Array())
	EnemyVeil.look_at(null)


## How many of a kind are out, motes and flakes too.
func count_of(id: String) -> int:
	var herd: Herd = herds.get(id)
	return 0 if herd == null else herd.multi.visible_instance_count


func _follow_level() -> void:
	var level: Level = world.level
	if level == _level:
		return
	_level = level
	_places = AmbiencePlaces.new(level) if level and level.layout else null
	if _places == null:
		_level = null
	clear()


## Who is near: what frightens them, and what the plants make way for.
func _look_around(player: Node3D) -> void:
	var at := player.global_position
	places = _places.around(at, at + Vector3.UP * 1.6)
	_threats.clear()
	_bend_players.clear()
	_bend_slots.clear()
	for p: Node3D in world.players.values():
		_threats.append(p.global_position)
		if at.distance_squared_to(p.global_position) <= BEND_REACH * BEND_REACH:
			_bend_players.append(p)
	var close := 0
	var near: Array = []
	if world.enemy_view:
		var cur: Dictionary = world.enemy_view.cur
		var slots: Variant = cur
		var crowded: bool = world.enemy_view.crowded()
		if crowded:
			# A horde: a frightener to each square of it, not thousands for every creature to look through; only those
			# right about the player are asked about one by one, for the plants.
			slots = world.enemy_view.around(at, BEND_NEAR)
			var squares: Dictionary = world.enemy_view.squares()
			for key: Vector2i in squares:
				var middle := (Vector2(key) + Vector2(0.5, 0.5)) * EnemyCells.CELL
				if middle.distance_squared_to(Vector2(at.x, at.z)) > THREAT_REACH * THREAT_REACH:
					continue
				for slot: int in squares[key]:
					_threats.append(cur[slot][2])
					break
				if middle.distance_squared_to(Vector2(at.x, at.z)) <= FIGHT_REACH * FIGHT_REACH:
					close += (squares[key] as Dictionary).size()
		for slot: int in slots:
			var feet: Vector3 = cur[slot][2]
			var far := at.distance_squared_to(feet)
			if far > THREAT_REACH * THREAT_REACH:
				continue
			if not crowded:
				_threats.append(feet)
				if far <= FIGHT_REACH * FIGHT_REACH:
					close += 1
			if far <= BEND_REACH * BEND_REACH:
				near.append([far, slot])
	fighting = close >= FIGHT_COUNT
	var room := PlantBend.MAX - _bend_players.size()
	if near.size() > room:
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		near.resize(maxi(room, 0))
	for entry: Array in near:
		_bend_slots.append(entry[1])


func _send_bodies() -> void:
	var bodies := PackedVector4Array()
	for p: Variant in _bend_players:
		if is_instance_valid(p):
			var feet: Vector3 = p.global_position
			bodies.append(Vector4(feet.x, feet.y, feet.z, PLAYER_BODY))
	if world.enemy_view:
		var cur: Dictionary = world.enemy_view.cur
		for slot in _bend_slots:
			var record: Variant = cur.get(slot)
			if record != null:
				var feet: Vector3 = record[2]
				bodies.append(Vector4(feet.x, feet.y, feet.z, world.enemy_view.radius_of(slot) + 0.45))
	PlantBend.set_bodies(bodies)


## How many of each there should be now, and their places.
func _count_out(at: Vector3) -> void:
	var planet := PlanetDef.current
	var weather := ""
	if _level.weather:
		weather = _level.weather.at(world.run_time).weather
	var kills: int = world.soundscape.kills if world.soundscape else 0
	var boss_dead: bool = world.boss_view != null and world.boss_view.state.stage == "dead"
	toll = AmbienceMix.toll(world.difficulty, kills, boss_dead)
	var ctx := {"world": world, "places": places, "toll": toll, "share": {}, "planet": planet.id if planet else "",
		"own": planet.ambient_life.duplicate() if planet else [], "weather": weather, "difficulty": world.difficulty}
	if Hooks.has_handlers("ambient_life.update"):
		Hooks.emit("ambient_life.update", ctx)
	var under: bool = float(places.get("underwater", 0.0)) > 0.5
	# A new herd is its model and everything its kind draws with: one a look, and the next look on the next frame while
	# more are waiting, or the first one (as the hero comes) makes all of them in one frame.
	var made := false
	for id: String in Content.ambient_life:
		var def: LifeDef = Content.ambient_life[id]
		var amount := 0.0
		if def.belongs(ctx.planet, ctx.own, ctx.weather, ctx.difficulty):
			amount = def.share(ctx.toll) * def.presence(places) * float(ctx.share.get(id, 1.0)) * EffectLoad.level
			if def.kind in [LifeDef.SWARM, LifeDef.DRIFT]:
				amount *= float(Settings.values.particle_amount)
			if def.kind == LifeDef.DRIFT and under:
				amount = 0.0
		var want := clampi(roundi(def.count * amount), 0, def.count)
		var herd: Herd = herds.get(id)
		if herd == null:
			if want == 0 or _broken.has(def.model):
				continue
			if made:
				_think = 0.0
				continue
			made = true
			herd = _make(def)
			if herd == null:
				continue
			herds[id] = herd
		herd.want = want
		match def.kind:
			LifeDef.CRAWLER, LifeDef.FLYER:
				_populate(herd, at)
			LifeDef.SWARM:
				_place_motes(herd, at)
			LifeDef.FLOCK:
				_place_flocks(herd, at)
			LifeDef.DRIFT:
				herd.multi.visible_instance_count = want


func _make(def: LifeDef) -> Herd:
	var mesh := _mesh(def.model)
	if mesh == null:
		push_warning("[life] no model %s for %s" % [def.model, def.id])
		_broken[def.model] = true
		return null
	var herd := Herd.new()
	herd.def = def
	herd.node = _drawer(def, mesh, def.count)
	herd.multi = herd.node.multimesh
	herd.material = herd.node.material_override
	herd.node.name = def.id.validate_node_name()
	# The shaders move them about: the box is all of the level.
	var half := _level.outer_half + FLOCK_FAR
	herd.node.custom_aabb = AABB(Vector3(-half, -40.0, -half), Vector3(half * 2.0, 160.0, half * 2.0))
	add_child(herd.node)
	match def.kind:
		LifeDef.DRIFT:
			for i in def.count:
				var size := _rng.randf_range(def.size.x, def.size.y)
				herd.multi.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), Vector3.ZERO))
				herd.multi.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), 0.0))
		LifeDef.SWARM:
			herd.homes.resize(maxi(1, ceili(float(def.count) / MOTES_PER_HOME)))
			herd.homes.fill(Vector3.INF)
			for i in def.count:
				herd.multi.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		LifeDef.FLOCK:
			herd.homes.resize(maxi(1, ceili(float(def.count) / maxi((def.group.x + def.group.y) / 2, 1))))
			herd.homes.fill(Vector3.INF)
	return herd


## What draws a herd of `count`, none of them shown yet.
static func _drawer(def: LifeDef, mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = FAR_SHADER if def.kind == LifeDef.FLOCK else SHADER
	material.set_shader_parameter("tint", def.color)
	if def.kind != LifeDef.FLOCK:
		material.set_shader_parameter("motion",
			{LifeDef.CRAWLER: 0, LifeDef.FLYER: 1, LifeDef.SWARM: 2, LifeDef.DRIFT: 3}[def.kind])
		material.set_shader_parameter("glow", def.glow)
		material.set_shader_parameter("speed", def.speed)
		material.set_shader_parameter("rise", def.rise)
		material.set_shader_parameter("drift_way", def.way)
		material.set_shader_parameter("box", Vector3(DRIFT_BOX.x, maxf(def.height.y, 1.0), DRIFT_BOX.z))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = count
	multi.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## One creature of a kind where `parent` is, for EffectWarmup: the first herds come out in the frame the hero appears in,
## and what the renderer builds for them would hold that frame.
static func sample(parent: Node3D, def: LifeDef) -> void:
	var mesh := _mesh(def.model)
	if mesh == null:
		return
	var node := _drawer(def, mesh, 1)
	node.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	node.multimesh.visible_instance_count = 1
	parent.add_child(node)


static func _mesh(path: String) -> Mesh:
	var scene := ModFiles.scene(path)
	if scene == null:
		return null
	var root := scene.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [root]
	while not stack.is_empty() and found == null:
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			found = (node as MeshInstance3D).mesh
		stack.append_array(node.get_children())
	root.free()
	return found


## The ground there, if a small thing can stand on it: no water, nothing built or fallen on it. INF if not.
func _footing(x: float, z: float, over_water: bool = false) -> float:
	if maxf(absf(x), absf(z)) > _level.map_half - 2.0:
		return INF
	var layout := _level.layout
	if layout.is_water(x, z):
		return layout.water_at(x, z) if over_water else INF
	var ground := layout.terrain_at(x, z)
	return INF if _level.height_at(x, z) > ground + 0.3 else ground


func _frightener(at: Vector3, reach: float) -> Vector3:
	for p in _threats:
		var dx := p.x - at.x
		var dz := p.z - at.z
		if dx * dx + dz * dz < reach * reach and absf(p.y - at.y) < 6.0:
			return p
	return Vector3.INF


## Brings out more of a herd of crawlers or flyers, or sends some away.
func _populate(herd: Herd, at: Vector3) -> void:
	var def := herd.def
	var staying: Array[Being] = []
	for b in herd.beings:
		if b.state != State.FLEE and b.state != State.BURROW:
			staying.append(b)
	if staying.size() > herd.want:
		staying.sort_custom(func(a: Being, b: Being) -> bool:
			return at.distance_squared_to(a.at) > at.distance_squared_to(b.at))
		for i in staying.size() - herd.want:
			_leave(herd, staying[i], at)
		return
	if fighting:
		return
	var missing := mini(herd.want - staying.size(), def.count - herd.beings.size())
	# At most two groups a look: they do not all turn up at once.
	for n in 2:
		if missing <= 0:
			return
		var spot := _spot(def, at)
		if spot == Vector3.INF:
			continue
		var together := mini(_rng.randi_range(def.group.x, def.group.y), missing)
		for i in together:
			var x := spot.x + _rng.randf_range(-1.6, 1.6)
			var z := spot.z + _rng.randf_range(-1.6, 1.6)
			var ground := _footing(x, z, def.kind == LifeDef.FLYER)
			if ground == INF:
				continue
			var b := Being.new()
			b.home = Vector3(x, ground + (_rng.randf_range(def.height.x, def.height.y) if def.kind == LifeDef.FLYER else 0.0), z)
			b.at = b.home
			b.yaw = _rng.randf() * TAU
			b.state = State.HOVER if def.kind == LifeDef.FLYER else State.REST
			b.timer = _rng.randf_range(0.5, 4.0)
			b.look = _rng.randf() * LOOK_TIME
			b.size = _rng.randf_range(def.size.x, def.size.y)
			b.phase = _rng.randf()
			herd.beings.append(b)
			missing -= 1


## Somewhere to come out: out of the way of everyone, among the plants if it lives there.
func _spot(def: LifeDef, at: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_score := -1.0
	var grows := "growth" in def.places
	var wet := "water" in def.places and def.kind == LifeDef.FLYER
	for n in 6:
		var a := _rng.randf() * TAU
		var far := _rng.randf_range(APPEAR_NEAR, APPEAR_FAR)
		var x := at.x + cos(a) * far
		var z := at.z + sin(a) * far
		var ground := _footing(x, z, wet)
		if ground == INF or _frightener(Vector3(x, ground, z), def.flee + 4.0) != Vector3.INF:
			continue
		var score := _rng.randf() * 0.3
		if grows:
			score += _level.grass_at(x, z)
		if wet and _level.layout.is_water(x, z):
			score += 1.0
		if score > best_score:
			best_score = score
			best = Vector3(x, ground, z)
	return best


## Off it goes, away from `from`.
func _leave(herd: Herd, b: Being, from: Vector3) -> void:
	var away := Vector2(b.at.x - from.x, b.at.z - from.z)
	away = away.normalized() if away.length_squared() > 0.01 else Vector2.from_angle(_rng.randf() * TAU)
	away = away.rotated(_rng.randf_range(-0.6, 0.6))
	b.state = State.FLEE
	if herd.def.kind == LifeDef.FLYER:
		b.timer = LEAVE_TIME
		b.vel = Vector3(away.x, 0.0, away.y) * herd.def.speed * 4.0 + Vector3.UP * _rng.randf_range(1.6, 2.8)
	else:
		b.timer = _rng.randf_range(0.9, 1.7)
		b.yaw = atan2(-away.x, -away.y)


func _move(herd: Herd, delta: float) -> void:
	var def := herd.def
	var flyer := def.kind == LifeDef.FLYER
	var count := 0
	var at_player: Vector3 = world.view_player().global_position
	for i in range(herd.beings.size() - 1, -1, -1):
		var b := herd.beings[i]
		b.age += delta
		b.timer -= delta
		b.look -= delta
		if b.look <= 0.0:
			b.look += LOOK_TIME
			if at_player.distance_squared_to(b.at) > FORGET * FORGET:
				herd.beings.remove_at(i)
				continue
			if b.state != State.FLEE and b.state != State.BURROW:
				var from := _frightener(b.at, def.flee)
				if from != Vector3.INF:
					_leave(herd, b, from)
		if b.state == State.FLEE and flyer and b.timer <= 0.0 or b.state == State.BURROW and b.timer <= 0.0:
			herd.beings.remove_at(i)
	for b in herd.beings:
		var size := b.size * minf(b.age / APPEAR_TIME, 1.0)
		var moving := 0.0
		var lift := 0.0
		if flyer:
			if b.state == State.FLEE:
				b.at += b.vel * delta
				size *= clampf(b.timer / 0.8, 0.0, 1.0)
				b.yaw = atan2(-b.vel.x, -b.vel.z)
			else:
				var t := b.age * def.speed
				var next := b.home + Vector3(sin(t * 1.3 + b.phase * 6.0) * 1.3, sin(b.age * 2.3 + b.phase * 9.0) * 0.22,
					cos(t * 0.9 + b.phase * 4.0) * 1.3)
				var went := next - b.at
				if went.x * went.x + went.z * went.z > 0.000001:
					b.yaw = atan2(-went.x, -went.z)
				b.at = next
		else:
			match b.state:
				State.REST:
					if b.timer <= 0.0:
						b.state = State.WALK
						b.timer = _rng.randf_range(1.0, 3.0)
						var back := Vector2(b.home.x - b.at.x, b.home.z - b.at.z)
						b.yaw = atan2(-back.x, -back.y) if back.length_squared() > 16.0 else _rng.randf() * TAU
				State.WALK:
					moving = 1.0
					_walk(b, def.speed * delta)
					if b.timer <= 0.0:
						b.state = State.REST
						b.timer = _rng.randf_range(1.0, 5.0)
				State.FLEE:
					moving = 1.0
					_walk(b, def.speed * 4.5 * delta)
					if b.timer <= 0.0:
						b.state = State.BURROW
						b.timer = BURROW_TIME
				State.BURROW:
					size *= clampf(b.timer / BURROW_TIME, 0.0, 1.0)
			if moving > 0.0 and def.hop > 0.0:
				lift = absf(sin(b.age * (7.0 if b.state == State.WALK else 13.0) + b.phase * TAU)) * def.hop
		herd.multi.set_instance_transform(count, Transform3D(Basis(Vector3.UP, b.yaw).scaled(Vector3.ONE * size),
			b.at + Vector3(0.0, lift, 0.0)))
		herd.multi.set_instance_custom_data(count, Color(b.phase, moving, 0.0, 0.0))
		count += 1
	herd.multi.visible_instance_count = count


func _walk(b: Being, step_length: float) -> void:
	var x := b.at.x - sin(b.yaw) * step_length
	var z := b.at.z - cos(b.yaw) * step_length
	var ground := _footing(x, z)
	if ground == INF:
		b.yaw += 2.2
		return
	b.at = Vector3(x, ground, z)


## Keeps the clouds of motes by the plants (or over the water) near the player.
func _place_motes(herd: Herd, at: Vector3) -> void:
	var def := herd.def
	herd.multi.visible_instance_count = herd.want
	if herd.want == 0:
		return
	var free: Array[int] = []
	for h in herd.homes.size():
		var home := herd.homes[h]
		if home == Vector3.INF or home.distance_squared_to(at) > (HOME_REACH + 8.0) * (HOME_REACH + 8.0):
			free.append(h)
	if free.is_empty():
		return
	var wet := "water" in def.places
	var plants := PackedVector3Array() if wet else _level.plants_near(at, HOME_REACH, 32)
	for h in free:
		var home := Vector3.INF
		for n in 6:
			var candidate := Vector3.INF
			if not plants.is_empty():
				candidate = plants[_rng.randi() % plants.size()]
			else:
				var x := at.x + _rng.randf_range(-HOME_REACH, HOME_REACH)
				var z := at.z + _rng.randf_range(-HOME_REACH, HOME_REACH)
				var ground := _footing(x, z, wet)
				if ground != INF and (_level.layout.is_water(x, z) if wet else _level.grass_at(x, z) > 0.2):
					candidate = Vector3(x, ground, z)
			if candidate != Vector3.INF:
				home = candidate
				break
		herd.homes[h] = home
		var i := h
		while i < def.count:
			var size := 0.0 if home == Vector3.INF else _rng.randf_range(def.size.x, def.size.y)
			var off := Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(def.height.x, def.height.y),
				_rng.randf_range(-0.5, 0.5))
			herd.multi.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size),
				Vector3.ZERO if home == Vector3.INF else home + off))
			herd.multi.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf_range(0.2, 0.9), _rng.randf(), 0.0))
			i += herd.homes.size()


## Keeps the flocks far off round the player.
func _place_flocks(herd: Herd, at: Vector3) -> void:
	var def := herd.def
	herd.multi.visible_instance_count = herd.want
	var flocks := herd.homes.size()
	for f in flocks:
		var home := herd.homes[f]
		if home != Vector3.INF:
			var gap := Vector2(home.x - at.x, home.z - at.z).length()
			if gap < FLOCK_FORGET and gap > FLOCK_NEAR * 0.5:
				continue
		var a := _rng.randf() * TAU
		var far := _rng.randf_range(FLOCK_NEAR, FLOCK_FAR)
		home = Vector3(at.x + cos(a) * far, at.y + _rng.randf_range(def.height.x, def.height.y), at.z + sin(a) * far)
		herd.homes[f] = home
		var radius := _rng.randf_range(14.0, 30.0)
		var turn := def.speed / radius * (-1.0 if _rng.randf() < 0.5 else 1.0)
		var lead := _rng.randf()
		# Birds in turn to the flocks, so that a smaller number thins them all.
		var i := f
		while i < def.count:
			var size := _rng.randf_range(def.size.x, def.size.y)
			herd.multi.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), home))
			herd.multi.set_instance_custom_data(i, Color(lead + _rng.randf_range(-0.06, 0.06),
				radius + _rng.randf_range(-3.0, 3.0), turn, _rng.randf_range(-2.5, 2.5)))
			i += flocks
