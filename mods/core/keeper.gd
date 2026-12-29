extends RefCounted
## The second planet's boss, the Keeper of the Drowned Harbour (Бакенщик): a harbour beacon that walks on the shell and
## legs of a great crab, with a crane's chain and anchor for one of its arms. It still keeps its lamp burning for ships
## that will never come. Its attacks, the items that carry them and the enemy itself, and the item it leaves behind.
## Registered like any mod's content; its visuals are keeper_fx.gd.
##
## Three phases by health, built on the planet's tide. "Ebb": it drives the sea out; claws, the anchor that drags whoever
## stands in its lane towards it, water bursting up under the players, and flares out of its lamp for those up in the air
## or far off. "Flood": it calls the sea in over its arena, which slows all but it, and lets the ninth wave loose, which
## leaves only small dry circles. "Dead water": the sea rises higher, the lamp's beams sweep the arena and a maelstrom
## drags everybody to the middle.
## Health and blows are counted in docs/rebalance/bosses.md; tools/tests/perf/boss_balance.gd measures bosses.

const KeeperFx := preload("keeper_fx.gd")

const ID := "drowned_keeper"
## The yellow item every living player gets when it falls.
const DROP := "keeper_chain"

## The anchor's lanes, metres long and wide, and where they start from the Keeper's middle, for one of its ordinary size.
const LANE_LENGTH := 30.0
const LANE_WIDTH := 3.4
const LANE_FROM := 2.0
## The ninth wave sweeps this far round the Keeper, leaving dry circles this wide.
const SURGE_RADIUS := 24.0
const ISLAND := 3.2
## The sea over the ground at the boss point in the second and third phase, metres: waded at 60 % of the speed.
const FLOOD := 0.45
const DEAD_WATER := 0.65
## Its lamp, metres from its feet.
const LAMP := Vector3(0.0, 7.9, -0.9)

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	api.vfx({"id": "keeper_warm", "play": KeeperFx.warm})
	_shapes()
	_attacks()
	_items()
	_keeper()
	api.on("damage.after", _on_hit)


