extends RefCounted
## The boss of Storm Roost, the Windborne (Ветроносец): it hangs over the ground, gaunt, a long notched sword held out
## from its side, and the ribbons on it stream all one way, in a wind of its own.
##
## Its ribbons are what it fights with, and each stage takes some away. "A steady wind": the sword drawn round in a wide
## arc; ribbons laid out in lanes on the ground that snap tight and drag whoever stands in one towards it; scraps of
## ribbon thrown at those up in the air or far off. "Squall": one lane fewer, and a gust that draws everybody in and
## then blows them off. "The storm": fewer lanes still, and the sword raised for the lightning, which it drives into the
## ground: it strikes where the blade goes in and a ring of it runs out, to be jumped over.
##
## The attacks of a stage are named by the stage ("attacks"), so that its body in each shows the ribbons it has left
## (the clips "<anim>", "<anim>_torn", "<anim>_bare"). Its items carry the same, for whoever else is given them.
## Health and blows are counted in docs/rebalance/bosses.md.

const WindFx := preload("storm_windborne_fx.gd")
const StormFx := preload("storm_fx.gd")

const ID := "storm_windborne"
const PLANET := "storm_roost"
## Its ribbon lanes, metres long and wide and where they start from its middle, for one of its ordinary size; how many
## there are in each stage, and how far apart, radians, where no player takes one.
const LANE_LENGTH := 15.0
const LANE_WIDTH := 1.5
const LANE_FROM := 2.0
const LANES := [5, 4, 3]
const LANE_SPREAD := 0.55
## Where the scraps of ribbon leave it: the raised hand of its throw, as modelled (x right, y up, z behind).
const THROW_FROM := Vector3(-2.0, 9.1, -0.2)

## Each stage's ending of the clip and attack names, and the attacks it fights with.
const STAGES := ["", "_torn", "_bare"]

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_sounds()
	api.vfx({"id": "storm_wind_warm", "play": WindFx.warm})
	api.attack_shape({"id": "storm_ribbons", "outline": _lanes, "aim": _aim_lanes})
	_attacks()
	_items()
	_boss()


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
	for stage in STAGES.size():
		var worn: String = STAGES[stage]
		# The long sword drawn round it, low, in one wide arc.
		attack.call({"id": "storm_sweep" + worn, "anim": "sweep" + worn, "shape": "cone", "reach": 7.6, "angle": 80.0,
			"damage": 32.0, "windup": 1.4, "recover": 0.9, "cooldown": 4.0 - 0.4 * stage, "max_range": 7.0,
			"knock": 12.0, "knock_up": 5.0, "warn_sound": "storm_edge", "hit_sound": "storm_blade",
			"strike_view": WindFx.swept})
		# Ribbons laid out along the ground, which then snap tight and drag in whoever stands on one.
		attack.call({"id": "storm_lanes" + worn, "anim": "lanes" + worn, "shape": "storm_ribbons", "damage": 28.0,
			"windup": 1.8, "recover": 0.9, "cooldown": 9.0, "min_range": 3.0, "max_range": 22.0, "knock": -11.0,
			"knock_up": 4.0, "values": {"length": LANE_LENGTH, "width": LANE_WIDTH, "count": LANES[stage]},
			"warn_sound": "storm_rustle", "hit_sound": "storm_snap", "warn_view": WindFx.laid,
			"strike_view": WindFx.snapped})
		# For whoever is up in the air or far off: scraps of ribbon, ahead of one who moves.
		attack.call({"id": "storm_scraps" + worn, "anim": "fling" + worn, "shape": "volley",
			"projectile": "storm_scrap", "salvos": [3, 3, 3], "spread": 8.0, "duration": 1.2, "muzzle": THROW_FROM,
			"damage": 10.0, "windup": 1.2, "recover": 0.8, "cooldown": 7.5, "min_range": 9.0, "max_range": 75.0,
			"knock": 6.0, "knock_up": 3.0, "warn_sound": "storm_rustle", "hit_sound": "storm_snap"})
		if stage >= 1:
			# It draws the wind in, everybody with it, and lets it go: the wide cone before it is blown far off.
			attack.call({"id": "storm_gust" + worn, "anim": "gust" + worn, "shape": "cone", "reach": 11.0,
				"angle": 50.0, "damage": 16.0, "windup": 1.5, "recover": 0.8, "cooldown": 10.0, "max_range": 10.0,
				"reach_up": 9.0, "knock": 24.0, "knock_up": 6.0, "current": 1.8, "current_radius": 14.0,
				"warn_sound": "storm_gather_wind", "hit_sound": "storm_gust", "warn_view": WindFx.drawing,
				"strike_view": WindFx.gusted})
	# The sword takes the lightning and drives it into the ground: it falls where the blade goes in, and runs out from
	# there in a ring.
	attack.call({"id": "storm_bolt_bare", "anim": "bolt_bare", "shape": "wave", "radius": 3.4, "reach": 4.0,
		"length": 20.0, "width": 1.2, "duration": 1.6, "height": 1.1, "damage": 32.0, "wave_damage": 22.0,
		"damage_type": "magical", "windup": 2.0, "recover": 1.0, "cooldown": 11.0, "max_range": 22.0, "knock": 10.0,
		"knock_up": 6.0, "mark": "scorch", "warn_sound": "storm_charge", "hit_sound": "storm_strike",
		"warn_view": WindFx.charging, "strike_view": StormFx.bolt})


