extends Node
## mods_src/example_turret on a server World: the kit's ability puts down a turret that shoots enemies for its owner
## and that enemies attack, and the cart rolls along its points while somebody stands by it. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/example_turret.gd

const DT := 1.0 / 60.0

var _world: World
var _p: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file("res://mods_src/example_turret/mod.json"))
	Content.register_enemy(EnemyDef.new({"id": "t_walker", "health": 20.0, "speed": 4.0, "damage": 5.0,
		"attack_range": 2.0}, "test"))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_run()


func _run() -> void:
	_check("the mod loaded without problems",
		(Mods.problems + ModCheck.run([])).filter(func(t: String) -> bool: return "example_turret" in t), [])
	_flatten()
	var home := Vector3(0.0, 0.0, 20.0)
	_p = _world._create_player(1, "T1", false, home)
	_world.set_character(_p, "spearman")
	_check_turret()
	_check_cart()
	print("[test] example_turret: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_turret() -> void:
	var all := _world.entities
	var caster := {"kind": "player", "id": 1}
	var def: AbilityDef = Content.abilities["example_turret_deploy"]
	_p.yaw = 0.0
	def.use.call(_world, caster, 1)
	def.use.call(_world, caster, 1)
	_check("one turret at a time, in front of its owner",
		[all.count(), all.list.values()[0].position.distance_to(_p.position) < 2.5], [1, true])
	var turret: Dictionary = all.list.values()[0]
	var i := _world.enemies.spawn("t_walker", turret.position + Vector3(0.0, 0.0, -10.0), {}, 3.0)
	var kills: int = _world.counters.kills
	_step(240)
	_check("it shoots the enemy, and the kill is its owner's", [_world.enemies.alive[i], _world.counters.kills],
		[0, kills + 1])
	i = _world.enemies.spawn("t_walker", turret.position + Vector3(1.5, 0.0, 0.0), {}, 1000.0)
	_step(240)
	_check("an enemy attacks it", turret.health < turret.max_health, true)
	_check("the key takes it back", Interact.pick(_world, _p, {}, {}).is_empty(), false)
	Interact.use(_world, _p, Interact.pick(_world, _p, {}, {}))
	_check("... and it is gone", all.count(), 0)
	_world.enemies.clear()


func _check_cart() -> void:
	var all := _world.entities
	var mod: ModBase = Mods._instances.back()
	var id: int = mod.place_cart(_world)
	_check("the cart is placed", [id > 0, _world.objectives.list.has("example_cart")], [true, true])
	var cart := all.info(id)
	var start: Vector3 = cart.position
	_p.teleport(start + Vector3(30.0, 0.0, 0.0))
	_step(30)
	_check("it waits while nobody is by it", cart.position, start)
	for n in 60:
		_p.teleport(cart.position + Vector3(2.0, 0.0, 0.0))
		_step(30)
		if _world.objectives.list.example_cart.get("done", false):
			break
	_check("it rolls to the end while somebody is",
		[_world.objectives.list.example_cart.done, _world.objectives.list.example_cart.progress, _p.gold > 0.0],
		[true, 1.0, true])
	_check("... far from where it began", cart.position.distance_to(start) > 10.0, true)


## Server ticks as World._server_tick runs them.
func _step(ticks: int) -> void:
	for n in ticks:
		_world.tick += 1
		if _world.tick % NetConst.ENEMY_TICK_EVERY == 0:
			_world.enemies.step(DT * NetConst.ENEMY_TICK_EVERY)
			_world.enemy_attacks.step(DT * NetConst.ENEMY_TICK_EVERY)
			_world.projectiles.step(DT * NetConst.ENEMY_TICK_EVERY)
		_world.entities.step(DT)


func _flatten() -> void:
	var level := _world.level
	for z in range(-70, 60):
		for x in range(-40, 41):
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			var k := cz * level._hsize + cx
			if k >= 0 and k < level.heights.size():
				level.heights[k] = 0.0


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
