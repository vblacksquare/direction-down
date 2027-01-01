extends RefCounted
## The fauna of the Ashen Coast, the second planet: each one uses the sea, and each asks for another answer. The
## hoppers are a swarm, quick in water and clumsy on the dry (meet them on high ground). The grabber lies buried in
## ground the tide covers and seizes who walks over it (watch for its lure, step or jump out of the ring, then kill it
## while it is up). The spitter climbs onto the harbour works and lobs brine from there (take its perch or cover). They
## live only where a planet names them (Fauna), so their own weight is 0.
##
## What the sea does to them is seen: standing in water they glow (the effect "sea_fed"), and strike faster.

## The grabber seizes from within this, metres, and lies waiting for whoever is nearer than LURK_FAR, at most this long.
const GRAB_REACH := 9.0
const LURK_FAR := 16.0
const PATIENCE := 12.0
## The spitter looks for a perch this often, seconds, this far round, at least this much above its target and the
## ground it stands on, and no more than PERCH_TOP above the target, metres.
const PERCH_LOOK := 1.5
const PERCH_NEAR := 3.0
const PERCH_FAR := 13.0
const PERCH_RISE := 1.2
const PERCH_TOP := 7.0
const PERCH_TRIES := 14
## It shoots from between these.
const SPIT_NEAR := 8.0
const SPIT_FAR := 21.0
## The light of the shore's creatures.
const FOAM := Color(0.45, 1.0, 0.72)

var api: ModApi


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_looks()
	_register_attacks()
	_register_enemies()
	_register_camp()


## Built by tools/sounds (recorded.py). Swarms: few voices each.
func _register_sounds() -> void:
	_sound("hopper_attack", 4, -7.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 25.0, "subtitle": "CAPTION_HOPPER"})
	_sound("hopper_death", 5, -4.0, {"max_voices": 4, "min_interval": 0.05})
	_sound("grabber_warn", 3, -2.0, {"max_voices": 3, "min_interval": 0.15, "max_distance": 45.0, "priority": 1, "subtitle": "CAPTION_GRABBER_WARN"})
	_sound("grabber_snap", 3, -3.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 45.0, "subtitle": "CAPTION_GRABBER_SNAP"})
	_sound("grabber_death", 3, -1.0, {"max_voices": 3, "max_distance": 60.0})
	_sound("spitter_spit", 4, -4.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 50.0, "subtitle": "CAPTION_SPITTER_SPIT"})
	_sound("spitter_splash", 4, -6.0, {"max_voices": 3, "min_interval": 0.08, "max_distance": 50.0, "subtitle": "CAPTION_SPITTER_SPLASH"})
	_sound("spitter_death", 3, -3.0, {"max_voices": 3, "max_distance": 60.0})


