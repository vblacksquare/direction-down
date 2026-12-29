extends RefCounted
## The boss of Storm Roost, the Windborne (Ветроносец): it hangs over the ground, gaunt, a long notched sword held out
## from its side, and the ribbons on it stream all one way, in a wind of its own.
##
## It is never still: it glides round its hero and fights with its sword, its ribbons and its wind, six abilities and no
## phases (docs/bosses/storm_windborne.md). Its worn bodies (the clips "<anim>_torn", "<anim>_bare") are looks only,
## chosen by the clients from the health it has left.
##
## What stays after a blow (the lying ribbons, the wind, the lightning's paths) is cast in nobody's name, so it has
## neither the boss's size nor its 30% more damage: both are written into those here.

const WindFx := preload("storm_windborne_fx.gd")
const StormFx := preload("storm_fx.gd")

const ID := "storm_windborne"
const PLANET := "storm_roost"
## As large again by half ("size_pct" 50): what nobody's casts are multiplied by.
const SIZE := 1.5

## Its ribbon lanes, metres long and wide and where they start from its middle, for one of its ordinary size; how many
## there are, and how far apart, radians, where no player takes one.
const LANE_LENGTH := 15.0
const LANE_WIDTH := 1.5
const LANE_FROM := 2.0
const LANES := 5
const LANE_SPREAD := 0.55
## Whose feet are higher over a lying ribbon than this have hopped it.
const SNAG_HOP := 0.5
const SNAG_TIME := 6.0
## Where the scraps of ribbon leave it: the raised hand of its throw, as modelled (x right, y up, z behind).
const THROW_FROM := Vector3(-2.0, 9.1, -0.2)
## Where its sword comes down in a stoop, metres before its body; a shelf this much higher or lower is another floor.
const STOOP_SHORT := 3.5
const FLOOR_STEP := 1.2
const WIND_TIME := 8.0
const WIND_SPEED := 3.5
## How far off the point the wind blows to lies: far enough that it blows one way all over.
const WIND_FROM := 300.0
## A target farther than this from it is blown towards it.
const WIND_DRAWS := 12.0
## The stakes of the storm: how many, their health as a share of the boss's, how many cut break it, and how they stand
## across their target: so far apart, and by turns so far before and behind, metres.
const STAKE := "storm_stake"
const STAKES := 5
const STAKE_SHARE := 0.01
const CUT_TO_BREAK := 3
const STAKE_APART := 6.0
const STAKE_DEEP := 4.0
## A stake on ground this much higher or lower than its target stands nearer to them.
const STAKE_DROP := 4.0
## The lightning of the paths starts this far out from the blade, past the blow that falls there.
const ARC_PAST := 5.5
const ARC_WIDTH := LANE_WIDTH * SIZE
## Its walk: how near it circles, from how far it takes the way to its target, and how often it may change side, seconds.
const RING := 8.0
const OUTER := 12.0
const SIDE_FOR := Vector2(3.0, 6.0)

## The attacks it fights with.
const ATTACKS := ["storm_sweep", "storm_lanes", "storm_scraps", "storm_stoop", "storm_squall", "storm_bolt"]
## Those of its attacks that lie in the world by themselves, called off with it.
const LEFT_BEHIND := ["storm_snag", "storm_wind", "storm_arc"]

