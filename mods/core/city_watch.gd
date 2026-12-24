extends RefCounted
## The watchtowers of the last city (planet_native_city.gd): the great lamp on each sweeps the two streets that meet
## under it. Who stays in its light is seen: the tower calls down mortar shells or a patrol, turn about. A lamp can be
## shot out, and that tower is over.
##
## The looks of it are city_watch_view.gd's.
##
## A lamp is an entity of the mod (api.entity). Where its light lies is a function of its state and the run's clock
## alone (spot), so the server and every client draw the same beam and nothing is sent while it moves. The state
## changes only when it sees somebody: the light stays on the place for a while, red.
##
## state: {"path": [three points of the ground: along one street, the corner, along the other], "phase": metres,
## "lock": where it saw somebody, "lock_at": when (run time)}.

const LAMP := "watch_lamp"
const DARK := "watch_dark"
## The tag of the tower's piece; the tower stands in the -x, -z corner of its block.
const TAG := "city_watch"
## The middle of the lamp above the foot of its tower, and the half of its own height.
const LAMP_HEIGHT := 13.1
const HALF := 0.8
## The pool of light on the ground, metres, and how far along each street from the corner it goes.
const RADIUS := 3.4
const REACH := 28.0
## How fast the pool crawls, m/s: a hero runs twice as fast.
const SPEED := 3.3
## Seconds in the light before the tower sees you, and how fast that wears off out of it (seconds a second).
const NOTICE := 1.1
const CALM := 0.7
## Seconds the light stays where it saw somebody, then goes back to its round.
const LOCK := 3.0
const BLEND := 1.2
## Seconds between two calls of one tower.
const COOLDOWN := 9.0
const HEALTH := 90.0
const SHELLS: Array[String] = ["watch_shell_a", "watch_shell_b", "watch_shell_c"]
## What a tower calls on foot, a pair at a time.
const PATROLS: Array = [["army_bulwark", "army_bulwark"], ["army_bulwark", "army_mortar"], ["army_herald", "army_bulwark"]]

const COLD := Color(0.72, 0.83, 1.0)
const RED := Color(1.0, 0.2, 0.12)


static func register(api: ModApi, planet: String) -> void:
	# It reads this file's numbers, so it is loaded here rather than preloaded: no circle.
	var view: GDScript = load("res://mods/core/city_watch_view.gd")
	for i in SHELLS.size():
		api.enemy_attack({"id": SHELLS[i], "shape": "circle", "at": "self", "radius": 2.6, "damage": 14.0,
			"windup": 1.25 + 0.35 * i, "cooldown": 1.0, "recover": 0.0, "warn_sound": "army_lob",
			"hit_sound": "army_shell_hit", "knock": 3.0, "knock_up": 3.0})
	_sounds(api)
	api.entity({"id": LAMP, "health": HEALTH, "radius": 1.1, "height": HALF * 2.0, "side": "army", "mark": "dot",
		"color": COLD,
		"tick": func(world: World, e: Dictionary, delta: float) -> void: _watch(world, e, delta),
		"on_death": func(world: World, e: Dictionary, _attacker: Dictionary) -> void:
			world.entities.spawn(DARK, e.position, {"state": {"at": world.run_time}}),
		"view": func(_def: EntityDef, entity: Dictionary) -> Node3D: return view.lamp(entity)})
	api.entity({"id": DARK, "health": 0.0, "radius": 1.1, "height": HALF * 2.0, "mark": "",
		"view": func(_def: EntityDef, entity: Dictionary) -> Node3D: return view.dark(entity)})
	api.on("run.started", func(ctx: Dictionary) -> void:
		if is_instance_valid(ctx.world):
			_light_up(ctx.world, planet))
	api.on("level.changed", func(ctx: Dictionary) -> void: _light_up(ctx.world, planet))
	# Nobody is left to work them once the city's keeper has fallen; not a mini-boss or a boss called on the way.
	api.on("boss.killed", func(ctx: Dictionary) -> void:
		if int(ctx.get("fight", 0)) == 0:
			_all_out(ctx.world, planet))
	var warning: RefCounted = view.warning()
	api.on("hud.ready", func(ctx: Dictionary) -> void: warning.attach(ctx.hud))
	api.on("client.tick", func(ctx: Dictionary) -> void: warning.tick(ctx.world, ctx.delta))


