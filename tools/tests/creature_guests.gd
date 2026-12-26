extends Node
## Creatures away from home (mods/core/creature_range.gd): on every planet each guest, put down where the director puts
## those it buys, finds its way to a hero who stands still and hurts them. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/creature_guests.gd
## GUESTS_ON=planet,planet looks at these planets only ("first" is the first one).

const CreatureRange := preload("res://mods/core/creature_range.gd")
const SEED := 4
const EACH := 4
const DT := NetConst.PHYS_DT
## They come over the whole map, and the ones that lie in wait do so for up to 20 s.
const TIME := 75.0

var _world: World
var _p: Player
var _planet := ""
var _hurt := 0.0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Hooks.on("level.choose", func(ctx: Dictionary) -> void:
		ctx.planet = _planet
		ctx.seed = SEED)
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.items = {})
	# Counted and not taken: a hero who dies would begin a new run, on another planet.
	Hooks.on("damage.before", func(ctx: Dictionary) -> void:
		if ctx.target.kind == "player":
			_hurt += ctx.amount
			ctx.cancel = true)
	_run()


func _run() -> void:
	var planets: Array = CreatureRange.GUESTS.keys()
	if OS.has_environment("GUESTS_ON"):
		planets = Array(OS.get_environment("GUESTS_ON").replace("first", "").split(","))
	_planet = planets[0]
	_world = World.new()
	add_child(_world)
	_world.setup_server(SEED)
	_world.set_physics_process(false)
	await _frames(3)
	_p = _world._create_player(1, "T1", false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(_p, "")
	for planet: String in planets:
		_planet = planet
		_world.stages.begin(_world.stages.choose("run"))
		await _frames(3)
		_world.director.enabled = false
		_check("this is the planet", _world.stages.info.planet, planet)
		for id: String in CreatureRange.GUESTS[planet]:
			_meet(id)
	print("[test] creature_guests: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _meet(id: String) -> void:
	_world.enemies.clear()
	_world.enemy_attacks.clear()
	_world.projectiles.clear()
	var at := _world.level.player_spawn_point(_world.rng)
	_p.teleport(at)
	_p.alive = true
	_p.effects.clear()
	var put := 0
	for k in EACH:
		var spot: Variant = _world.pick_enemy_spawn_point()
		if spot != null and _world.director.put(id, spot) >= 0:
			put += 1
	_check("%s: they are put down on '%s'" % [id, _planet], put, EACH)
	_hurt = 0.0
	var first := INF
	var time := 0.0
	while time < TIME and _hurt < 30.0:
		_world._server_tick(DT)
		if _hurt > 0.0:
			first = minf(first, time)
		time += DT
	print("[test] '%s' %s: first hit after %.0f s, %.0f damage by %.0f s" % [_planet, id, first, _hurt, time])
	_check("%s hurts a hero on '%s'" % [id, _planet], _hurt > 0.0, true)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("[test] FAILED %s: got %s, want %s" % [what, got, want])
