extends RefCounted
## The creatures of the Salt Waste (planet `salt_waste`), a flat floor where everything is seen from far off and there
## is nowhere to hide.
##
## The dry pincertail strikes far and along a narrow lane: a step aside beats it, and a blow that lands on nobody stays
## stuck in the crust, which is the moment to go for it. They live only where a planet names them (Fauna), so their own
## weight is 0.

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
## The light of its eyes, and the dust of the crust.
const AMBER := Color(1.0, 0.68, 0.2)
const DUST := Color(0.93, 0.9, 0.84)

var api: ModApi
## Enemy slot -> whether the strike it has under way has hit somebody.
var _landed: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_attacks()
	_register_enemies()
	api.fauna("salt_waste", {"salt_pincer": 0.24})
	api.on("damage.after", _hit_done)


## The game's own recordings, chosen to fit.
func _register_sounds() -> void:
	_sound("salt_pincer_nip", "spider_attack", 4, -8.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 25.0})
	_sound("salt_pincer_warn", "grabber_warn", 3, -3.0, {"max_voices": 3, "min_interval": 0.15, "max_distance": 45.0,
		"priority": 1, "subtitle": "CAPTION_SALT_PINCER"})
	_sound("salt_pincer_strike", "boulder_impact", 4, -8.0, {"max_voices": 3, "min_interval": 0.1, "max_distance": 45.0})
	_sound("salt_pincer_death", "spider_death", 5, -2.0, {"max_voices": 3, "min_interval": 0.08})


func _sound(id: String, from: String, variants: int, volume_db: float, extra: Dictionary) -> void:
	var files: Array = []
	for i in variants:
		files.append("sounds/enemies/%s_%02d.wav" % [from, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_attacks() -> void:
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
		"cost": 17.0,
		"gold": 13.0,
		"weight": 0.0,
		"control_resist": 20.0,
		"color": AMBER,
		"model": "models/salt_pincer.glb",
		"behavior": _pincer, "behavior_apart": true,
		"attack_sound": "salt_pincer_nip",
		"death_sound": "salt_pincer_death",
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
		var side := 1.0 if turn.enemy % 2 == 0 else -1.0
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
