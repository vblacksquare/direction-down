extends Node
## The fauna of the Ashen Coast: a planet names who lives on it and mods change that; the first planet is as it was; the
## coast's creatures use the sea (the hoppers, the grabber under it, the spitter above it) and what they do is announced
## and can be jumped. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/coast_fauna.gd

const ID := "ashen_coast"
const CreatureRange := preload("res://mods/core/creature_range.gd")
const COAST := ["coast_hopper", "coast_grabber", "coast_spitter"]
const HOME := ["spider", "wisp", "golem"]
const SEED := 2
const DT := 1.0 / 30.0

var _world: World
var _p: Player
var _flats := Vector3.ZERO
var _dry := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = ID
		ctx.seed = SEED)
	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	_world.set_process(false)
	# About the coast and its water: no moods taking a creature round first (tools/tests/enemy_tactics.gd).
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the mods have no problems", Mods.check(), [] as Array[String])
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_p.set_process(false)
	_p.set_physics_process(false)
	_check_registry()
	_check_who_lives()
	_check_mods_change_it()
	_check_camps()
	_find_ground()
	_check_water()
	_check_grabber()
	_check_hopper()
	_check_spitter()
	print("[test] coast_fauna: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_registry() -> void:
	for id: String in COAST + ["coast_roe"]:
		var def: EnemyDef = Content.enemies.get(id)
		_check(id + " is a creature with a model, a name and a line", [def != null and def.faction == "fauna",
			def != null and ResourceLoader.exists(def.model), tr("ENEMY_" + id.to_upper()) != "ENEMY_" + id.to_upper(),
			tr("ENEMY_%s_LORE" % id.to_upper()) != "ENEMY_%s_LORE" % id.to_upper()], [true, true, true, true])
	_check("one of them shoots", Content.enemies["coast_spitter"].projectile, "coast_brine")
	_check("its effects and the camp have names", ["EFFECT_SEA_FED_NAME", "EFFECT_GRABBED_NAME", "CAMP_COAST_NEST",
		"CAMP_COAST_NEST_CLEARED"].filter(func(k: String) -> bool: return tr(k) == k), [])


func _lives(planet: String) -> Array:
	var out := Fauna.of(planet).keys().filter(func(id: String) -> bool:
		return Content.enemies[id].faction == "fauna")
	out.sort()
	return out


func _check_who_lives() -> void:
	var home: Array = HOME + CreatureRange.GUESTS[""].keys()
	home.sort()
	var coast: Array = COAST + CreatureRange.GUESTS[ID].keys()
	coast.sort()
	_check("the first planet has its own creatures and those that stray there", _lives(""), home)
	_check("... at their own weights", HOME.map(func(id: String) -> float: return Fauna.weight(Content.enemies[id], "")),
		HOME.map(func(id: String) -> float: return Content.enemies[id].weight))
	_check("the coast has its own and those that stray there", _lives(ID), coast)
	var army := Content.enemies["army_bulwark"] as EnemyDef
	_check("the army goes to both", [Fauna.weight(army, ID), Fauna.weight(army, "")], [army.weight, army.weight])
	_check("the director agrees", HOME.map(func(id: String) -> float: return _world.director.weight(Content.enemies[id]))
		+ COAST.map(func(id: String) -> bool: return _world.director.weight(Content.enemies[id]) > 0.0),
		[0.0, 0.0, 0.0, true, true, true])
	_world.difficulty = 3.0
	var picked := {}
	for k in 400:
		picked[_world.director._pick().id] = true
	_check("... and buys nobody from home", HOME.filter(func(id: String) -> bool: return picked.has(id)), [])
	_check("... but every one of the coast", COAST.filter(func(id: String) -> bool: return not picked.has(id)), [])


func _check_mods_change_it() -> void:
	var api := ModApi.new(ModInfo.new())
	api.fauna(ID, {"spider": 0.5, "coast_hopper": 0.0})
	_check("a mod adds a creature to the coast and takes one away", [Fauna.of(ID).get("spider", 0.0),
		Fauna.of(ID).has("coast_hopper")], [0.5, false])
	api.fauna("", {"coast_spitter": 0.2})
	_check("... or brings one to the first planet", Fauna.of("").get("coast_spitter", 0.0), 0.2)
	Content.fauna.clear()
	var seen: Array = []
	var hook := func(ctx: Dictionary) -> void:
		seen.append([ctx.planet, ctx.stage])
		ctx.weights["spider"] = 1.0
	Hooks.on("level.fauna", hook)
	_world.director._fauna_of = []
	_check("the hook changes who lives on a level", _world.director.weight(Content.enemies["spider"]), 1.0)
	_world.director.weight(Content.enemies["wisp"])
	_check("... asked once for it", seen, [[ID, 0]])
	Hooks.off("level.fauna", hook)
	_world.director._fauna_of = []


func _check_camps() -> void:
	_world.camps.plan()
	var kinds := {}
	for camp: Dictionary in _world.camps.list:
		kinds[camp.kind] = int(kinds.get(camp.kind, 0)) + 1
	_check("the coast's nests and the army's outposts, no nest from home", [kinds.get("coast_nest", 0),
		kinds.get("outpost", 0), kinds.get("nest", 0)], [2, 1, 0])
	PlanetDef.current = null
	_world.director._fauna_of = []
	_check("on the first planet the coast's nest does not stand", [_world.camps.stands_here(Content.camps["coast_nest"]),
		_world.camps.stands_here(Content.camps["nest"]), _world.camps.stands_here(Content.camps["outpost"])],
		[false, true, true])
	PlanetDef.current = Content.planets[ID]
	_world.director._fauna_of = []
	_world.camps.clear()


## A spot the tide covers with open ground round it, and one it never reaches.
func _find_ground() -> void:
	var level := _world.level
	var high := float(level.tide.clock.rules.high)
	var low := float(level.tide.clock.rules.low)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 20000:
		var p := Vector3(rng.randf_range(-150.0, 150.0), 0.0, rng.randf_range(-150.0, 150.0))
		p.y = level.height_at(p.x, p.z)
		var like := func(dx: float, dz: float) -> bool:
			var h := level.height_at(p.x + dx, p.z + dz)
			return h < high - 0.4 if p.y < high - 0.4 else h > high + 0.05 and absf(h - p.y) < 0.25
		var open: bool = like.call(14.0, 0.0) and like.call(-3.0, 0.0) and like.call(7.0, 0.0) and like.call(0.0, 3.0) \
			and like.call(0.0, -3.0) and like.call(3.0, 0.0)
		if not open:
			continue
		# Not a channel: with the sea out it is dry.
		if p.y < high - 0.4 and p.y > low + 0.1 and _flats == Vector3.ZERO and not level.is_water(p.x, p.z):
			_flats = p
		elif p.y > high + 0.05 and _dry == Vector3.ZERO:
			_dry = p
		if _flats != Vector3.ZERO and _dry != Vector3.ZERO:
			break
	_check("there is open ground the tide covers, and open ground it does not", [_flats != Vector3.ZERO,
		_dry != Vector3.ZERO], [true, true])


func _sea(phase: String) -> void:
	var tide := _world.level.tide
	tide.phase = phase
	tide.height = float(tide.clock.rules.high if phase == TideClock.HIGH else tide.clock.rules.low)


func _clear() -> void:
	_world.enemies.clear()
	_world.enemy_roles.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	_world.events.clear()


func _place(p: Vector3) -> void:
	_p.position = p
	_p.velocity = Vector3.ZERO
	_p.effects.clear()
	_p.hp = float(_p.stats["max_health"])


## Steps the enemies, as a tick of the server does; `watch` is called after each step.
func _step(seconds: float, watch: Callable = Callable()) -> void:
	for k in int(seconds / DT):
		_world.tick += 1
		_world.run_time += DT
		_world.enemies.step(DT)
		_world.enemy_roles.step(DT)
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)
		if watch.is_valid():
			watch.call()


