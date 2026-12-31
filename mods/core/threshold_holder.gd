extends RefCounted
## The boss of the Threshold and of the chapter, the Holder (Держащий): the last of the station's guards. Its left arm
## is wound in chains that run into the black hole, so it fights with the other, until it lets go.
## The server's part; what is seen of it is threshold_holder_fx.gd. Design: docs/bosses/threshold_holder.md.

const Site := preload("threshold_site.gd")
const Fx := preload("threshold_holder_fx.gd")

const ID := Site.BOSS
const DROP := "holder_link"
const UNBOUND := "holder_unbound"
const AMBER := Color(1.0, 0.62, 0.22)

## It holds its point: no further from it than this, metres, or the chain would be somewhere else.
const LEASH := 14.0
## Its stumps of stone, the cover from the pull: where they stand from its point, x and south, outside the leash.
const STUMPS: Array[Vector2] = [Vector2(-22.0, 13.0), Vector2(-11.0, 25.0), Vector2(11.0, 25.0), Vector2(22.0, 13.0),
	Vector2(-28.0, -6.0), Vector2(28.0, -6.0)]
const STUMP_SIZE := Vector3(4.0, 4.6, 3.0)
const STUMP_KEY := "holder_stump"
## Its fight reaches this far round its point, metres: the deck, and the gate before it. The pull and the haul take
## nobody who is further.
const REACH := 66.0
## Where who went over the edge in the pull is put instead of back at the edge, from its point: inboard, so far that
## what is left of the pull cannot take them over again. The first that no stone stands on.
const SAFE: Array[Vector2] = [Vector2(9.0, 22.0), Vector2(-9.0, 22.0), Vector2(17.0, 14.0), Vector2(-17.0, 14.0),
	Vector2(0.0, 30.0)]
## The key of the solid that keeps what is left of it, for who joins after it fell.
const REMNANT_KEY := "holder_remnant"
const HERE_KEY := "holder_here"

## The chain lash: how fast its wave runs, how much of the lane it takes at once, how high a jump clears it.
const LASH_SPEED := 34.0
const LASH_THICK := 2.6
const LASH_CLEARS := 1.2
## The haul: how it flings whoever has their feet on the deck, north (the hole's side) and up.
const HAUL := Vector3(0.0, 3.5, -17.0)
const HAUL_GROUNDED := 0.6

## Not before this many seconds of its fight does it let go.
const FIRST_LET_GO := 16.0
## How long the pull lasts, the steps it grows in (each its own cast, so that clients can foresee it), and the share of
## its health that makes it catch the chain.
const PULL_SECONDS := 9.0
const PULL_STEP := 3.0
const FORCE_SHARE := 0.04
## When in the pull a block of the station flies by, seconds.
const BLOCKS: Array[float] = [1.4, 4.0, 6.4]
## How far north the pull leads: far beyond the edge, so that it is one direction wherever one stands.
const NORTH := 600.0
## A body flying this far above the deck is drawn this many times as hard.
const ALOFT := [4.0, 1.5]

## The darkness: how long it stands, how far it draws and how hard.
const WELL_SECONDS := 8.0
const WELL_REACH := 14.0
const WELL_PULL := 2.6
const MOST_WELLS := 2
## How hard it bends a shot that passes, m/s².
const WELL_BENDS := 70.0

## The planet's file only calls `register`: this keeps the object its callables point at.
static var _made: RefCounted

var api: ModApi
## Server: what the cast about to be made is to be told (the aim of a shape takes it).
var _tell: Dictionary = {}
## Server: "projectile.fly" is listened to only while a darkness stands: a handler slows every shot of the game.
var _bending := false
var _wells: Array = []
## The client's side of them: node of the point's telegraph -> where it stands.
var _seen: Dictionary = {}


static func register(p_api: ModApi) -> void:
	_made = new(p_api)
	_made._register()


func _init(p_api: ModApi) -> void:
	api = p_api


func _register() -> void:
	_sounds()
	_shapes()
	_attacks()
	_items()
	api.effect({"id": UNBOUND, "color": AMBER, "tint": 0.0, "duration": 1.0, "buff": true,
		"stats": {"damage_pct": 15.0}})
	_holder()
	api.on("enemy.spawned", _marked)
	api.on("boss.spawned", _spawned)
	api.on("boss.choose", _choose)
	api.on("enemy.strike", _striking)
	api.on("enemy.killed", _on_death)
	api.on("run.tick", _on_tick)
	api.on("damage.after", _on_hit)
	api.on("player.swallowed", _swallowed)
	api.on("boss.activate", _rise)
	api.on("level.choose", _coming)
	api.on("solid.draw", Fx.draw_solid.bind(api.mod.dir))