static func _sounds(api: ModApi) -> void:
	api.sound({"id": "watch_bell", "files": ["sounds/world/watch_bell_01.wav"], "volume_db": 1.0, "priority": 1,
		"pitch_random": 0.02, "max_distance": 90.0, "subtitle": "CAPTION_WATCH_BELL"})
	api.sound({"id": "watch_break", "files": ["sounds/world/watch_break_01.wav", "sounds/world/watch_break_02.wav"],
		"volume_db": 0.0, "priority": 1, "max_distance": 90.0, "subtitle": "CAPTION_WATCH_BREAK"})
	api.sound({"id": "watch_sweep", "files": ["sounds/world/watch_sweep_01.wav"], "volume_db": -8.0,
		"pitch_random": 0.02, "volume_random_db": 0.0, "subtitle": "CAPTION_WATCH_SWEEP"})
	# While the light stays on somebody, and as it loses them (city_watch_view.gd).
	api.sound({"id": "watch_hold", "files": ["sounds/world/watch_hold_loop.ogg"], "volume_db": -4.0, "loop": true,
		"pitch_random": 0.0, "volume_random_db": 0.0})
	api.sound({"id": "watch_lose", "files": ["sounds/world/watch_lose_01.wav"], "volume_db": -10.0,
		"pitch_random": 0.03, "min_interval": 1.0, "subtitle": "CAPTION_WATCH_LOSE"})


# --- Where the light is -------------------------------------------------------------------------------------------

## The round of the light at `time`: a point of the path (y is not used).
static func round_at(state: Dictionary, time: float) -> Vector3:
	var path: Array = state.get("path", [])
	if path.size() < 3:
		return Vector3.ZERO
	var s := pingpong(time * SPEED + float(state.get("phase", 0.0)), 2.0 * REACH)
	if s < REACH:
		return (path[0] as Vector3).lerp(path[1], s / REACH)
	return (path[1] as Vector3).lerp(path[2], s / REACH - 1.0)


## Where the middle of the light lies at `time` of the run (y is not used): on its round, or held where it saw somebody.
static func spot(state: Dictionary, time: float) -> Vector3:
	var at := round_at(state, time)
	if not state.has("lock"):
		return at
	var since := time - float(state.lock_at)
	if since < 0.0 or since >= LOCK + BLEND:
		return at
	var held: Vector3 = state.lock
	if since < 0.35:
		return round_at(state, float(state.lock_at)).lerp(held, since / 0.35)
	return held if since < LOCK else held.lerp(at, (since - LOCK) / BLEND)


static func locked(state: Dictionary, time: float) -> bool:
	return state.has("lock") and time >= float(state.lock_at) and time < float(state.lock_at) + LOCK


## Whether the light of the lamp at `lamp`, lying at `middle` of the ground, falls on a hero whose feet are at
## `feet`: within the pool and with nothing between.
static func lit(world: World, lamp: Vector3, middle: Vector3, feet: Vector3) -> bool:
	if Vector2(feet.x - middle.x, feet.z - middle.z).length() > RADIUS:
		return false
	var ground := world.level.height_at(middle.x, middle.z)
	if feet.y > ground + 6.0 or feet.y < ground - 2.5:
		return false
	var chest := feet + Vector3(0.0, 1.0, 0.0)
	# Not from inside the lamp and the horns round it.
	var from := lamp + (chest - lamp).normalized() * 3.0
	var query := PhysicsRayQueryParameters3D.create(from, chest, 1)
	return world.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# --- Server -------------------------------------------------------------------------------------------------------

## The lamps of the level that has just begun, if it is this planet's.
static func _light_up(world: World, planet: String) -> void:
	if str(world.level_info().get("planet", "")) != planet:
		return
	var layout := world.level.layout
	var n := 0
	for pl: Dictionary in layout.placements:
		var piece: LevelPieceDef = Content.level_pieces.get(pl.id)
		if piece == null or not piece.has_tag(TAG):
			continue
		var turn := Basis(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER)
		var foot: Vector3 = pl.center + turn * Vector3(-2.0, float(pl.lift), -2.0)
		# The corner of the streets it stands at, and the two streets that leave it past the tower's block.
		var away: Vector3 = (turn * Vector3(-1.0, 0.0, -1.0)).round()
		var corner: Vector3 = pl.center + away * LevelPieceDef.BLOCK
		corner.y = 0.0
		var path := [corner - Vector3(away.x * REACH, 0.0, 0.0), corner, corner - Vector3(0.0, 0.0, away.z * REACH)]
		world.entities.spawn(LAMP, foot + Vector3(0.0, LAMP_HEIGHT - HALF, 0.0),
			{"state": {"path": path, "phase": fposmod(n * 37.3 + world.run_seed % 61, 2.0 * REACH)}})
		n += 1


