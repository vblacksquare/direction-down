extends RefCounted
## The boss of the Salt Waste, the Salt Colossus (Соляной исполин): a sluice that walks. The ancients set it to hold back
## a water that is long gone. Two great open rings stand where its shoulders would be, its arms hang from them, and it
## wades on two long blades. Its attacks, the items that carry them, the enemy itself and what it leaves behind; its
## visuals are salt_colossus_fx.gd. Registered by salt_fauna.gd.
##
## No phases (docs/bosses/salt_colossus.md): from the first second its blades stab down in turn; a ring is rolled out
## down a lane and comes back by a bow; it drives its arms into the crust, a ring of brine runs out and hardens into walls
## of salt; it closes in with great strides while it throws salt from its rings; its right arm comes off its ring and it
## whirls it round itself on its chain; and it opens the sluice, a torrent out of the empty ring that sweeps the whole
## floor and that only the walls hold back.
## Its blows and what answers them: docs/bosses/salt_colossus.md; its health: docs/rebalance/bosses.md.

const Looks := preload("salt_colossus_fx.gd")

const ID := "salt_colossus"
## The yellow item every living player gets when it falls.
const DROP := "salt_ring"
## The lane a ring rolls down: metres long and wide, and where it begins ahead of its middle, for one of the usual size.
const ROLL_LENGTH := 24.0
const ROLL_WIDTH := 2.6
const ROLL_FROM := 1.6
## Seconds a slowed enemy stays held in the salt of the item.
const HELD := 0.8
## Where its salt leaves from: over its head, clear of its face, metres from its feet for one of the usual size.
const RINGS := Vector3(0.0, 12.8, -0.9)
## What a cast in nobody's name is not given: the boss's own 30%, written into its damage.
const OWN := 1.3

## A wall of salt, metres: wide, tall (a little of it under the ground) and thick.
const WALL := Vector3(6.5, 3.4, 1.6)
const WALL_SUNK := 0.3
## Seconds a wall stands if nothing breaks it, the most that stand at once, and how many one brine leaves for one hero
## (one more for every other, up to WALL_CASTS).
const WALL_LIFE := 40.0
const WALLS_MOST := 6
const WALL_CASTS := 3
## How far from the boss walls grow, metres, how far off a hero's bearing (radians), and how far apart at least.
const WALL_AWAY := Vector2(11.0, 17.0)
const WALL_OFF := 0.6
const WALLS_APART := 6.0
## How far over or under the boss's feet the ground of a wall may be, metres.
const WALL_DROP := 6.0
## A wall is shelter for a hero this near to it, metres: that far is run while the sluice opens.
const SHELTER := 18.0

## The sluice: seconds of one turn of the torrent, metres from the boss it starts beyond (between its legs it passes
## overhead) and reaches to, how high it fills, and how far behind the nearest hero it starts (radians).
const SWEEP := 4.8
const TORRENT := Vector2(7.0, 45.0)
const TORRENT_HIGH := 16.0
const TORRENT_BEHIND := 2.6

## The strides it takes while it throws: seconds into the throw each foot lands (the first as the windup ends, then as in
## its clip "volley_loop"), how long a step is in the air, the shortest and the longest step, metres, how far past its
## hero it goes, and how far to its side the blades come down.
const STRIDES: Array[float] = [1.4, 2.25, 3.1]
const STRIDE_TIME := 0.6
const STRIDE := Vector2(6.0, 9.0)
const STRIDE_PAST := 3.0
const STRIDE_SIDE := 2.2
## A step up or down this high in its way ends the walking.
const STRIDE_DROP := 3.0

## The ring comes back: the bow it may make at most, metres off its lane.
const BOW_MOST := 18.0

var api: ModApi
## Telegraph id of a throw -> {slot, gen, gone, points, dir} (server): the strides under way.
var _strides: Dictionary = {}
## Handed to the `aim` of the cast that is being made (server): which way a wall faces, how far out the ring turns round
## and the middle of its bow, and when a footfall lands.
var _wall_yaw := 0.0
var _bow := Vector2.ZERO
var _footfall := 0.0


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_shapes()
	_attacks()
	_items()
	_colossus()
	Looks.register(api)
	api.on("damage.after", _on_hit)
	api.on("run.tick", _tick)
	api.on("boss.choose", _weigh)
	api.on("enemy.telegraph", _telegraphed)
	api.on("enemy.strike", _struck)
	api.on("boss.killed", _killed)
	api.on("run.started", func(_ctx: Dictionary) -> void: _strides.clear())
	api.on("level.changed", func(_ctx: Dictionary) -> void: _strides.clear())


