extends RefCounted
## The natives' army: what joins the fauna once the planet raises the alarm. Four bodies, each asking for another
## answer: the bulwark covers those behind its shield (get round it), the mortar shells marked ground from afar
## (keep moving, or go and reach it), the herald heals and hurries the others (kill it first) and the stinger
## swoops down from the air (step aside, then hit it while it is low).

## The sight of the alarm, and the faction it wakes.
const FACTION := "army"
const ALARM_DIFFICULTY := 2.2

## The bulwark turns its shield no faster than this, radians a second: whoever runs round it gets behind it.
const BULWARK_TURN := 1.3
## The mortar stays between these from its target, and shells from within these, metres.
const MORTAR_NEAR := 12.0
const MORTAR_FAR := 22.0
const LOB_NEAR := 5.0
const LOB_FAR := 28.0
## The herald stays between these.
const HERALD_NEAR := 13.0
const HERALD_FAR := 20.0
## The stinger circles this far off and dives from within these.
const STINGER_RING := 8.0
const DIVE_NEAR := 2.5
const DIVE_FAR := 14.0
## Those who shelter look for a shield within this, and stand this far behind it.
const SHELTER_REACH := 14.0
const SHELTER_BEHIND := 3.0
const WARM := Color(1.0, 0.5, 0.12)
## The army's ember: its shells, rally and marks glow like the fire in its eyes and kilns.
const HOT := Color(1.0, 0.32, 0.06)

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_looks()
	_register_attacks()
	_register_enemies()
	api.alarm({
		"id": "natives",
		"difficulty": ALARM_DIFFICULTY,
		"factions": [FACTION],
		"weights": {"fauna": 0.7},
		"squad": {"army_bulwark": 2, "army_mortar": 1, "army_herald": 1},
		"message_key": "ALARM_NATIVES",
		"sound": "alarm_horn",
		"color": WARM,
	})


## Built by tools/sounds (recorded.py, make_sounds.py). Hordes: few voices each.
func _register_sounds() -> void:
	_sound("army_strike", "enemies", 4, -5.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 30.0})
	_sound("army_block", "enemies", 4, -6.0, {"max_voices": 3, "min_interval": 0.12, "max_distance": 40.0})
	_sound("army_lob", "enemies", 3, -3.5, {"max_voices": 3, "min_interval": 0.15, "max_distance": 50.0, "subtitle": "CAPTION_ARMY_LOB"})
	_sound("army_shell_hit", "enemies", 3, -3.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 60.0, "subtitle": "CAPTION_EXPLOSION"})
	_sound("army_rally", "enemies", 3, -5.0, {"max_voices": 2, "min_interval": 0.3, "max_distance": 45.0, "subtitle": "CAPTION_ARMY_RALLY"})
	_sound("army_dive", "enemies", 3, -4.5, {"max_voices": 3, "min_interval": 0.15, "max_distance": 45.0})
	_sound("army_death", "enemies", 5, -2.0, {"max_voices": 4, "min_interval": 0.05})
	# Over the whole map (AlarmView).
	_sound("alarm_horn", "world", 1, -2.0, {"pitch_random": 0.0, "volume_random_db": 0.0, "priority": 1, "subtitle": "CAPTION_HORN"})