## Made by tools/sounds/make_sounds.py.
func _sounds() -> void:
	var take := func(id: String, count: int) -> Array:
		var out: Array = []
		for i in count:
			out.append("sounds/keeper/%s_%02d.wav" % [id, i + 1])
		return out
	api.sound({"id": "keeper_roar", "subtitle": "CAPTION_KEEPER_ROAR", "files": take.call("keeper_roar", 2), "volume_db": 0.0, "pitch_random": 0.03,
		"priority": 1, "max_distance": 150.0})
	# Its call, and a cue of its own for each kind of attack.
	api.sound({"id": "keeper_call", "subtitle": "CAPTION_KEEPER_CALL", "files": take.call("keeper_call", 1), "volume_db": 0.5,
		"pitch_random": 0.0, "max_voices": 1, "priority": 1, "max_distance": 200.0})
	var warnings := {"keeper_warn_blow": [3, -0.5, "CAPTION_KEEPER_WARN_BLOW"], "keeper_warn_spout": [2, -2.5, "CAPTION_KEEPER_WARN_SPOUT"],
		"keeper_warn_wave": [2, -3.5, "CAPTION_KEEPER_WARN_WAVE"], "keeper_warn_lamp": [1, -4.0, "CAPTION_KEEPER_WARN_LAMP"]}
	for id: String in warnings:
		api.sound({"id": id, "subtitle": warnings[id][2], "files": take.call(id, warnings[id][0]), "volume_db": warnings[id][1],
			"pitch_random": 0.02, "max_voices": 2, "min_interval": 0.1, "priority": 1, "max_distance": 90.0})
	api.sound({"id": "keeper_warn_flare", "subtitle": "CAPTION_KEEPER_WARN_FLARE", "files": take.call("keeper_warn_flare", 2),
		"volume_db": -1.0, "pitch_random": 0.02, "max_voices": 2, "min_interval": 0.1, "priority": 1, "max_distance": 110.0})
	api.sound({"id": "keeper_flare", "files": take.call("keeper_flare", 3), "volume_db": -2.0, "pitch_random": 0.05,
		"max_voices": 4, "min_interval": 0.08, "priority": 1, "max_distance": 110.0})
	api.sound({"id": "keeper_swing", "subtitle": "CAPTION_KEEPER_SWING", "files": take.call("keeper_swing", 3), "volume_db": 0.0, "pitch_random": 0.05,
		"max_voices": 2, "min_interval": 0.1, "priority": 1, "max_distance": 80.0})
	api.sound({"id": "keeper_chain", "subtitle": "CAPTION_KEEPER_CHAIN", "files": take.call("keeper_chain", 3), "volume_db": -1.0, "pitch_random": 0.06,
		"max_voices": 3, "min_interval": 0.08, "priority": 1, "max_distance": 90.0})
	api.sound({"id": "keeper_spout", "subtitle": "CAPTION_KEEPER_SPOUT", "files": take.call("keeper_spout", 3), "volume_db": 0.0, "pitch_random": 0.06,
		"max_voices": 3, "min_interval": 0.08, "priority": 1, "max_distance": 90.0})
	api.sound({"id": "keeper_surge", "subtitle": "CAPTION_KEEPER_SURGE", "files": take.call("keeper_surge", 1), "volume_db": 1.0, "pitch_random": 0.0,
		"priority": 1, "max_distance": 150.0})
	api.sound({"id": "keeper_lamp", "subtitle": "CAPTION_KEEPER_LAMP", "files": take.call("keeper_lamp", 1), "volume_db": -2.0, "pitch_random": 0.02,
		"max_voices": 2, "priority": 1, "max_distance": 120.0})
	api.sound({"id": "keeper_death", "files": take.call("keeper_death", 1), "volume_db": 0.0, "pitch_random": 0.0,
		"priority": 1, "max_distance": 180.0})
	# Its own variation of the boss music (tools/music/compose.py, with the same tempo and length).
	api.music({"id": "music_boss_sea", "track": "boss_sea", "file": "sounds/music/boss_sea.ogg", "bpm": 108.0,
		"beats": 256, "volume_db": -6.0})


## Shapes of its own. `aim` runs on the server before the telegraph is shown: it chooses where the blow falls.
func _shapes() -> void:
	api.attack_shape({"id": "keeper_lane", "outline": _lanes, "aim": _aim_lanes})
	api.attack_shape({"id": "keeper_spouts", "outline": _disc, "aim": _aim_spouts})
	api.attack_shape({"id": "keeper_surge", "outline": _disc, "aim": _aim_surge})
	api.attack_shape({"id": "keeper_maelstrom", "outline": _disc, "draw": KeeperFx.swirl})