var api: ModApi
## What the attack being cast in nobody's name is made of, for its shape's `aim`.
static var _pending := {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	api.vfx({"id": "storm_wind_warm", "play": WindFx.warm})
	api.effect({"id": "storm_snagged", "color": WindFx.RIBBON, "priority": 15, "duration": 0.3, "control": true,
		"move_speed_pct": -45.0})
	api.entity({"id": STAKE, "health": 40.0, "radius": 0.8, "height": 3.8, "side": "", "mark": "",
		"color": WindFx.RIBBON, "view": WindFx.stake,
		"on_death": func(world: World, e: Dictionary, _attacker: Dictionary) -> void:
			world.push_event(["bosssfx", "storm_snap", e.position])})
	api.attack_shape({"id": "storm_ribbons", "outline": _lanes, "aim": _aim_lanes, "strike": _lay_snag})
	api.attack_shape({"id": "storm_snag", "outline": _lanes, "aim": _aim_snag, "hold": _snag})
	api.attack_shape({"id": "storm_still", "outline": func(_t: Dictionary) -> Array: return [], "aim": _aim_wind,
		"hold": func(_world: World, _t: Dictionary, _enemy: int, _dt: float) -> bool: return true})
	api.attack_shape({"id": "storm_arc", "outline": _strips, "aim": _aim_arc, "drape": true})
	_attacks()
	_item()
	_boss()
	api.on("boss.choose", _choose)
	api.on("enemy.strike", func(ctx: Dictionary) -> void:
		if str(ctx.attack) == "storm_squall":
			_let_wind(ctx.world, int(ctx.enemy)))
	api.on("enemy.killed", func(ctx: Dictionary) -> void:
		if str(ctx.def_id) == ID:
			_call_off(ctx.world))


## Its wind and its ribbons (tools/sounds/storm.py), and the game's own for the rest.
func _sounds() -> void:
	var take := func(path: String, count: int) -> Array:
		var out: Array = []
		for i in count:
			out.append("%s_%02d.wav" % [path, i + 1])
		return out
	var cue := func(id: String, files: Array, volume: float, subtitle: String) -> void:
		api.sound({"id": id, "files": files, "volume_db": volume, "pitch_random": 0.04, "max_voices": 2,
			"min_interval": 0.1, "priority": 1, "max_distance": 100.0, "subtitle": subtitle})
	cue.call("storm_gather_wind", take.call("sounds/storm/storm_gather", 2), -2.0, "CAPTION_STORM_GUST_GATHER")
	cue.call("storm_gust", take.call("sounds/storm/storm_gust", 2), 0.0, "CAPTION_STORM_GUST")
	cue.call("storm_snap", take.call("sounds/storm/storm_snap", 2), 0.0, "CAPTION_STORM_SNAP")
	cue.call("storm_rustle", take.call("sounds/storm/storm_gather", 2), -6.0, "CAPTION_STORM_RIBBONS")
	cue.call("storm_blade", take.call("sounds/boss/treant_swing", 3), -1.0, "CAPTION_STORM_BLADE")
	cue.call("storm_edge", take.call("sounds/guardian/guardian_warn_blow", 3), -3.0, "CAPTION_STORM_EDGE")
	cue.call("storm_charge", take.call("sounds/effects/chain_arc", 4), 1.0, "CAPTION_STORM_CHARGE")
	api.sound({"id": "storm_roar", "files": take.call("sounds/boss/boss_roar", 3), "volume_db": -1.0,
		"pitch_random": 0.03, "priority": 1, "max_distance": 150.0, "subtitle": "CAPTION_STORM_ROAR"})


func _attacks() -> void:
	# A scrap torn off it, flung on its wind.
	api.projectile({"id": "storm_scrap", "speed": 27.0, "radius": 0.4, "life": 3.6, "damage_type": "physical",
		"color": Color(0.86, 0.78, 0.6), "hit_sound": "storm_snap", "glow": 0.0, "view": WindFx.scrap})
	var attack := func(d: Dictionary) -> void:
		d.merge({"mark": "", "shove": false})
		api.enemy_attack(d)
	# It comes down out of the storm and stops short of the ground.
	attack.call({"id": "storm_descent", "anim": "arrival", "shape": "circle", "radius": 7.0, "damage": 26.0,
		"windup": 2.2, "recover": 1.4, "knock": 14.0, "knock_up": 7.0, "warn_sound": "storm_gather_wind",
		"hit_sound": "boss_slam", "strike_view": WindFx.landing})
	# Pressure: the long sword drawn round it, low, in one wide arc, as it glides on. It can be jumped.
	attack.call({"id": "storm_sweep", "anim": "sweep", "shape": "cone", "reach": 7.6, "angle": 80.0, "damage": 30.0,
		"height": 1.1, "windup": 1.2, "recover": 0.8, "cooldown": 4.0, "max_range": 7.0, "knock": 10.0,
		"knock_up": 4.0, "moves": 0.35, "warn_sound": "storm_edge", "hit_sound": "storm_blade",
		"warn_view": WindFx.worn, "strike_view": WindFx.swept})
	# Air: scraps of ribbon, thrown ahead of one who moves, from wherever it has got to.
	attack.call({"id": "storm_scraps", "anim": "fling", "shape": "volley", "projectile": "storm_scrap",
		"salvos": [3, 3, 3], "spread": 8.0, "duration": 1.2, "muzzle": THROW_FROM, "damage": 10.0, "windup": 1.2,
		"recover": 0.8, "cooldown": 7.5, "min_range": 9.0, "max_range": 75.0, "knock": 6.0, "knock_up": 3.0,
		"moves": 0.7, "warn_sound": "storm_rustle", "hit_sound": "storm_snap", "warn_view": WindFx.worn})
	# Distance: it rises and comes down on the marked spot behind its sword, which sticks there a while (_stoop_to).
	attack.call({"id": "storm_stoop", "anim": "stoop", "shape": "circle", "at": "target", "radius": 5.5,
		"grows": false, "damage": 32.0, "windup": 1.8, "recover": 1.8, "cooldown": 10.0, "max_range": 32.0,
		"knock": 12.0, "knock_up": 6.0, "moves": 0.01, "warn_sound": "storm_gather_wind", "hit_sound": "boss_slam",
		"warn_view": WindFx.stooping, "strike_view": WindFx.landing})
	# Ground: ribbons laid out along it, which snap tight and drag in whoever stands on one, and stay lying.
	attack.call({"id": "storm_lanes", "anim": "lanes", "shape": "storm_ribbons", "damage": 28.0, "windup": 1.8,
		"recover": 0.8, "cooldown": 10.0, "min_range": 3.0, "max_range": 22.0, "knock": -11.0, "knock_up": 4.0,
		"values": {"length": LANE_LENGTH, "width": LANE_WIDTH, "count": LANES}, "warn_sound": "storm_rustle",
		"hit_sound": "storm_snap", "warn_view": WindFx.laid, "strike_view": WindFx.snapped})
	attack.call({"id": "storm_snag", "anim": "", "shape": "storm_snag", "windup": 0.0, "duration": SNAG_TIME,
		"warn_view": WindFx.lying})
	# Space: it draws the wind in, everybody with it, lets it go all round, and then it blows one way for a while.
	attack.call({"id": "storm_squall", "anim": "gust", "shape": "circle", "radius": 5.0, "reach": 5.0,
		"damage": 22.0, "windup": 1.6, "recover": 0.6, "cooldown": 18.0, "max_range": 7.0, "knock": 12.0,
		"knock_up": 5.0, "current": 1.8, "current_radius": 16.0, "moves": 0.35, "warn_sound": "storm_gather_wind",
		"hit_sound": "storm_gust", "warn_view": WindFx.drawing, "strike_view": WindFx.gusted})
	attack.call({"id": "storm_wind", "anim": "", "shape": "storm_still", "windup": 0.0, "duration": WIND_TIME,
		"current": WIND_SPEED, "current_radius": WIND_FROM * 2.0, "warn_view": WindFx.blowing})
	# The signature: stakes of ribbon are planted, the sword takes the lightning and drives it into the ground: it falls
	# where the blade goes in, runs from stake to stake, and a ring of it runs out, to be jumped.
	attack.call({"id": "storm_bolt", "anim": "bolt", "shape": "wave", "radius": 3.4, "reach": 4.0, "length": 20.0,
		"width": 1.2, "duration": 1.6, "height": 1.1, "damage": 32.0, "wave_damage": 24.0, "damage_type": "magical",
		"windup": 4.0, "recover": 1.8, "cooldown": 30.0, "max_range": 22.0, "air": true, "knock": 10.0,
		"knock_up": 6.0, "moves": 0.01, "mark": "scorch", "warn_sound": "storm_charge", "hit_sound": "storm_strike",
		"warn_view": WindFx.charging, "strike_view": StormFx.bolt})
	# The lightning's paths: the boss's 30% is in the damage.
	attack.call({"id": "storm_arc", "anim": "", "shape": "storm_arc", "damage": 31.0, "damage_type": "magical",
		"windup": 4.0, "reach_up": 14.0, "air": true, "knock": 6.0, "knock_up": 4.0, "warn_view": WindFx.crackling,
		"strike_view": WindFx.arced})
	# Its lightning gone back into the sword: it reels.
	attack.call({"id": "storm_reel", "anim": "reel", "shape": "storm_still", "windup": 3.5, "moves": 0.01,
		"warn_view": WindFx.worn})


## For whoever else is given its ribbons.
func _item() -> void:
	api.item({"id": "storm_ribbons_whole", "enemy_attacks": ATTACKS.duplicate(), "rarity": "yellow", "hidden": true})


func _boss() -> void:
	api.enemy({
		"id": ID,
		"health": 3850.0,
		"speed": 3.0,
		"behavior": _walk,
		"attack_range": 4.5,
		"radius": 2.2,
		# The top of its highest ribbon: the horn stands at about 10, the claws of its feet hang clear of the ground.
		"height": 11.0,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 210.0,
		"control_resist": 80.0,
		"color": Color(0.86, 0.78, 0.6),
		# tools/blender/storm_windborne.py, made as tall as `height`.
		"model": "models/storm_windborne.glb",
		"death_sound": "boss_death",
		# Worn down it has fewer ribbons and hangs lower (the "@2" and "@3" clips); its eyes and the crack in its sword
		# grow brighter.
		"bearings": [0.66, 0.33],
		"charge": {"rest": [0.6, 1.2, 2.0], "peak": 3.2},
		"boss": {
			# It waits at Storm Roost's boss point and at no other planet's.
			"planets": [PLANET],
			"phases": [{"below": 1.0, "items": {"storm_ribbons_whole": 1}, "attacks": ATTACKS.duplicate()}],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"storm_lanes": ["storm_sweep"],
				"storm_scraps": ["storm_stoop"],
				"storm_squall": ["storm_scraps"],
				"storm_bolt": ["storm_scraps"],
			},
			# Its walk is its own (_walk); the head only weighs what to strike with (and _choose with it).
			"nature": {"against": {
				"navij": {"storm_squall": 1.2, "storm_sweep": 1.1},
				"hex": {"storm_stoop": 1.4, "storm_lanes": 1.2},
				"ruda": {"storm_scraps": 1.4},
				"toll": {"storm_squall": 1.25, "storm_scraps": 1.15},
			}},
			"arrival": "storm_descent",
			"roar": "storm_roar",
			"line_key": "ENEMY_STORM_WINDBORNE_LINE",
			"director_rate": 0.25,
			"finale": "evacuation",
		},
	})


