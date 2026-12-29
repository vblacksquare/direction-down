extends RefCounted
## The third boss, the Guardian of the planet (Страж): an old beast the natives kept chained under the square of their
## last city for so long that the city grew over it. Its attacks, the items that carry them, the enemy itself and the item
## it leaves behind. Its model is tools/blender/guardian.py, its visuals are guardian_fx.gd, its design is
## docs/bosses/guardian.md.
##
## One phase. It ends its arrival by tearing its chains out and fights with what was done to it: the chain of its wrist,
## a block of masonry torn off its back, a leap with a ring of broken paving under it, chains flung across the square that
## stay lying there, the tocsin that the city's spiders answer, and the furnace in its chest, a wall of heat that only the
## slabs it raises itself give shelter from.
## Damage is written as for any boss before the 30% its stats add; what lies on in nobody's name has them written in.

const GuardianFx := preload("guardian_fx.gd")
const GuardianSleep := preload("guardian_sleep.gd")

const ID := "guardian"
## The yellow item every living player gets when it falls.
const DROP := "guardian_clapper"
## The third planet of the base game (planet_native_city.gd): the Guardian waits there and nowhere else.
const PLANET := "native_city"

## Chains across the square: how long one is across a hero's way, how far from them the two that pen them in run, how
## many lie at most, and how wide the blow of one is and what it trips on.
const CHAIN_ACROSS := 18.0
const CHAIN_PEN := 7.0
const CHAINS_MOST := 5
const CHAIN_WIDTH := 1.6
const STRUNG_WIDTH := 1.2
## A lying chain: how long after it falls it begins to bite, how high over the ground it catches, and how long before it
## catches the same hero again.
const SETTLE := 0.8
const TRIP_HEIGHT := 0.9
const TRIP_AGAIN := 2.0
## The furnace: the slabs of paving that give shelter from it (wide, tall, thick), how near and far from the Guardian they
## stand, how many besides one by every hero, and what a hero has to be under to be hidden by one.
const SLAB_SIZE := Vector3(4.2, 2.3, 1.3)
const SLAB_NEAR := 11.0
const SLAB_FAR := 36.0
const SLAB_OUT := 24.0
const SLABS_ROUND := 4
const SLAB_HIDES := 1.9
## The wall of heat: how fast it turns, degrees a second, and how wide its front is, radians.
const HEAT_SPIN := 95.0
const HEAT_FRONT := 0.24
## After its arrival the furnace stays shut this long, seconds of the fight.
const FURNACE_HELD := 9.0
## Its mind: a hero this near its side hugs its legs, one going this fast round it circles it.
const HUGS := 5.0
const CIRCLING := 4.5
## Metres from its feet: where its hand is as it tears a block off its back and as it lets go of it (the clip "hurl").
const BACK := Vector3(2.5, 8.8, 1.4)
const HURLED := Vector3(2.4, 7.6, -6.2)

var api: ModApi
## Telegraph id -> [slot of who raised them, the solids of its slabs] (server).
var _slabs: Dictionary = {}
## Telegraph id -> slot of the enemy whose blow left it lying: rings and chains, cast in nobody's name (server).
var _lying: Dictionary = {}
## What the chains that have just fallen hand on to what lies on: {"yaw", "lines"} (server).
var _fallen := {}
## Enemy slot -> the run time from which the furnace may be opened (server).
var _shut: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	GuardianFx.register(api)
	GuardianSleep.register(api, ID, PLANET)
	_shapes()
	_attacks()
	_items()
	_guardian()
	api.effect({"id": "guardian_tripped", "color": Color(0.55, 0.47, 0.38), "priority": 40, "duration": 1.0,
		"control": true, "move_speed_pct": -50.0})
	api.on("enemy.telegraph", _telegraphed)
	api.on("enemy.strike", _striking)
	api.on("boss.choose", _choose)
	api.on("boss.killed", _fell)
	api.on("damage.after", _on_hit)
	api.on("run.started", func(_ctx: Dictionary) -> void: _forget())
	api.on("level.changed", func(_ctx: Dictionary) -> void: _forget())


func _forget() -> void:
	_slabs.clear()
	_lying.clear()
	_shut.clear()