## Sounds the game already has, under names and captions of their own.
func _sounds() -> void:
	var files := func(path: String, count: int) -> Array:
		var out: Array = []
		for i in count:
			out.append("sounds/%s_%02d.wav" % [path, i + 1])
		return out
	api.sound({"id": "holder_call", "subtitle": "CAPTION_HOLDER_CALL", "files": files.call("boss/treant_rumble", 2),
		"volume_db": 3.0, "pitch_random": 0.02, "max_voices": 1, "priority": 1, "max_distance": 400.0})
	api.sound({"id": "holder_roar", "subtitle": "CAPTION_HOLDER_ROAR", "files": files.call("boss/boss_roar", 3),
		"volume_db": 1.0, "pitch_random": 0.02, "priority": 1, "max_distance": 300.0})
	api.sound({"id": "holder_chain", "subtitle": "CAPTION_HOLDER_CHAIN",
		"files": files.call("guardian/guardian_bell", 3), "volume_db": -3.0, "pitch_random": 0.05,
		"max_voices": 3, "min_interval": 0.2, "priority": 1, "max_distance": 200.0})
	api.sound({"id": "holder_stone", "subtitle": "CAPTION_HOLDER_STONE",
		"files": files.call("enemies/boulder_impact", 4), "volume_db": 2.0, "pitch_random": 0.08,
		"max_voices": 4, "min_interval": 0.07, "priority": 1, "max_distance": 140.0})
	api.sound({"id": "holder_dark", "subtitle": "CAPTION_HOLDER_DARK", "files": files.call("boss/treant_creak", 3),
		"volume_db": 4.0, "pitch_random": 0.03, "max_voices": 2, "min_interval": 0.4, "priority": 1,
		"max_distance": 200.0})


func _shapes() -> void:
	# What it does with its own body: nothing to stand out of.
	api.attack_shape({"id": "holder_none", "outline": _nothing, "aim": _aim_told})
	# The darkness is pressed where a hero stands: the shape only takes their place for its point.
	api.attack_shape({"id": "holder_press", "outline": _nothing})
	api.attack_shape({"id": "holder_lash", "outline": _lane, "hold": _lash_on, "drape": true, "draw": Fx.lash_marks})
	api.attack_shape({"id": "holder_haul", "outline": _nothing, "strike": _haul})
	# The current of the pull: no mark on the ground, the whole deck is it.
	api.attack_shape({"id": "holder_pull", "outline": _nothing, "aim": _aim_pull})
	api.attack_shape({"id": "holder_block", "outline": _block_lane, "aim": _aim_block, "drape": true})