# --- How it moves -------------------------------------------------------------

## It glides round its target, never still; every blow of its is one of the attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	var world := turn.world
	var memory := turn.memory
	var bolt := _cast_of(world, turn.enemy, "storm_bolt")
	if not bolt.is_empty():
		_tend_storm(world, turn.enemy, memory, bolt)
		return true
	if not _cast_of(world, turn.enemy, "storm_reel").is_empty():
		return true
	var stoop := _cast_of(world, turn.enemy, "storm_stoop")
	if not stoop.is_empty() and float(stoop.time) > 0.0:
		memory.stuck_until = world.run_time + float(stoop.time) + float((stoop.def as EnemyAttackDef).recover)
		_stoop_to(turn, stoop)
		return true
	# Its sword is still in the ground.
	if world.run_time < float(memory.get("stuck_until", 0.0)):
		return true
	turn.facing = turn.to_target()
	_glide(turn, memory)
	return true


static func _glide(turn: EnemyTurn, memory: Dictionary) -> void:
	var world := turn.world
	if turn.distance > OUTER:
		turn.direction = turn.way()
		return
	var to := turn.to_target()
	to.y = 0.0
	to = to.normalized()
	if world.run_time >= float(memory.get("side_until", 0.0)):
		memory.side = -float(memory.get("side", -1.0))
		memory.side_until = world.run_time + world.rng.randf_range(SIDE_FOR.x, SIDE_FOR.y)
	# Round its target, in or out towards the ring it keeps; it gives ground slowly.
	var radial := to * clampf((turn.distance - RING) / 4.0, -0.5, 1.0)
	for k in 2:
		var way := (Vector3(-to.z, 0.0, to.x) * float(memory.side) + radial).normalized()
		if _same_floor(world, turn.position, turn.position + way * 4.0):
			turn.direction = way
			return
		memory.side = -float(memory.side)
	if turn.distance > RING:
		turn.direction = turn.way()


