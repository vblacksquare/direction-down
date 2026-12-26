extends RefCounted
## The fauna of the Barren Fields (planet `barren_fields`): what came up where the first settlement sowed. They live only
## where the planet names them (Fauna), so their own weight is 0.
##
## The hungry locusts come three and four together and wait at the edge. One after another they leap high and come down
## with the spear where someone stands (the ring shows where: step out), and between leaps they back off through the
## furrows. The mad cockerel walks in behind a wheel shield, circles and kicks; now and then it throws its head back to
## crow, and if it is let finish, those round it hurry. A heavy blow or a stun while it draws breath stops the crow.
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
## The cockerel circles from this near, metres, and crows when its prey is nearer than CROW_FROM and there is someone
## within CROW_RADIUS to hurry.
const CIRCLE_AT := 3.6
const CROW_FROM := 17.0
const CROW_RADIUS := 10.0
const CROW_MOST := 16
## What a broken crow costs it: seconds it stands reeling.
const REEL := 1.0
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
	_register_looks()
	_register_attacks()
	_register_enemies()
	api.fauna("barren_fields", {"fields_locust": 0.45, "fields_cockerel": 0.3})
	# Last to hear of the purchase, to see it as it will be; first to hear it arrived, before anyone else spawns.
	api.on("director.spawn", _expect, 1000)
	api.on("enemy.spawned", _company, -1000)
	api.on("enemy.push", _struck)
	api.on("run.tick", _hushed)
	_sower = Sower.new(api)
	_sower.register()


## fields_chirr and fields_crow are built by tools/sounds/fields.py.
func _register_sounds() -> void:
	_sound("fields_chirr", 3, -6.0, {"max_voices": 3, "min_interval": 0.12, "max_distance": 40.0, "priority": 1,
		"subtitle": "CAPTION_FIELDS_CHIRR"})
	_sound("fields_crow", 2, -1.0, {"max_voices": 2, "min_interval": 0.3, "max_distance": 60.0, "priority": 1,
		"subtitle": "CAPTION_FIELDS_CROW"})


func _sound(id: String, variants: int, volume_db: float, extra: Dictionary) -> void:
	var files: Array = []
	for i in variants:
		files.append("sounds/enemies/%s_%02d.wav" % [id, i + 1])
	var d := {"id": id, "files": files, "volume_db": volume_db}
	d.merge(extra)
	api.sound(d)


func _register_looks() -> void:
	api.effect({"id": "fields_crowed", "color": Color(1.0, 0.78, 0.34), "priority": 7, "duration": 6.0, "tint": 0.55,
		"buff": true, "move_speed_pct": 25.0, "attack_speed_pct": 30.0})