## The game's own recordings of its bosses, under ids and words of its own.
func _sounds() -> void:
	_sound("salt_call", "guardian", "guardian_call", 1, 0.0, "CAPTION_SALT_CALL",
		{"max_voices": 1, "max_distance": 200.0})
	_sound("salt_roar", "keeper", "keeper_roar", 2, 0.0, "CAPTION_SALT_ROAR", {"max_distance": 150.0})
	for warn: Array in [["salt_warn_blow", "guardian", "guardian_warn_blow", 3, "CAPTION_SALT_WARN_BLOW"],
			["salt_warn_roll", "guardian", "guardian_warn_hurl", 2, "CAPTION_SALT_WARN_ROLL"],
			["salt_warn_jump", "keeper", "keeper_warn_wave", 2, "CAPTION_SALT_WARN_JUMP"],
			["salt_warn_shards", "guardian", "guardian_warn_crack", 2, "CAPTION_SALT_WARN_SHARDS"],
			["salt_warn_sluice", "keeper", "keeper_call", 1, "CAPTION_SALT_WARN_SLUICE"],
			["salt_warn_wall", "guardian", "guardian_warn_fall", 2, "CAPTION_SALT_WALL"]]:
		_sound(warn[0], warn[1], warn[2], warn[3], 0.0, warn[4], {"max_voices": 2, "min_interval": 0.1,
			"max_distance": 100.0, "pitch_random": 0.02})
	_sound("salt_stab", "boss", "boss_slam", 3, 0.0, "CAPTION_SALT_STAB", {"max_voices": 3, "min_interval": 0.1,
		"max_distance": 90.0})
	_sound("salt_roll", "guardian", "guardian_chain", 3, -1.0, "CAPTION_SALT_ROLL", {"max_voices": 2,
		"min_interval": 0.1, "max_distance": 90.0})
	_sound("salt_swing", "boss", "treant_swing", 3, 1.0, "CAPTION_SALT_SWING", {"max_voices": 2, "min_interval": 0.1,
		"max_distance": 90.0})
	_sound("salt_throw", "guardian", "guardian_hurl", 3, -2.0, "", {"max_voices": 3, "min_interval": 0.08,
		"max_distance": 110.0})
	_sound("salt_torrent", "keeper", "keeper_surge", 1, 1.0, "CAPTION_SALT_TORRENT", {"max_voices": 1,
		"max_distance": 180.0})
	_sound("salt_wall", "guardian", "guardian_burst", 3, -3.0, "", {"max_voices": 3, "min_interval": 0.08,
		"max_distance": 90.0})
	_sound("salt_wall_break", "guardian", "guardian_burst", 3, 0.0, "CAPTION_SALT_WALL_BREAK", {"max_voices": 3,
		"min_interval": 0.08, "max_distance": 110.0})
	_sound("salt_death", "guardian", "guardian_death", 1, 0.0, "", {"max_distance": 180.0})