func _attacks() -> void:
	# Its trail and its amber heat are what read at 25 m: a dark stone coming at the eye in the station's light is a dot.
	api.vfx({"id": "holder_shard_trail", "play": Fx.shard_trail})
	api.projectile({"id": "holder_shard", "speed": 30.0, "gravity": 4.0, "radius": 1.0, "life": 6.0,
		"splash_radius": 2.4, "color": Color(0.54, 0.38, 0.25), "shape": "rock", "glow": 0.3,
		"trail_vfx": "holder_shard_trail", "hit_sound": "holder_stone", "mark": "crater"})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "boss_warning", "hit_sound": "boss_slam", "mark": "crater", "shove": true})
		api.enemy_attack(d)
	var own := func(d: Dictionary) -> void:
		d.merge({"shape": "holder_none", "damage": 0.0, "cooldown": 1.0, "max_range": 300.0, "warn_sound": "",
			"hit_sound": "", "mark": "", "shove": false, "air": true})
		api.enemy_attack(d)
	# It has stood here all along: it turns its head, and then the rest of it.
	attack.call({"id": "holder_arrival", "anim": "arrival", "shape": "circle", "radius": 9.0, "damage": 20.0,
		"windup": 4.2, "recover": 1.4, "knock": 12.0, "knock_up": 8.0, "warn_sound": "holder_call",
		"warn_view": Fx.waking, "strike_view": Fx.arrived})
	# Pressure. The free hand sweeps low across all that is before it.
	attack.call({"id": "holder_sweep", "anim": "sweep", "shape": "cone", "reach": 11.0, "angle": 75.0,
		"height": 1.3, "damage": 20.0, "windup": 1.3, "recover": 0.8, "cooldown": 5.0, "max_range": 17.0,
		"knock": 14.0, "knock_up": 6.0, "moves": 0.5, "strike_view": Fx.swept})
	# And comes down flat.
	attack.call({"id": "holder_palm", "anim": "palm", "shape": "circle", "at": "target", "radius": 4.5,
		"damage": 24.0, "windup": 1.5, "recover": 1.0, "cooldown": 8.0, "max_range": 19.0, "knock": 11.0,
		"knock_up": 8.0, "moves": 0.3, "strike_view": Fx.palmed})
	# A slack loop jerked: a wave runs along the deck.
	attack.call({"id": "holder_lash", "anim": "lash", "shape": "holder_lash", "length": 30.0, "width": 4.5,
		"damage": 20.0, "windup": 1.6, "duration": 1.6, "recover": 0.8, "cooldown": 10.0, "min_range": 6.0,
		"max_range": 46.0, "knock": 8.0, "knock_up": 9.0, "hit_sound": "holder_chain", "mark": "", "shove": false,
		"warn_view": Fx.lashing, "strike_view": Fx.lashed})
	# Distance and air. The stones that circle its face, one after another.
	attack.call({"id": "holder_stones", "anim": "stones", "shape": "volley", "projectile": "holder_shard",
		"salvos": [1, 1, 1, 1, 1], "duration": 2.0, "muzzle": Vector3(0.0, 12.0, -3.0), "damage": 8.0,
		"windup": 1.4, "recover": 0.8, "cooldown": 11.0, "min_range": 9.0, "max_range": 90.0, "knock": 8.0,
		"knock_up": 4.0, "moves": 0.4, "air": true, "lead": 0.8, "hit_sound": "holder_chain", "mark": "",
		"shove": false, "warn_view": Fx.gathering})
	# Ground. It presses a point of darkness into the deck.
	own.call({"id": "holder_press", "anim": "press", "shape": "holder_press", "at": "target", "windup": 1.4,
		"recover": 0.6, "cooldown": 14.0, "min_range": 4.0, "max_range": 60.0, "air": true,
		"warn_sound": "holder_dark", "warn_view": Fx.pressing})
	api.enemy_attack({"id": "holder_well", "shape": "circle", "radius": 5.5, "damage": 26.0, "windup": WELL_SECONDS,
		"current": WELL_PULL, "current_radius": WELL_REACH, "knock_up": 8.0, "air": true, "grows": false,
		"hit_sound": "holder_stone", "mark": "crater", "warn_view": _well_seen, "strike_view": Fx.well_falls})
	# Closing the distance: the whole deck jolts towards the edge.
	own.call({"id": "holder_haul", "anim": "haul", "shape": "holder_haul", "windup": 1.8, "recover": 1.0,
		"cooldown": 18.0, "warn_sound": "holder_chain", "hit_sound": "holder_chain", "warn_view": Fx.hauling,
		"strike_view": Fx.hauled, "air": false})
	# The signature: it lets go.
	own.call({"id": "holder_letgo", "anim": "letgo", "windup": 2.0, "recover": 0.4, "cooldown": 36.0,
		"air": true, "warn_sound": "holder_roar", "warn_view": Fx.letting_go})
	for i in 3:
		api.enemy_attack({"id": "holder_pull_%d" % (i + 1), "shape": "holder_pull", "damage": 0.0, "windup": PULL_STEP,
			"current": [2.0, 3.5, 5.0][i], "current_radius": NORTH + REACH, "air": true, "grows": false,
			"warn_view": Fx.pulling})
	api.enemy_attack({"id": "holder_block", "shape": "holder_block", "length": 44.0, "width": 4.5, "height": 1.7,
		"damage": 18.0, "windup": 1.6, "knock": 9.0, "knock_up": 6.0, "grows": false, "warn_sound": "holder_stone",
		"hit_sound": "", "mark": "", "warn_view": Fx.block, "strike_view": Fx.blocked})
	# Made to catch the chain: its open moment.
	own.call({"id": "holder_catch", "anim": "caught", "windup": 0.6, "recover": 3.0, "warn_sound": "holder_roar",
		"warn_view": Fx.caught})
	# It hauls the chain home itself.
	attack.call({"id": "holder_haulback", "anim": "haulback", "shape": "wave", "reach": 0.0, "radius": 4.0,
		"damage": 24.0, "length": 24.0, "width": 1.8, "height": 1.0, "duration": 2.0, "windup": 1.7,
		"recover": 1.5, "max_range": 300.0, "knock": 14.0, "knock_up": 9.0, "air": true, "warn_sound": "holder_chain",
		"warn_view": Fx.hauling_back, "strike_view": Fx.hauled_back})


func _items() -> void:
	for d: Dictionary in [
			{"id": "holder_hands", "enemy_attacks": ["holder_sweep", "holder_palm", "holder_lash", "holder_stones"]},
			{"id": "holder_dark_hand", "enemy_attacks": ["holder_press", "holder_haul"]},
			{"id": "holder_unbinding", "enemy_attacks": ["holder_letgo"]}]:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	# What it leaves behind. "power" by the ruler (docs/balance-units.md): 4 base cards of armor and a stun.
	api.item({"id": DROP, "rarity": "yellow", "power": 7.0, "enemy_allowed": false, "chest_allowed": false,
		"stats": {"armor": 16.0}, "hit_effects": {"stun": 1},
		"values": {"chance": [8.0, 4.0, "%"], "time": [1.0, 0.3, "UNIT_SECONDS"]}})


