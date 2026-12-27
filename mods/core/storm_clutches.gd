extends RefCounted
## The device of the Storm Roost (planet_storm_roost.gd): five clutches of eggs in nests over the map. Breaking one
## wakes those near and is answered by a cry, nearer each time; after the fifth the mother of them comes, a mini-boss,
## and whoever brings her down takes what she guarded. A clutch is broken only by a player who means to (the interact
## key): the eggs never hatch by themselves and no stray blow breaks them.
##
## Everything is decided by the server. What a clutch looks like and says follows its `used` and `state`, so a player
## who joins late sees it right.

const Flat := preload("storm_roost_plan.gd")

const CLUTCH := "storm_clutch"
const MOTHER := "storm_mother"
const COUNT := 5
const MODELS := "res://mods/core/level/storm_roost/"

## Where a clutch may lie, metres: how far from the landing at least, from the border, from each other and from a
## piece, and the most the ground may differ under its nest.
const FROM_LANDING := 62.0
const FROM_BORDER := 16.0
const APART := 55.0
const CLEAR := 3.2
const EVEN := 0.35
const TRIES := 200

## Who wakes round a broken clutch: a number for one player and more for each further one, and how far off, metres.
const WOKEN := {"wisp": [1.0, 0.5], "spider": [3.0, 1.0]}
const WAKE_RING := Vector2(6.0, 12.0)
const WAKE_AFTER := 0.9
## The cry after the first, second, third and fourth clutch: the sound and how far from the clutch it is heard from.
const CRIES := [["storm_cry_far", 190.0], ["storm_cry_far", 130.0], ["storm_cry_near", 90.0], ["storm_cry_near", 45.0]]
const CRY_AFTER := 1.7
## Seconds from the last clutch to the mother, how high over it she appears, and what of her health each further
## player and each point of difficulty adds.
const MOTHER_AFTER := 4.0
const MOTHER_HEIGHT := 9.0
const HEALTH_PER_PLAYER := 0.75
const HEALTH_PER_DIFFICULTY := 0.5
## What every living player is thrown when she falls: the rarity weights of one item.
const REWARD := {"red": 100.0}

static var _spots := _Spots.new()


## The clutches of the level being filled, so that each new one lies in its own part of the map.
class _Spots:
	extends RefCounted
	var level := 0
	var taken: Array[Vector2] = []
	var from := 0.0


static func register(api: ModApi, planet: String) -> void:
	_sounds(api)
	api.map_object({"id": CLUTCH, "count": COUNT, "planets": [planet], "cost": 0.0, "bot": false, "mark": "altar",
		"ping": "object", "sound": "storm_egg_break", "placement": _place, "body_size": Vector3.ZERO, "reach": 3.4,
		"item_chance": 0.0, "look": _look, "update": _update, "hint": _hint, "on_use": _broken})
	_mother(api)
	api.on("enemy.killed", _fell)
	# Only a spot a clutch really took counts against the next ones: the objects may turn a spot down and ask again.
	api.on("object.spawn", func(ctx: Dictionary) -> void:
		if ctx.def_id == CLUTCH:
			_spots.taken.append(Vector2(ctx.position.x, ctx.position.z)))


static func _sounds(api: ModApi) -> void:
	api.sound({"id": "storm_egg_break", "subtitle": "CAPTION_STORM_EGG", "max_distance": 60.0, "volume_db": -3.0,
		"files": ["sounds/storm/egg_break_01.wav", "sounds/storm/egg_break_02.wav"]})
	for cry: Array in [["storm_cry_near", "sounds/storm/cry_near.wav", 260.0, -1.0],
			["storm_cry_far", "sounds/storm/cry_far.wav", 420.0, 0.0]]:
		api.sound({"id": cry[0], "subtitle": "CAPTION_STORM_CRY", "files": [cry[1]], "max_distance": cry[2],
			"volume_db": cry[3], "priority": 2, "pitch_random": 0.02, "volume_random_db": 0.0})


