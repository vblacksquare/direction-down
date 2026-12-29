extends RefCounted
## The second planet's boss, the Keeper of the Drowned Harbour (Бакенщик): a harbour beacon that walks on the shell and
## legs of a great crab, with a crane's chain and anchor for one of its arms. It still keeps its lamp burning for ships
## that will never come. Its attacks, the items that carry them and the enemy itself, and the item it leaves behind.
## Registered like any mod's content; its visuals are keeper_fx.gd, its rules docs/bosses/drowned_keeper.md.
##
## One fight from full health to none, six abilities: the claw; the anchor flung down a lane, which sticks there while
## the Keeper heaves at it and is then hauled home, dragging along; signal flares it fires while scuttling sideways; the
## sea bursting up underfoot and leaving whirlpools; a beam of its lamp that only old pilings stop, dark under the lamp
## itself; and the ninth wave, which leaves only small dry circles and keeps the sea in for a while.
## Health and blows are counted in docs/rebalance/bosses.md; tools/tests/perf/boss_balance.gd measures bosses.

const KeeperFx := preload("keeper_fx.gd")

const ID := "drowned_keeper"
## The yellow item every living player gets when it falls.
const DROP := "keeper_chain"

## The anchor, metres for one of ordinary size: where it lands from the Keeper's middle (keeper_anim.py throws the
## model's anchor there), where its lane starts and how wide it is, and how far round where it lies a blow reaches: as it
## lands, and as it is hauled home.
const THROW := 12.0
const LANE_FROM := 2.0
const LANE_WIDTH := 3.4
const THROW_HEAD := 2.6
const HAUL_HEAD := 3.8
## The whirlpools a spout leaves: how wide (metres in the game), how long, how often they bite and how many at once
## for the players there are.
const POOL_RADIUS := 4.2
const POOL_TIME := 7.0
const POOL_EVERY := 1.0
const POOLS := 3
## The beam of its lamp, metres for one of ordinary size: dark this near its middle, under the lamp, and lit this far
## out. Half its width and how fast it turns, degrees (the lamp of keeper_anim.py turns as fast), how far behind its
## prey it starts, how long it burns, and how long before it burns the same hero again. It reaches this high.
const DARK := 6.0
const LIGHT := 30.0
const LIGHT_HALF := 7.0
const LIGHT_SPIN := 50.0
const LIGHT_BEHIND := 70.0
const LIGHT_TIME := 5.0
const LIGHT_AGAIN := 1.5
const LIGHT_TOP := 20.0
## The pilings it tears out of the harbour's bed as it takes aim, in metres: how many, how large, and how far from it.
const PILINGS := 5
const PILING := Vector3(2.6, 5.0, 2.6)
const PILING_RING := Vector2(12.0, 19.0)
## The ninth wave sweeps this far round the Keeper, leaving dry circles this wide; then the sea stands this high over
## the ground at the Keeper, waded at 60 % of the speed, for this long.
const SURGE_RADIUS := 24.0
const ISLAND := 3.2
const FLOOD := 0.45
const FLOOD_TIME := 9.0
## Its lamp, metres from its feet.
const LAMP := Vector3(0.0, 7.9, -0.9)

var api: ModApi
## The throw the next haul follows, and who the next pool or flood belongs to: handed to the `aim` of those shapes,
## which runs as they are cast.
var _haul_yaw := 0.0
var _owner: Array = []
## Server: telegraph id of a beam -> the pilings raised for it.
var _pilings: Dictionary = {}
## Server: player -> when they last spent an ability that takes a while to come back.
var _spent: Dictionary = {}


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
	api.on("enemy.telegraph", _raise_pilings)
	api.on("boss.killed", _on_fallen)
	api.on("boss.choose", _choose)
	api.on("ability.used", _on_ability)
	api.on("solid.draw", KeeperFx.draw_piling)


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