func _holder() -> void:
	api.enemy({
		"id": ID,
		"health": 5200.0,
		"speed": 2.2,
		"behavior": _walk,
		"attack_range": 8.0,
		"radius": 3.4,
		"height": 13.0,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 240.0,
		"mass": 100.0,
		"control_resist": 85.0,
		"color": Color(0.3, 0.31, 0.34),
		# tools/blender/threshold_holder.py, made as tall as `height`.
		"model": "models/threshold_holder.glb",
		"tracks": "treant_track",
		"death_sound": "boss_death",
		"death_view": Fx.dies,
		"charge": {"rest": [1.0], "peak": 2.4},
		"boss": {
			# The Threshold's and nobody else's.
			"planets": [Site.ID],
			"phases": [{"below": 1.0, "items": {"holder_hands": 1, "holder_dark_hand": 1, "holder_unbinding": 1}}],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind and the thinking head).
			"chains": {
				"holder_press": ["holder_lash", "holder_stones"],
				"holder_haul": ["holder_sweep", "holder_palm"],
				"holder_lash": ["holder_palm"],
				"holder_stones": ["holder_press"],
				"holder_palm": ["holder_sweep"],
			},
			# No stance: the chain's leash walks it (_walk), and no head of its own does.
			"nature": {
				"against": {
					# She flies: what reaches up.
					"ruda": {"holder_stones": 1.4, "holder_lash": 1.1},
					# Keeps far off and stands to shoot: move her.
					"hex": {"holder_haul": 1.35, "holder_press": 1.3},
					# They come to its feet: what is under its hand.
					"navij": {"holder_sweep": 1.25, "holder_palm": 1.25},
					"toll": {"holder_sweep": 1.25, "holder_palm": 1.25},
				},
			},
			"arrival": "holder_arrival",
			"call": "holder_call",
			"roar": "holder_roar",
			"line_key": "ENEMY_THRESHOLD_HOLDER_LINE",
			# Waits standing over its point, its back to the party (BossView).
			"sleeps": {"planet": Site.ID, "clip": "wait", "wake": "wake", "every": 14.0},
			"director_rate": 0.2,
			# A track of its own may replace this one.
			"music": "holder",
			"drops": {DROP: 1},
			"finale": "evacuation",
			"evacuation": {"at": "landing", "leaves": true, "time": 75.0, "charge": 8.0, "end": "swallowed",
				"hold_radius": 6.0},
		},
	})