static func _same_floor(world: World, a: Vector3, b: Vector3) -> bool:
	return absf(world.level.height_at(b.x, b.z) - world.level.height_at(a.x, a.z)) <= FLOOR_STEP


## Over the windup of its stoop it travels to just short of the marked spot, so that its sword comes down in the middle.
static func _stoop_to(turn: EnemyTurn, cast: Dictionary) -> void:
	var world := turn.world
	var point: Vector3 = cast.telegraph.points[0]
	var from := turn.position
	var way := Vector3(point.x - from.x, 0.0, point.z - from.z)
	turn.facing = way
	var goal := point
	if way.length() > STOOP_SHORT:
		var short := world.level.clamp_inside(point - way.normalized() * STOOP_SHORT)
		short.y = world.level.height_at(short.x, short.z)
		if absf(short.y - point.y) <= FLOOR_STEP:
			goal = short
	else:
		goal = Vector3(from.x, point.y, from.z)
	var share := clampf(turn.delta / maxf(float(cast.time), turn.delta), 0.0, 1.0)
	world.enemies.pos[turn.enemy] = from.lerp(goal, share)
	world.enemies.vel[turn.enemy] = Vector3.ZERO


static func _cast_of(world: World, slot: int, id: String) -> Dictionary:
	for c: Dictionary in world.enemy_attacks.casts:
		if c.slot == slot and c.telegraph.attack == id:
			return c
	return {}