## Shapes of its own. `aim` runs on the server before the telegraph is shown: it chooses where the blow falls. `strike`
## adds to the blow, `hold` keeps it up after.
func _shapes() -> void:
	api.attack_shape({"id": "keeper_throw", "outline": _anchored, "aim": _aim_throw, "strike": _begin_haul})
	api.attack_shape({"id": "keeper_haul", "outline": _anchored, "aim": _aim_haul, "draw": KeeperFx.taut})
	api.attack_shape({"id": "keeper_spouts", "outline": _disc, "aim": _aim_spouts, "strike": _leave_pools})
	api.attack_shape({"id": "keeper_pool", "outline": _disc, "aim": _aim_owned, "hold": _churn,
		"draw": KeeperFx.swirl})
	api.attack_shape({"id": "keeper_light", "outline": _nothing, "aim": _aim_light, "hold": _shine,
		"draw": KeeperFx.searchlight})
	api.attack_shape({"id": "keeper_surge", "outline": _disc, "aim": _aim_surge, "strike": _leave_sea})
	api.attack_shape({"id": "keeper_flood", "outline": _nothing, "aim": _aim_owned, "hold": _stand})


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
	# The anchor, flung down a lane: it lands where the model throws it and bites into the ground ...
	attack.call({"id": "keeper_anchor", "anim": "anchor", "shape": "keeper_throw", "damage": 28.0, "windup": 1.4,
		"recover": 0.3, "cooldown": 9.0, "min_range": 5.0, "max_range": 13.0, "knock": 9.0, "knock_up": 6.0,
		"hit_sound": "keeper_chain", "shove": false, "strike_view": KeeperFx.anchored})
	# ... where it stays while the Keeper heaves at it, rooted; then it comes home and drags with it who is in its way.
	# No item gives it: the throw casts it.
	attack.call({"id": "keeper_haul", "anim": "haul", "shape": "keeper_haul", "damage": 24.0, "windup": 1.8,
		"recover": 1.0, "knock": -15.0, "knock_up": 5.0, "hit_sound": "keeper_chain", "shove": false,
		"strike_view": KeeperFx.hauled})
	# For whoever is up in the air or far off: signal flares out of its lamp, one after another, each ahead of one who
	# moves, while it scuttles off to its right.
	attack.call({"id": "keeper_flares", "anim": "flares", "shape": "volley", "projectile": "keeper_flare",
		"salvos": [1, 1, 1, 1, 1], "duration": 2.0, "muzzle": LAMP, "damage": 8.0, "windup": 1.6, "recover": 0.6,
		"cooldown": 7.5, "min_range": 8.0, "max_range": 75.0, "knock": 3.0, "knock_up": 2.0, "hit_sound": "keeper_flare",
		"shove": false, "warn_sound": "keeper_warn_flare", "moves": 0.8})
	# The sea bursts up under everybody's feet, and where it did it goes on turning.
	attack.call({"id": "keeper_spout", "anim": "spout", "shape": "keeper_spouts", "values": {"radius": 2.8}, "damage": 30.0,
		"windup": 1.25, "cooldown": 8.0, "max_range": 60.0, "knock": 3.0, "knock_up": 12.0, "hit_sound": "keeper_spout",
		"recover": 0.5, "strike_view": KeeperFx.spouts, "shove": false, "warn_sound": "keeper_warn_spout"})
	# A whirlpool: nobody's, so the Keeper's size and 30% are written into it.
	attack.call({"id": "keeper_pool", "shape": "keeper_pool", "radius": POOL_RADIUS, "values": {"radius": POOL_RADIUS},
		"damage": 7.0, "windup": 0.7, "recover": 0.0, "duration": POOL_TIME, "current": 2.2, "current_radius": 8.0,
		"hit_sound": "", "warn_sound": "", "shove": false})
	# The lamp turns a beam over the arena, at any height, and only a piling stops it. Under the lamp it is dark.
	attack.call({"id": "keeper_lamp", "anim": "beacon", "shape": "keeper_light", "damage": 30.0, "damage_type": "magical",
		"windup": 2.0, "recover": 1.5, "cooldown": 18.0, "max_range": 30.0, "duration": LIGHT_TIME, "air": true,
		"hit_sound": "keeper_lamp", "shove": false, "warn_sound": "keeper_warn_lamp"})
	# The ninth wave over all but the dry circles.
	attack.call({"id": "keeper_surge", "anim": "surge", "shape": "keeper_surge", "radius": SURGE_RADIUS, "damage": 32.0,
		"windup": 3.8, "recover": 2.0, "cooldown": 28.0, "max_range": 40.0, "knock": 11.0, "knock_up": 7.0,
		"values": {"radius": SURGE_RADIUS}, "hit_sound": "keeper_surge", "strike_view": KeeperFx.surge,
		"warn_sound": "keeper_warn_wave"})
	# The sea it leaves standing: nothing to see but the water, and it goes out again when the time is up.
	attack.call({"id": "keeper_flood", "shape": "keeper_flood", "damage": 0.0, "windup": 0.1, "recover": 0.0,
		"duration": FLOOD_TIME + 1.0, "hit_sound": "", "warn_sound": "", "shove": false})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	var item := func(d: Dictionary) -> void:
		d.merge(own)
		api.item(d)
	item.call({"id": "keeper_claws", "enemy_attacks": ["keeper_claw", "keeper_anchor", "keeper_flares"]})
	item.call({"id": "keeper_bilge", "enemy_attacks": ["keeper_spout"]})
	item.call({"id": "keeper_horn", "enemy_attacks": ["keeper_surge"]})
	item.call({"id": "keeper_lamp", "enemy_attacks": ["keeper_lamp"],
		"stats": {"attack_speed_pct": 10.0, "move_speed_pct": 10.0}})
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
			# It walks by its own behaviour (no "stance"), and has no attacks but its own.
			"nature": {
				"against": {
					"navij": {"keeper_anchor": 1.2, "keeper_lamp": 0.8},
					"hex": {"keeper_anchor": 1.4, "keeper_lamp": 1.2},
					"ruda": {"keeper_flares": 1.3, "keeper_lamp": 1.3, "keeper_surge": 0.8},
					"toll": {"keeper_anchor": 1.2, "keeper_claw": 1.1}}},
			"phases": [
				{"below": 1.0, "items": {"keeper_claws": 1, "keeper_bilge": 1, "keeper_horn": 1, "keeper_lamp": 1}},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind, and its head). The claw waits for whom the haul drags up
			# and for who hid under the lamp; the pools are what the anchor drags into.
			"chains": {
				"keeper_anchor": ["keeper_claw"],
				"keeper_claw": ["keeper_flares"],
				"keeper_spout": ["keeper_anchor"],
				"keeper_lamp": ["keeper_claw", "keeper_spout"],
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


# --- How it behaves ------------------------------------------------------------------------------------------------

## It walks up to its target, and scuttles off to its right while its flares fly. Every blow of its is one of the
## attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.world.enemy_attacks.is_striding(turn.enemy):
		turn.direction = turn.facing.cross(Vector3.UP)
	elif turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true


## "boss.choose": what it notices. A hero who hugs its legs is under the lamp, out of the anchor's way and in the
## claw's; one who hides is got at from below; one who runs round it runs into the spouts, or into the beam if it runs
## against its turning.
func _choose(ctx: Dictionary) -> void:
	if str(ctx.def_id) != ID:
		return
	var world: World = ctx.world
	var e := world.enemies
	var slot := int(ctx.enemy)
	var from := e.pos[slot]
	var size := e.scale_of(slot)
	var scores: Dictionary = ctx.scores
	for id: String in scores:
		var p: Player = world.players.get((ctx.targets as Dictionary).get(id, 0))
		if p == null:
			continue
		var d := p.position - from
		var flat := Vector2(d.x, d.z)
		var close := flat.length() <= DARK * size
		var high := p.position.y - world.level.height_at(p.position.x, p.position.z) > EnemyAttacks.REACH_Y
		var covered := _blocked(world, from + Vector3(0.0, LAMP.y * size, 0.0), p.position + Vector3.UP)
		# How fast it goes round the Keeper, m/s: above 0 the way a yaw grows, as the beam turns.
		var v := p.velocity
		var round_it := Vector2(v.x, v.z).dot(Vector2(flat.y, -flat.x).normalized())
		var spent := world.run_time - float(_spent.get(p.peer_id, -100.0)) < 2.0
		var worth := 1.0
		match id:
			"keeper_claw":
				worth = 1.5 if close else 1.0
			"keeper_anchor":
				worth = 0.4 if close else (1.3 if spent else 1.0)
			"keeper_lamp":
				worth = (0.3 if close else 1.0) * (1.3 if high or round_it < -3.5 else 1.0)
			"keeper_spout":
				worth = (1.6 if covered else 1.0) * (1.3 if absf(round_it) > 3.5 else 1.0)
			"keeper_flares":
				worth = (1.3 if high else 1.0) * (0.5 if covered else 1.0)
			"keeper_surge":
				worth = 1.5  # it is not to be kept waiting once it can be had again
		scores[id] = float(scores[id]) * worth


func _on_ability(ctx: Dictionary) -> void:
	var def: AbilityDef = Content.abilities.get(str(ctx.ability))
	if def and def.cooldown >= 4.0 and (ctx.caster as Dictionary).get("kind", "") == "player":
		_spent[ctx.caster.id] = (ctx.world as World).run_time


# --- Where its blows fall ------------------------------------------------------------------------------------------

## A flat circle of `values.radius`, or of the attack's radius.
static func _disc(telegraph: Dictionary) -> PackedVector2Array:
	var radius := float(telegraph.values.get("radius", telegraph.radius))
	var out := PackedVector2Array()
	for i in 40:
		out.append(Vector2.from_angle(TAU * i / 40.0) * radius)
	return out


## For what is all `hold` and looks.
static func _nothing(_telegraph: Dictionary) -> Array:
	return []


## The lane of the anchor and the round where it lies. `values` are already as large as the Keeper (_anchor_values).
static func _anchored(telegraph: Dictionary) -> Array:
	var half := float(telegraph.values.width) * 0.5
	var near := float(telegraph.values.from)
	var far := float(telegraph.values.throw)
	var head := PackedVector2Array()
	for i in 24:
		head.append(Vector2.from_angle(TAU * i / 24.0) * float(telegraph.values.head) + Vector2(0.0, far))
	return [PackedVector2Array([Vector2(-half, near), Vector2(half, near), Vector2(half, far), Vector2(-half, far)]),
		head]


static func _anchor_values(t: Dictionary, head: float) -> void:
	var size := float(t.size)
	t.values.merge({"from": LANE_FROM * size, "throw": THROW * size, "width": LANE_WIDTH * size, "head": head * size},
		true)


## At the one it is cast at: the lane turns with it (the way the telegraph faces).
func _aim_throw(_world: World, t: Dictionary) -> void:
	_anchor_values(t, THROW_HEAD)


func _aim_haul(_world: World, t: Dictionary) -> void:
	_anchor_values(t, HAUL_HEAD)
	t.yaw = _haul_yaw


## The anchor has bitten: the Keeper sets to hauling it home.
func _begin_haul(world: World, t: Dictionary, slot: int) -> void:
	if slot < 0:
		return
	_haul_yaw = float(t.yaw)
	world.enemy_attacks.cast(Content.enemy_attacks.keeper_haul, slot, world.enemies.pos[slot])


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


## Where the sea burst up under the players it goes on turning (the thinking enemies' spouts leave nothing).
func _leave_pools(world: World, t: Dictionary, slot: int) -> void:
	if slot < 0 or t.attack != "keeper_spout":
		return
	_owner = [slot, world.enemies.gen[slot]]
	for i in mini(mini(world.alive_player_targets().size(), POOLS), (t.points as Array).size()):
		world.enemy_attacks.cast(Content.enemy_attacks.keeper_pool, -1, t.points[i])


## A pool and a flood keep in mind whose they are: they end with them.
func _aim_owned(_world: World, t: Dictionary) -> void:
	t.values.owner = _owner.duplicate()


static func _lives(world: World, telegraph: Dictionary) -> bool:
	var owner: Array = telegraph.values.get("owner", [])
	return owner.size() == 2 and world.enemies.alive[owner[0]] == 1 and world.enemies.gen[owner[0]] == owner[1]


## One tick of a whirlpool: whoever has their feet in it is bitten, now and then.
func _churn(world: World, t: Dictionary, _slot: int, dt: float) -> bool:
	if not _lives(world, t):
		return false
	var def: EnemyAttackDef = Content.enemy_attacks.keeper_pool
	var bitten: Dictionary = t.values.get_or_add("hits", {})
	_cool(bitten, dt, t)
	var middle: Vector3 = t.points[0]
	var sides := world.enemies.sides
	for target: Array in sides.victims(-1, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		if bitten.has(target[0]) or absf(feet.y - middle.y) > def.reach_up \
				or Vector2(feet.x - middle.x, feet.z - middle.z).length() > float(t.values.radius) + sides.width_of(target[0]):
			continue
		bitten[target[0]] = POOL_EVERY
		_deal(world, -1, target[0], def, Vector3.ZERO)
	return true


## The waits of whoever was bitten or burnt run down, and `values.gone` counts the seconds since the blow.
static func _cool(hits: Dictionary, dt: float, t: Dictionary) -> void:
	for peer: int in hits.keys():
		hits[peer] -= dt
		if hits[peer] <= 0.0:
			hits.erase(peer)
	t.values.gone = float(t.values.get("gone", 0.0)) + dt


## A blow of its own, outside the engine's strike.
static func _deal(world: World, slot: int, peer: int, def: EnemyAttackDef, push: Vector3) -> void:
	var attacker := {"kind": "enemy", "id": slot} if slot >= 0 else {"kind": "none", "id": 0}
	var hit := Combat.deal(world, attacker, world.enemies.sides.body(peer), def.damage, def.damage_type, 1.0,
		{"enemy_attack": def.id, "knock": push})
	var p: Player = world.players.get(peer)
	if p and not hit.is_empty() and not hit.cancel and not hit.evaded and not hit.killed:
		p.knock(hit.tags.get("knock", Vector3.ZERO))


## The beam starts behind the one it is cast at, so that it comes at them; the Keeper faces where it starts.
func _aim_light(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var size := float(t.size)
	var targets := world.enemy_attacks.aims_at()
	if not targets.is_empty():
		var near: Vector3 = targets[0][1]
		for target: Array in targets:
			if from.distance_squared_to(target[1]) < from.distance_squared_to(near):
				near = target[1]
		t.yaw = atan2(from.x - near.x, from.z - near.z)
	t.yaw = float(t.yaw) - deg_to_rad(LIGHT_BEHIND)
	t.values.merge({"dark": DARK * size, "light": LIGHT * size, "half": deg_to_rad(LIGHT_HALF),
		"spin": deg_to_rad(LIGHT_SPIN), "time": LIGHT_TIME, "lamp": LAMP.y * size}, true)


## Pilings come up out of the harbour's bed as the lamp takes aim: one within a few steps of every player the beam
## could reach, and more round about.
func _raise_pilings(ctx: Dictionary) -> void:
	if ctx.attack != "keeper_lamp" or ctx.cancel:
		return
	var world: World = ctx.world
	var t: Dictionary = ctx.telegraph
	var from: Vector3 = t.points[0]
	var dark := float(t.values.dark)
	var spots: Array = []
	for target: Array in world.alive_player_targets():
		var d: Vector3 = (target[1] as Vector3) - from
		var away := Vector2(d.x, d.z).length()
		if away <= dark + 1.0 or away > float(t.values.light) or spots.size() >= PILINGS + 3:
			continue
		var out := Vector3(d.x, 0.0, d.z) / away
		var aside := Vector3(-out.z, 0.0, out.x) * (2.5 if world.rng.randf() < 0.5 else -2.5)
		var p := from + out * maxf(away - 3.5, dark) + aside
		if spots.all(func(s: Vector3) -> bool: return s.distance_to(p) > PILING.x * 2.0):
			spots.append(p)
	var turn := world.rng.randf() * TAU
	for i in PILINGS:
		if spots.size() >= PILINGS:
			break
		var a := turn + TAU * i / PILINGS
		var p := from + Vector3(sin(a), 0.0, cos(a)) * world.rng.randf_range(PILING_RING.x, PILING_RING.y)
		if spots.all(func(s: Vector3) -> bool: return s.distance_to(p) > PILING.x * 2.0):
			spots.append(p)
	var cover: Array = []
	var made: Array = []
	for p: Vector3 in spots:
		if world.level.distance_outside(p) > 0.0:
			continue
		p.y = world.level.height_at(p.x, p.z)
		if absf(p.y - from.y) > 2.0:
			continue
		var yaw := world.rng.randf() * TAU
		var center := p + Vector3(0.0, PILING.y * 0.5 - 0.15, 0.0)
		cover.append([center, PILING, yaw])
		var id := world.solids.add({"center": center, "size": PILING, "yaw": yaw, "color": Color(0.24, 0.18, 0.13),
			"data": {"keeper": "piling"}})
		if id >= 0:
			made.append(id)
	t.cover = cover
	_pilings[t.id] = made
	var telegraph: int = t.id
	api.after(float(t.windup) + float(t.active) + 0.6, _sink.bind(world, telegraph))


func _sink(world: World, telegraph: int) -> void:
	if is_instance_valid(world):
		for id: int in _pilings.get(telegraph, []):
			world.solids.remove(id)
	_pilings.erase(telegraph)


func _on_fallen(ctx: Dictionary) -> void:
	if str(ctx.def_id) == ID:
		for telegraph: int in _pilings.keys():
			_sink(ctx.world, telegraph)


## One tick of the beam: it burns whoever it passes over, at any height up to LIGHT_TOP, unless a piling or the level
## stands between them and the lamp.
func _shine(world: World, t: Dictionary, slot: int, dt: float) -> bool:
	if slot < 0:
		return false
	var def: EnemyAttackDef = Content.enemy_attacks.keeper_lamp
	var burnt: Dictionary = t.values.get_or_add("hits", {})
	_cool(burnt, dt, t)
	var from: Vector3 = t.points[0]
	var lamp := from + Vector3(0.0, float(t.values.lamp), 0.0)
	var yaw := float(t.yaw) + float(t.values.spin) * float(t.values.gone)
	var sides := world.enemies.sides
	for target: Array in sides.victims(slot, world.alive_player_targets()):
		var feet: Vector3 = target[1]
		var flat := Vector2(feet.x - from.x, feet.z - from.z)
		var away := flat.length()
		if burnt.has(target[0]) or away < float(t.values.dark) or away > float(t.values.light) \
				or feet.y - from.y > LIGHT_TOP:
			continue
		var width := asin(clampf(sides.width_of(target[0]) / away, 0.0, 1.0))
		if absf(angle_difference(yaw, atan2(-flat.x, -flat.y))) > float(t.values.half) + width:
			continue
		var chest := feet + Vector3(0.0, 1.0 * sides.size_of(target[0]), 0.0)
		if _blocked(world, lamp, chest):
			continue
		burnt[target[0]] = LIGHT_AGAIN
		_deal(world, slot, target[0], def, Vector3.ZERO)
		world.push_event(["bosssfx", def.hit_sound, feet])
	return true


## Whether something of the level, a piling among it, stands between two points.
static func _blocked(world: World, from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	return not world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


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


## The ninth wave has broken: the sea stays over the arena a while.
func _leave_sea(world: World, t: Dictionary, slot: int) -> void:
	if slot < 0:
		return
	_owner = [slot, world.enemies.gen[slot]]
	var at: Vector3 = t.points[0]
	world.call_tide(at.y + FLOOD, 1.5)
	world.enemy_attacks.cast(Content.enemy_attacks.keeper_flood, -1, at)


## The sea it left goes out again, as far as before; without the Keeper it goes back to its own clock.
func _stand(world: World, t: Dictionary, _slot: int, dt: float) -> bool:
	if not _lives(world, t):
		world.release_tide(3.0)
		return false
	t.values.gone = float(t.values.get("gone", 0.0)) + dt
	if float(t.values.gone) < FLOOD_TIME:
		return true
	if world.level.tide:
		world.call_tide(float(world.level.tide.clock.rules.low), 4.0)
	return false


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