func _sound(id: String, folder: String, variants: int, volume_db: float, extra: Dictionary) -> void:
	var files: Array = []
	for i in variants:
		files.append("sounds/%s/%s_%02d.wav" % [folder, id, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_looks() -> void:
	api.effect({"id": "rallied", "color": HOT, "priority": 8, "duration": 4.5, "move_speed_pct": 20.0,
		"attack_speed_pct": 20.0})
	# Only seen: the mortar's shell, flying into its circle (EnemyAttackDef.lob).
	api.projectile({"id": "army_shell", "radius": 0.28, "color": HOT})


func _register_attacks() -> void:
	# One shell into the ground under the nearest player: warned by the circle and the whistle.
	api.enemy_attack({"id": "army_lob", "shape": "circle", "at": "target", "radius": 3.0, "damage": 18.0,
		"windup": 1.7, "cooldown": 4.5, "recover": 0.5, "warn_sound": "army_lob", "hit_sound": "army_shell_hit",
		"lob": "army_shell", "mark": "scorch"})
	# Down onto where a player stands, and low for a moment after: the time to hit it.
	api.enemy_attack({"id": "army_dive", "shape": "dive", "radius": 2.2, "damage": 14.0, "windup": 1.0,
		"duration": 0.45, "recover": 1.2, "cooldown": 5.0, "knock": 4.0, "warn_sound": "army_dive"})


func _register_enemies() -> void:
	api.enemy({
		"id": "army_bulwark",
		"appear": {"after": 0.3},  # it drops in from above: the ground gives when it lands
		"faction": FACTION,
		"health": 140.0,
		"speed": 2.7,
		"damage": 11.0,
		"attack_range": 1.9,
		"attack_cooldown": 1.5,
		"radius": 0.7,
		"height": 1.9,
		"cost": 18.0,
		"gold": 14.0,
		"min_difficulty": 2.0,
		"weight": 0.3,
		"control_resist": 30.0,
		"mass": 4.0,  # it holds its ground
		"color": WARM,
		"model": "models/army_bulwark.glb",
		"guard": {"angle": 65.0, "width": 3.2, "reach": 5.0, "reduction": 0.75, "sound": "army_block", "vfx": "burst",
			"look": {"color": WARM, "size": 0.7}},
		"behavior": _bulwark, "behavior_apart": true,
		"attack_sound": "army_strike",
		"death_sound": "army_death",
		"tracks": "footprint",
		"remains": "ashes",
	})
	api.enemy({
		"id": "army_mortar",
		"appear": {"after": 0.3},  # it drops in from above: the ground gives when it lands
		"faction": FACTION,
		"health": 65.0,
		"speed": 3.0,
		"damage": 6.0,
		"attack_range": 1.5,
		"radius": 0.6,
		"height": 1.5,
		"hop": 1.0,  # over the small in its way
		"cost": 16.0,
		"gold": 12.0,
		"min_difficulty": 2.0,
		"weight": 0.25,
		"color": HOT,
		"preferred_range": MORTAR_FAR,
		"model": "models/army_mortar.glb",
		"behavior": _mortar, "behavior_apart": true,
		"death_sound": "army_death",
		"tracks": "footprint",
		"remains": "ashes",
	})
	api.enemy({
		"id": "army_herald",
		"appear": {"after": 0.3},  # it drops in from above: the ground gives when it lands
		"faction": FACTION,
		"health": 90.0,
		"speed": 3.4,
		"damage": 7.0,
		"attack_range": 1.6,
		"attack_cooldown": 1.3,
		"radius": 0.5,
		"height": 2.3,
		"hop": 1.0,
		"cost": 20.0,
		"gold": 18.0,
		"min_difficulty": 2.0,
		"weight": 0.12,
		"color": HOT,
		"preferred_range": HERALD_FAR,
		"model": "models/army_herald.glb",
		"aura": {"every": 4.0, "radius": 9.0, "count": 12, "heal": 0.08, "effect": "rallied", "duration": 4.5,
			"sound": "army_rally", "vfx": "shockwave", "look": {"color": HOT, "duration": 1.6}},
		"behavior": _herald, "behavior_apart": true,
		"attack_sound": "army_strike",
		"death_sound": "army_death",
		"tracks": "footprint",
		"remains": "ashes",
	})
	api.enemy({
		"id": "army_stinger",
		"faction": FACTION,
		"health": 50.0,
		"speed": 6.0,
		"damage": 10.0,
		"attack_range": 1.5,
		"radius": 0.5,
		"height": 0.9,
		"fly_height": 5.0,
		"cost": 13.0,
		"gold": 10.0,
		"min_difficulty": 2.0,
		"weight": 0.3,
		"color": WARM,
		"model": "models/army_stinger.glb",
		"behavior": _stinger, "behavior_apart": true,
		"death_sound": "army_death",
	})


## Marches where its shield points, and swings it round slowly.
func _bulwark(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	var want := turn.way() if turn.distance > 2.5 else turn.to_target()
	var have := PlayerMotor.aim_dir(e.yaw[i], 0.0)
	var angle := have.signed_angle_to(want, Vector3.UP) if want != Vector3.ZERO else 0.0
	var most := BULWARK_TURN * turn.delta * e.fx_speed[i]
	var look := have.rotated(Vector3.UP, clampf(angle, -most, most))
	turn.facing = look
	if turn.distance > e.attack_range_of(i) * 0.7 and absf(angle) < 1.2:
		turn.direction = look
	if absf(angle) < 0.8:
		turn.attack()
	return true


## Keeps its distance, behind a shield if there is one, and shells the ground under its target.
func _mortar(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance >= LOB_NEAR and turn.distance <= LOB_FAR and turn.cast("army_lob"):
		return true
	if turn.distance < MORTAR_NEAR:
		turn.direction = -turn.to_target()
	elif turn.distance > MORTAR_FAR:
		turn.direction = turn.way()
		turn.facing = Vector3.ZERO
	else:
		turn.direction = _shelter(turn)
	return true


## Stays at the back of its own, and strikes only who gets to it.
func _herald(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.attack():
		return true
	if turn.distance < HERALD_NEAR:
		turn.direction = -turn.to_target()
	elif turn.distance > HERALD_FAR:
		turn.direction = turn.way()
		turn.facing = Vector3.ZERO
	else:
		turn.direction = _shelter(turn)
	return true


## Circles overhead and drops on whoever it circles.
func _stinger(turn: EnemyTurn) -> bool:
	var to := turn.to_target()
	turn.facing = to
	if turn.distance >= DIVE_NEAR and turn.distance <= DIVE_FAR and turn.cast("army_dive"):
		return true
	if turn.distance > DIVE_FAR - 2.0:
		turn.direction = to
		return true
	var side := 1.0 if turn.enemy % 2 == 0 else -1.0
	var out := clampf((turn.distance - STINGER_RING) / 4.0, -1.0, 1.0)
	turn.direction = (to.rotated(Vector3.UP, side * PI * 0.5) + to * out).normalized() * 0.7
	return true


## The way to a place behind the nearest shield bearer, zero if there is none or it stands there already. Which one it
## hides behind is looked up now and then.
func _shelter(turn: EnemyTurn) -> Vector3:
	var roles := turn.world.enemy_roles
	var e := turn.world.enemies
	var i := turn.enemy
	var memory := turn.memory
	memory.look = float(memory.get("look", 0.0)) - turn.delta
	if memory.look <= 0.0:
		memory.look = 1.0 + float(i % 7) * 0.05
		var found := roles.guard_near(e.pos[i], SHELTER_REACH, i)
		memory.guard = found
		memory.gen = e.gen[found] if found >= 0 else 0
	var guard: int = memory.get("guard", -1)
	if guard < 0 or e.alive[guard] == 0 or e.gen[guard] != memory.gen:
		return Vector3.ZERO
	var spot := e.pos[guard] - PlayerMotor.aim_dir(e.yaw[guard], 0.0) * SHELTER_BEHIND
	var to := spot - e.pos[i]
	to.y = 0.0
	return to.normalized() * 0.8 if to.length() > 1.5 else Vector3.ZERO