func _has(target: Dictionary, effect: String) -> bool:
	return Effects.stacks(_world, target, effect) > 0


func _enemy(slot: int) -> Dictionary:
	return {"kind": "enemy", "id": slot}


func _check_water() -> void:
	_clear()
	_place(Vector3(200.0, 30.0, 200.0))
	var enemies := _world.enemies
	var hopper: EnemyDef = Content.enemies["coast_hopper"]
	_sea(TideClock.HIGH)
	_check("a hopper is quick in the water", enemies.pace_at(hopper, _flats), 1.4)
	_check("... and clumsy on dry ground", enemies.pace_at(hopper, _dry), 0.7)
	_check("a spider is slowed by the tide as before", enemies.pace_at(Content.enemies["spider"], _flats),
		_world.level.ground_mult(_flats))
	var wet := enemies.spawn("coast_hopper", _flats, {}, 1.0)
	var dry := enemies.spawn("coast_hopper", _dry, {}, 1.0)
	_step(1.0)
	_check("in the water it glows, on dry ground it does not", [_has(_enemy(wet), "sea_fed"), _has(_enemy(dry), "sea_fed")],
		[true, false])
	_clear()
	_sea(TideClock.LOW)
	wet = enemies.spawn("coast_hopper", _flats, {}, 1.0)
	var spitter := enemies.spawn("coast_spitter", _dry, {}, 1.0)
	_step(1.0)
	_check("with the sea out neither", [_has(_enemy(wet), "sea_fed"), _has(_enemy(spitter), "sea_fed")], [false, false])
	_sea(TideClock.RISING)
	_step(1.0)
	_check("with the sea coming the spitter has it on its side, up on dry ground too", _has(_enemy(spitter), "sea_fed"), true)