# --- How it chooses -----------------------------------------------------------

## "boss.choose": what it has noticed about each one it may go for.
static func _choose(ctx: Dictionary) -> void:
	if str(ctx.def_id) != ID:
		return
	var world: World = ctx.world
	var from: Vector3 = world.enemies.pos[int(ctx.enemy)]
	var scores: Dictionary = ctx.scores
	for id: String in scores.keys():
		var p: Player = world.players.get(int((ctx.targets as Dictionary).get(id, 0)))
		if p != null:
			scores[id] = float(scores[id]) * float(_reading(world, from, p).get(id, 1.0))
	# The storm comes whenever it is ready and can reach.
	if scores.has("storm_bolt"):
		scores.storm_bolt = float(scores.storm_bolt) * 2.0


## What each attack is worth more or less against this hero just now.
static func _reading(world: World, from: Vector3, p: Player) -> Dictionary:
	var out := {}
	var weigh := func(id: String, by: float) -> void:
		out[id] = float(out.get(id, 1.0)) * by
	var to := p.position - from
	var flat := Vector2(to.x, to.z)
	if world.enemy_attacks.is_up(p.position):
		weigh.call("storm_scraps", 1.5)
	# Hidden from its eyes by the land or what stands on it.
	var eye := from + Vector3.UP * 8.0
	var chest := p.position + Vector3.UP
	var ray := world.aim_ray(eye, chest - eye, eye.distance_to(chest), {"kind": "enemy", "id": -1})
	if float(ray.distance) < eye.distance_to(chest) - 1.0:
		weigh.call("storm_stoop", 2.0)
		weigh.call("storm_scraps", 0.4)
		weigh.call("storm_bolt", 1.3)
	if flat.length() < 5.0:
		weigh.call("storm_squall", 1.8)
		weigh.call("storm_stoop", 1.3)
	elif absf(flat.normalized().cross(Vector2(p.velocity.x, p.velocity.z))) > 4.0:
		weigh.call("storm_lanes", 1.5)
		weigh.call("storm_squall", 1.2)
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities.get(id)
		var s: Array = p.ability_state[id]
		if def != null and def.weapon == null and not def.attack and s.size() > 2 and int(s[0]) < int(s[2]) \
				and float(s[1]) > 2.0:
			weigh.call("storm_stoop", 1.4)
			weigh.call("storm_squall", 1.3)
			break
	return out