func _attacks() -> void:
	# A signal flare, the warm yellow of its lamp.
	api.projectile({"id": "keeper_flare", "speed": 29.0, "radius": 0.4, "life": 3.6, "damage_type": "magical",
		"color": Color(1.0, 0.62, 0.22), "hit_sound": "fireball_impact", "mark": "scorch"})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "keeper_warn_blow", "hit_sound": "boss_slam", "mark": "", "shove": true})
		api.enemy_attack(d)
	# It comes up out of the sea.
	attack.call({"id": "keeper_arrival", "anim": "arrival", "shape": "circle", "radius": 8.0, "damage": 26.0,
		"windup": 3.6, "recover": 1.0, "knock": 13.0, "knock_up": 8.0, "hit_sound": "keeper_surge", "warn_sound": "keeper_call",
		"strike_view": KeeperFx.surfacing})
	# The big claw swept wide in front of it.
	attack.call({"id": "keeper_claw", "anim": "claw", "shape": "cone", "reach": 9.5, "angle": 70.0, "damage": 25.0,
		"windup": 1.0, "recover": 0.7, "cooldown": 3.0, "max_range": 8.5, "knock": 14.0, "knock_up": 6.0,
		"hit_sound": "keeper_swing"})
	# The anchor, flung down a lane and drawn back: whoever stands in the lane is dragged to it.
	attack.call({"id": "keeper_anchor", "anim": "anchor", "shape": "keeper_lane", "damage": 28.0, "windup": 1.4,
		"recover": 0.8, "cooldown": 7.5, "min_range": 5.0, "max_range": 40.0, "knock": -17.0, "knock_up": 5.0,
		"hit_sound": "keeper_chain", "values": {"length": LANE_LENGTH, "width": LANE_WIDTH}, "shove": false,
		"strike_view": KeeperFx.dragged})
	# For whoever is up in the air or far off: signal flares out of its lamp, one after another, each ahead of one who
	# moves, so that nobody hangs in one place.
	attack.call({"id": "keeper_flares", "anim": "beacon", "shape": "volley", "projectile": "keeper_flare",
		"salvos": [1, 1, 1, 1, 1], "duration": 2.0, "muzzle": LAMP, "damage": 8.0, "windup": 1.6, "recover": 0.6,
		"cooldown": 7.5, "min_range": 8.0, "max_range": 75.0, "knock": 3.0, "knock_up": 2.0, "hit_sound": "keeper_flare",
		"shove": false, "warn_sound": "keeper_warn_flare"})
	# The sea bursts up under everybody's feet.
	attack.call({"id": "keeper_spout", "anim": "spout", "shape": "keeper_spouts", "values": {"radius": 2.8}, "damage": 26.0,
		"windup": 1.25, "cooldown": 6.5, "max_range": 60.0, "knock": 3.0, "knock_up": 12.0, "hit_sound": "keeper_spout",
		"recover": 0.5, "strike_view": KeeperFx.spouts, "shove": false, "warn_sound": "keeper_warn_spout"})
	# The ninth wave over all but the dry circles.
	attack.call({"id": "keeper_surge", "anim": "surge", "shape": "keeper_surge", "radius": SURGE_RADIUS, "damage": 32.0,
		"windup": 3.8, "recover": 0.9, "cooldown": 14.0, "max_range": 40.0, "knock": 11.0, "knock_up": 7.0,
		"values": {"radius": SURGE_RADIUS}, "hit_sound": "keeper_surge", "strike_view": KeeperFx.surge,
		"warn_sound": "keeper_warn_wave"})
	# The lamp turns: beams over the arena, to be jumped over.
	attack.call({"id": "keeper_beacon", "anim": "beacon", "shape": "beams", "count": 2, "length": 28.0, "width": 1.3,
		"spin": 50.0, "duration": 4.5, "beam_height": 0.75, "damage": 21.0, "damage_type": "magical", "windup": 1.6,
		"recover": 0.6, "cooldown": 13.0, "max_range": 80.0, "hit_sound": "keeper_lamp", "shove": false,
		"warn_sound": "keeper_warn_lamp"})
	# A maelstrom: the sea drags everybody to it, and breaks over the middle.
	attack.call({"id": "keeper_maelstrom", "anim": "maelstrom", "shape": "keeper_maelstrom", "radius": 7.5,
		"damage": 32.0, "windup": 3.6, "recover": 1.0, "cooldown": 17.0, "max_range": 24.0, "knock": 12.0,
		"knock_up": 10.0, "current": 1.8, "current_radius": 22.0, "hit_sound": "keeper_surge",
		"strike_view": KeeperFx.maelstrom_break, "warn_sound": "keeper_warn_wave"})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "keeper_claws", "enemy_attacks": ["keeper_claw", "keeper_anchor", "keeper_flares"]})
	item.call({"id": "keeper_bilge", "enemy_attacks": ["keeper_spout"]})
	item.call({"id": "keeper_horn", "enemy_attacks": ["keeper_surge"], "stats": {"attack_speed_pct": 10.0}})
	item.call({"id": "keeper_lamp", "enemy_attacks": ["keeper_beacon", "keeper_maelstrom"],
		"stats": {"attack_speed_pct": 20.0, "move_speed_pct": 25.0}})
	# What it leaves behind: the one of its items a player ever holds.
	# "power" by the ruler (docs/balance-units.md): 7.2 chains a minute of 35 over 6 m.
	api.item({"id": DROP, "rarity": "yellow", "power": 5.5, "enemy_allowed": false, "chest_allowed": false,
		"values": {"chance": [12.0, 4.0, "%"], "damage": [35.0, 35.0, ""], "radius": [6.0, 0.0, "UNIT_METRES"]}})


