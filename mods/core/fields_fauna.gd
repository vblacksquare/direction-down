extends RefCounted
## The fauna of the Barren Fields (planet `barren_fields`): what came up where the first settlement sowed. They live only
## where the planet names them (Fauna), so their own weight is 0.
##
## The hungry locusts come three and four together and wait at the edge. One after another they leap high and come down
## with the spear where someone stands (the ring shows where: step out), and between leaps they back off through the
## furrows.
##
## Their master, the Last Sower, is fields_sower.gd.

const Sower := preload("fields_sower.gd")

## A locust waits between these from who it hunts, metres, and backs off from anyone nearer than LOCUST_CLOSE.
const LOCUST_WAIT := 9.0
const LOCUST_FAR := 14.0
const LOCUST_CLOSE := 7.0
## It leaps from between these, at no one higher above it than LEAP_UP, and no two leap at one body sooner than
## LEAP_GAP seconds apart: one after another.
const LEAP_NEAR := 3.5
const LEAP_RANGE := 15.0
const LEAP_UP := 2.5
const LEAP_GAP := 1.1
const LEAPT := "fields_leapt"
## This many more come up round the one the director bought: at least, at most. COMPANY_SPREAD metres from it.
const COMPANY_LEAST := 2
const COMPANY_MOST := 3
const COMPANY_SPREAD := 2.2
## The light of the fields' creatures: old straw.
const STRAW := Color(0.92, 0.66, 0.24)

var api: ModApi
var _sower: Sower
## What "director.spawn" says of a locust the director is buying, until it is on the map; else empty.
var _bought: Dictionary = {}


func _init(p_api: ModApi) -> void:
	api = p_api


func register() -> void:
	_register_sounds()
	_register_attacks()
	_register_enemies()
	api.fauna("barren_fields", {"fields_locust": 0.45})
	# Last to hear of the purchase, to see it as it will be; first to hear it arrived, before anyone else spawns.
	api.on("director.spawn", _expect, 1000)
	api.on("enemy.spawned", _company, -1000)
	_sower = Sower.new(api)
	_sower.register()


## fields_chirr is built by tools/sounds/fields.py.
func _register_sounds() -> void:
	_sound("fields_chirr", 3, -6.0, {"max_voices": 3, "min_interval": 0.12, "max_distance": 40.0, "priority": 1,
		"subtitle": "CAPTION_FIELDS_CHIRR"})


func _sound(id: String, variants: int, volume_db: float, extra: Dictionary) -> void:
	var files: Array = []
	for i in variants:
		files.append("sounds/enemies/%s_%02d.wav" % [id, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_attacks() -> void:
	# Up out of its crouch and down on the ring: the ring is where its prey stood when it left the ground.
	api.enemy_attack({"id": "fields_pounce", "shape": "dive", "radius": 2.1, "duration": 0.7, "damage": 17.0,
		"windup": 1.35, "recover": 0.9, "cooldown": 6.0, "min_range": LEAP_NEAR, "max_range": LEAP_RANGE + 1.0,
		"knock": 4.0, "anim": "pounce", "warn_sound": "fields_chirr", "hit_sound": "spider_attack"})


func _register_enemies() -> void:
	api.enemy({
		"id": "fields_locust",
		"faction": Fauna.FACTION,
		"health": 55.0,
		"speed": 4.4,
		"damage": 7.0,
		"attack_range": 2.1,
		"attack_cooldown": 1.3,
		"radius": 0.55,
		"height": 2.35,
		# One is bought and three or four come: the price is the company's.
		"cost": 30.0,
		"gold": 6.0,
		"min_difficulty": 1.2,
		"weight": 0.0,
		"color": STRAW,
		"model": "models/fields_locust.glb",
		"behavior": _locust,
		"attack_sound": "spider_attack",
		"death_sound": "spider_death",
		"remains": "ashes",
	})


## Only what the director buys for itself has a company: a locust put down or called by name (Director.put, call_one)
## was asked for as one. The hook does not say which it is, so it is read off the director's burst of purchases.
func _expect(ctx: Dictionary) -> void:
	var world: World = ctx.world
	_bought = ctx if ctx.enemy == "fields_locust" and world.director._in_burst else {}


## The other two or three of a company, round the one that was bought, once it has really come: with the items and the
## health it was given, and never past the director's limit.
func _company(ctx: Dictionary) -> void:
	var bought := _bought
	_bought = {}
	if bought.is_empty() or bought.cancel or ctx.def_id != "fields_locust":
		return
	var world: World = ctx.world
	var e := world.enemies
	var first: Vector3 = e.pos[ctx.enemy]
	var count := mini(world.rng.randi_range(COMPANY_LEAST, COMPANY_MOST), world.director.max_enemies - e.hostile_count())
	var from := world.rng.randf() * TAU
	for i in count:
		var at := first + Vector3.FORWARD.rotated(Vector3.UP, from + TAU * i / count) * COMPANY_SPREAD
		var ground := world.level.height_at(at.x, at.z)
		# Not through a wall or off a ledge: there it comes up where the first one does.
		if absf(ground - first.y) > 1.5:
			at = first
		else:
			at.y = ground
		e.spawn("fields_locust", at, (bought.items as Dictionary).duplicate(), bought.hp_mult)


## Waits at the edge and leaps when its turn comes; spears whoever stands next to it.
func _locust(turn: EnemyTurn) -> bool:
	var at: Vector3 = turn.world.enemies.pos[turn.enemy]
	turn.facing = turn.to_target()
	if turn.attack():
		return true
	var now := turn.world.run_time
	# Peer -> when a locust last leapt at it (World.run_time): the crowd's own, so it goes with its EnemyWorld.
	var leapt: Dictionary = turn.world.enemies.get_meta(LEAPT, {})
	var since := now - float(leapt.get(turn.target, -100.0))
	if turn.distance >= LEAP_NEAR and turn.distance <= LEAP_RANGE and absf(turn.target_position.y - at.y) < LEAP_UP \
			and (since >= LEAP_GAP or since < 0.0) and turn.cast("fields_pounce"):
		leapt[turn.target] = now
		turn.world.enemies.set_meta(LEAPT, leapt)
		return true
	var side := 1.0 if turn.enemy % 2 == 0 else -1.0
	if turn.distance < LOCUST_CLOSE:
		turn.direction = -turn.to_target().rotated(Vector3.UP, 0.5 * side)
		turn.facing = Vector3.ZERO
	elif turn.distance > LOCUST_FAR:
		turn.direction = turn.way()
		turn.facing = Vector3.ZERO
	elif turn.distance > LOCUST_WAIT:
		# At the edge: it shifts along it, each its own way.
		turn.direction = turn.to_target().cross(Vector3.UP) * side * 0.3
	return true