# --- The lanes and what stays of them ----------------------------------------

## A strip per angle of `values.angles` (radians off the way it faces), from just in front of it outwards. `values` are
## already as large as it is (_aim_lanes).
static func _lanes(telegraph: Dictionary) -> Array:
	var half := float(telegraph.values.width) * 0.5
	var long := float(telegraph.values.length)
	var near := LANE_FROM * float(telegraph.size)
	var out: Array = []
	for angle: float in telegraph.values.get("angles", [0.0]):
		var polygon := PackedVector2Array()
		for p: Vector2 in [Vector2(-half, near), Vector2(half, near), Vector2(half, long), Vector2(-half, long)]:
			polygon.append(Vector2(p.x * cos(angle) + p.y * sin(angle), -p.x * sin(angle) + p.y * cos(angle)))
		out.append(polygon)
	return out


## As many lanes as it has ribbons for: one at each player, the nearest first, and the rest beside the nearest one's,
## with room to stand between.
static func _aim_lanes(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var targets := world.enemy_attacks.aims_at()
	targets.sort_custom(func(a: Array, b: Array) -> bool:
		return from.distance_squared_to(a[1]) < from.distance_squared_to(b[1]))
	var back := Basis(Vector3.UP, float(t.yaw)).inverse()
	var count := int(t.values.get("count", LANES))
	var angles: Array = []
	var clear := func(angle: float) -> bool:
		return not angles.any(func(a: float) -> bool: return absf(angle_difference(a, angle)) < LANE_SPREAD * 0.8)
	for target: Array in targets:
		var d: Vector3 = back * ((target[1] as Vector3) - from)
		var angle := atan2(d.x, -d.z)
		if angles.size() < count and clear.call(angle):
			angles.append(angle)
	var first: float = angles[0] if not angles.is_empty() else 0.0
	var step := 1
	while angles.size() < count and step <= 2 * count:
		# Now to one side of the first, now to the other, further each time.
		var angle := first + LANE_SPREAD * ((step + 1) / 2) * (1.0 if step % 2 == 1 else -1.0)
		if clear.call(angle):
			angles.append(angle)
		step += 1
	t.values.angles = angles if not angles.is_empty() else [0.0]
	t.values.length = float(t.values.length) * float(t.size)
	t.values.width = float(t.values.width) * float(t.size)


## The lanes have snapped: the same ribbons stay lying.
static func _lay_snag(world: World, t: Dictionary, _enemy: int) -> void:
	_cast_nobody(world, "storm_snag", t.points[0], {"lanes": t})


static func _aim_snag(_world: World, t: Dictionary) -> void:
	var lanes: Dictionary = _pending.get("lanes", {})
	if lanes.is_empty():
		return
	t.points = (lanes.points as Array).duplicate()
	t.yaw = lanes.yaw
	t.size = lanes.size
	t.values = (lanes.values as Dictionary).duplicate(true)


## Whoever wades through the lying ribbons goes slower; a jump clears them.
static func _snag(world: World, t: Dictionary, _enemy: int, _dt: float) -> bool:
	var shape: AttackShapeDef = Content.attack_shapes.storm_snag
	var effect := Effects.index_of("storm_snagged")
	for target: Array in world.alive_player_targets():
		var feet: Vector3 = target[1]
		var p: Player = world.players.get(target[0])
		if p == null or absf(feet.y - world.level.height_at(feet.x, feet.z)) > SNAG_HOP:
			continue
		for point: Vector3 in t.points:
			if shape.touches(t, point, feet, 0.3):
				p.add_effect(effect, 0.3, 1, 1.0, 0)
				break
	return true


# --- The wind -----------------------------------------------------------------

## The squall has gone off: the wind goes on one way, across the way to its target, or back at it from afar.
static func _let_wind(world: World, slot: int) -> void:
	var from: Vector3 = world.enemies.pos[slot]
	var to := PlayerMotor.aim_dir(world.enemies.yaw[slot], 0.0)
	var least := INF
	for target: Array in world.alive_player_targets():
		var d: Vector3 = (target[1] as Vector3) - from
		d.y = 0.0
		if d.length() < least and d.length() > 0.1:
			least = d.length()
			to = d
	var way := to.normalized()
	if least < INF and least > WIND_DRAWS:
		way = -way
	else:
		way = Vector3(-way.z, 0.0, way.x) * (1.0 if world.rng.randf() < 0.5 else -1.0)
	for c: Dictionary in world.enemy_attacks.casts.duplicate():
		if c.telegraph.attack == "storm_wind":
			world.enemy_attacks.end_casts_of(-1, c.telegraph.id)
	_cast_nobody(world, "storm_wind", from, {"way": way})


static func _aim_wind(_world: World, t: Dictionary) -> void:
	if not _pending.has("way"):
		return
	var way: Vector3 = _pending.way
	t.values.way = way
	t.yaw = atan2(-way.x, -way.z)
	t.points = [(t.points[0] as Vector3) + way * WIND_FROM]


# --- The storm ----------------------------------------------------------------

## Its bolt is on the way: the stakes go in, the lightning's paths are shown, and it watches them being cut.
static func _tend_storm(world: World, slot: int, memory: Dictionary, bolt: Dictionary) -> void:
	var t: Dictionary = bolt.telegraph
	var storm: Dictionary = memory.get("storm", {})
	if int(storm.get("id", -1)) != int(t.id):
		if float(bolt.time) > 0.0:
			storm = _plant(world, slot, t)
			memory.storm = storm
			storm.arc = _arc(world, storm, float(bolt.time))
		return
	if float(bolt.time) <= 0.0:
		# It has struck, and burnt its stakes.
		_clear(world, storm)
		return
	var standing: Array = (storm.stakes as Array).filter(func(id: int) -> bool: return world.entities.alive(id))
	if standing.size() == int(storm.standing):
		return
	storm.standing = standing.size()
	world.enemy_attacks.end_casts_of(-1, int(storm.arc))
	if STAKES - standing.size() < CUT_TO_BREAK:
		storm.arc = _arc(world, storm, float(bolt.time))
		return
	# Too few left to carry it: it earths back into the sword.
	world.enemy_attacks.end_casts_of(slot, int(t.id))
	_clear(world, storm)
	world.push_event(["bosssfx", "storm_strike", world.enemies.pos[slot]])
	world.enemy_attacks.cast(Content.enemy_attacks.storm_reel, slot, world.enemies.pos[slot])


## The stakes, in a zigzag across the target, one of the lightning's paths right through where they stand.
static func _plant(world: World, slot: int, t: Dictionary) -> Dictionary:
	var blade: Vector3 = t.points[0]
	var from: Vector3 = world.enemies.pos[slot]
	var target := blade + PlayerMotor.aim_dir(float(t.yaw), 0.0) * 10.0
	var least := INF
	for found: Array in world.alive_player_targets():
		var d := from.distance_to(found[1])
		if d < least:
			least = d
			target = found[1]
	var ahead := Vector3(target.x - from.x, 0.0, target.z - from.z)
	ahead = ahead.normalized() if ahead.length() > 0.1 else PlayerMotor.aim_dir(float(t.yaw), 0.0)
	var side := Vector3(-ahead.z, 0.0, ahead.x)
	var health := maxf(world.enemies.max_hp[slot] * STAKE_SHARE, 1.0)
	var points: Array = [blade]
	var stakes: Array = []
	for i in STAKES:
		var off := side * ((i - 2.5) * STAKE_APART) + ahead * (STAKE_DEEP if i % 2 == 0 else -STAKE_DEEP)
		var p := _ground_near(world, target, off)
		points.append(p)
		stakes.append(world.entities.spawn(STAKE, p, {"health": health, "lifetime": float(t.windup) + 1.0}))
	return {"id": int(t.id), "points": points, "stakes": stakes, "standing": STAKES, "arc": -1}


static func _ground_near(world: World, middle: Vector3, off: Vector3) -> Vector3:
	var floor_y := world.level.height_at(middle.x, middle.z)
	for share: float in [1.0, 0.75, 0.5, 0.25]:
		var p := world.level.clamp_inside(middle + off * share)
		p.y = world.level.height_at(p.x, p.z)
		if absf(p.y - floor_y) <= STAKE_DROP:
			return p
	return Vector3(middle.x, floor_y, middle.z)


## The paths still carried: from the blade to the first stake and from stake to stake, where both ends stand. Returns the
## telegraph's id, -1 when there are none.
static func _arc(world: World, storm: Dictionary, windup: float) -> int:
	var points: Array = storm.points
	var blade: Vector3 = points[0]
	var segments: Array = []
	for i in STAKES:
		var stake_before: bool = i == 0 or world.entities.alive(int(storm.stakes[i - 1]))
		if not stake_before or not world.entities.alive(int(storm.stakes[i])):
			continue
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var from := Vector2(a.x - blade.x, blade.z - a.z)
		var to := Vector2(b.x - blade.x, blade.z - b.z)
		if i == 0:
			if from.distance_to(to) <= ARC_PAST + 1.0:
				continue
			from = from.move_toward(to, ARC_PAST)
		segments.append([from, to])
	if segments.is_empty():
		return -1
	return _cast_nobody(world, "storm_arc", blade, {"segments": segments, "windup": windup})


static func _aim_arc(_world: World, t: Dictionary) -> void:
	if not _pending.has("segments"):
		return
	t.yaw = 0.0
	t.values.segments = _pending.segments
	t.values.width = ARC_WIDTH
	t.windup = _pending.windup


## A strip along each of `values.segments` ([from, to], metres east and north of the telegraph's point).
static func _strips(telegraph: Dictionary) -> Array:
	var half := float(telegraph.values.get("width", ARC_WIDTH)) * 0.5
	var out: Array = []
	for segment: Array in telegraph.values.get("segments", []):
		var a: Vector2 = segment[0]
		var b: Vector2 = segment[1]
		var across := (b - a).normalized().orthogonal() * half
		out.append(PackedVector2Array([a - across, b - across, b + across, a + across]))
	return out


static func _clear(world: World, storm: Dictionary) -> void:
	for id: int in storm.get("stakes", []):
		world.entities.remove(id)


# --- Casting in nobody's name -------------------------------------------------

## Returns the id of the telegraph, -1 if it was refused.
static func _cast_nobody(world: World, attack: String, at: Vector3, made_of: Dictionary) -> int:
	_pending = made_of
	var begun := world.enemy_attacks.cast(Content.enemy_attacks[attack], -1, at)
	_pending = {}
	return int(world.enemy_attacks.casts.back().telegraph.id) if begun else -1


## It is dead: nothing of it goes on.
static func _call_off(world: World) -> void:
	for c: Dictionary in world.enemy_attacks.casts.duplicate():
		if str(c.telegraph.attack) in LEFT_BEHIND:
			world.enemy_attacks.end_casts_of(-1, c.telegraph.id)
	for id: int in world.entities.list.keys():
		if str(world.entities.list[id].def) == STAKE:
			world.entities.remove(id)