## It walks up to its target but never far from its point: every blow of its is one of the attacks above.
static func _walk(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var at: Vector3 = e.pos[turn.enemy]
	var home: Vector3 = e.memories[turn.enemy].get("holder_home", at)
	turn.facing = turn.to_target()
	var back := Vector3(home.x - at.x, 0.0, home.z - at.z)
	if back.length() > LEASH:
		turn.direction = back.normalized()
	elif turn.distance > e.attack_range_of(turn.enemy):
		var way := turn.way()
		if (at + way * 2.0 - home).length() <= LEASH:
			turn.direction = way
	return true


# --- The fight ----------------------------------------------------------------

## A Holder is on the map: its point is where the chain holds it, and the stumps rise round it.
func _spawned(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var home: Vector3 = world.enemies.pos[ctx.enemy]
	var memory := world.enemies.memories[ctx.enemy]
	memory.holder_home = home
	memory.holder_since = world.run_time
	_raise_stumps(world, home)


## Where the level has no cover of its own (any planet but the Threshold, by the console or a test), it raises some.
func _raise_stumps(world: World, home: Vector3) -> void:
	if world.solids == null or not stumps(world).is_empty() or not Fx.land_stumps(world.level).is_empty():
		return
	for i in STUMPS.size():
		var at := home + Vector3(STUMPS[i].x, 0.0, STUMPS[i].y)
		var ground := world.level.height_at(at.x, at.z)
		# None over the void or up a cliff.
		if absf(ground - home.y) > 1.5:
			continue
		at.y = ground + STUMP_SIZE.y * 0.5 - 0.3
		world.solids.add({"center": at, "size": STUMP_SIZE, "yaw": atan2(STUMPS[i].x, STUMPS[i].y) * 0.4,
			"color": Color(0.3, 0.3, 0.33), "walkable": true, "data": {STUMP_KEY: true, "n": i}})


static func stumps(world: World) -> Array:
	if world.solids == null:
		return []
	return world.solids.list.values().filter(func(s: Dictionary) -> bool: return (s.data as Dictionary).has(STUMP_KEY))


## The boxes that shelter from the pull.
static func lee_boxes(world: World) -> Array:
	return Fx.land_stumps(world.level) + stumps(world).map(
		func(s: Dictionary) -> Array: return [s.center, s.size, float(s.yaw)])


## Whether a body with its feet at `feet` stands in the lee of a stone: the hole does not see it.
static func in_lee(lee: Array, feet: Vector3) -> bool:
	return EnemyAttacks.beam_reach(lee, feet, Vector2(0.0, -1.0), EnemyAttacks.LEE_REACH, feet.y + 1.0) \
		< EnemyAttacks.LEE_REACH


func _rise(ctx: Dictionary) -> void:
	if ctx.def_id != ID or ctx.cancel or not is_instance_valid(ctx.world):
		return
	var world: World = ctx.world
	if world.solids == null:
		return
	for s: Dictionary in world.solids.list.values():
		if (s.data as Dictionary).has("sleeper") and str(s.data.sleeper) == ID:
			world.solids.remove(s.id)


## It stands on the station from the moment the level is there, before anybody has joined: the first to join is told of it
## with the rest of the level.
func _coming(ctx: Dictionary) -> void:
	var world: Variant = ctx.get("world")
	# Only a server that has nobody yet: later levels are cleared and built after this, and every tick keeps it up.
	if world is World and (world as World).is_server and (world as World).players.is_empty():
		_keep_sleeper.call_deferred(world)


## While nobody has woken it, it stands on the Threshold: a solid says so to the clients, who draw it (BossView).
func _keep_sleeper(world: World) -> void:
	if world.solids == null or world.boss_fight == null:
		return
	var there: Array = world.solids.list.values().filter(
		func(s: Dictionary) -> bool: return str((s.data as Dictionary).get("sleeper", "")) == ID)
	var waits: bool = str(world.level_info().get("planet", "")) == Site.ID and world.boss_fight.stage == "idle" \
		and not world.run_over and GameModeDef.now().boss and world.boss_fight.has_point() \
		and not world.boss_fight.test
	if waits and there.is_empty():
		var at := world.boss_fight.point()
		var yaw := BossFight.lair_yaw(at)
		# A step to the north of its point, so that the point itself stays free.
		var stands := at + Vector3(0.0, 0.0, -Fx.STANDS_OFF)
		world.solids.add({"center": stands + Vector3(0.0, 7.0, 0.0), "size": Vector3(8.0, 14.0, 5.0), "yaw": yaw,
			"data": {"sleeper": ID, "at": at}})
	elif not waits:
		for s: Dictionary in there:
			world.solids.remove(s.id)


# --- What it chooses ----------------------------------------------------------

func _choose(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	var scores: Dictionary = ctx.scores
	var memory := world.enemies.memories[slot]
	if not memory.has("holder_since"):
		memory.holder_since = world.run_time
		memory.holder_home = world.enemies.pos[slot]
	if memory.has("holder_pull"):
		# Its hands are busy with what it can do free: no jerking of chains it does not hold.
		scores.erase("holder_letgo")
		scores.erase("holder_haul")
		scores.erase("holder_press")
		scores.erase("holder_lash")
	elif scores.has("holder_letgo"):
		if world.run_time - float(memory.holder_since) < FIRST_LET_GO:
			scores.erase("holder_letgo")
		else:
			scores["holder_letgo"] = float(scores["holder_letgo"]) + 8.0  # the fight turns on it
	if scores.has("holder_press") and wells(world).size() >= MOST_WELLS:
		scores.erase("holder_press")
	var at: Vector3 = world.enemies.pos[slot]
	for id: String in scores.keys():
		var p: Player = world.players.get(int(ctx.targets.get(id, 0)))
		if p == null:
			continue
		var out := Vector2(p.position.x - at.x, p.position.z - at.z).length()
		var high := p.position.y - world.level.height_at(p.position.x, p.position.z) > 3.0
		var more := 0.0
		if high:
			if id == "holder_stones":
				more = 0.8
		elif out < world.enemies.radius_of(slot) + 6.0:
			if id in ["holder_sweep", "holder_palm"]:
				more = 0.6
		elif out > 24.0:
			if id in ["holder_lash", "holder_stones", "holder_haul"]:
				more = 0.4
		scores[id] = float(scores[id]) + more


func _striking(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var slot: int = ctx.enemy
	if ctx.attack == "holder_lash":
		# The blow is not the whole lane at once: the wave carries it (_lash_on).
		(ctx.telegraph.values as Dictionary)["spent"] = true
		ctx.telegraph.values.front = 3.0
	if slot < 0 or world.enemies.alive[slot] == 0:
		return
	if ctx.attack == "holder_press":
		_cast_for(world, "holder_well", slot, ctx.telegraph.points[0])
	elif ctx.attack == "holder_letgo":
		_let_go(world, slot)


func _on_tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if not world.is_server:
		return
	_keep_sleeper(world)
	_keep_wells(world, ctx.delta)
	var e := world.enemies
	for slot in e.size:
		if e.alive[slot] == 1 and e.defs[e.etype[slot]].id == ID and e.memories[slot].has("holder_pull"):
			_keep_pull(world, slot, ctx.delta)


# --- Let go -------------------------------------------------------------------

func _let_go(world: World, slot: int) -> void:
	var e := world.enemies
	var memory := e.memories[slot]
	_raise_stumps(world, memory.get("holder_home", e.pos[slot]))
	memory.holder_pull = {"gone": 0.0, "hp": e.hp[slot], "step": 0, "blocks": 0}
	memory.holder_over = world.run_time + 4.0
	_pull_step(world, slot, 0)


func _pull_step(world: World, slot: int, step: int) -> void:
	var at: Vector3 = world.enemies.pos[slot]
	_tell = {"from": at, "home": world.enemies.memories[slot].get("holder_home", at)}
	_cast_for(world, "holder_pull_%d" % (step + 1), slot, at)
	_tell = {}


## A cast in nobody's name that is one Holder's all the same: that Holder ends it (_call_off).
static func _cast_for(world: World, id: String, slot: int, from: Vector3) -> void:
	if world.enemy_attacks.cast(Content.enemy_attacks[id], -1, from):
		(world.enemy_attacks.casts[-1].telegraph.values as Dictionary)["holder"] = slot


## The cast of the step `step` of this Holder's pull, if it is under way, else {}.
static func _step_cast(world: World, slot: int, step: int) -> Dictionary:
	var id := "holder_pull_%d" % (step + 1)
	for c: Dictionary in world.enemy_attacks.casts:
		if c.def.id == id and c.telegraph.values.get("holder", -1) == slot:
			return c
	return {}


func _keep_pull(world: World, slot: int, dt: float) -> void:
	var e := world.enemies
	var memory := e.memories[slot]
	var pull: Dictionary = memory.holder_pull
	# One clock, its steps' own: what slows or speeds the blows does so to the whole of the pull.
	var live := _step_cast(world, slot, int(pull.step))
	var into := PULL_STEP - maxf(float(live.time), 0.0) if not live.is_empty() else PULL_STEP
	pull.gone = float(pull.step) * PULL_STEP + into
	# A fall off the edge takes a moment: the last of them arrive after the pull has stopped.
	memory.holder_over = world.run_time + 4.0
	var me := {"kind": "enemy", "id": slot}
	Effects.apply(world, me, me, UNBOUND, 0.3)
	if float(pull.hp) - e.hp[slot] >= e.max_hp[slot] * FORCE_SHARE:
		# It hurts enough to take hold again.
		memory.erase("holder_pull")
		_call_off(world, slot, false)
		world.enemy_attacks.end_casts_of(slot)
		world.enemy_attacks.cast(Content.enemy_attacks["holder_catch"], slot, e.pos[slot])
		return
	if float(pull.gone) >= PULL_SECONDS:
		memory.erase("holder_pull")
		_call_off(world, slot, false)
		world.enemy_attacks.end_casts_of(slot)
		world.enemy_attacks.cast(Content.enemy_attacks["holder_haulback"], slot, e.pos[slot])
		return
	var step := int(float(pull.gone) / PULL_STEP)
	if step > int(pull.step):
		pull.step = step
		_pull_step(world, slot, step)
	if int(pull.blocks) < BLOCKS.size() and float(pull.gone) >= BLOCKS[int(pull.blocks)]:
		pull.blocks += 1
		var home: Vector3 = memory.get("holder_home", e.pos[slot])
		var targets := world.alive_player_targets().filter(func(t: Array) -> bool: return _near(home, t[1]))
		if not targets.is_empty():
			_tell = {"at": targets[world.rng.randi() % targets.size()][1], "home": home}
			_cast_for(world, "holder_block", slot, e.pos[slot])
			_tell = {}
	_drag_enemies(world, slot, dt, 2.0 + 1.5 * step)


## Whether `at` is where the pull of a Holder at `home` reaches: its own deck and the way to it.
static func _near(home: Vector3, at: Vector3) -> bool:
	return Vector2(at.x - home.x, at.z - home.z).length() <= REACH


## The pull takes the small creatures on the deck too.
func _drag_enemies(world: World, slot: int, dt: float, speed: float) -> void:
	var e := world.enemies
	var lee := lee_boxes(world)
	var home: Vector3 = e.memories[slot].get("holder_home", e.pos[slot])
	for i in e.size:
		if e.alive[i] == 1 and e.appearing[i] <= 0.0 and e.defs[e.etype[i]].boss.is_empty():
			var feet: Vector3 = e.pos[i]
			if _near(home, feet) and not in_lee(lee, feet):
				e.pos[i] = world.level.clamp_inside(feet + Vector3(0.0, 0.0, -speed * 0.6 * dt))


## Everything the Holder in `slot` has cast in nobody's name stops: its pull and blocks, and with `all` its darkness.
static func _call_off(world: World, slot: int, all: bool) -> void:
	for c: Dictionary in world.enemy_attacks.casts.duplicate():
		var id: String = c.def.id
		if c.telegraph.values.get("holder", -1) == slot \
				and (id.begins_with("holder_pull") or id == "holder_block" or (all and id == "holder_well")):
			world.enemy_attacks.end_casts_of(c.slot, c.telegraph.id)


func _on_death(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	_call_off(world, ctx.enemy, true)
	if world.solids != null:
		# What is left of it, for who comes later: a mark in the solids, under the deck.
		var at: Vector3 = ctx.position
		at.y = world.level.height_at(at.x, at.z)  # its feet: the hook tells the middle of it
		var size := world.enemies.scale_of(ctx.enemy)
		var stays := Fx.rest_spot(world.boss_fight.point(), at, Fx.land_stumps(world.level),
			size / Content.enemies[ID].size_scale())
		# Who has the mark of the living one saw it: they are shown it die. Who comes later has this alone.
		var mark := int(world.enemies.memories[ctx.enemy].get("holder_mark", -1))
		world.solids.remove(mark)
		_mark(world, at, {REMNANT_KEY: true, "mark": mark, "from": at, "yaw": world.enemies.yaw[ctx.enemy],
			"stays": stays, "size": size})


## A word to the clients that stays for who joins later: a solid nobody meets, under the deck. Returns its id.
static func _mark(world: World, at: Vector3, data: Dictionary) -> int:
	return world.solids.add({"center": at + Vector3(0.0, -30.0, 0.0), "size": Vector3(0.2, 0.2, 0.2), "yaw": 0.0,
		"walkable": false, "players": false, "data": data})


## While it lives it has a mark: its chain is hung by it, for who comes in the middle of the fight too.
func _marked(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if world.is_server and world.solids != null and world.enemies.defs[world.enemies.etype[ctx.enemy]].id == ID:
		world.enemies.memories[ctx.enemy]["holder_mark"] = _mark(world, world.enemies.pos[ctx.enemy], {HERE_KEY: true})


# --- The darkness -------------------------------------------------------------

## The points of darkness that stand: [telegraph, ...].
static func wells(world: World) -> Array:
	var out: Array = []
	for c: Dictionary in world.enemy_attacks.casts:
		if c.def.id == "holder_well":
			out.append(c.telegraph)
	return out


## It draws the small creatures in with the rest, and bends what is shot past it.
func _keep_wells(world: World, dt: float) -> void:
	_wells = wells(world).map(func(t: Dictionary) -> Vector3: return t.points[0])
	if _wells.is_empty() == _bending:
		_bending = not _wells.is_empty()
		if _bending:
			api.on("projectile.fly", _bend)
		else:
			api.off("projectile.fly", _bend)
	if _wells.is_empty():
		return
	var e := world.enemies
	for i in e.size:
		if e.alive[i] == 0 or e.appearing[i] > 0.0 or not e.defs[e.etype[i]].boss.is_empty():
			continue
		for point: Vector3 in _wells:
			var to := Vector3(point.x - e.pos[i].x, 0.0, point.z - e.pos[i].z)
			var far := to.length()
			if far > 1.0 and far < WELL_REACH:
				e.pos[i] += to / far * WELL_PULL * dt


func _bend(ctx: Dictionary) -> void:
	ctx.velocity = bent(_wells, ctx.position, ctx.velocity, ctx.dt)


## A client sees a point of darkness: the shots it draws must curve into it as the server's do. Only while one stands:
## a handler of "projectile.draw" takes every shot off the graphics card.
func _well_seen(world: World, data: Dictionary, node: Node3D) -> void:
	Fx.well(world, data, node)
	if _seen.is_empty():
		api.on("projectile.draw", _bend_seen)
	_seen[node] = data.points[0]
	node.tree_exiting.connect(func() -> void:
		_seen.erase(node)
		if _seen.is_empty():
			api.off("projectile.draw", _bend_seen), CONNECT_ONE_SHOT)


func _bend_seen(ctx: Dictionary) -> void:
	ctx.velocity = bent(_seen.values(), ctx.position, ctx.velocity, ctx.dt)


## A shot's velocity, turned towards the darkness it passes; as fast as it was.
static func bent(points: Array, at: Vector3, velocity: Vector3, dt: float) -> Vector3:
	var out := velocity
	for point: Vector3 in points:
		var to := point + Vector3(0.0, 1.5, 0.0) - at
		var far := to.length()
		if far < WELL_REACH and far > 0.5:
			out += to / far * WELL_BENDS * (1.0 - far / WELL_REACH) * dt
	var speed := velocity.length()
	return out.normalized() * speed if out.length() > 0.01 else velocity


# --- Shapes -------------------------------------------------------------------

## What was to be told to this cast.
func _aim_told(_world: World, t: Dictionary) -> void:
	(t.values as Dictionary).merge(_tell, true)
	_tell = {}


## One direction for all: north, far beyond the edge; and the stones that shelter from it.
func _aim_pull(world: World, t: Dictionary) -> void:
	var from: Vector3 = _tell.get("from", t.points[0])
	t.within = [_tell.get("home", from), REACH]
	# Two Holders do not pull twice as hard.
	t.current_kind = "holder_pull"
	_tell = {}
	t.points = [Vector3(from.x, from.y, from.z - NORTH)]
	t.yaw = 0.0
	t.lee = lee_boxes(world)
	t.aloft = ALOFT


## A lane from south to north through where a hero stands.
func _aim_block(world: World, t: Dictionary) -> void:
	var at: Vector3 = _tell.get("at", t.points[0])
	var home: Vector3 = _tell.get("home", at)
	_tell = {}
	# It flies at the height of the deck under whom it is aimed at, though its lane may begin over the void.
	var ground := world.level.height_at(at.x, at.z)
	if ground < home.y - 20.0:
		ground = home.y
	at += Vector3(world.rng.randf_range(-1.5, 1.5), 0.0, 22.0)
	at.y = ground
	t.points = [at]
	t.yaw = 0.0


static func _nothing(_telegraph: Dictionary) -> Array:
	return []


static func _lane(t: Dictionary) -> Array:
	if (t.values as Dictionary).get("spent", false):
		return []
	var half := float(t.width) * 0.5
	var length := float(t.length)
	return [PackedVector2Array([Vector2(-half, 3.0), Vector2(half, 3.0), Vector2(half, length), Vector2(-half, length)])]


static func _block_lane(t: Dictionary) -> Array:
	var half := float(t.width) * 0.5
	var length := float(t.length)
	return [PackedVector2Array([Vector2(-half, 0.0), Vector2(half, 0.0), Vector2(half, length), Vector2(-half, length)])]


## The wave of the lash runs out along its lane: each body once, if its feet are low as it passes.
func _lash_on(world: World, t: Dictionary, enemy: int, dt: float) -> bool:
	var def: EnemyAttackDef = Content.enemy_attacks[t.attack]
	var was := float(t.values.get("front", 3.0))
	var front := was + LASH_SPEED * dt
	t.values.front = front
	var hit: Array = t.values.get("hit", [])
	var from: Vector3 = t.points[0]
	var ahead := Vector2(-sin(t.yaw), -cos(t.yaw))
	var side := Vector2(-ahead.y, ahead.x)
	var sides := world.enemies.sides
	for target: Array in sides.victims(enemy, world.alive_player_targets()):
		if hit.has(target[0]):
			continue
		var feet: Vector3 = target[1]
		var d := Vector2(feet.x - from.x, feet.z - from.z)
		var along := d.dot(ahead)
		var wide: float = sides.width_of(target[0])
		if along < was - LASH_THICK * 0.5 - wide or along > front + LASH_THICK * 0.5 + wide \
				or absf(d.dot(side)) > float(t.width) * 0.5 + wide:
			continue
		if feet.y - world.level.ground_along(from, feet.x, feet.z) > LASH_CLEARS:
			continue
		hit.append(target[0])
		_wound(world, enemy, target[0], def, Vector3(ahead.x, 0.0, ahead.y))
	t.values.hit = hit
	return front < float(t.length)


## A blow of its own on one body, flung along `way`.
static func _wound(world: World, slot: int, peer: int, def: EnemyAttackDef, way: Vector3) -> void:
	var attacker := {"kind": "enemy", "id": slot} if slot >= 0 and world.enemies.alive[slot] == 1 \
		else {"kind": "none", "id": 0}
	var body := world.enemies.sides.body(peer)
	var push := way * def.knock + Vector3(0.0, def.knock_up, 0.0)
	var res := Combat.deal(world, attacker, body, def.damage, def.damage_type, 1.0,
		{"enemy_attack": def.id, "knock": push})
	var p: Player = world.players.get(peer)
	if p and not res.is_empty() and not res.cancel and not res.evaded and not res.killed:
		p.knock(res.tags.get("knock", Vector3.ZERO))


## The whole deck jolts: all who stand on it slide north, and so do the small creatures.
func _haul(world: World, _t: Dictionary, enemy: int) -> void:
	var home: Vector3 = world.enemies.memories[enemy].get("holder_home", world.enemies.pos[enemy])
	for target: Array in world.alive_player_targets():
		var p: Player = world.players.get(target[0])
		if p == null or Vector2(p.position.x - home.x, p.position.z - home.z).length() > REACH:
			continue
		if p.position.y - world.level.height_at(p.position.x, p.position.z) <= HAUL_GROUNDED:
			p.knock(HAUL)
	var e := world.enemies
	for i in e.size:
		if e.alive[i] == 1 and e.appearing[i] <= 0.0 and e.defs[e.etype[i]].boss.is_empty() \
				and e.defs[e.etype[i]].fly_height <= 0.0:
			e.toss(i, HAUL * 0.6)


# --- The edge -----------------------------------------------------------------

## Who goes over while the pull is on would be set back at the edge and drawn over it again, and again: they are set
## inboard of the Holder, so that doing nothing costs the fall once.
func _swallowed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var e := world.enemies
	for slot in e.size:
		if e.alive[slot] != 1 or e.defs[e.etype[slot]].id != ID \
				or world.run_time > float(e.memories[slot].get("holder_over", -1.0)):
			continue
		var home: Vector3 = e.memories[slot].get("holder_home", e.pos[slot])
		var fell: Vector3 = ctx.position
		if Vector2(fell.x - home.x, fell.z - home.z).length() > REACH + 20.0:
			continue
		var at := clear_of(lee_boxes(world), SAFE.map(
			func(off: Vector2) -> Vector3: return home + Vector3(off.x, 0.0, off.y)))
		at.y = world.level.height_at(at.x, at.z)
		ctx.to = at
		return


## The first of `spots` with no stone of `boxes` within `room` metres of it, else the first of them.
static func clear_of(boxes: Array, spots: Array, room: float = 4.0) -> Vector3:
	for spot: Vector3 in spots:
		if boxes.all(func(b: Array) -> bool:
				return Vector2(spot.x - (b[0] as Vector3).x, spot.z - (b[0] as Vector3).z).length() > room):
			return spot
	return spots[0]


# --- The Last Link ------------------------------------------------------------

## The yellow item: a blow may chain its target in place.
func _on_hit(ctx: Dictionary) -> void:
	if ctx.proc <= 0.0 or ctx.target.get("kind", "") != "enemy":
		return
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.attacker, DROP)
	if stacks <= 0:
		return
	var def: ItemDef = Content.items[DROP]
	if world.rng.randf() >= def.value("chance", stacks) / 100.0 * float(ctx.proc):
		return
	Effects.apply(world, ctx.attacker, ctx.target, "stun", def.value("time", stacks), 1.0, 1, DROP)