func _sound(id: String, folder: String, from: String, takes: int, volume_db: float, subtitle: String,
		extra: Dictionary) -> void:
	var files: Array = []
	for i in takes:
		files.append("sounds/%s/%s_%02d.wav" % [folder, from, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db, "priority": 1, "pitch_random": 0.04}
	if subtitle != "":
		d.subtitle = subtitle
	d.merge(extra, true)
	api.sound(d)


## Shapes of its own: what is shown is what is hit, but for the torrent, which is drawn by itself as it goes round.
func _shapes() -> void:
	# A ring rolled out along a lane: a step aside beats it.
	api.attack_shape({"id": "salt_roll_lane", "outline": _lane, "strike": _rolled, "drape": true})
	# ... and back by a bow through where its hero stood when it turned round.
	api.attack_shape({"id": "salt_bow", "outline": _bow_lane, "aim": _aim_bow, "strike": _came_back, "drape": true})
	# Where the brine is about to stand up as a wall.
	api.attack_shape({"id": "salt_bar", "outline": _bar, "aim": _aim_bar, "strike": _grow_wall})
	api.attack_shape({"id": "salt_sluice", "outline": _nowhere, "aim": _aim_sluice, "hold": _pour,
		"draw": Looks.field})


## Windups and recoveries are those of its clips (tools/blender/salt_colossus_anim.py).
func _attacks() -> void:
	# A lump of salt off a ring: it breaks into a small burst.
	api.projectile({"id": "salt_shard", "speed": 30.0, "gravity": 6.0, "radius": 0.5, "life": 6.0, "splash_radius": 1.5,
		"color": Color(0.66, 0.62, 0.54), "shape": "rock", "glow": 0.0, "hit_sound": "boulder_impact"})
	var attack := func(d: Dictionary) -> void:
		d.merge({"warn_sound": "salt_warn_blow", "hit_sound": "salt_stab", "mark": "", "shove": true})
		api.enemy_attack(d)
	# It comes up out of the crust and brings both arms down on it.
	attack.call({"id": "salt_arrival", "anim": "arrival", "shape": "circle", "radius": 6.0, "damage": 24.0,
		"windup": 3.6, "recover": 1.0, "knock": 13.0, "knock_up": 8.0, "warn_sound": "salt_call",
		"strike_view": Looks.arrival})
	# A blade drawn up high and driven down where the nearest one stands: the right leg, then the left.
	for side: String in ["r", "l"]:
		attack.call({"id": "salt_stab_" + side, "anim": "stab_" + side, "shape": "circle", "at": "target",
			"radius": 2.4, "damage": 25.0, "windup": 1.1, "recover": 0.8, "cooldown": 5.0, "max_range": 11.0,
			"knock": 9.0, "knock_up": 6.0, "strike_view": Looks.stab})
	# The ring of its right shoulder rolled out. It stands without it, open, until the ring is back.
	attack.call({"id": "salt_roll", "anim": "roll", "shape": "salt_roll_lane", "length": ROLL_LENGTH,
		"width": ROLL_WIDTH, "damage": 32.0, "windup": 1.5, "recover": 2.4, "cooldown": 9.0, "min_range": 6.0,
		"max_range": 23.0, "knock": 13.0, "knock_up": 5.0, "warn_sound": "salt_warn_roll", "hit_sound": "salt_roll",
		"strike_view": Looks.roll, "shove": false})
	# (In nobody's name, so its damage has the boss's 30% written into it.)
	attack.call({"id": "salt_roll_back", "shape": "salt_bow", "length": ROLL_LENGTH, "width": ROLL_WIDTH,
		"damage": 25.0 * OWN, "windup": 1.3, "recover": 0.0, "cooldown": 0.0, "max_range": 90.0, "knock": 12.0,
		"knock_up": 5.0, "warn_sound": "salt_warn_roll", "hit_sound": "salt_roll", "warn_view": Looks.turning,
		"strike_view": Looks.roll_back, "shove": false})
	# Both arms into the crust: the brine bursts out ahead and runs on as a ring, to be jumped over, and leaves walls.
	attack.call({"id": "salt_brine", "anim": "brine", "shape": "wave", "reach": 6.0, "radius": 4.0, "damage": 32.0,
		"wave_damage": 20.0, "length": 18.0, "width": 1.4, "height": 0.9, "duration": 2.0, "windup": 1.4, "recover": 0.8,
		"cooldown": 12.0, "max_range": 40.0, "knock": 12.0, "knock_up": 8.0, "warn_sound": "salt_warn_jump",
		"strike_view": Looks.brine, "wave_view": Looks.brine_wave})
	attack.call({"id": "salt_crystal", "shape": "salt_bar", "damage": 10.0 * OWN, "windup": 1.6, "recover": 0.0,
		"cooldown": 0.0, "max_range": 90.0, "knock": 5.0, "knock_up": 7.0, "warn_sound": "salt_warn_wall",
		"hit_sound": "salt_wall", "warn_view": Looks.pooling, "shove": false,
		"values": {"width": WALL.x, "depth": WALL.z}})
	# Salt thrown from the rings, three times over, at everybody, up in the air too; the boss comes on in great strides
	# meanwhile (_tick).
	attack.call({"id": "salt_volley", "anim": "volley", "shape": "volley", "projectile": "salt_shard",
		"salvos": [2, 3, 2], "duration": 2.0, "spread": 8.0, "lead": 1.0, "muzzle": RINGS, "damage": 10.0, "windup": 1.4,
		"recover": 0.7, "cooldown": 9.0, "min_range": 0.0, "max_range": 70.0, "knock": 6.0, "knock_up": 3.0,
		"moves": 0.3, "warn_sound": "salt_warn_shards", "hit_sound": "salt_throw", "shove": false})
	# Where a blade comes down on its way. (In nobody's name as well.)
	attack.call({"id": "salt_footfall", "shape": "circle", "radius": 2.0, "damage": 25.0 * OWN, "windup": 1.4,
		"recover": 0.0, "cooldown": 0.0, "max_range": 90.0, "knock": 11.0, "knock_up": 7.0, "warn_sound": "",
		"strike_view": Looks.stab})
	# The loose arm, whirled round on its chain low over the crust as it walks on.
	attack.call({"id": "salt_swing", "anim": "swing", "shape": "circle", "radius": 7.5, "height": 1.4, "damage": 32.0,
		"windup": 1.7, "recover": 1.5, "cooldown": 10.0, "max_range": 8.0, "knock": 16.0, "knock_up": 7.0,
		"moves": 0.5, "warn_sound": "salt_warn_jump", "hit_sound": "salt_swing", "strike_view": Looks.swing})
	# The signature: the sluice opens.
	attack.call({"id": "salt_sluice", "anim": "sluice", "shape": "salt_sluice", "damage": 32.0, "windup": 3.0,
		"duration": 5.0, "recover": 2.5, "cooldown": 26.0, "max_range": 45.0, "knock": 17.0, "knock_up": 7.0,
		"air": true, "reach_up": TORRENT_HIGH, "grows": false, "warn_sound": "salt_warn_sluice",
		"hit_sound": "salt_torrent", "strike_view": Looks.torrent, "shove": false,
		"values": {"inner": TORRENT.x, "far": TORRENT.y, "sweep": SWEEP, "behind": TORRENT_BEHIND}})


## Its abilities are items of its own: whoever else holds one strikes as it does.
func _items() -> void:
	var item := func(d: Dictionary) -> void:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	item.call({"id": "salt_blades", "enemy_attacks": ["salt_stab_r", "salt_stab_l", "salt_volley"]})
	item.call({"id": "salt_wheel", "enemy_attacks": ["salt_roll"]})
	item.call({"id": "salt_sluice", "enemy_attacks": ["salt_brine", "salt_sluice"]})
	item.call({"id": "salt_loose", "enemy_attacks": ["salt_swing"]})
	# What it leaves behind: the one of its items a player ever holds.
	# "power" by the ruler (docs/balance-units.md): 7.2 bursts a minute of 30 over 5 m.
	api.item({"id": DROP, "rarity": "yellow", "power": 4.4, "enemy_allowed": false, "chest_allowed": false,
		"values": {"chance": [12.0, 4.0, "%"], "damage": [30.0, 30.0, ""], "radius": [5.0, 0.0, "UNIT_METRES"]}})


func _colossus() -> void:
	api.enemy({
		"id": ID,
		"health": 4000.0,
		"speed": 2.4,
		"behavior": _walk,
		"attack_range": 6.0,
		"radius": 2.6,
		"height": 12.0,
		"stats": {"size_pct": 50.0, "damage_pct": 30.0},  # half as large again, its blows with it
		"cost": 0.0,
		"weight": 0.0,
		"gold": 220.0,
		"control_resist": 80.0,
		"tide_proof": true,
		"color": Color(1.0, 0.68, 0.2),
		# tools/blender/salt_colossus.py, made as tall as `height`.
		"model": "models/salt_colossus.glb",
		"tracks": "treant_track",
		"death_sound": "salt_death",
		"death_view": Looks.fall,
		# Worn down, its right arm hangs off its ring on the chain ("idle@2" and "walk@2"): wear, nothing more.
		"bearings": [0.35],
		"charge": {"rest": [0.35, 1.0], "peak": 2.4},
		"boss": {
			"phases": [
				{"below": 1.0, "items": {"salt_blades": 1, "salt_wheel": 1, "salt_sluice": 1, "salt_loose": 1}},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind): walls and then the sluice, its arm after it has closed in.
			"chains": {
				"salt_stab_r": ["salt_stab_l", "salt_swing"],
				"salt_stab_l": ["salt_stab_r", "salt_swing"],
				"salt_roll": ["salt_stab_r", "salt_volley"],
				"salt_volley": ["salt_stab_r", "salt_swing"],
				"salt_brine": ["salt_sluice", "salt_roll"],
			},
			"nature": {
				"against": {
					"navij": {"salt_swing": 1.2, "salt_roll": 1.15},
					"hex": {"salt_volley": 1.3, "salt_roll": 1.2},
					"ruda": {"salt_volley": 1.5},
					"toll": {"salt_swing": 1.25, "salt_stab_r": 1.15, "salt_stab_l": 1.15}}},
			# Its planet and no other: a boss that says none waits on the first.
			"planets": ["salt_waste"],
			"arrival": "salt_arrival",
			"roar": "salt_roar",
			"music": "boss",
			"line_key": "ENEMY_SALT_COLOSSUS_LINE",
			"director_rate": 0.25,
			"drops": {DROP: 1},
			"finale": "evacuation",
		},
	})


## It walks up to its target; every blow of its is one of the attacks above, shown before it lands. While it strides it
## faces the way it goes, and while the sluice pours, the way the torrent does.
func _walk(turn: EnemyTurn) -> bool:
	if float(turn.memory.get("salt_pours", -1.0)) >= turn.world.run_time - 0.1:
		turn.facing = PlayerMotor.aim_dir(turn.world.enemies.yaw[turn.enemy], 0.0)
		return true
	turn.facing = turn.to_target()
	for stride: Dictionary in _strides.values():
		if stride.slot == turn.enemy:
			turn.facing = stride.dir
			return true
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true


## The lane of the rolled ring: a strip from just before its feet, its far end rounded as the ring is.
static func _lane(telegraph: Dictionary) -> Array:
	var half := float(telegraph.width) * 0.5
	var far := float(telegraph.length)
	var near := ROLL_FROM * float(telegraph.get("size", 1.0))
	return [PackedVector2Array([Vector2(-half, near), Vector2(half, near), Vector2(half, far - half * 0.8),
		Vector2(half * 0.55, far), Vector2(-half * 0.55, far), Vector2(-half, far - half * 0.8)])]


static func _nowhere(_telegraph: Dictionary) -> Array:
	return []


static func _ground(world: World, p: Vector3) -> Vector3:
	return Vector3(p.x, world.level.height_at(p.x, p.z), p.z)


## The yaw that faces from one place to another; forward is -Z.
static func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


## The living hero nearest to `from`, [peer, feet], [] without one.
static func _nearest_hero(world: World, from: Vector3) -> Array:
	var best: Array = []
	for target: Array in world.alive_player_targets():
		if best.is_empty() or _flat(from, target[1]) < _flat(from, best[1]):
			best = target
	return best


static func _is_colossus(world: World, slot: int) -> bool:
	var e := world.enemies
	return slot >= 0 and e.alive[slot] == 1 and e.defs[e.etype[slot]].id == ID


## A cast of this boss's in nobody's name: it outlives the attack that made it, and dies with the boss.
func _cast_loose(world: World, id: String, owner: int, from: Vector3, size: float) -> Dictionary:
	if not world.enemy_attacks.cast(Content.enemy_attacks[id], -1, from, size):
		return {}
	var telegraph: Dictionary = world.enemy_attacks.casts.back().telegraph
	telegraph.values.owner = owner
	return telegraph


# --- The ring, out and back (server) ----------------------------------------------------------------------------------

## The ring has rolled out: it breaks any wall in its way, and turns round for home by a bow through where the hero
## nearest the lane stands now.
func _rolled(world: World, t: Dictionary, enemy: int) -> void:
	var from: Vector3 = t.points[0]
	var ahead := PlayerMotor.aim_dir(float(t.yaw), 0.0)
	_break_along(world, [from + ahead * ROLL_FROM, from + ahead * float(t.length)], float(t.width) * 0.5)
	if enemy < 0 or world.enemies.alive[enemy] == 0:
		return
	var right := ahead.cross(Vector3.UP)
	var size := float(t.get("size", 1.0))
	var far := float(t.length)
	var near := ROLL_FROM * size
	var hero := _nearest_hero(world, from + ahead * far * 0.5)
	_bow = Vector2(float(t.yaw), 0.0)
	if not hero.is_empty():
		var off: Vector3 = (hero[1] as Vector3) - from
		# The bow passes through them: the middle point of a curve that runs home evenly.
		var u := clampf((far - off.dot(ahead)) / maxf(far - near, 1.0), 0.2, 0.8)
		_bow.y = clampf(off.dot(right) / (2.0 * u * (1.0 - u)), -BOW_MOST, BOW_MOST)
	_cast_loose(world, "salt_roll_back", enemy, from, size)


## (The lane it went out by, whatever the cast that brings it back would have faced.)
func _aim_bow(_world: World, t: Dictionary) -> void:
	t.yaw = _bow.x
	t.values.bend = _bow.y


static func _bow_lane(t: Dictionary) -> Array:
	var half := float(t.width) * 0.5
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	const STEPS := 16
	for i in STEPS + 1:
		var at := Looks.bow_at(t, float(i) / STEPS, ROLL_FROM)
		var on := Looks.bow_at(t, minf(float(i) / STEPS + 0.02, 1.02), ROLL_FROM) \
			- Looks.bow_at(t, maxf(float(i) / STEPS - 0.02, -0.02), ROLL_FROM)
		var side := Vector2(-on.y, on.x).normalized() * half
		right.append(at + side)
		left.append(at - side)
	left.reverse()
	right.append_array(left)
	return [right]


func _came_back(world: World, t: Dictionary, _enemy: int) -> void:
	var turn := Basis(Vector3.UP, float(t.yaw))
	var way: Array = []
	for i in 9:
		var p := Looks.bow_at(t, i / 8.0, ROLL_FROM)
		way.append((t.points[0] as Vector3) + turn * Vector3(p.x, 0.0, -p.y))
	_break_along(world, way, float(t.width) * 0.5)


# --- The walls of salt ------------------------------------------------------------------------------------------------

## Whether a wall is between `origin` and somebody with their feet at `feet`: nothing of the torrent gets there.
static func sheltered(standing: Array, origin: Vector3, feet: Vector3) -> bool:
	var to := Vector2(feet.x - origin.x, feet.z - origin.z)
	var away := to.length()
	if away < 0.1:
		return false
	for wall: Dictionary in standing:
		var center: Vector3 = wall.center
		var size: Vector3 = wall.size
		# Over the top of it nobody is behind it.
		if feet.y > center.y + size.y * 0.5 - 0.8:
			continue
		# (A body's width past its ends is still behind it.)
		var box := [center, size + Vector3(0.6, 0.0, 0.0), wall.yaw]
		if EnemyAttacks.beam_reach([box], origin, to / away, away, center.y) < away - 0.05:
			return true
	return false


static func _bar(t: Dictionary) -> Array:
	var half := Vector2(float(t.values.width), float(t.values.depth)) * 0.5
	return [PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y),
		Vector2(-half.x, half.y)])]