## Made by tools/sounds/make_sounds.py.
func _sounds() -> void:
	var take := func(id: String, count: int) -> Array:
		var out: Array = []
		for i in count:
			out.append("sounds/guardian/%s_%02d.wav" % [id, i + 1])
		return out
	var made := func(id: String, count: int, volume: float, extra: Dictionary) -> void:
		var d := {"id": id, "files": take.call(id, count), "volume_db": volume, "pitch_random": 0.03, "priority": 1,
			"max_voices": 2, "min_interval": 0.1, "max_distance": 110.0}
		d.merge(extra, true)
		api.sound(d)
	made.call("guardian_roar", 2, -1.5, {"subtitle": "CAPTION_GUARDIAN_ROAR", "max_distance": 200.0})
	made.call("guardian_call", 1, 0.5, {"subtitle": "CAPTION_GUARDIAN_CALL", "pitch_random": 0.0, "max_voices": 1,
		"max_distance": 220.0})
	made.call("guardian_warn_blow", 3, -1.5, {"subtitle": "CAPTION_GUARDIAN_WARN_BLOW"})
	made.call("guardian_warn_crack", 2, -0.5, {"subtitle": "CAPTION_GUARDIAN_WARN_CRACK"})
	made.call("guardian_warn_fall", 2, -1.0, {"subtitle": "CAPTION_GUARDIAN_WARN_FALL", "max_distance": 130.0})
	made.call("guardian_warn_hurl", 2, -1.0, {"subtitle": "CAPTION_GUARDIAN_WARN_HURL", "max_distance": 130.0})
	made.call("guardian_hurl", 3, -1.0, {"max_distance": 130.0})
	made.call("guardian_coals", 3, -2.0, {"max_voices": 3, "max_distance": 130.0})
	made.call("guardian_warn_fire", 1, -1.0, {"subtitle": "CAPTION_GUARDIAN_WARN_FIRE", "max_distance": 220.0})
	made.call("guardian_bell", 3, -1.0, {"subtitle": "CAPTION_GUARDIAN_BELL", "pitch_random": 0.0, "max_voices": 3,
		"max_distance": 260.0})
	made.call("guardian_slam", 3, 1.0, {"subtitle": "CAPTION_GUARDIAN_SLAM", "max_voices": 3, "max_distance": 130.0})
	made.call("guardian_chain", 3, -1.0, {"subtitle": "CAPTION_GUARDIAN_CHAIN", "max_voices": 3})
	made.call("guardian_snap", 1, 0.0, {"subtitle": "CAPTION_GUARDIAN_SNAP", "pitch_random": 0.0})
	made.call("guardian_burst", 3, -0.5, {"subtitle": "CAPTION_GUARDIAN_BURST", "max_voices": 4, "min_interval": 0.06})
	made.call("guardian_fire", 1, -0.5, {"subtitle": "CAPTION_GUARDIAN_FIRE", "max_distance": 200.0})
	made.call("guardian_death", 1, -0.5, {"pitch_random": 0.0, "max_distance": 260.0})
	# Its own theme (tools/music/compose.py).
	api.music({"id": "music_boss_guardian", "track": "boss_guardian", "file": "sounds/music/boss_guardian.ogg",
		"bpm": 90.0, "beats": 256, "volume_db": -6.0})


## Shapes of its own. `aim` runs on the server before the telegraph is shown: it chooses where the blow falls.
func _shapes() -> void:
	api.attack_shape({"id": "guardian_chains", "outline": _strips.bind(CHAIN_WIDTH), "aim": _aim_chains,
		"strike": _string, "drape": true})
	api.attack_shape({"id": "guardian_strung", "outline": _strips.bind(STRUNG_WIDTH), "aim": _aim_strung,
		"hold": _trip_on, "drape": true})
	api.attack_shape({"id": "guardian_furnace", "outline": _heat_outline, "aim": _aim_furnace, "hold": _burn_round,
		"drape": true})


