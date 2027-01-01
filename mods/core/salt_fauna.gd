extends RefCounted
## The creatures of the Salt Waste (planet `salt_waste`), a flat floor where everything is seen from far off and there
## is nowhere to hide.
##
## The dry pincertail strikes far and along a narrow lane: a step aside beats it, and a blow that lands on nobody stays
## stuck in the crust, which is the moment to go for it. The pale gazer stands and stares: stay in its look and you are
## marked, slowed and come for. A ruin, a rock or somebody's body between you and it breaks the look. They live only
## where a planet names them (Fauna), so their own weight is 0.

## The pincertail's strike: from how near and how far it uses it, metres, and the lane it comes down on.
const STING_NEAR := 1.8
const STING_FAR := 6.0
const STING_LENGTH := 6.3
const STING_WIDTH := 1.7
## Where the lane begins ahead of it, and how far along it the pincer comes down, for a pincertail of the usual size.
const STING_FROM := 1.1
const STING_TIP := 0.84
## It waits for its tail at this distance, circling.
const WAIT_AT := 4.6
## The gazer looks this far, metres; a look lasts through a break shorter than this, seconds.
const GAZE_RANGE := 22.0
const GAZE_GRACE := 0.3
## Where its eye is, as a share of its height.
const EYE_AT := 0.73
## Having marked somebody it comes for them this long, seconds, this much faster than it walks up.
const MARCH_TIME := 6.0
const MARCH_PACE := 1.55
const MACE_FAR := 3.2
const WatchView := preload("salt_watch_view.gd")
const Colossus := preload("salt_colossus.gd")
## The light of its eyes, and the dust of the crust.
const AMBER := Color(1.0, 0.68, 0.2)
const DUST := Color(0.93, 0.9, 0.84)

var api: ModApi
## Enemy slot -> whether the strike it has under way has hit somebody.
var _landed: Dictionary = {}
## The gazers' looks under way and their hunts after one that took hold, by _key.
var _looks: Dictionary = {}
var _marches: Dictionary = {}
## The planet's boss (salt_colossus.gd), kept: its hooks belong to it.
var _colossus: RefCounted


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_looks()
	_register_attacks()
	_register_enemies()
	api.fauna("salt_waste", {"salt_pincer": 0.27, "salt_watcher": 0.1})
	api.on("damage.after", _hit_done)
	api.on("run.tick", _watch_on)
	_colossus = Colossus.new(api)
	_colossus.register()


## The game's own recordings, chosen to fit.
func _register_sounds() -> void:
	_sound("salt_pincer_nip", "spider_attack", 4, -8.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 25.0})
	_sound("salt_pincer_warn", "grabber_warn", 3, -3.0, {"max_voices": 3, "min_interval": 0.15, "max_distance": 45.0,
		"priority": 1, "subtitle": "CAPTION_SALT_PINCER"})
	_sound("salt_pincer_strike", "boulder_impact", 4, -8.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 45.0})
	_sound("salt_pincer_death", "spider_death", 5, -2.0, {"max_voices": 3, "min_interval": 0.08})


	_sound("salt_watcher_look", "grabber_warn", 3, -6.0, {"max_voices": 3, "min_interval": 0.2, "max_distance": 45.0,
		"priority": 1, "subtitle": "CAPTION_SALT_WATCHER"})
	_sound("salt_watcher_mace", "boulder_impact", 4, -6.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 45.0})
	_sound("salt_watcher_swing", "army_strike", 4, -6.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 30.0})
	_sound("salt_watcher_death", "spitter_death", 3, -2.0, {"max_voices": 3, "min_interval": 0.1})