func _aim_bar(_world: World, t: Dictionary) -> void:
	t.yaw = _wall_yaw


## Where the brine leaves its walls: one by each hero, off their bearing so that it has to be gone to, and others round
## about, up to WALL_CASTS for one hero and one more for every other.
func _crystallise(world: World, slot: int) -> void:
	var from := _ground(world, world.enemies.pos[slot])
	var heroes := world.alive_player_targets()
	var wanted: Array = []  # [yaw, metres]
	for target: Array in heroes.slice(0, 4):
		var off := WALL_OFF * (1.0 if world.rng.randf() < 0.5 else -1.0)
		var away := clampf(_flat(from, target[1]) * 0.75, WALL_AWAY.x, WALL_AWAY.y)
		wanted.append([_yaw_to(from, target[1]) + off, away])
	var first: float = wanted[0][0] if not wanted.is_empty() else world.rng.randf() * TAU
	for k in [2.3, -2.3, PI, 1.2, -1.2]:
		wanted.append([first + k, world.rng.randf_range(WALL_AWAY.x, WALL_AWAY.y)])
	var most := mini(WALL_CASTS + maxi(heroes.size() - 1, 0), WALLS_MOST - 1)
	var taken: Array = Looks.walls(world).map(func(s: Dictionary) -> Vector3: return s.center)
	var made := 0
	for spot: Array in wanted:
		if made >= most:
			break
		var at := from + PlayerMotor.aim_dir(float(spot[0]), 0.0) * float(spot[1])
		if world.level.distance_outside(at) > 0.0 or world.level.is_water(at.x, at.z):
			continue
		at = _ground(world, at)
		# (It may stand on a mound or a rock of the flat, a few metres over the floor the walls grow on.)
		if absf(at.y - world.enemies.pos[slot].y) > WALL_DROP or taken.any(func(p: Vector3) -> bool: return _flat(p, at) < WALLS_APART):
			continue
		_wall_yaw = float(spot[0])
		if not _cast_loose(world, "salt_crystal", slot, at, 1.0).is_empty():
			taken.append(at)
			made += 1