func _attacks() -> void:
	api.projectile({"id": "guardian_block", "speed": 25.0, "gravity": 8.0, "radius": 1.0, "life": 7.0, "splash_radius": 3.0,
		"color": Color(0.36, 0.36, 0.4), "shape": "rock", "glow": 0.0, "hit_sound": "guardian_burst", "mark": "crater"})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "guardian_warn_blow", "hit_sound": "guardian_slam", "shove": true})
		api.enemy_attack(d)
	# The square swells and breaks, and it comes up, and tears its chains out.
	attack.call({"id": "guardian_arrival", "anim": "arrival", "shape": "circle", "radius": 11.0, "damage": 28.0,
		"windup": 5.2, "recover": 1.4, "knock": 16.0, "knock_up": 11.0, "warn_sound": "guardian_call",
		"warn_view": GuardianFx.emerge, "strike_view": GuardianFx.arrival})
	# Close by: the chain of its wrist round its front, low enough to jump.
	attack.call({"id": "guardian_lash", "anim": "lash", "shape": "cone", "reach": 14.5, "angle": 100.0, "height": 1.2,
		"damage": 32.0, "windup": 1.35, "recover": 0.5, "cooldown": 4.5, "max_range": 12.5, "knock": 12.0,
		"knock_up": 5.0, "hit_sound": "guardian_chain", "warn_view": GuardianFx.gather,
		"strike_view": GuardianFx.lash})
	# Far off or in the air: a block of its own back, hurled ahead of one who moves.
	attack.call({"id": "guardian_hurl", "anim": "hurl", "shape": "volley", "projectile": "guardian_block", "pickup": BACK,
		"muzzle": HURLED, "damage": 32.0, "windup": 1.55, "recover": 0.5, "cooldown": 5.5, "min_range": 10.0,
		"max_range": 75.0, "moves": 0.5, "knock": 12.0, "knock_up": 6.0, "warn_sound": "guardian_warn_hurl",
		"hit_sound": "guardian_hurl", "shove": false, "warn_view": GuardianFx.gather})
	# The distance closer: down on whoever keeps far off, swatting whoever hangs over the spot, and the paving runs out
	# from where it lands (guardian_ripple). Then it is bent for a moment.
	attack.call({"id": "guardian_leap", "anim": "leap", "shape": "leap", "radius": 7.5, "grows": false, "damage": 32.0,
		"windup": 1.55, "recover": 1.5, "cooldown": 10.0, "min_range": 13.0, "max_range": 70.0, "knock": 13.0,
		"knock_up": 9.0, "air": true, "reach_up": 20.0, "warn_sound": "guardian_warn_fall",
		"warn_view": GuardianFx.gather, "strike_view": GuardianFx.landing})
	attack.call({"id": "guardian_ripple", "shape": "wave", "radius": 0.5, "reach": 0.0, "length": 22.0, "width": 2.0,
		"duration": 1.8, "height": 1.0, "grows": false, "damage": 0.0, "wave_damage": 26.0, "windup": 0.25,
		"warn_sound": "", "hit_sound": "", "shove": false, "wave_view": GuardianFx.paving})
	# It tears chains up and flings them across the square, where they lie for a while (guardian_strung).
	attack.call({"id": "guardian_chains", "anim": "chains", "shape": "guardian_chains", "radius": 4.0, "grows": false,
		"height": 1.2, "damage": 28.0, "windup": 1.7, "recover": 0.7, "cooldown": 15.0, "max_range": 45.0,
		"knock": 6.0, "knock_up": 6.0, "warn_sound": "guardian_chain", "shove": false, "warn_view": GuardianFx.gather,
		"strike_view": GuardianFx.flung})
	attack.call({"id": "guardian_strung", "shape": "guardian_strung", "grows": false, "damage": 18.0, "windup": 0.0,
		"duration": 10.0, "knock_up": 4.0, "warn_sound": "", "hit_sound": "", "shove": false,
		"warn_view": GuardianFx.strung})
	attack.call({"id": "guardian_toll", "anim": "toll", "shape": "summon", "summon": {"spider": 4},
		"per_player": 0.35, "windup": 1.8, "recover": 0.9, "cooldown": 21.0, "max_range": 90.0, "moves": 0.6,
		"warn_sound": "guardian_bell", "hit_sound": "", "shove": false, "warn_view": GuardianFx.tolling,
		"strike_view": GuardianFx.tolled})
	# The signature: the furnace in its chest torn open, and a wall of heat once round the square.
	attack.call({"id": "guardian_furnace", "anim": "furnace", "shape": "guardian_furnace", "radius": 10.0,
		"length": 48.0, "grows": false, "duration": 4.0, "damage": 32.0, "damage_type": "magical", "windup": 3.2,
		"recover": 2.4, "cooldown": 30.0, "max_range": 45.0, "air": true, "reach_up": 30.0, "knock": 10.0,
		"knock_up": 5.0, "warn_sound": "guardian_warn_fire", "hit_sound": "guardian_fire", "shove": false,
		"warn_view": GuardianFx.heat})