static func _mother(api: ModApi) -> void:
	api.enemy_attack({"id": "storm_mother_dive", "shape": "dive", "radius": 4.6, "damage": 24.0, "windup": 1.6,
		"duration": 0.6, "recover": 1.5, "cooldown": 7.0, "min_range": 5.0, "max_range": 34.0, "knock": 9.0,
		"knock_up": 4.0, "warn_sound": "boss_warning", "hit_sound": "boss_slam"})
	# Her wings beating where she hangs: whoever stands under them is thrown off the shelf.
	api.enemy_attack({"id": "storm_mother_buffet", "shape": "circle", "radius": 8.5, "damage": 14.0, "windup": 1.2,
		"recover": 0.7, "cooldown": 8.0, "max_range": 9.0, "knock": 15.0, "knock_up": 5.0, "shove": true,
		"warn_sound": "boss_warning", "hit_sound": "boss_slam"})
	api.enemy_attack({"id": "storm_mother_embers", "shape": "volley", "projectile": "fireball", "salvos": [3, 3, 5],
		"duration": 1.0, "spread": 8.0, "damage": 11.0, "windup": 1.0, "recover": 0.8, "cooldown": 6.5,
		"min_range": 7.0, "max_range": 60.0, "warn_sound": "boss_warning"})
	api.enemy({
		"id": MOTHER, "faction": "fauna", "health": 1300.0, "speed": 6.5, "damage": 11.0, "attack_range": 26.0,
		"preferred_range": 12.0, "attack_cooldown": 1.5, "projectile": "fireball", "spread": 5.0, "fly_height": 4.2,
		"radius": 2.3, "height": 5.2, "cost": 60.0, "weight": 0.0, "gold": 90.0, "control_resist": 80.0, "mass": 12.0,
		"color": Color(1.0, 0.45, 0.12), "model": "models/wisp.glb", "attack_sound": "wisp_shot",
		"death_sound": "storm_cry_near",
		# She is drawn by a body of her own, from any distance: the model above is only what is hit and measured.
		"view": _body, "view_range": 600.0,
		"boss": {"mini": true, "phases": [
			{"below": 1.0, "attacks": ["storm_mother_dive", "storm_mother_buffet"]},
			{"below": 0.55, "attacks": ["storm_mother_dive", "storm_mother_buffet", "storm_mother_embers"]},
		]},
	})


# --- Where the clutches lie (server) --------------------------------------------------------

static func _place(level: Level, rng: RandomNumberGenerator) -> Variant:
	if _spots.level != level.get_instance_id() or _spots.taken.size() >= COUNT:
		_spots.level = level.get_instance_id()
		_spots.taken = []
		_spots.from = rng.randf() * TAU
	var layout := level.layout
	var k := _spots.taken.size()
	var half := layout.map_half() - FROM_BORDER
	for attempt in TRIES:
		# Its own fifth of the way round first; any place at all once that has no room.
		var turn := _spots.from + (k + rng.randf_range(-0.4, 0.4)) * TAU / COUNT
		if attempt > TRIES / 2:
			turn = rng.randf() * TAU
		var at := Vector2.from_angle(turn) * rng.randf_range(FROM_LANDING, half * 1.2)
		at = at.clamp(Vector2(-half, -half), Vector2(half, half))
		if _fits(layout, at):
			return Vector3(at.x, layout.terrain_at(at.x, at.y), at.y)
	return null


static func _fits(layout: LevelGenerator.Layout, at: Vector2) -> bool:
	if at.length() < FROM_LANDING - 6.0 or layout.target_rect.grow(14.0).has_point(at):
		return false
	for other: Vector2 in _spots.taken:
		if at.distance_to(other) < APART:
			return false
	var middle := layout.terrain_at(at.x, at.y)
	# Up on a shelf, not down where the cloud lies.
	if middle < Flat.HEIGHTS[0] - 0.8:
		return false
	for ring: float in [1.5, 3.0]:
		for i in 8:
			var p := at + Vector2.from_angle(i * TAU / 8.0) * ring
			if absf(layout.terrain_at(p.x, p.y) - middle) > EVEN:
				return false
	for pl: Dictionary in layout.placements:
		if pl.kind != "piece":
			continue
		var reach := maxi(pl.size.x, pl.size.y) * LevelPieceDef.BLOCK * 0.5 + CLEAR
		if Vector2(pl.center.x, pl.center.z).distance_to(at) < reach:
			return false
	return true


# --- Breaking one (server) ------------------------------------------------------------------

static func _broken(world: World, _player: Player, object: Dictionary) -> void:
	var clutches: Array = world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == CLUTCH)
	var left := clutches.filter(func(o: Dictionary) -> bool: return not o.used).size()
	for other: Dictionary in clutches:
		other.state["left"] = left
		world.objects.refresh(other)
	var at: Vector3 = object.pos
	if left > 0:
		world.objects.tell(0, object, "STORM_CLUTCH_BROKEN", [left])
		world.after(WAKE_AFTER, _wake.bind(world, at))
		var cry: Array = CRIES[clampi(clutches.size() - left - 1, 0, CRIES.size() - 1)]
		var from := at + Vector3(cos(at.x), 0.0, sin(at.x)) * float(cry[1]) + Vector3(0.0, 30.0, 0.0)
		world.after(CRY_AFTER, _sound.bind(world, str(cry[0]), from))
	else:
		world.objects.tell(0, object, "STORM_CLUTCH_LAST", [])
		world.after(WAKE_AFTER, _sound.bind(world, "storm_cry_near", at + Vector3(0.0, 25.0, 0.0)))
		world.after(MOTHER_AFTER, _call_mother.bind(world, at))


static func _sound(world: World, sound: String, from: Vector3) -> void:
	world.push_event(["bosssfx", sound, from])