## The brine stands up as a wall.
func _grow_wall(world: World, t: Dictionary, _enemy: int) -> void:
	var at: Vector3 = t.points[0]
	at.y = world.level.height_at(at.x, at.z)
	var standing := Looks.walls(world)
	while standing.size() >= WALLS_MOST:
		var old: Dictionary = standing.pop_front()
		_break(world, old)
	world.solids.add({"center": at + Vector3(0.0, WALL.y * 0.5 - WALL_SUNK, 0.0), "size": WALL, "yaw": float(t.yaw),
		"color": Looks.SALT, "data": {"salt_wall": true, "owner": int(t.values.get("owner", -1)), "born": world.run_time}})


func _break(world: World, wall: Dictionary) -> void:
	var at := Vector3(wall.center.x, wall.center.y - wall.size.y * 0.5 + WALL_SUNK, wall.center.z)
	world.solids.remove(wall.id)
	world.push_event(["bosssfx", "salt_wall_break", at])
	world.push_event(["vfx", "salt_wall_break", at, {"yaw": wall.yaw}])


## Breaks every wall within `reach` metres of the line through `way`.
func _break_along(world: World, way: Array, reach: float) -> void:
	for wall: Dictionary in Looks.walls(world):
		var c := Vector2(wall.center.x, wall.center.z)
		for i in way.size():
			var a := Vector2(way[i].x, way[i].z)
			var b := Vector2(way[maxi(i - 1, 0)].x, way[maxi(i - 1, 0)].z)
			if Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) <= reach + wall.size.x * 0.4:
				_break(world, wall)
				break


