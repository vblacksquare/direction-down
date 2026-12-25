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
var _double := false
var _listening := false
var _example: ModBase
var _factor := 1.0
var _heals: Array = []
var _seen: Array = []
var _changes: Array = []
var _rolled_for: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for the key bindings saved on the way.
	Settings.load_file("user://mod_builds_%d.cfg" % OS.get_process_id())
	Mods.load_all("client")
	InputSetup.apply()
	_api = ModApi.new(ModInfo.from_file("res://tools/tests/mods/example_shock/mod.json"))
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
	_api.item({"id": "t_crown", "max_copies": 2, "hidden": true})
	_api.item({"id": "t_bow_charm", "characters": ["archer"], "hidden": true})
	_api.item({"id": "t_cursed", "hidden": true})
	Hooks.on("item.before_take", func(ctx: Dictionary) -> void:
		if ctx.item == "t_cursed":
			ctx.why = "HUD_TOO_MANY_PICKUPS"
			ctx.cancel = true
		elif ctx.item == "armor_plate" and _double:
			ctx.count *= 2)
	Hooks.on("items.changed", func(ctx: Dictionary) -> void:
		_changes.append([ctx.player.id, ctx.item, ctx.before, ctx.after]))
	Hooks.on("chest.roll", func(ctx: Dictionary) -> void:
		_rolled_for.append(ctx.player))
	# The example mod, registered the way the loader would.
	_example = preload("res://tools/tests/mods/example_shapeshifter/main.gd").new()
	_example.api = ModApi.new(ModInfo.from_file("res://tools/tests/mods/example_shapeshifter/mod.json"))
	_example._mod_init()
	Hooks.on("heal.before", func(ctx: Dictionary) -> void:
		if not _listening:
			return
		_heals.append([ctx.reason, ctx.source.kind, ctx.target.id])
		ctx.amount *= _factor)
	Hooks.on("mana.before", func(ctx: Dictionary) -> void:
		if not _listening:
			return
		_heals.append(["mana " + ctx.reason, ctx.source.kind, ctx.target.id])
		ctx.amount *= _factor)
	Hooks.on("damage.apply", func(ctx: Dictionary) -> void:
		if ctx.tags.get("capped", false):
			_seen = [ctx.amount, ctx.crits]
			ctx.amount = minf(ctx.amount, 5.0))
	Hooks.on("damage.crit", func(ctx: Dictionary) -> void:
		if ctx.tags.has("sure"):
			ctx.chance = 1.0 if ctx.tags.sure else 0.0
			ctx.mult = 3.0)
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
	_check_items()
	_check_healing()
	_check_damage()
	_check_forms()
	DirAccess.remove_absolute(Settings.path)
	print("[test] mod_builds: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _player(peer: int) -> Player:
	var p: Player = _world.players.get(peer)
	if p == null:
		p = _world._create_player(peer, "T%d" % peer, false, Vector3.ZERO)
		_world.set_character(p, "navij")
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


func _drop_at_feet(p: Player, item_id: String) -> Dictionary:
	_world.pickups.launch(item_id, p.position, p)
	var entry: Dictionary = _world.pickups.list.values().back()
	entry.lands_at = 0.0
	return entry


func _check_items() -> void:
	var p := _player(1)
	var q := _player(2)
	_changes.clear()
	_check("an item's max_copies", [_world.give_item(p, "t_crown", 5), p.items.t_crown, _world.give_item(p, "t_crown")],
		[2, 2, 0])
	_check("... and why none", _world.take_refusal(p, "t_crown"), "HUD_ITEM_MAX")
	_check("items.changed says before and after", _changes, [[1, "t_crown", 0, 2]])
	var lying := _drop_at_feet(p, "t_crown")
	_check("a refused pickup stays on the ground", [_world.pickups.take(p, lying), _world.pickups.list.has(lying.id)],
		[false, true])
	_check("... and another may take it", [_world.pickups.take(q, lying), q.items.t_crown], [true, 1])
	_check("an item for some characters only", [_world.give_item(p, "t_bow_charm"), _world.take_refusal(p, "t_bow_charm")],
		[0, "HUD_ITEM_CHARACTER"])
	var archer := _player(3)
	_world.set_character(archer, "archer")
	_check("... and its own", _world.give_item(archer, "t_bow_charm"), 1)
	_check("the hook refuses, with its own words", [_world.give_item(p, "t_cursed"), _world.take_refusal(p, "t_cursed")],
		[0, "HUD_TOO_MANY_PICKUPS"])
	_double = true
	_check("... or changes the count", _world.give_item(p, "armor_plate"), 2)
	_double = false
	_check("a gift past the limit does not happen", [_world.pass_item(q, p, "t_crown"), q.items.t_crown, p.items.t_crown],
		[false, 1, 2])
	_changes.clear()
	_world.take_item(p, "armor_plate", 2)
	_world.pass_item(p, q, "t_crown")
	_check("taking and passing are changes too", _changes, [[1, "armor_plate", 2, 0], [1, "t_crown", 2, 1],
		[2, "t_crown", 1, 2]])
	_rolled_for.clear()
	_world.objects.roll_item("common", {"white": 1.0}, [], p)
	_world.objects.roll_item("common", {"white": 1.0})
	_check("chest.roll is told for whom", _rolled_for, [_me(p), {"kind": "none", "id": 0}])
	_check("max_copies and characters are in the room left", [(Content.items.t_crown as ItemDef).room("navij", 1),
		(Content.items.t_bow_charm as ItemDef).room("navij", 0), (Content.items.armor_plate as ItemDef).room("x", 9) > 1000],
		[1, 0, true])


func _check_healing() -> void:
	var p := _player(1)
	_listening = true
	_factor = 2.0
	var me := _me(p)
	p.hp = 10.0
	_world.ref_heal(me, 5.0)
	_check("heal.before changes a heal", [p.hp, _heals], [20.0, [["heal", "none", 1]]])
	_heals.clear()
	p.hp = 10.0
	p.server_tick(0.5)
	_check("... and regeneration", [p.hp, ["regen", "player", 1] in _heals], [10.0 + p.stats.health_regen, true])
	_heals.clear()
	_world.set_modifier(me, "vamp", {"lifesteal": 100.0})
	p.hp = 10.0
	var drained := Combat.deal(_world, me, _enemy(), 4.0, "pure", 1.0, {"sure": false})
	_check("... and lifesteal", [p.hp, _heals], [10.0 + drained.amount * 2.0, [["lifesteal", "player", 1]]])
	_world.set_modifier(me, "vamp", {})
	_heals.clear()
	p.mana = 0.0
	_world.restore_mana(me, 5.0)
	_check("mana.before changes what is restored", [p.mana, _heals], [10.0, [["mana restore", "none", 1]]])
	p.mana = 0.0
	p._simulate([1, 0.0, 0.0, 0.0, 0.0, 0, [], 0], 1.0)
	_check("... and what comes back by itself", p.mana, p.stats.mana_regen * 2.0)
	_factor = -1.0
	p.hp = 10.0
	_world.ref_heal(me, 5.0)
	_check("a heal cannot be turned into harm", p.hp, 10.0)
	_listening = false


func _check_damage() -> void:
	var p := _player(1)
	var me := _me(p)
	var foe := _enemy()
	_world.enemies.hp[foe.id] = 1000.0
	_world.enemies.max_hp[foe.id] = 1000.0
	var dealt := Combat.deal(_world, me, foe, 40.0, "pure", 1.0, {"capped": true, "sure": true})
	_check("damage.crit makes it a sure crit", [_seen, dealt.crits], [[120.0, 1], 1])
	_check("damage.apply has the last word", [dealt.amount, _world.enemies.hp[foe.id]], [5.0, 995.0])
	dealt = Combat.deal(_world, me, foe, 40.0, "pure", 1.0, {"sure": false})
	_check("... or no crit at all", [dealt.amount, dealt.crits], [40.0, 0])


func _press_ability(p: Player, id: String) -> void:
	p._apply_frame(_frame_with(id), 1.0 / 60.0)


func _check_forms() -> void:
	var p := _player(4)
	_world.set_character(p, "shapeshifter")
	_check("the example's hero", [p.character, p.picked, p.ability_state.has("shift")], ["shapeshifter", "shapeshifter", true])
	_world.give_item(p, "armor_plate", 2)
	_press_ability(p, "shift")
	_check("no essence, no change", [p.character, p.ability_state.shift[0]], ["shapeshifter", 1])
	var foe := _enemy()
	_world.enemies.hp[foe.id] = 1000.0
	_world.enemies.max_hp[foe.id] = 1000.0
	Combat.deal(_world, _me(p), foe, 240.0, "pure", 0.0)
	_check("hurting enemies gives essence", p.motor.shapeshifter_essence, 60.0)
	p.hp = p.stats.max_health * 0.5
	_press_ability(p, "shift")
	_check("... which the change spends", [p.character, p.motor.shapeshifter_essence], ["shifted_machine", 10.0])
	_check("... into another body with its weapons, keeping what was collected", [p.ability_state.has("twin_guns"),
		p.ability_state.has("shift"), p.items.armor_plate], [true, false, 2])
	_check("... and its share of health", p.hp / p.stats.max_health, 0.5)
	_check("... and an effect that carries stats", p.stats.attack_speed_pct, 40.0)
	_check("a form is not picked", [_world.builds.joining("shifted_machine", {}),
		_world.builds.joining("shapeshifter", p.save_state()), _world.builds.next_run_character(p)],
		["", "shifted_machine", "shapeshifter"])
	_press_ability(p, "shift_back")
	_check("back again", [p.character, p.items.armor_plate, p.items.has("hex_guns")], ["shapeshifter", 2, false])


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if got is float and want is float:
		ok = is_equal_approx(got, want)
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