static func _wake(world: World, at: Vector3) -> void:
	var players := maxi(world.run_player_count(), 1)
	for kind: String in WOKEN:
		for i in roundi(float(WOKEN[kind][0]) + float(WOKEN[kind][1]) * (players - 1)):
			world.enemies.spawn(kind, _ground_near(world, at), {}, Dials.enemy_health_growth(world.difficulty))


static func _ground_near(world: World, from: Vector3) -> Vector3:
	var level := world.level
	for i in 16:
		var angle := world.rng.randf() * TAU
		var to := from + Vector3(cos(angle), 0.0, sin(angle)) * world.rng.randf_range(WAKE_RING.x, WAKE_RING.y)
		if level.distance_outside(to) <= 0.0 and absf(level.height_at(to.x, to.z) - from.y) <= 1.5:
			to.y = level.height_at(to.x, to.z)
			return to
	return from


static func _call_mother(world: World, at: Vector3) -> void:
	var health := (1.0 + HEALTH_PER_PLAYER * (maxi(world.run_player_count(), 1) - 1)) \
		* (1.0 + HEALTH_PER_DIFFICULTY * maxf(world.difficulty - 1.0, 0.0))
	var from := at + Vector3(0.0, MOTHER_HEIGHT, 0.0)
	if world.enemies.spawn(MOTHER, from, {}, health) < 0:
		return
	world.push_event(["vfx", "shockwave", from, {"radius": 11.0, "color": Color(1.0, 0.45, 0.1), "duration": 1.4}])
	_sound(world, "storm_cry_near", from)


static func _fell(ctx: Dictionary) -> void:
	if ctx.def_id != MOTHER:
		return
	var world: World = ctx.world
	var at: Vector3 = ctx.position
	at.y = world.level.height_at(at.x, at.z)
	for player: Player in world.players.values():
		if not player.alive:
			continue
		var item := world.objects.roll_item("large", REWARD, [], player)
		if item != "":
			world.pickups.launch(item, at, player)


# --- Looks and words (clients) --------------------------------------------------------------

static func _look(_def: MapObjectDef) -> Node3D:
	return (load(MODELS + "clutch/clutch.glb") as PackedScene).instantiate() as Node3D


static func _update(node: Node3D, object: Dictionary) -> void:
	if not object.used or node.has_meta("broken"):
		return
	var whole := node.get_node_or_null("Look") as Node3D
	if whole == null:
		return
	node.set_meta("broken", true)
	var left := (load(MODELS + "clutch/broken.glb") as PackedScene).instantiate() as Node3D
	left.transform = whole.transform
	whole.hide()
	node.add_child(left)


static func _hint(_world: World, _player: Player, object: Dictionary) -> String:
	return String(TranslationServer.translate("OBJECT_STORM_CLUTCH_HINT")) % int(object.get("state", {}).get("left", COUNT))


static func _body(_world: Node, _info: Dictionary) -> Node3D:
	return _Body.new()


## The mother herself, as large as she is: a body of her own (she is drawn by it, not by the model of her definition)
## with wings that beat.
class _Body:
	extends Node3D
	## Where the wings are set on the body, metres, and how many times the size they were made.
	const SHOULDER := Vector3(0.52, 2.2, -0.3)
	const SPAN := 2.9
	## How many times as large as it was made the whole of her is.
	const SIZE := 1.5
	## Beats a second, and how far up and down a wing swings, radians.
	const BEAT := 0.6
	const SWING := 0.55
	## Faster for this long after she strikes, seconds.
	const RAGE := 1.4

	var _made: Node3D
	var _wings: Array[Node3D] = []
	var _phase := 0.0
	var _rage := 0.0

	func _init() -> void:
		_made = (load("res://mods/core/level/storm_roost/mother/mother.glb") as PackedScene).instantiate() as Node3D
		_made.scale = Vector3.ONE * SIZE
		add_child(_made)
		for side: int in [-1, 1]:
			var wing := _made.find_child("wing_l" if side < 0 else "wing_r", true, false) as Node3D
			wing.position = SHOULDER * Vector3(side, 1.0, 1.0)
			wing.scale = Vector3.ONE * SPAN
			_wings.append(wing)

	func on_state(clip: String, _time: float) -> void:
		if clip == "attack":
			_rage = RAGE

	func _process(delta: float) -> void:
		_rage = maxf(_rage - delta, 0.0)
		_phase += delta * BEAT * TAU * (1.0 + _rage)
		# Down hard and up slowly.
		var beat := sin(_phase + 0.6 * sin(_phase))
		var lift := 0.15 + beat * SWING
		for k in _wings.size():
			_wings[k].rotation = Vector3(0.0, 0.0, lift * (-1.0 if k == 0 else 1.0))
		# The body rides the beat.
		_made.position.y = -beat * 0.3