# --- The sluice (server) ----------------------------------------------------------------------------------------------

## The torrent starts behind the nearest hero, one way or the other, so that there is time to get behind a wall.
func _aim_sluice(world: World, t: Dictionary) -> void:
	var from: Vector3 = t.points[0]
	var hero := _nearest_hero(world, from)
	var way := 1.0 if world.rng.randf() < 0.5 else -1.0
	var at_them := float(t.yaw) if hero.is_empty() else _yaw_to(from, hero[1])
	t.yaw = wrapf(at_them - way * TORRENT_BEHIND, -PI, PI)
	t.values.way = way


## One tick of the torrent: the boss turns with it, whoever it passes over is hit once unless a wall is between, and the
## walls it has passed give way.
func _pour(world: World, t: Dictionary, enemy: int, dt: float) -> bool:
	var def: EnemyAttackDef = Content.enemy_attacks[t.attack]
	var gone := float(t.get("gone", 0.0)) + dt
	t.gone = gone
	var way := float(t.values.way)
	var from := float(t.yaw)
	var turned := Looks.swept(t, gone)
	var origin: Vector3 = t.points[0]
	if enemy >= 0:
		world.enemies.yaw[enemy] = wrapf(from + way * turned, -PI, PI)
		world.enemies.memories[enemy]["salt_pours"] = world.run_time
	var seen: Dictionary = t.get_or_add("seen", {})  # code -> radians the torrent still had to go, a tick ago
	var standing := Looks.walls(world)
	var sides := world.enemies.sides
	for target: Array in sides.victims(enemy, world.alive_player_targets()):
		var code: int = target[0]
		var feet: Vector3 = target[1]
		var left := wrapf(wrapf(way * (_yaw_to(origin, feet) - from), 0.0, TAU) - turned, -PI, PI)
		var before := float(seen.get(code, absf(left)))
		seen[code] = left
		if not (before > 0.0 and left <= 0.0 and before - left < PI):
			continue
		var away := _flat(origin, feet)
		# (How far they are over the floor, however high it is standing itself: the water comes down.)
		var rise := feet.y - minf(world.level.height_at(feet.x, feet.z), origin.y)
		if away < float(t.values.inner) or away > float(t.values.far) or rise > def.reach_up \
				or sheltered(standing, origin, feet):
			continue
		var out := Vector3(feet.x - origin.x, 0.0, feet.z - origin.z).normalized()
		var push := out * def.knock + Vector3(0.0, def.knock_up, 0.0)
		var by := {"kind": "enemy", "id": enemy} if enemy >= 0 else {"kind": "none", "id": 0}
		var hit := Combat.deal(world, by, sides.body(code), def.damage, def.damage_type, 1.0,
			{"enemy_attack": def.id, "knock": push})
		var p: Player = world.players.get(code)
		if p and not hit.is_empty() and not hit.cancel and not hit.evaded and not hit.killed:
			p.knock(hit.tags.get("knock", Vector3.ZERO))
	var over := gone >= def.duration - dt * 0.5
	for wall: Dictionary in standing:
		var away := _flat(origin, wall.center)
		var half := atan(wall.size.x * 0.5 / maxf(away, 1.0))
		var at := wrapf(way * (_yaw_to(origin, wall.center) - from), 0.0, TAU)
		if away <= float(t.values.far) and (turned > at + half + 0.1 or over):
			_break(world, wall)
	return not over