func _sound(id: String, from: String, variants: int, volume_db: float, extra: Dictionary) -> void:
	var files: Array = []
	for i in variants:
		files.append("sounds/enemies/%s_%02d.wav" % [from, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_looks() -> void:
	# Seen by the gazer: the legs are heavy under its look, a jump and the dash are not.
	api.effect({"id": "salt_marked", "color": Color(1.0, 0.45, 0.12), "priority": 50, "duration": 4.0, "control": true,
		"move_speed_pct": -35.0})


func _register_attacks() -> void:
	# A look, not a blow: nothing on the ground and nobody hit. What is seen is its eye reddening and a thread of light.
	api.attack_shape({"id": "salt_look", "outline": _no_outline, "aim": _aim_look, "strike": _look_taken})
	api.enemy_attack({"id": "salt_gaze", "shape": "salt_look", "anim": "gaze", "damage": 0.0, "windup": 1.6,
		"cooldown": 5.5, "recover": 0.45, "max_range": GAZE_RANGE, "warn_sound": "salt_watcher_look",
		"warn_view": _look_view})
	api.enemy_attack({"id": "salt_mace", "shape": "cone", "anim": "attack", "damage": 24.0, "windup": 0.8,
		"cooldown": 3.0, "recover": 0.6, "max_range": MACE_FAR, "reach": 3.6, "angle": 55.0, "knock": 7.0,
		"knock_up": 3.0, "hit_sound": "salt_watcher_mace", "strike_view": _mace_view})
	api.attack_shape({"id": "salt_lane", "outline": _lane, "aim": _aim_lane, "strike": _lane_struck, "hold": _stuck,
		"drape": true})
	# The tail draws back high, then the pincer comes down six metres out. Missed, it stays in the crust.
	api.enemy_attack({"id": "salt_sting", "shape": "salt_lane", "anim": "sting", "damage": 26.0, "windup": 1.05,
		"cooldown": 4.2, "recover": 0.65, "duration": 2.0, "min_range": STING_NEAR, "max_range": STING_FAR,
		"length": STING_LENGTH, "width": STING_WIDTH, "warn_sound": "salt_pincer_warn",
		"hit_sound": "salt_pincer_strike", "strike_view": _sting_view})


func _register_enemies() -> void:
	api.enemy({
		"id": "salt_pincer",
		"faction": Fauna.FACTION,
		"health": 120.0,
		"speed": 3.3,
		"damage": 8.0,
		"attack_range": 2.1,
		"attack_cooldown": 1.5,
		"radius": 0.85,
		"height": 2.6,
		"cost": 15.0,
		"gold": 11.0,
		"weight": 0.0,
		"control_resist": 20.0,
		"color": AMBER,
		"model": "models/salt_pincer.glb",
		"behavior": _pincer, "behavior_apart": true,
		"attack_sound": "salt_pincer_nip",
		"death_sound": "salt_pincer_death",
		"remains": "ashes",
	})
	api.enemy({
		"id": "salt_watcher",
		"faction": Fauna.FACTION,
		"health": 230.0,
		"speed": 2.4,
		"damage": 12.0,
		"attack_range": 2.5,
		"attack_cooldown": 2.0,
		"radius": 0.9,
		"height": 2.4,
		"cost": 24.0,
		"gold": 18.0,
		"min_difficulty": 1.4,
		"weight": 0.0,
		"control_resist": 30.0,
		"color": AMBER,
		"model": "models/salt_watcher.glb",
		"behavior": _watcher,
		"attack_sound": "salt_watcher_swing",
		"death_sound": "salt_watcher_death",
		"remains": "ashes",
	})


## Comes up to the length of its tail and works from there: strikes when it can, nips whoever walks up to it, and
## circles while it waits.
func _pincer(turn: EnemyTurn) -> bool:
	turn.facing = turn.to_target()
	if turn.distance <= STING_FAR and turn.distance >= STING_NEAR and turn.cast("salt_sting"):
		return true
	if turn.attack():
		return true
	if turn.distance > WAIT_AT + 0.6:
		turn.direction = turn.way()
		turn.facing = Vector3.ZERO
	elif turn.distance > STING_NEAR + 1.0:
		var side := 1.0 if (turn.enemy & 1) == 0 else -1.0
		turn.direction = turn.to_target().rotated(Vector3.UP, side * PI * 0.5) * 0.45
	elif turn.distance > turn.reach * 0.8:
		turn.direction = turn.way()
	return true


## The lane of the strike: a narrow strip ahead, rounded at its far end where the pincer comes down.
static func _lane(telegraph: Dictionary) -> Array:
	var half := float(telegraph.width) * 0.5
	var far := float(telegraph.length)
	var near := STING_FROM * float(telegraph.get("size", 1.0))
	return [PackedVector2Array([Vector2(-half * 0.6, near), Vector2(half * 0.6, near), Vector2(half, far - half),
		Vector2(half * 0.6, far - half * 0.25), Vector2(0.0, far), Vector2(-half * 0.6, far - half * 0.25),
		Vector2(-half, far - half)])]


func _aim_lane(world: World, telegraph: Dictionary) -> void:
	_landed.erase(_key(world, int(telegraph.enemy)))


func _hit_done(ctx: Dictionary) -> void:
	if ctx.tags.get("enemy_attack", "") == "salt_sting" and ctx.attacker.get("kind", "") == "enemy" \
			and not ctx.evaded:
		_landed[_key(ctx.world, int(ctx.attacker.id))] = true


func _lane_struck(world: World, telegraph: Dictionary, slot: int) -> void:
	telegraph.stuck = slot >= 0 and not _landed.has(_key(world, slot))


## Stuck while nothing was hit; the attack's `duration` ends it.
func _stuck(_world: World, telegraph: Dictionary, _slot: int, _dt: float) -> bool:
	return telegraph.get("stuck", false)


static func _key(world: World, slot: int) -> Vector2i:
	return Vector2i(world.get_instance_id() % 0x7fffffff, slot)


## The crust breaking where the pincer lands.
static func _sting_view(world: World, telegraph: Dictionary) -> void:
	var yaw := float(telegraph.yaw)
	var at: Vector3 = telegraph.points[0] + PlayerMotor.aim_dir(yaw, 0.0) * float(telegraph.length) * STING_TIP
	at.y = world.level.height_at(at.x, at.z)
	var size := float(telegraph.get("size", 1.0))
	Fx.show("shockwave", world.fx_root(), {"position": at, "radius": 1.6 * size, "color": DUST})
	world.leave_mark("crater", at, Vector2.ONE * 1.7 * size, yaw)
	GroundMarks.press(at, 1.4 * size)


## Stands and stares. It walks, slowly, only to where it can see somebody; having marked them it comes with the mace.
func _watcher(turn: EnemyTurn) -> bool:
	var world := turn.world
	var i := turn.enemy
	var key := _key(world, i)
	turn.facing = turn.to_target()
	if turn.distance <= MACE_FAR and turn.cast("salt_mace"):
		return true
	if turn.attack():
		return true
	var march: Dictionary = _marches.get(key, {})
	if not march.is_empty() and march.gen == world.enemies.gen[i]:
		march.left -= turn.delta
		if march.left > 0.0:
			turn.pace *= MARCH_PACE
			if turn.distance > turn.reach * 0.8:
				turn.direction = turn.way()
				turn.facing = Vector3.ZERO
			return true
	_marches.erase(key)
	if turn.distance <= GAZE_RANGE and _sees(world, i, turn.target):
		_looks[key] = {"world": world, "slot": i, "gen": world.enemies.gen[i], "peer": turn.target, "unseen": 0.0,
			"cast": false}
		if turn.cast("salt_gaze"):
			_looks[key].cast = true
		else:
			_looks.erase(key)
	elif turn.distance > turn.reach:
		turn.direction = turn.way()
		turn.facing = Vector3.ZERO
		turn.pace *= 0.7
	return true


## Whether the gazer in `slot` sees player `peer`: one still standing, with no ground, ruin or rock between its eye and
## their chest, and nobody's body.
func _sees(world: World, slot: int, peer: int) -> bool:
	var p: Player = world.players.get(peer)
	if p == null or not p.alive:
		return false
	var e := world.enemies
	var eye: Vector3 = e.pos[slot] + Vector3(0.0, e.height_of(slot) * EYE_AT, 0.0)
	var to := p.position + Vector3(0.0, 1.0, 0.0) - eye
	var clear := e.radius_of(slot) + 0.1
	var far := to.length() - clear - 0.5
	if far <= 0.0:
		return true
	var dir := to.normalized()
	var from := eye + dir * clear
	if world.aim_ray(from, dir, far, {"kind": "enemy", "id": slot}).hit:
		return false
	var body := e.raycast(from, dir, far)
	if not body.is_empty() and int(body[0]) != slot:
		return false
	for other: Player in world.players.values():
		if other != p and other.alive \
				and EnemyBody.along(from, dir, far, other.position, 1.8, 0.4, 0.0) >= 0.0:
			return false
	return true


## Every tick of a run: a gazer's eye follows whom it looks at, and lets go once they are out of sight.
func _watch_on(ctx: Dictionary) -> void:
	var world: World = ctx.world
	for key: Vector2i in _looks.keys():
		var look: Dictionary = _looks[key]
		if look.world != world:
			continue
		var e := world.enemies
		var slot: int = look.slot
		if e.alive[slot] == 0 or e.gen[slot] != look.gen or not _looking(world, slot):
			_looks.erase(key)
			continue
		look.unseen = 0.0 if _sees(world, slot, look.peer) else look.unseen + float(ctx.delta)
		if look.unseen > GAZE_GRACE:
			_looks.erase(key)
			world.enemy_attacks.end_casts_of(slot)
			e.rooted[slot] = minf(e.rooted[slot], 0.5)
			continue
		var p: Player = world.players.get(look.peer)
		if p:
			var to: Vector3 = p.position - e.pos[slot]
			e.yaw[slot] = atan2(-to.x, -to.z)


static func _looking(world: World, slot: int) -> bool:
	return world.enemy_attacks.casts.any(func(c: Dictionary) -> bool:
		return c.slot == slot and c.def.id == "salt_gaze")


static func _no_outline(_telegraph: Dictionary) -> Array:
	return []


func _aim_look(world: World, telegraph: Dictionary) -> void:
	var look: Dictionary = _looks.get(_key(world, int(telegraph.enemy)), {})
	if look.is_empty():
		return
	telegraph.values["peer"] = look.peer
	var p: Player = world.players.get(look.peer)
	if p:
		var to: Vector3 = p.position - (telegraph.points[0] as Vector3)
		telegraph.yaw = atan2(-to.x, -to.z)


## The look has lasted: whoever is still in it is marked, and the gazer comes for them.
func _look_taken(world: World, telegraph: Dictionary, slot: int) -> void:
	var key := _key(world, slot)
	var look: Dictionary = _looks.get(key, {})
	_looks.erase(key)
	var peer := int(telegraph.values.get("peer", 0))
	if slot < 0 or look.is_empty() or not _sees(world, slot, peer):
		return
	Effects.apply(world, {"kind": "enemy", "id": slot}, world.enemies.sides.body(peer), "salt_marked")
	_marches[key] = {"gen": world.enemies.gen[slot], "left": MARCH_TIME}


## The thread of light from its eye to whom it is looking at.
static func _look_view(world: World, telegraph: Dictionary, node: Node3D) -> void:
	var view := WatchView.new()
	view.setup(world, telegraph, EYE_AT)
	node.add_child(view)


static func _mace_view(world: World, telegraph: Dictionary) -> void:
	var size := float(telegraph.get("size", 1.0))
	var at: Vector3 = telegraph.points[0] + PlayerMotor.aim_dir(float(telegraph.yaw), 0.0) * 1.9 * size
	at.y = world.level.height_at(at.x, at.z)
	Fx.show("shockwave", world.fx_root(), {"position": at, "radius": 1.3 * size, "color": DUST})
	world.leave_mark("crater", at, Vector2.ONE * 1.3 * size, float(telegraph.yaw))