## Whoever else holds one of its items strikes with what the item is named after.
func _items() -> void:
	var item := func(d: Dictionary) -> void:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	item.call({"id": "guardian_fetters", "enemy_attacks": ["guardian_lash", "guardian_leap", "guardian_chains"]})
	item.call({"id": "guardian_bells", "enemy_attacks": ["guardian_toll", "guardian_hurl"]})
	item.call({"id": "guardian_furnace", "enemy_attacks": ["guardian_furnace"]})
	# What it leaves behind: the one of its items a player ever holds. The clapper of its great bell.
	# "power" by the ruler (docs/balance-units.md): 5 tolls a minute of 70 over 7 m.
	api.item({"id": DROP, "rarity": "yellow", "power": 8.1, "enemy_allowed": false, "chest_allowed": false,
		"values": {"hits": [12.0, -1.0, ""], "damage": [70.0, 55.0, ""], "radius": [7.0, 1.0, "UNIT_METRES"]}})


func _guardian() -> void:
	api.enemy({
		"id": ID,
		"health": 3700.0,
		"speed": 3.0,
		"behavior": _walk,
		"attack_range": 7.0,
		"radius": 4.2,
		"height": 16.4,  # GuardianFx.SCALE times as modelled (guardian.anim.json)
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 240.0,
		"control_resist": 85.0,
		"color": Color(0.42, 0.34, 0.3),
		"model": "models/guardian.glb",
		"tracks": "treant_track",
		"charge": {"rest": [1.2], "peak": 4.5},
		"death_sound": "guardian_death",
		"death_view": GuardianFx.dies,
		"boss": {
			# It closes in by leaps and lands on what it has penned.
			"nature": {"stance": 8.0,
				"against": {
					"navij": {"guardian_lash": 1.2, "guardian_leap": 0.8},
					"toll": {"guardian_lash": 1.2, "guardian_leap": 0.8},
					"hex": {"guardian_leap": 1.35, "guardian_hurl": 1.2},
					"ruda": {"guardian_hurl": 1.4, "guardian_leap": 1.3, "guardian_furnace": 1.2, "guardian_toll": 0.8}}},
			"planets": [PLANET],
			# It lies under the point before it is called (guardian_sleep.gd).
			"sleeps": {"planet": PLANET, "clip": "sleep", "wake": "wake", "every": GuardianSleep.BELL_EVERY},
			"phases": [{"below": 1.0, "items": {"guardian_fetters": 1, "guardian_bells": 1, "guardian_furnace": 1}}],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack.
			"chains": {
				"guardian_chains": ["guardian_lash", "guardian_leap", "guardian_hurl"],
				"guardian_leap": ["guardian_lash"],
				"guardian_lash": ["guardian_chains", "guardian_hurl"],
				"guardian_hurl": ["guardian_leap"],
				"guardian_toll": ["guardian_chains", "guardian_furnace"],
				"guardian_furnace": ["guardian_lash", "guardian_leap", "guardian_hurl"],
			},
			"arrival": "guardian_arrival",
			"roar": "guardian_roar",
			"music": "boss_guardian",
			"line_key": "ENEMY_GUARDIAN_LINE",
			"director_rate": 0.2,
			"drops": {DROP: 1},
			"finale": "evacuation",
		},
	})


## It only walks up to its target: every blow of its is one of the attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true


# --- The turns of the fight (server) ----------------------------------------------------------------------------------

## The furnace raises its slabs as its warning begins; the arrival starts the time it stays shut.
func _telegraphed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if ctx.attack == "guardian_furnace" and not ctx.cancel:
		_raise_cover(world, ctx.enemy, ctx.telegraph)
	elif ctx.attack == "guardian_arrival" and int(ctx.enemy) >= 0:
		var def: EnemyAttackDef = Content.enemy_attacks.guardian_arrival
		_shut[int(ctx.enemy)] = world.run_time + def.windup + def.recover + FURNACE_HELD


func _striking(ctx: Dictionary) -> void:
	var world: World = ctx.world
	match ctx.attack:
		"guardian_leap":
			_ripple(world, ctx.enemy, ctx.telegraph)
		"guardian_furnace":
			# The blow itself takes nobody: the wall does, as it comes round (_burn_round).
			ctx.telegraph.values.struck = true


