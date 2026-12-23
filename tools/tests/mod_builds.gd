extends Node
## What mods can change of a build (World.set_modifier, EffectDef.stats, ability gates and costs, item rules, healing and
## final damage), the server's side on a world of its own. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/mod_builds.gd

var _world: World
var _frames := 0
var _failed := 0
var _api: ModApi
## What the hook "stats.compute" was last told: [body, world].
var _told: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings saved on the way.
	Settings.load_file("user://mod_builds_%d.cfg" % OS.get_process_id())
	Mods.load_all("client")
	InputSetup.apply()
	_api = ModApi.new(ModInfo.from_file("res://mods_src/example_shock/mod.json"))
	_register()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _register() -> void:
	_api.effect({"id": "t_rage", "duration": 5.0, "max_stacks": 3, "stats": {"move_speed": 2.0, "max_health": 100.0}})
	_api.ability({"id": "t_bolt", "mana_cost": 20.0, "cooldown": 10.0, "charges": 2,
		"can_use": func(p: Player, _stacks: int) -> bool: return not p.motor.get("silenced", false)})
	_api.item({"id": "t_bolt_item", "ability": "t_bolt", "hidden": true})
	Hooks.on("ability.check", func(ctx: Dictionary) -> void:
		if ctx.ability == "t_bolt" and (ctx.body as Player).motor.get("combo_points", 0) > 0:
			ctx.mana = 0.0
			ctx.cooldown = 2.0)
	Hooks.on("stats.compute", func(ctx: Dictionary) -> void:
		if not ctx.enemy:
			_told = [ctx.body, ctx.world])


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_effect_stats()
	_check_modifiers()
	_check_abilities()
	DirAccess.remove_absolute(Settings.path)
	print("[test] mod_builds: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _player(peer: int) -> Player:
	var p: Player = _world.players.get(peer)
	if p == null:
		p = _world._create_player(peer, "T%d" % peer, false, Vector3.ZERO)
		_world.set_character(p, "spearman")
		p.hp = p.stats.max_health
		p.mana = p.stats.max_mana
	return p


func _me(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _enemy() -> Dictionary:
	var at := Vector3(20, 0, 20)
	at.y = _world.level.height_at(at.x, at.z)
	return {"kind": "enemy", "id": _world.enemies.spawn("spider", at, {}, 1.0)}


func _check_effect_stats() -> void:
	var p := _player(1)
	var speed: float = p.stats.move_speed
	var health: float = p.stats.max_health
	_check("stats.compute knows the body and the world", _told, [_me(p), _world])
	p.hp = health * 0.5
	Effects.apply(_world, _me(p), _me(p), "t_rage", -1.0, 1.0, 2)
	_check("an effect adds its stats per stack", [p.stats.move_speed, p.stats.max_health], [speed + 4.0, health + 200.0])
	_check("... and keeps the share of health", p.hp, (health + 200.0) * 0.5)
	p._step_effects(10.0)
	p._sync_motor_effects()
	_check("... until it runs out", [p.stats.move_speed, p.stats.max_health, p.hp], [speed, health, health * 0.5])

	var foe := _enemy()
	var was: float = _world.ref_stats(foe).move_speed
	var full: float = _world.ref_max_health(foe)
	Effects.apply(_world, _me(p), foe, "t_rage")
	_check("an enemy's too", [_world.ref_stats(foe).move_speed, _world.ref_max_health(foe)], [was + 2.0, full + 100.0])
	_world.enemies._step_effects(foe.id, 10.0)
	_check("... until it runs out", [_world.ref_stats(foe).move_speed, _world.ref_max_health(foe)], [was, full])


func _check_modifiers() -> void:
	var p := _player(1)
	var health: float = p.stats.max_health
	var damage: float = p.stats.damage_pct
	p.hp = health * 0.5
	_check("set_modifier", _world.set_modifier(_me(p), "talent", {"max_health": 50.0, "damage_pct": 10.0, "nonsense": 1.0}), true)
	_check("... adds to the stats", [p.stats.max_health, p.stats.damage_pct, p.modifiers.talent.has("nonsense")],
		[health + 50.0, damage + 10.0, false])
	_check("... keeps the share of health", p.hp, (health + 50.0) * 0.5)
	_world.set_modifier(_me(p), "other", {"damage_pct": 5.0})
	_check("... sources add up", p.stats.damage_pct, damage + 15.0)
	_world.set_modifier(_me(p), "talent", {})
	_check("... and an empty one takes its own back", [p.stats.max_health, p.stats.damage_pct], [health, damage + 5.0])
	p.recompute_stats()
	_check("... which survives a recompute", p.stats.damage_pct, damage + 5.0)
	var state := p.save_state()
	p.modifiers.clear()
	p.restore_state(state)
	_check("... and a reconnect", p.stats.damage_pct, damage + 5.0)
	_world.set_modifier(_me(p), "other", {})

	var foe := _enemy()
	var full: float = _world.ref_max_health(foe)
	_world.set_modifier(foe, "curse", {"max_health": full})
	_check("an enemy's modifier", _world.ref_max_health(foe), full * 2.0)
	_world.enemies.kill(foe.id)
	var next := _enemy()
	_check("... is gone with it", [next.id == foe.id, _world.ref_max_health(next)], [true, full])
	_check("... and nobody's body takes none", _world.set_modifier({"kind": "none", "id": 0}, "x", {"armor": 1.0}), false)


func _frame_with(id: String) -> Array:
	return [1, 0.0, 0.0, 0.0, 0.0, 0, [Abilities.index_of(id)], 0]


func _check_abilities() -> void:
	var p := _player(1)
	_world.give_item(p, "t_bolt_item")
	p.mana = p.stats.max_mana
	var full: float = p.mana
	var def: AbilityDef = Content.abilities.t_bolt
	p.motor["silenced"] = true
	_check("can_use refuses", Abilities.activate(p, _frame_with("t_bolt")), [] as Array[String])
	_check("... and spends nothing", [p.mana, p.ability_state.t_bolt], [full, [2, 0.0, 2]])
	_check("... the press is answered as refused", p._refused(def), true)
	p.motor["silenced"] = false
	_world.set_modifier(_me(p), "haste", {"cooldown_pct": -50.0, "mana_cost_pct": -25.0})
	_check("the stats change the cost and the cooldown", [Abilities.cost_of(def, p.stats), Abilities.cooldown_of(def, p.stats)],
		[15.0, 5.0])
	var weapons := Abilities.table().filter(func(d: AbilityDef) -> bool: return d.weapon != null)
	_check("... weapons keep their pace", weapons.all(func(d: AbilityDef) -> bool:
		return Abilities.cooldown_of(d, p.stats) == d.cooldown), true)
	var tip := HoverTip.of_ability(def, p.items, p.stats)
	_check("... and the tip says so", [tip.cost, tip.cooldown], [15.0, 5.0])
	_check("it goes off", Abilities.activate(p, _frame_with("t_bolt")), ["t_bolt"] as Array[String])
	_check("... at that price", [p.mana, p.ability_state.t_bolt], [full - 15.0, [1, 5.0, 2, 5.0]])
	p.motor["combo_points"] = 3
	Abilities.activate(p, _frame_with("t_bolt"))
	_check("the hook's own price and cooldown", [p.mana, p.ability_state.t_bolt], [full - 15.0, [0, 5.0, 2, 2.0]])
	Abilities.recharge(p.ability_state, 5.0)
	_check("... for the charges that follow", p.ability_state.t_bolt, [1, 2.0, 2, 2.0])
	p.motor["combo_points"] = 0
	_world.set_modifier(_me(p), "haste", {})
	_world.take_item(p, "t_bolt_item")


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if got is float and want is float:
		ok = is_equal_approx(got, want)
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