func _keeper() -> void:
	api.enemy({
		"id": ID,
		"health": 4000.0,
		"speed": 2.6,
		"behavior": _walk,
		"attack_range": 6.0,
		"radius": 2.8,
		"height": 9.4,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 220.0,
		"control_resist": 80.0,
		"tide_proof": true,
		"color": Color(0.36, 0.42, 0.5),
		# tools/blender/keeper.py, made as tall as `height`.
		"model": "models/keeper.glb",
		"tracks": "treant_track",
		"death_sound": "keeper_death",
		"death_view": KeeperFx.sinking,
		"boss": {
			# It drags, and has its claw ready for what it has dragged up.
			"nature": {"extra": ["warband_cage", "warband_brine"], "stance": 7.0,
				"chains": {"keeper_anchor": ["keeper_claw", "keeper_maelstrom"], "warband_cage": ["keeper_anchor", "keeper_claw"],
					"keeper_spout": ["keeper_anchor"], "keeper_surge": ["keeper_spout"], "keeper_claw": ["warband_cage"]},
				"against": {
					"navij": {"keeper_beacon": 1.2, "warband_cage": 1.2},
					"hex": {"keeper_anchor": 1.4, "warband_cage": 1.25},
					"ruda": {"warband_brine": 1.4, "keeper_surge": 0.7}}},
			"phases": [
				{"below": 1.0, "items": {"keeper_claws": 1, "keeper_bilge": 1}, "name_key": "PHASE_KEEPER_EBB",
					"tide": {"low": true, "seconds": 3.0}},
				{"below": 0.66, "items": {"keeper_horn": 1}, "name_key": "PHASE_KEEPER_FLOOD",
					"tide": {"above": FLOOD, "seconds": 7.0}},
				{"below": 0.33, "items": {"keeper_lamp": 1}, "name_key": "PHASE_KEEPER_DEAD",
					"tide": {"above": DEAD_WATER, "seconds": 5.0}},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"keeper_anchor": ["keeper_claw", "keeper_maelstrom"],
				"keeper_claw": ["keeper_spout"],
				"keeper_spout": ["keeper_anchor", "keeper_flares"],
				"keeper_surge": ["keeper_spout", "keeper_flares"],
			},
			"arrival": "keeper_arrival",
			# The sea draws back before it rises.
			"arrival_tide": {"low": true, "seconds": 3.0},
			"roar": "keeper_roar",
			"music": "boss_sea",
			"line_key": "ENEMY_DROWNED_KEEPER_LINE",
			"director_rate": 0.25,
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


## A flat circle of `values.radius`, or of the attack's radius.
static func _disc(telegraph: Dictionary) -> PackedVector2Array:
	var radius := float(telegraph.values.get("radius", telegraph.radius))
	var out := PackedVector2Array()
	for i in 40:
		out.append(Vector2.from_angle(TAU * i / 40.0) * radius)
	return out


## A strip per angle of `values.angles` (radians off the way it faces), from just in front of it outwards. `values` are
## already as large as the Keeper (_aim_lanes).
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


## A lane towards each of one player in three, those nearest first.
static func _aim_lanes(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var targets := world.enemy_attacks.aims_at()
	targets.sort_custom(func(a: Array, b: Array) -> bool:
		return from.distance_squared_to(a[1]) < from.distance_squared_to(b[1]))
	var back := Basis(Vector3.UP, float(t.yaw)).inverse()
	var angles: Array = []
	for i in mini(1 + (targets.size() - 1) / 3, targets.size()):
		var d: Vector3 = back * ((targets[i][1] as Vector3) - from)
		var angle := atan2(d.x, -d.z)
		if not angles.any(func(a: float) -> bool: return absf(angle_difference(a, angle)) < 0.3):
			angles.append(angle)
	t.values.angles = angles if not angles.is_empty() else [0.0]
	t.values.length = float(t.values.length) * float(t.size)
	t.values.width = float(t.values.width) * float(t.size)


## Under every player, and a few more round the Keeper.
static func _aim_spouts(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var points: Array = []
	var targets := world.enemy_attacks.aims_at()
	for target: Array in targets:
		points.append(_ground(world, target[1]))
	for i in 2 + targets.size() / 2:
		var p := from + Vector3.FORWARD.rotated(Vector3.UP, world.rng.randf() * TAU) \
			* world.rng.randf_range(6.0 * float(t.size), 16.0)
		points.append(_ground(world, world.level.clamp_inside(p)))
	t.points = points


## The dry circles of the ninth wave: one within reach of every player it could catch, so that one, or eight, can all get
## out; and never fewer than three.
static func _aim_surge(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var radius := float(t.values.radius)
	# Clear of its own feet.
	var clear := (Content.enemies[ID] as EnemyDef).radius * float(t.size) + ISLAND * 0.5
	var safe: Array = []
	for target: Array in world.alive_player_targets():
		var feet: Vector3 = target[1]
		if Vector2(feet.x - from.x, feet.z - from.z).length() > radius + 6.0:
			continue
		if safe.any(func(s: Array) -> bool: return feet.distance_to(s[0]) <= ISLAND + 2.0):
			continue
		safe.append([_island(world, from, feet, 4.0, 7.0, clear, radius), ISLAND])
	while safe.size() < 3:
		var out := from + Vector3.FORWARD.rotated(Vector3.UP, world.rng.randf() * TAU) * 9.0 * float(t.size)
		safe.append([_island(world, from, out, 0.0, 6.0, clear, radius), ISLAND])
	t.safe = safe


## A place `least` to `most` metres from `near`, inside the wave, `clear` metres from the Keeper's middle and on ground a
## body can walk to.
static func _island(world: World, from: Vector3, near: Vector3, least: float, most: float, clear: float,
		radius: float) -> Vector3:
	var best := _ground(world, near)
	for attempt in 8:
		var p := near + Vector3.FORWARD.rotated(Vector3.UP, world.rng.randf() * TAU) * world.rng.randf_range(least, most)
		var off := Vector2(p.x - from.x, p.z - from.z).limit_length(radius - ISLAND)
		if off.length() < clear:
			off = (off.normalized() if off.length() > 0.1 else Vector2.RIGHT) * clear
		p = _ground(world, world.level.clamp_inside(Vector3(from.x + off.x, p.y, from.z + off.y)))
		if absf(p.y - near.y) <= 1.2 and not world.level.is_water(p.x, p.z):
			return p
	return best


static func _ground(world: World, p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


## The Keeper's chain (yellow): a blow may drag the enemies round its target in to it and hurt them.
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
	var e := world.enemies
	var target: int = ctx.target.id
	var at: Vector3 = e.pos[target]
	var points: Array = [e.center_of(target)]
	for i in e.nearest(at, def.value("radius", stacks), 8, [target]):
		var pull := at - e.pos[i]
		pull.y = 0.0
		e.toss(i, pull.limit_length(1.0) * 9.0 + Vector3(0.0, 3.0, 0.0))
		points.append(e.center_of(i))
		Combat.deal(world, ctx.attacker, {"kind": "enemy", "id": i}, def.value("damage", stacks), "magical", 0.0,
			{"source": DROP})
	Combat.deal(world, ctx.attacker, ctx.target, def.value("damage", stacks), "magical", 0.0, {"source": DROP})
	world.push_event(["bosssfx", "keeper_chain", at])
	if points.size() > 1:
		world.push_event(["chain", points])