func _sound(id: String, variants: int, volume_db: float, extra: Dictionary) -> void:
	var files: Array = []
	for i in variants:
		files.append("sounds/enemies/%s_%02d.wav" % [id, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_looks() -> void:
	api.effect({"id": "sea_fed", "color": Color(0.62, 1.0, 0.86), "priority": 6, "duration": 0.8,
		"buff": true, "attack_speed_pct": 35.0})
	# Held by the grabber's arms: the legs are slow, a jump and the dash are not.
	api.effect({"id": "grabbed", "color": Color(0.2, 0.75, 0.5), "priority": 55, "duration": 1.4, "control": true,
		"move_speed_pct": -55.0})
	api.projectile({"id": "coast_brine", "speed": 19.0, "gravity": 11.0, "radius": 0.4, "life": 4.0,
		"damage_type": "magical", "splash_radius": 1.8, "color": FOAM,
		"hit_sound": "spitter_splash"})


func _register_attacks() -> void:
	# Out of the ground under the nearest player: warned by the ring, low enough to jump over.
	api.enemy_attack({"id": "coast_grab", "shape": "circle", "at": "target", "radius": 2.4, "damage": 28.0,
		"windup": 0.85, "cooldown": 3.0, "recover": 0.9, "max_range": GRAB_REACH, "height": 0.9,
		"effect": "grabbed", "warn_sound": "grabber_warn", "hit_sound": "grabber_snap"})


func _register_enemies() -> void:
	api.enemy({
		"id": "coast_hopper",
		"faction": Fauna.FACTION,
		"health": 30.0,
		"speed": 5.0,
		"damage": 5.0,
		"attack_range": 1.4,
		"attack_cooldown": 0.8,
		"radius": 0.45,
		"height": 0.95,
		"cost": 4.0,
		"gold": 3.0,
		"weight": 0.0,
		"color": FOAM,
		"model": "models/coast_hopper.glb",
		"jump_height": 1.6,
		# A loose, restless swarm: it weaves more than a pack and opens less.
		"warband": true,
		"flock": {"wander": 1.6, "wings": 0.8},
		"water": {"speed": 1.4, "dry": 0.7, "effect": "sea_fed"},
		"attack_sound": "hopper_attack",
		"death_sound": "hopper_death",
		"remains": "ashes",
	})
	api.enemy({
		"id": "coast_grabber",
		"faction": Fauna.FACTION,
		"health": 150.0,
		"speed": 2.8,
		"damage": 12.0,
		"attack_range": 2.0,
		"attack_cooldown": 1.6,
		"radius": 0.85,
		"height": 1.95,
		"cost": 18.0,
		"gold": 14.0,
		"min_difficulty": 1.6,
		"weight": 0.0,
		"control_resist": 30.0,
		"color": FOAM,
		"model": "models/coast_grabber.glb",
		"water": {"speed": 1.8, "dry": 0.7, "effect": "sea_fed"},
		"behavior": _grabber, "behavior_apart": true,
		"attack_sound": "grabber_snap",
		"death_sound": "grabber_death",
		"remains": "ashes",
	})
	api.enemy({
		"id": "coast_spitter",
		"faction": Fauna.FACTION,
		"health": 65.0,
		"speed": 3.8,
		"damage": 16.0,
		"attack_range": 23.0,
		"preferred_range": 15.0,
		"attack_cooldown": 2.8,
		"projectile": "coast_brine",
		"spread": 2.0,
		"radius": 0.65,
		"height": 2.0,
		"cost": 42.0,
		"gold": 10.0,
		"min_difficulty": 1.6,
		"weight": 0.0,
		"color": FOAM,
		"model": "models/coast_spitter.glb",
		"climbs": true,
		"water": {"effect": "sea_fed", "tide": true},
		"behavior": _spitter,
		"attack_sound": "spitter_spit",
		"death_sound": "spitter_death",
		"remains": "ashes",
	})


## The coast's nest: a mound of roe among the hoppers. It stands only on the coast; the first planet's nest does not,
## since none of its guards live here.
func _register_camp() -> void:
	api.enemy({"id": "coast_roe", "faction": Fauna.FACTION, "health": 420.0, "speed": 0.0, "damage": 0.0,
		"attack_range": 0.0, "weight": 0.0, "control_resist": 100.0, "behavior": _still, "behavior_apart": true, "radius": 1.2, "height": 1.6,
		"cost": 40.0, "gold": 25.0, "color": FOAM, "model": "models/coast_roe.glb", "death_sound": "grabber_death"})
	api.camp({"id": "coast_nest", "planets": ["ashen_coast"], "count": 2, "min_from_start": 45.0, "spacing": 60.0,
		"radius": 6.0, "wake": 20.0, "leash": 32.0, "core": "coast_roe",
		"guards": {"coast_hopper": 8, "coast_spitter": 2}, "per_player": 0.5, "cache": "nest_cache", "gold": 30.0,
		"mark": "nest", "color": FOAM,
		"reinforce": {"first": 3.0, "every": 9.0, "squad": {"coast_hopper": 4}, "max": 8, "waves": 4,
			"sound": "hopper_attack"}})


func _still(_turn: EnemyTurn) -> bool:
	return true


## Comes for its target, but where the ground can bury it, it stops short and waits for them to come to it; the ring
## goes off under their feet once they are near. Hurt, or tired of waiting, it goes on.
func _grabber(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	if turn.distance <= GRAB_REACH and turn.cast("coast_grab"):
		return true
	turn.facing = turn.to_target()
	if turn.attack():
		return true
	var memory := turn.memory
	var hurt := e.hp[i] < e.max_hp[i]
	if not hurt and turn.distance > GRAB_REACH and turn.distance < LURK_FAR and _buries(turn.world.level, turn.position) \
			and float(memory.get("waited", 0.0)) < PATIENCE:
		memory.waited = float(memory.get("waited", 0.0)) + turn.delta
		return true
	if turn.distance > turn.reach * 0.7:
		turn.direction = turn.way()
		turn.facing = Vector3.ZERO
	return true


## Whether the ground at `p` is wet sand or shallows: what the sea covers when it is in, or a pool.
func _buries(level: Level, p: Vector3) -> bool:
	return (is_instance_valid(level.tide) and level.tide.floods(p)) or level.is_water(p.x, p.z)


## Climbs to a perch above its target and lobs brine from there; without one it keeps its distance.
func _spitter(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	var memory := turn.memory
	memory.look = float(memory.get("look", 0.0)) - turn.delta
	if memory.look <= 0.0:
		memory.look = PERCH_LOOK + float(i % 7) * 0.07
		memory.perch = _perch(turn)
	turn.facing = turn.to_target()
	var perch: Variant = memory.get("perch")
	if perch != null:
		var to: Vector3 = (perch as Vector3) - e.pos[i]
		to.y = 0.0
		if to.length() > 0.7:
			turn.direction = to.normalized()
			turn.facing = Vector3.ZERO
		turn.attack()
		return true
	if turn.distance > SPIT_FAR:
		turn.direction = turn.way()
		turn.facing = Vector3.ZERO
	elif turn.distance < SPIT_NEAR:
		turn.direction = -turn.to_target()
	turn.attack()
	return true


## A place to shoot from: where it stands if that is high enough, else the highest of a few near by, or null.
func _perch(turn: EnemyTurn) -> Variant:
	var level := turn.world.level
	var rng := turn.world.rng
	var here: Vector3 = turn.world.enemies.pos[turn.enemy]
	var target := turn.target_position
	var floor_y := target.y + PERCH_RISE
	if _shoots_from(here, target, floor_y):
		return here
	var best: Variant = null
	var best_y := maxf(floor_y, level.height_at(here.x, here.z) + 0.3)
	for k in PERCH_TRIES:
		var a := rng.randf() * TAU
		var p := here + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(PERCH_NEAR, PERCH_FAR)
		if level.distance_outside(p) > 0.0:
			continue
		p.y = level.height_at(p.x, p.z)
		if p.y > best_y and _shoots_from(p, target, floor_y):
			best = p
			best_y = p.y
	return best


func _shoots_from(p: Vector3, target: Vector3, floor_y: float) -> bool:
	var far := Vector2(p.x - target.x, p.z - target.z).length()
	return p.y >= floor_y and p.y <= target.y + PERCH_TOP and far >= SPIT_NEAR and far <= SPIT_FAR