## The grabber lies still where the sea can bury it, and its ring can be stepped out of or jumped.
func _check_grabber() -> void:
	_clear()
	_sea(TideClock.HIGH)
	_place(_flats + Vector3(12.0, 0.0, 0.0))
	var enemies := _world.enemies
	var slot := enemies.spawn("coast_grabber", _flats, {}, 1.0)
	var from := enemies.pos[slot]
	_step(3.0)
	_check("it lies in wait, unmoving", Vector2(enemies.pos[slot].x - from.x, enemies.pos[slot].z - from.z).length() < 0.2, true)
	_check("... and does nothing yet", _world.enemy_attacks.casts.size(), 0)

	_place(_flats + Vector3(5.0, 0.0, 0.0))
	var taken := [0.0]
	var full: float = _p.hp
	var seen := func() -> void:
		taken[0] = maxf(taken[0], full - _p.hp)
	_step(0.8, seen)
	_check("coming near, a ring opens under the player, harmless while it warns", [_world.enemy_attacks.casts.size(),
		taken[0]], [1, 0.0])
	var held := [false]
	_step(0.7, func() -> void:
		seen.call()
		held[0] = held[0] or _has({"kind": "player", "id": 1}, "grabbed"))
	_check("standing in it: hurt and held", [taken[0] > 0.0, held[0]], [true, true])

	_clear()
	slot = enemies.spawn("coast_grabber", _flats, {}, 1.0)
	_place(_flats + Vector3(5.0, 0.0, 0.0))
	taken[0] = 0.0
	_step(0.8, seen)
	_p.position.y += 1.2
	_step(0.6, seen)
	_check("jumped over, it takes nothing", [taken[0], _has({"kind": "player", "id": 1}, "grabbed")], [0.0, false])

	_clear()
	_place(_flats + Vector3(12.0, 0.0, 0.0))
	slot = enemies.spawn("coast_grabber", _flats, {}, 1.0)
	enemies.hp[slot] -= 10.0
	from = enemies.pos[slot]
	_step(2.0)
	_check("hurt, it stops waiting and comes", enemies.pos[slot].x - from.x > 1.0, true)


func _check_hopper() -> void:
	_clear()
	_sea(TideClock.HIGH)
	_place(_flats + Vector3(6.0, 0.0, 0.0))
	var slot := _world.enemies.spawn("coast_hopper", _flats, {}, 1.0)
	var full: float = _p.hp
	_step(3.0)
	_check("a hopper gets to its prey through the water and nips", [_world.enemies.pos[slot].distance_to(_p.position) < 3.0,
		_p.hp < full], [true, true])


func _check_spitter() -> void:
	_clear()
	_sea(TideClock.LOW)
	_place(_dry + Vector3(14.0, 0.0, 0.0))
	var slot := _world.enemies.spawn("coast_spitter", _dry, {}, 1.0)
	var full: float = _p.hp
	var shots := [0]
	_step(8.0, func() -> void: shots[0] = maxi(shots[0], _world.projectiles.count))
	_check("a spitter shoots its brine from afar", [shots[0] > 0, _world.enemies.pos[slot].distance_to(_p.position) > 6.0,
		_p.hp < full], [true, true, true])
	_check("... and climbs", Content.enemies["coast_spitter"].climbs, true)

	# Somewhere on the coast there is a height over a player's head within its reach: it takes it.
	var level := _world.level
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var found := false
	var climbed := false
	for k in 4000:
		var high := Vector3(rng.randf_range(-200.0, 200.0), 0.0, rng.randf_range(-200.0, 200.0))
		high.y = level.height_at(high.x, high.z)
		if high.y < 2.0 or high.y > 6.0:
			continue
		for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			var target := high + side * 14.0
			target.y = level.height_at(target.x, target.z)
			if target.y > 0.5:
				continue
			var from: Vector3 = high - side * 2.0
			from.y = level.height_at(from.x, from.z)
			_clear()
			_place(target)
			slot = _world.enemies.spawn("coast_spitter", from, {}, 1.0)
			found = true
			_step(6.0)
			climbed = _world.enemies.pos[slot].y > _p.position.y + 1.0
			break
		if climbed:
			break
	_check("with a height near by it goes up and shoots from there", [found, climbed], [true, true])


func _check(what: String, got: Variant, want: Variant) -> void:
	if str(got) == str(want):
		return
	_failed += 1
	printerr("[test] coast_fauna: %s: got %s, want %s" % [what, got, want])