static func _watch(world: World, e: Dictionary, delta: float) -> void:
	var time := world.run_time
	var memory: Dictionary = e.memory
	var seen: Dictionary = memory.get_or_add("seen", {})
	if e.state.has("lock") and time < float(e.state.lock_at) + LOCK + BLEND:
		return
	var middle := spot(e.state, time)
	var lamp: Vector3 = (e.position as Vector3) + Vector3(0.0, HALF, 0.0)
	for p: Player in world.players.values():
		var held: float = seen.get(p.peer_id, 0.0)
		if p.alive and lit(world, lamp, middle, p.position):
			held += delta
		else:
			held = maxf(held - delta * CALM, 0.0)
		seen[p.peer_id] = held
		if held >= NOTICE and time >= float(memory.get("ready", 0.0)):
			_call(world, e, p)
			seen.clear()
			return


## The tower has seen `p`: the light holds the place, and it calls down shells or a patrol, turn about.
static func _call(world: World, e: Dictionary, p: Player) -> void:
	var memory: Dictionary = e.memory
	var time := world.run_time
	var at := p.position
	at.y = world.level.height_at(at.x, at.z)
	var state: Dictionary = e.state.duplicate()
	state.lock = at
	state.lock_at = time
	world.entities.set_state(e.id, state)
	memory.ready = time + COOLDOWN
	memory.calls = int(memory.get("calls", 0)) + 1
	if memory.calls % 2 == 1:
		for i in SHELLS.size():
			var off := Vector3.ZERO
			if i > 0:
				off = Vector3(world.rng.randf_range(2.0, 3.6), 0.0, 0.0).rotated(Vector3.UP, world.rng.randf() * TAU)
			world.enemy_attacks.cast(Content.enemy_attacks[SHELLS[i]], -1, at + off)
		return
	var squad: Array = PATROLS[(int(memory.calls) / 2 - 1) % PATROLS.size()]
	var path: Array = state.path
	# Down the longer of the two streets from where it saw them.
	var end: Vector3 = path[0] if at.distance_squared_to(path[0]) > at.distance_squared_to(path[2]) else path[2]
	var along := Vector3(end.x - at.x, 0.0, end.z - at.z).normalized()
	for i in squad.size():
		var from := at + along * (11.0 + 3.0 * i)
		from.y = world.level.height_at(from.x, from.z) + 0.1
		world.director.put(squad[i], from)


static func _all_out(world: World, planet: String) -> void:
	if str(world.level_info().get("planet", "")) != planet:
		return
	for id: int in world.entities.list.keys():
		var e: Dictionary = world.entities.list[id]
		if e.def == LAMP:
			var at: Vector3 = e.position
			world.entities.remove(id)
			world.entities.spawn(DARK, at, {"state": {"at": world.run_time}})


# --- What the client's side shares ---------------------------------------------------------------------------------

## The World above `node`.
static func world_of(node: Node) -> World:
	while node != null and not node is World:
		node = node.get_parent()
	return node as World


## The fittings of a lamp: the housing and the lens. Its -z is where it shines.
static func head(lens: Material) -> Node3D:
	var out := Node3D.new()
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.09, 0.095, 0.12)
	metal.metallic = 0.6
	metal.roughness = 0.55
	var body := CylinderMesh.new()
	body.top_radius = 0.85
	body.bottom_radius = 0.55
	body.height = 1.1
	body.radial_segments = 10
	body.material = metal
	var shell := MeshInstance3D.new()
	shell.mesh = body
	shell.rotation.x = -PI / 2.0
	out.add_child(shell)
	var glass := SphereMesh.new()
	glass.radius = 0.68
	glass.height = 0.7
	glass.radial_segments = 14
	glass.rings = 7
	glass.material = lens
	var eye := MeshInstance3D.new()
	eye.mesh = glass
	eye.position.z = -0.5
	eye.rotation.x = -PI / 2.0
	out.add_child(eye)
	return out