func _register_attacks() -> void:
	# Up out of its crouch and down on the ring: the ring is where its prey stood when it left the ground.
	api.enemy_attack({"id": "fields_pounce", "shape": "dive", "radius": 2.1, "duration": 0.7, "damage": 17.0,
		"windup": 1.35, "recover": 0.9, "cooldown": 6.0, "min_range": LEAP_NEAR, "max_range": LEAP_RANGE + 1.0,
		"knock": 4.0, "anim": "pounce", "warn_sound": "fields_chirr", "hit_sound": "spider_attack"})
	# The crow hits nobody and draws no red: a straw-coloured ring grows out to where it will be heard.
	api.attack_shape({"id": "fields_crow", "outline": _no_ground, "strike": _crowed, "draw": _draw_crow})
	api.enemy_attack({"id": "fields_crow", "shape": "fields_crow", "damage": 0.0, "windup": 1.45, "recover": 0.55,
		"cooldown": 11.0, "max_range": CROW_FROM + 2.0, "anim": "crow", "warn_sound": "fields_crow"})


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
	api.enemy({
		"id": "fields_cockerel",
		"faction": Fauna.FACTION,
		"health": 160.0,
		"speed": 4.1,
		"damage": 13.0,
		"attack_range": 2.4,
		"attack_cooldown": 1.5,
		"radius": 0.65,
		"height": 2.35,
		"cost": 20.0,
		"gold": 15.0,
		"min_difficulty": 1.4,
		"weight": 0.0,
		# Light for its height: a basic blow breaks off its kick.
		"mass": 2.2,
		"color": STRAW,
		"model": "models/fields_cockerel.glb",
		"guard": {"angle": 55.0, "width": 1.6, "reach": 2.5, "reduction": 0.6, "sound": "army_block", "vfx": "burst",
			"look": {"color": STRAW, "size": 0.5}},
		"behavior": _cockerel,
		"attack_sound": "army_strike",
		"death_sound": "army_death",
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


## Comes on behind its wheel, circles while its leg is not ready, and crows when there is someone to hurry.
func _cockerel(turn: EnemyTurn) -> bool:
	var e := turn.world.enemies
	var i := turn.enemy
	turn.facing = turn.to_target()
	if turn.distance <= CROW_FROM and e.ready_for(i, "fields_crow") and _has_company(e, i) and turn.cast("fields_crow"):
		return true
	if turn.attack():
		return true
	if turn.distance > CIRCLE_AT:
		var way := turn.way()
		turn.direction = way
		# Behind the wheel while the way is straight; round a wall it looks where it goes.
		if way.dot(turn.to_target()) < 0.8:
			turn.facing = Vector3.ZERO
		return true
	var to := turn.to_target()
	var side := 1.0 if (e.gen[i] + i) % 2 == 0 else -1.0
	if e.attack_cd[i] <= 0.0:
		if turn.distance > turn.reach * 0.8:
			turn.direction = to
	else:
		var close := clampf((turn.distance - turn.reach) * 0.8, -0.5, 0.5)
		turn.direction = (to.cross(Vector3.UP) * side * 0.6 + to * close).limit_length(1.0)
	return true


## Whether there is anyone of its own near enough to be hurried.
func _has_company(e: EnemyWorld, i: int) -> bool:
	return not _hearers(e, i, e.pos[i]).is_empty()


## Those of its own side within earshot of a crow at `at`, but the one that crows and bosses.
func _hearers(e: EnemyWorld, i: int, at: Vector3) -> Array:
	return Array(e.nearest(at, CROW_RADIUS, CROW_MOST, [i], true)).filter(
		func(o: int) -> bool: return e.defs[e.etype[o]].boss.is_empty() and not e.sides.opposed(i, o))


func _no_ground(_telegraph: Dictionary) -> Array:
	return []


## The crow takes hold: unless a stun stopped its mouth, those that hear it hurry.
func _crowed(world: World, telegraph: Dictionary, enemy: int) -> void:
	var e := world.enemies
	if enemy < 0 or e.alive[enemy] == 0 or e.fx_stun[enemy] == 1:
		return
	var crower := {"kind": "enemy", "id": enemy}
	for o: int in _hearers(e, enemy, telegraph.points[0]):
		Effects.apply(world, crower, {"kind": "enemy", "id": o}, "fields_crowed")
	Effects.apply(world, crower, crower, "fields_crowed")
	world.push_event(["vfx", "shockwave", e.pos[enemy], {"radius": CROW_RADIUS, "color": STRAW, "duration": 0.9}])


## A heavy blow while it draws breath stops the crow (the wait for the next one is already running).
func _struck(ctx: Dictionary) -> void:
	if not ctx.interrupt:
		return
	var world: World = ctx.world
	var i: int = ctx.enemy
	if world.enemies.def_of(i).id != "fields_cockerel":
		return
	for c: Dictionary in world.enemy_attacks.casts:
		if c.slot == i and c.def.id == "fields_crow":
			world.enemy_attacks.end_casts_of(i)
			world.enemies.rooted[i] = REEL
			return


## A stun shuts its beak at once: the crow is called off, and the clients stop drawing and playing it.
func _hushed(ctx: Dictionary) -> void:
	var world: World = ctx.world
	var silenced: Array[int] = []
	for c: Dictionary in world.enemy_attacks.casts:
		if c.def.id == "fields_crow" and c.slot >= 0 and world.enemies.fx_stun[c.slot] == 1:
			silenced.append(c.slot)
	for i: int in silenced:
		world.enemy_attacks.end_casts_of(i)


## Clients: a ring of straw-coloured light that widens from the crower over the windup.
func _draw_crow(telegraph: Dictionary, node: Node3D) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.93
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 4
	ring.mesh = torus
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(STRAW, 0.6)
	ring.material_override = paint
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ring)
	ring.position = telegraph.points[0] + Vector3.UP * 0.12
	ring.scale = Vector3(0.6, 0.25, 0.6)
	ring.create_tween().tween_property(ring, "scale", Vector3(CROW_RADIUS, 0.25, CROW_RADIUS),
		maxf(float(telegraph.windup), 0.05)).set_ease(Tween.EASE_IN)