# --- The strides (server) ---------------------------------------------------------------------------------------------

## Sixty times a second: the strides under way, and the walls it walks into or that have stood too long.
func _tick(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var casts := world.enemy_attacks.casts
	var live: Dictionary = {}
	for c: Dictionary in casts.duplicate():
		if c.def.id != "salt_volley" or not _is_colossus(world, c.slot) or c.gen != world.enemies.gen[c.slot]:
			continue
		var id: int = c.telegraph.id
		live[id] = true
		if not _strides.has(id):
			_set_out(world, c)
	for id: int in _strides.keys():
		var stride: Dictionary = _strides[id]
		if not live.has(id):
			_strides.erase(id)
			continue
		_stride(world, stride, float(ctx.delta))
	for wall: Dictionary in Looks.walls(world):
		var owner := int(wall.data.owner)
		if world.run_time - float(wall.data.born) >= WALL_LIFE:
			_break(world, wall)
		elif owner >= 0 and world.enemies.alive[owner] == 1 \
				and _flat(world.enemies.pos[owner], wall.center) < world.enemies.radius_of(owner) + 1.0:
			_break(world, wall)


## The throw has begun: the three steps are chosen, straight at its hero and past them, and each blade's fall is shown,
## unless every hero is too high up for a blade to matter.
func _set_out(world: World, c: Dictionary) -> void:
	var slot: int = c.slot
	var from := world.enemies.pos[slot]
	var gone := float(c.telegraph.windup) - float(c.time)
	var hero := _nearest_hero(world, from)
	var goal: Vector3 = from + PlayerMotor.aim_dir(world.enemies.yaw[slot], 0.0) * STRIDE.x if hero.is_empty() \
		else hero[1]
	var to := Vector3(goal.x - from.x, 0.0, goal.z - from.z)
	var dir := to.normalized() if to.length() > 1.0 else PlayerMotor.aim_dir(world.enemies.yaw[slot], 0.0)
	var step := clampf((to.length() + STRIDE_PAST) / STRIDES.size(), STRIDE.x, STRIDE.y)
	var right := dir.cross(Vector3.UP)
	var points: Array = [from]
	var grounded := world.alive_player_targets().any(func(target: Array) -> bool:
		return not world.enemy_attacks.is_up(target[1]))
	for k in STRIDES.size():
		var last: Vector3 = points.back()
		var next := world.level.clamp_inside(last + dir * step)
		next = _ground(world, next)
		if absf(next.y - last.y) > STRIDE_DROP or world.level.distance_outside(last + dir * step) > 0.0:
			next = last
		points.append(next)
		if not grounded:
			continue
		var blade := next + right * STRIDE_SIDE * (1.0 if k % 2 == 0 else -1.0)
		_footfall = maxf(STRIDES[k] - gone, 0.3)
		_cast_loose(world, "salt_footfall", slot, blade, world.enemies.scale_of(slot))
		_footfall = 0.0
	_strides[c.telegraph.id] = {"slot": slot, "gen": c.gen, "gone": gone, "points": points, "dir": dir}


func _stride(world: World, stride: Dictionary, dt: float) -> void:
	var e := world.enemies
	var slot: int = stride.slot
	var before := float(stride.gone)
	stride.gone = before + dt * e.time_of(slot)
	if e.fx_stun[slot] == 1:
		return
	var points: Array = stride.points
	for k in STRIDES.size():
		var lifts := STRIDES[k] - STRIDE_TIME
		if stride.gone <= lifts or before >= STRIDES[k]:
			continue
		var share := clampf((float(stride.gone) - lifts) / STRIDE_TIME, 0.0, 1.0)
		var at: Vector3 = (points[k] as Vector3).lerp(points[k + 1], smoothstep(0.0, 1.0, share))
		for wall: Dictionary in Looks.walls(world):
			if _flat(at, wall.center) < e.radius_of(slot) + 1.0:
				_break(world, wall)
		e.pos[slot] = _ground(world, at)
		e.vel[slot] = Vector3.ZERO


## A footfall is shown for as long as its step takes.
func _telegraphed(ctx: Dictionary) -> void:
	if ctx.attack == "salt_footfall" and _footfall > 0.0:
		ctx.telegraph.windup = _footfall


## A blade, or the arm on its chain, takes the walls it lands on; the brine, once it has struck, leaves new ones.
func _struck(ctx: Dictionary) -> void:
	var world: World = ctx.world
	match str(ctx.attack):
		"salt_stab_r", "salt_stab_l", "salt_footfall", "salt_swing":
			var t: Dictionary = ctx.telegraph
			_break_along(world, [t.points[0]], float(t.radius) - 1.5)
		"salt_brine":
			if int(ctx.enemy) >= 0 and world.enemies.alive[ctx.enemy] == 1:
				_crystallise(world, ctx.enemy)


## It falls: what it left behind goes with it.
func _killed(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot := int(ctx.enemy)
	for c: Dictionary in world.enemy_attacks.casts.duplicate():
		if c.slot < 0 and str(c.def.id).begins_with("salt_") and int(c.telegraph.values.get("owner", -1)) == slot:
			world.enemy_attacks.end_casts_of(-1, c.telegraph.id)
	for wall: Dictionary in Looks.walls(world):
		if int(wall.data.owner) == slot:
			_break(world, wall)


# --- What it reads off its heroes -------------------------------------------------------------------------------------

## Whether every hero has a wall, standing or still pooling, near enough to get behind before the torrent comes round.
func _shelters(world: World, slot: int) -> bool:
	var places: Array = Looks.walls(world).map(func(s: Dictionary) -> Vector3: return s.center)
	for c: Dictionary in world.enemy_attacks.casts:
		if c.def.id == "salt_crystal" and int(c.telegraph.values.get("owner", -1)) == slot:
			places.append(c.telegraph.points[0])
	var from := world.enemies.pos[slot]
	places = places.filter(func(p: Vector3) -> bool: return _flat(from, p) > TORRENT.x)
	return not places.is_empty() and world.alive_player_targets().all(func(target: Array) -> bool:
		return places.any(func(p: Vector3) -> bool: return _flat(p, target[1]) <= SHELTER))


## Hook "boss.choose", on top of what its mind makes of each attack: the sluice only where there is shelter from it, and
## then soon; more salt and strides at whoever flies; the ring at whoever hides behind a wall; the arm at whoever hugs
## its legs; brine and strides at whoever runs round it; the heavy ones at whoever has just spent what gets them away.
func _weigh(ctx: Dictionary) -> void:
	if ctx.def_id != ID:
		return
	var world: World = ctx.world
	var slot := int(ctx.enemy)
	var scores: Dictionary = ctx.scores
	if scores.has("salt_sluice"):
		if _shelters(world, slot):
			scores.salt_sluice = float(scores.salt_sluice) * 3.0
		else:
			scores.erase("salt_sluice")
	var from := world.enemies.pos[slot]
	var standing := Looks.walls(world)
	for id: String in scores.keys():
		var p: Player = world.players.get(int(ctx.targets.get(id, 0)))
		if p == null:
			continue
		var by := 1.0
		var to := Vector3(p.position.x - from.x, 0.0, p.position.z - from.z)
		var round_it := absf(p.velocity.x * to.z - p.velocity.z * to.x) / maxf(to.length(), 1.0)
		if id == "salt_volley" and world.enemy_attacks.is_up(p.position):
			by *= 1.8
		if (id == "salt_roll" or id == "salt_volley") and sheltered(standing, from, p.position):
			by *= 1.7
		if to.length() < 8.0:
			by *= 1.5 if id == "salt_swing" else (1.2 if id.begins_with("salt_stab") else 1.0)
		if round_it > 4.5 and (id == "salt_brine" or id == "salt_volley"):
			by *= 1.3
		if (id == "salt_roll" or id == "salt_swing") \
				and p.ability_state.values().any(func(s: Array) -> bool: return int(s[0]) == 0 and float(s[1]) > 2.0):
			by *= 1.25
		if id == "salt_brine" and standing.size() >= WALL_CASTS:
			by *= 0.6
		scores[id] = float(scores[id]) * by


## The ring of salt (yellow): a blow may break salt out round its target, which hurts those there and holds them a moment.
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
	var around: Array = e.nearest(at, def.value("radius", stacks), 8, [target])
	around.append(target)
	for i: int in around:
		if not world.boss_fight.is_boss(i):
			e.rooted[i] = maxf(e.rooted[i], HELD)
		Combat.deal(world, ctx.attacker, {"kind": "enemy", "id": i}, def.value("damage", stacks), "magical", 0.0,
			{"source": DROP})
	world.push_event(["bosssfx", "boulder_impact", at])
