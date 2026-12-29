extends RefCounted
## The boss of the Salt Waste, the Salt Colossus (Соляной исполин): a sluice that walks. The ancients set it to hold back
## a water that is long gone. Two great open rings stand where its shoulders would be, its arms hang from them, and it
## wades on two long blades. Its attacks, the items that carry them, the enemy itself and what it leaves behind; its
## visuals are salt_colossus_fx.gd. Registered by salt_fauna.gd.
##
## Three phases by health. "The sluice is shut": its blades stab down in turn, a ring is rolled out down a lane, and salt
## is thrown from the rings at those up in the air or far off. "Brine": it drives its arms into the crust and a ring of
## brine runs out over it. "The broken sluice": its right arm comes off its ring, and it whirls it round itself on its
## chain, low, to be jumped over.
## Health and blows are counted in docs/rebalance/bosses.md.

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

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	_attacks()
	_items()
	_colossus()
	api.on("damage.after", _on_hit)


## The game's own recordings of its bosses, under ids and words of its own.
func _sounds() -> void:
	_sound("salt_call", "guardian", "guardian_call", 1, 0.0, "CAPTION_SALT_CALL",
		{"max_voices": 1, "max_distance": 200.0})
	_sound("salt_roar", "keeper", "keeper_roar", 2, 0.0, "CAPTION_SALT_ROAR", {"max_distance": 150.0})
	for warn: Array in [["salt_warn_blow", "guardian", "guardian_warn_blow", 3, "CAPTION_SALT_WARN_BLOW"],
			["salt_warn_roll", "guardian", "guardian_warn_hurl", 2, "CAPTION_SALT_WARN_ROLL"],
			["salt_warn_jump", "keeper", "keeper_warn_wave", 2, "CAPTION_SALT_WARN_JUMP"],
			["salt_warn_shards", "guardian", "guardian_warn_crack", 2, "CAPTION_SALT_WARN_SHARDS"]]:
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
	# A ring rolled out along a lane: a step aside beats it.
	api.attack_shape({"id": "salt_roll_lane", "outline": _lane, "drape": true})
	attack.call({"id": "salt_roll", "anim": "roll", "shape": "salt_roll_lane", "length": ROLL_LENGTH,
		"width": ROLL_WIDTH, "damage": 32.0, "windup": 1.5, "recover": 1.0, "cooldown": 8.0, "min_range": 6.0,
		"max_range": 23.0, "knock": 13.0, "knock_up": 5.0, "warn_sound": "salt_warn_roll", "hit_sound": "salt_roll",
		"strike_view": Looks.roll, "shove": false})
	# Both arms into the crust: the brine bursts out ahead and runs on as a ring, to be jumped over.
	attack.call({"id": "salt_brine", "anim": "brine", "shape": "wave", "reach": 6.0, "radius": 4.0, "damage": 30.0,
		"wave_damage": 20.0, "length": 18.0, "width": 1.4, "height": 0.9, "duration": 2.0, "windup": 1.4, "recover": 0.8,
		"cooldown": 11.0, "max_range": 18.0, "knock": 12.0, "knock_up": 8.0, "warn_sound": "salt_warn_jump",
		"strike_view": Looks.brine, "wave_view": Looks.brine_wave})
	# For whoever its blades do not reach, up in the air or far off: salt thrown from the rings, three times over.
	attack.call({"id": "salt_volley", "anim": "volley", "shape": "volley", "projectile": "salt_shard",
		"salvos": [2, 3, 2], "duration": 2.0, "spread": 8.0, "lead": 1.0, "muzzle": RINGS, "damage": 10.0, "windup": 1.4,
		"recover": 0.7, "cooldown": 8.0, "min_range": 9.0, "max_range": 70.0, "knock": 6.0, "knock_up": 3.0,
		"warn_sound": "salt_warn_shards", "hit_sound": "salt_throw", "shove": false})
	# The loose arm, whirled round on its chain low over the crust.
	attack.call({"id": "salt_swing", "anim": "swing", "shape": "circle", "radius": 7.5, "height": 1.4, "damage": 32.0,
		"windup": 1.7, "recover": 1.1, "cooldown": 9.0, "max_range": 8.0, "knock": 16.0, "knock_up": 7.0,
		"warn_sound": "salt_warn_jump", "hit_sound": "salt_swing", "strike_view": Looks.swing})


func _items() -> void:
	var item := func(d: Dictionary) -> void:
		d.merge({"rarity": "yellow", "hidden": true})
		api.item(d)
	item.call({"id": "salt_blades", "enemy_attacks": ["salt_stab_r", "salt_stab_l", "salt_volley"]})
	item.call({"id": "salt_wheel", "enemy_attacks": ["salt_roll"]})
	item.call({"id": "salt_sluice", "enemy_attacks": ["salt_brine"], "stats": {"attack_speed_pct": 10.0}})
	item.call({"id": "salt_loose", "enemy_attacks": ["salt_swing"],
		"stats": {"attack_speed_pct": 20.0, "move_speed_pct": 25.0}})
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
		# With its right arm off its ring it bears itself by "idle@3" and "walk@3".
		"bearings": [0.66, 0.33],
		"charge": {"rest": [0.3, 0.55, 1.0], "peak": 2.4},
		"boss": {
			"phases": [
				{"below": 1.0, "items": {"salt_blades": 1, "salt_wheel": 1}, "name_key": "PHASE_SALT_SHUT"},
				{"below": 0.66, "items": {"salt_sluice": 1}, "name_key": "PHASE_SALT_BRINE"},
				{"below": 0.33, "items": {"salt_loose": 1}, "name_key": "PHASE_SALT_LOOSE"},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"salt_stab_r": ["salt_stab_l", "salt_swing"],
				"salt_stab_l": ["salt_stab_r", "salt_swing"],
				"salt_roll": ["salt_brine", "salt_stab_r"],
				"salt_volley": ["salt_roll"],
				"salt_brine": ["salt_roll", "salt_stab_l"],
			},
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


## It only walks up to its target: every blow of its is one of the attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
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