## The paving runs out from where it lands; whoever the leap itself takes is passed by.
func _ripple(world: World, slot: int, t: Dictionary) -> void:
	var at: Vector3 = t.points[0]
	var id := _leave(world, "guardian_ripple", at, slot)
	if id < 0:
		return
	var sides := world.enemies.sides
	var hits: Dictionary = world.enemy_attacks.casts.back().hits
	for target: Array in sides.victims(slot, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		if Vector2(feet.x - at.x, feet.z - at.z).length() <= float(t.radius) + sides.width_of(target[0]):
			hits[target[0]] = INF


## Casts `attack` in nobody's name from `at`, as what `slot` leaves lying; its telegraph's id, or -1.
func _leave(world: World, attack: String, at: Vector3, slot: int) -> int:
	if not world.enemy_attacks.cast(Content.enemy_attacks[attack], -1, at):
		return -1
	var id: int = world.enemy_attacks.casts.back().telegraph.id
	_lying[id] = slot
	return id


## It is dead: what it left lying goes with it.
func _fell(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var slot: int = ctx.enemy
	for id: int in _lying.keys():
		if _lying[id] == slot:
			world.enemy_attacks.end_casts_of(-1, id)
			_lying.erase(id)
	for id: int in _slabs.keys():
		if _slabs[id][0] == slot:
			_sink(world, id)
	_shut.erase(slot)


## What each of its ready attacks is worth, by what the hero it is meant for is doing.
func _choose(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot: int = ctx.enemy
	var from := world.enemies.pos[slot]
	for id: String in ctx.scores.keys():
		if id == "guardian_furnace" and world.run_time < float(_shut.get(slot, 0.0)):
			ctx.scores[id] = 0.0
			continue
		var p: Player = world.players.get(int(ctx.targets.get(id, 0)))
		if p == null:
			continue
		var worth := 1.0
		var arm := Vector2(p.position.x - from.x, p.position.z - from.z)
		# In the air: nothing that lies on the ground is worth much.
		if world.enemy_attacks.is_up(p.position):
			if id in ["guardian_lash", "guardian_chains"]:
				worth *= 0.2
		# Behind cover: come over it rather than throw at it.
		if _hidden(world, from + Vector3(0.0, world.enemies.height_of(slot) * 0.35, 0.0), p.position):
			worth *= {"guardian_leap": 1.6, "guardian_hurl": 0.5}.get(id, 1.0)
		if arm.length() < world.enemies.radius_of(slot) + HUGS:
			worth *= {"guardian_lash": 1.4, "guardian_chains": 0.7}.get(id, 1.0)
		var run := Vector2(p.velocity.x, p.velocity.z)
		if arm.length() > 1.0 and absf(run.cross(arm.normalized())) > CIRCLING:
			worth *= {"guardian_chains": 1.5}.get(id, 1.0)
		if _spent(p):
			worth *= {"guardian_leap": 1.2, "guardian_chains": 1.2}.get(id, 1.0)
		ctx.scores[id] = float(ctx.scores[id]) * worth


## Whether the ground or what stands on it is between its chest at `eye` and a hero at `feet`.
static func _hidden(world: World, eye: Vector3, feet: Vector3) -> bool:
	var at := feet + Vector3(0.0, 1.0, 0.0)
	var steps := ceili(eye.distance_to(at) / 1.5)
	for k in range(steps / 4, steps - 1):
		var p := eye.lerp(at, float(k) / steps)
		if world.level.height_at(p.x, p.z) > p.y:
			return true
	return false


## Whether a hero has just spent an ability.
static func _spent(p: Player) -> bool:
	for state: Array in p.ability_state.values():
		if state.size() >= 2 and int(state[0]) == 0 and float(state[1]) > 2.0:
			return true
	return false


# --- The chains -------------------------------------------------------------------------------------------------------

## One chain across every hero's way, and two running out past the first on either side: a pen open towards the beast.
func _aim_chains(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var middle := Vector2(from.x, from.z)
	var targets := world.enemy_attacks.aims_at()
	targets.sort_custom(func(a: Array, b: Array) -> bool:
		return from.distance_squared_to(a[1]) < from.distance_squared_to(b[1]))
	var lines: Array = []
	for i in targets.size():
		if lines.size() >= CHAINS_MOST:
			break
		var feet: Vector3 = targets[i][1]
		var at := Vector2(feet.x, feet.z)
		var out := (at - middle).normalized() if at.distance_to(middle) > 0.5 else Vector2(0.0, -1.0)
		var v := world.enemy_attacks.velocity_of(targets[i][0])
		var way := Vector2(v.x, v.z)
		var across := (way.normalized() if way.length() > 2.0 else out).orthogonal()
		lines.append([at - across * CHAIN_ACROSS * 0.5, at + across * CHAIN_ACROSS * 0.5])
		if i == 0:
			var far := at.distance_to(middle)
			var off := clampf(atan(CHAIN_PEN / maxf(far, 1.0)), 0.2, 0.8)
			for side: float in [-1.0, 1.0]:
				var ray := out.rotated(off * side)
				lines.append([middle + ray * clampf(far - 10.0, 7.0, 30.0), middle + ray * (far + 9.0)])
	# In the frame of the telegraph, x to its right and y ahead, kept inside the map.
	var back := Basis(Vector3.UP, float(t.yaw)).inverse()
	t.values.lines = lines.map(func(line: Array) -> Array:
		return line.map(func(end: Vector2) -> Vector2:
			var inside := world.level.clamp_inside(Vector3(end.x, from.y, end.y), 1.0)
			var d := back * (inside - from)
			return Vector2(d.x, -d.z)))


## A strip `wide` along every chain of `values.lines`.
static func _strips(telegraph: Dictionary, wide: float) -> Array:
	var out: Array = []
	for line: Array in telegraph.values.get("lines", []):
		var a: Vector2 = line[0]
		var b: Vector2 = line[1]
		var side := (b - a).normalized().orthogonal() * wide * 0.5
		out.append(PackedVector2Array([a + side, b + side, b - side, a - side]))
	return out


## The chains that have just struck stay where they fell.
func _string(world: World, t: Dictionary, enemy: int) -> void:
	_fallen = {"yaw": t.yaw, "lines": t.values.lines}
	_leave(world, "guardian_strung", t.points[0], enemy)
	_fallen = {}


func _aim_strung(_world: World, t: Dictionary) -> void:
	t.yaw = float(_fallen.get("yaw", t.yaw))
	t.values.lines = _fallen.get("lines", [])
	t.values.age = 0.0
	# Player -> the age of the chains from which they catch them again.
	t.values.again = {}


## One tick of the lying chains: whoever walks or runs into one trips over it.
func _trip_on(world: World, t: Dictionary, _enemy: int, dt: float) -> bool:
	t.values.age = float(t.values.age) + dt
	var age: float = t.values.age
	if age < SETTLE:
		return true
	var def: EnemyAttackDef = Content.enemy_attacks.guardian_strung
	var shape: AttackShapeDef = Content.attack_shapes.guardian_strung
	var from: Vector3 = t.points[0]
	var sides := world.enemies.sides
	var again: Dictionary = t.values.again
	for target: Array in sides.victims(-1, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		var rise := feet.y - world.level.ground_along(from, feet.x, feet.z)
		if rise > TRIP_HEIGHT or rise < -EnemyAttacks.REACH_Y or age < float(again.get(target[0], 0.0)) \
				or not shape.touches(t, from, feet, sides.width_of(target[0])):
			continue
		again[target[0]] = age + TRIP_AGAIN
		var body := sides.body(target[0])
		var by := {"kind": "none", "id": 0}
		var hit := Combat.deal(world, by, body, def.damage, def.damage_type, 1.0, {"enemy_attack": def.id})
		if hit.is_empty() or hit.cancel or hit.evaded or hit.killed:
			continue
		var p: Player = world.players.get(target[0])
		if p:
			p.knock(Vector3(0.0, def.knock_up, 0.0))
		Effects.apply(world, by, body, "guardian_tripped")
		world.push_event(["bosssfx", "guardian_chain", feet])
	return true


# --- The furnace ------------------------------------------------------------------------------------------------------

## Where the slabs will rise and which way the wall goes: one a few steps to the side of every hero, more round the
## square. It starts behind its own back.
func _aim_furnace(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var heroes := world.alive_player_targets()
	var cover: Array = []
	for target: Array in heroes.slice(0, 6):
		var feet: Vector3 = target[1]
		var arm := Vector2(feet.x - from.x, feet.z - from.z)
		var out := clampf(arm.length() - 2.0, SLAB_NEAR, SLAB_FAR)
		var off := 6.0 / out
		var side := 1.0 if world.rng.randf() < 0.5 else -1.0
		for turn: float in [off * side, -off * side, off * side * 1.6, -off * side * 1.6, off * side * 0.6]:
			if _place(world, from, arm.angle() + turn, out, heroes, cover):
				break
	var first := world.rng.randf() * TAU
	for i in SLABS_ROUND:
		_place(world, from, first + TAU * i / SLABS_ROUND + world.rng.randf_range(-0.3, 0.3),
			world.rng.randf_range(SLAB_NEAR, SLAB_OUT), heroes, cover)
	t.cover = cover
	t.values.start = wrapf(float(t.yaw) + PI, -PI, PI)
	t.values.spin = deg_to_rad(HEAT_SPIN) * (1.0 if world.rng.randf() < 0.5 else -1.0)
	t.values.age = 0.0
	# Player -> true once the wall has taken them.
	t.values.burnt = {}


## Adds a slab `out` metres from `from` at `angle`, facing it, if the ground there takes one.
static func _place(world: World, from: Vector3, angle: float, out: float, heroes: Array, cover: Array) -> bool:
	var away := Vector3(cos(angle), 0.0, sin(angle))
	var p := from + away * out
	if world.level.distance_outside(p) > 0.0 or world.level.is_water(p.x, p.z):
		return false
	p.y = world.level.height_at(p.x, p.z)
	if absf(p.y - from.y) > 2.5:
		return false
	for target: Array in heroes:
		var feet: Vector3 = target[1]
		if Vector2(feet.x - p.x, feet.z - p.z).length() < 2.6:
			return false
	var center := p + Vector3(0.0, SLAB_SIZE.y * 0.5 - 0.15, 0.0)
	for box: Array in cover:
		if center.distance_to(box[0]) < SLAB_SIZE.x + 0.5:
			return false
	cover.append([center, SLAB_SIZE, atan2(away.x, away.z)])
	return true


## The slabs stand through the warning and the wall, and sink after them.
func _raise_cover(world: World, slot: int, t: Dictionary) -> void:
	var made: Array = []
	for box: Array in t.get("cover", []):
		var id := world.solids.add({"center": box[0], "size": box[1], "yaw": box[2], "color": Color(0.26, 0.24, 0.22),
			"data": {"guardian": "slab"}})
		if id >= 0:
			made.append(id)
	var telegraph: int = t.id
	_slabs[telegraph] = [slot, made]
	api.after(float(t.windup) + float(t.active) + 0.8, func() -> void: _sink(world, telegraph))


func _sink(world: World, telegraph: int) -> void:
	if not _slabs.has(telegraph):
		return
	for id: int in _slabs[telegraph][1]:
		world.solids.remove(id)
	_slabs.erase(telegraph)


## How far the heat runs from `origin` along `way` (flat, of length 1) before a slab stops it.
static func _reach(cover: Array, origin: Vector3, way: Vector2, length: float) -> float:
	var reach := length
	for box: Array in cover:
		reach = minf(reach, EnemyAttacks.beam_reach([box], origin, way, length, (box[0] as Vector3).y))
	return reach


## All of the square the wall will pass over: a circle with the shadows of the slabs cut out of it. Nothing once it has
## begun: the wall takes people as it gets to them, not all at once.
static func _heat_outline(telegraph: Dictionary) -> Array:
	if telegraph.values.get("struck", false) or not telegraph.has("points"):
		return []
	var origin: Vector3 = telegraph.points[0]
	var yaw := float(telegraph.yaw)
	var cover: Array = telegraph.get("cover", [])
	var angles: Array = []
	for i in 72:
		angles.append(TAU * i / 72.0)
	# A ray to either side of every corner of a slab, so the edge of its shadow is where it is.
	var back := Basis(Vector3.UP, yaw).inverse()
	for box: Array in cover:
		var size: Vector3 = box[1]
		var turn := Basis(Vector3.UP, float(box[2]))
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var d := back * ((box[0] as Vector3) + turn * Vector3(corner.x * size.x, 0.0, corner.y * size.z) * 0.5 - origin)
			var angle := wrapf(atan2(d.x, -d.z), 0.0, TAU)
			angles.append(wrapf(angle - 0.002, 0.0, TAU))
			angles.append(wrapf(angle + 0.002, 0.0, TAU))
	angles.sort()
	var out := PackedVector2Array()
	for angle: float in angles:
		var local := Vector2(sin(angle), cos(angle))
		var way := Vector2(cos(yaw) * local.x - sin(yaw) * local.y, -sin(yaw) * local.x - cos(yaw) * local.y)
		var point := local * _reach(cover, origin, way, float(telegraph.length))
		if out.is_empty() or out[out.size() - 1].distance_to(point) > 0.02:
			out.append(point)
	return [out]


## One tick of the wall of heat: it takes whoever its front passes over, unless they are low behind a slab.
func _burn_round(world: World, t: Dictionary, enemy: int, dt: float) -> bool:
	t.values.age = float(t.values.age) + dt
	var def: EnemyAttackDef = Content.enemy_attacks.guardian_furnace
	var spin: float = t.values.spin
	var front := absf(spin) * float(t.values.age)
	var origin: Vector3 = t.points[0]
	var sides := world.enemies.sides
	var burnt: Dictionary = t.values.burnt
	var by := {"kind": "enemy", "id": enemy} if enemy >= 0 else {"kind": "none", "id": 0}
	for target: Array in sides.victims(enemy, world.alive_player_targets()):
		if burnt.has(target[0]):
			continue
		var feet: Vector3 = target[1]
		var d := Vector2(feet.x - origin.x, feet.z - origin.z)
		var far := d.length()
		var rise := feet.y - world.level.ground_along(origin, feet.x, feet.z)
		if far > float(t.length) + sides.width_of(target[0]) or rise < -EnemyAttacks.REACH_Y or rise > def.reach_up:
			continue
		var delta := wrapf((atan2(-d.x, -d.y) - float(t.values.start)) * signf(spin), 0.0, TAU)
		if front < delta or wrapf(front - delta, 0.0, TAU) > HEAT_FRONT:
			continue
		if rise < SLAB_HIDES and far > _reach(t.get("cover", []), origin, d / maxf(far, 0.001), float(t.length)) + 0.3:
			continue
		burnt[target[0]] = true
		var push := Vector3(d.x, 0.0, d.y).normalized() * def.knock + Vector3(0.0, def.knock_up, 0.0)
		var hit := Combat.deal(world, by, sides.body(target[0]), def.damage, def.damage_type, 1.0,
			{"enemy_attack": def.id, "knock": push})
		var p: Player = world.players.get(target[0])
		if p and not hit.is_empty() and not hit.cancel and not hit.evaded and not hit.killed:
			p.knock(hit.tags.get("knock", Vector3.ZERO))
			world.push_event(["bosssfx", "guardian_coals", feet])
	return true


# --- What it leaves behind --------------------------------------------------------------------------------------------

## The clapper (yellow): every so many blows the great bell answers, round whoever was struck.
func _on_hit(ctx: Dictionary) -> void:
	if ctx.proc <= 0.0 or ctx.target.get("kind", "") != "enemy" or ctx.attacker.get("kind", "") != "player":
		return
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.attacker, DROP)
	if stacks <= 0:
		return
	var p: Player = world.players.get(ctx.attacker.id)
	if p == null:
		return
	var def: ItemDef = Content.items[DROP]
	var count := int(p.get_meta("guardian_hits", 0)) + 1
	if count < maxi(int(def.value("hits", stacks)), 4):
		p.set_meta("guardian_hits", count)
		return
	p.set_meta("guardian_hits", 0)
	var e := world.enemies
	var target: int = ctx.target.id
	var at: Vector3 = e.pos[target]
	var radius := def.value("radius", stacks)
	var damage := def.value("damage", stacks)
	var struck := e.nearest(at, radius, 12, [target])
	struck.append(target)
	for i in struck:
		if e.alive[i] == 0:
			continue
		if i != target:
			e.toss(i, Vector3(0.0, 4.0, 0.0))
		Combat.deal(world, ctx.attacker, {"kind": "enemy", "id": i}, damage, "physical", 0.0, {"source": DROP})
	world.push_event(["bosssfx", "guardian_bell", at])
	world.push_event(["vfx", "guardian_ring", at, {"radius": radius}])