func _items() -> void:
	var own := {"rarity": "yellow", "hidden": true}
	for stage in STAGES.size():
		var worn: String = STAGES[stage]
		var attacks: Array = _attacks_of(stage)
		var d := {"id": "storm_ribbons" + ("_whole" if stage == 0 else worn), "enemy_attacks": attacks}
		d.merge(own)
		api.item(d)


## The attacks it fights with in stage 0, 1 or 2.
static func _attacks_of(stage: int) -> Array:
	var worn: String = STAGES[stage]
	var out: Array = ["storm_sweep" + worn, "storm_lanes" + worn, "storm_scraps" + worn]
	if stage >= 1:
		out.append("storm_gust" + worn)
	if stage >= 2:
		out.append("storm_bolt_bare")
	return out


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
			"phases": [
				{"below": 1.0, "items": {"storm_ribbons_whole": 1}, "attacks": _attacks_of(0),
					"name_key": "PHASE_STORM_STEADY"},
				{"below": 0.66, "items": {"storm_ribbons_torn": 1}, "attacks": _attacks_of(1),
					"name_key": "PHASE_STORM_SQUALL"},
				{"below": 0.33, "items": {"storm_ribbons_bare": 1}, "attacks": _attacks_of(2),
					"name_key": "PHASE_STORM_BREAKS"},
			],
			"health_per_player": 0.8,
			"health_per_difficulty": 2.15,
			"health_difficulty_power": 1.3,
			# What it goes on with after an attack (BossMind).
			"chains": {
				"storm_lanes": ["storm_sweep"],
				"storm_scraps": ["storm_lanes"],
				"storm_lanes_torn": ["storm_sweep_torn", "storm_gust_torn"],
				"storm_scraps_torn": ["storm_lanes_torn"],
				"storm_gust_torn": ["storm_scraps_torn"],
				"storm_lanes_bare": ["storm_sweep_bare", "storm_bolt_bare"],
				"storm_scraps_bare": ["storm_lanes_bare"],
				"storm_gust_bare": ["storm_scraps_bare"],
				"storm_bolt_bare": ["storm_scraps_bare"],
			},
			"arrival": "storm_descent",
			"roar": "storm_roar",
			"line_key": "ENEMY_STORM_WINDBORNE_LINE",
			"director_rate": 0.25,
			"finale": "evacuation",
		},
	})


## It only floats up to its target: every blow of its is one of the attacks above, shown before it lands.
static func _walk(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance > turn.world.enemies.attack_range_of(turn.enemy):
		turn.direction = turn.way()
	return true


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
	var count := int(t.values.get("count", 3))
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
