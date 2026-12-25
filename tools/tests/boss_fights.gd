extends Node
## Several boss fights on a server World (BossFight.call_boss): each with its own phases and end, the hooks that name the
## fight, groups that fall together, the boss point made usable again, mini-bosses, and mods_src/example_boss_rush from
## its first rest to its win. Then what a client makes of many fights: the bars and their layout on the smallest screen.
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/boss_fights.gd

const DT := 1.0 / 30.0
const EXAMPLE := "res://mods_src/example_boss_rush/mod.json"

var _world: World
var _a: Player
var _b: Player
var _frames := 0
var _failed := 0
## [hook, fight, def_id] of every boss hook.
var _heard: Array = []
var _finales: Array = []
var _ended: Array = []
var _cancel_finale := false
var _settings := "user://boss_fights_test_%d.cfg" % OS.get_process_id()


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# A file of its own for whatever the HUD saves on the way.
	Settings.load_file(_settings)
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file(EXAMPLE))
	# Only what the fights themselves bring.
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = ctx.enemy != "test_brute")
	for hook: String in ["boss.spawned", "boss.phase", "boss.killed", "boss.activate"]:
		Hooks.on(hook, func(ctx: Dictionary) -> void: _heard.append([hook, ctx.get("fight"), ctx.def_id]))
	Hooks.on("finale.start", func(ctx: Dictionary) -> void:
		_finales.append([ctx.finale, ctx.fight])
		ctx.cancel = ctx.cancel or _cancel_finale)
	Hooks.on("run.ended", func(ctx: Dictionary) -> void: _ended.append(ctx.won))
	Content.register_enemy(EnemyDef.new({"id": "test_brute", "health": 400.0, "speed": 2.0, "radius": 1.0,
		"height": 3.0, "cost": 1.0, "boss": {"mini": true, "phases": [{"below": 1.0, "items": {"treant_limbs": 1}},
			{"below": 0.5, "items": {"armor_plate": 1}}], "drops": {"armor_plate": 1}}}, "test"))


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true
	_a = _player(1)
	_b = _player(2)
	_check_data()
	_check_called()
	_check_main_beside()
	_check_group()
	_check_end_and_loss()
	_check_mini()
	_check_point_moves()
	_check_checker()
	_check_example()
	await _check_client()
	DirAccess.remove_absolute(_settings)
	print("[test] boss_fights: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_data() -> void:
	_check("a mini-boss waits at no boss point", "test_brute" in BossFight.bosses(), false)
	var brute: EnemyDef = Content.enemies["test_brute"]
	_check("... the director may buy it", [brute.bought(), Fauna.of("").has("test_brute")], [true, true])
	_check("... a boss it may not", Content.enemies["rotten_treant"].bought(), false)


func _check_called() -> void:
	var boss := _world.boss_fight
	var at := boss.point()
	_check("an unknown boss is not called", boss.call_boss("spider", at), -1)
	var tree := boss.call_boss("rotten_treant", at + Vector3(14.0, 0.0, 0.0))
	var keeper := boss.call_boss("drowned_keeper", at + Vector3(-14.0, 0.0, 0.0), {"health_mult": 0.5,
		"count_players": false})
	_check("two fights, each with an id", [tree, keeper, boss.fights()], [1, 2, [1, 2] as Array[int]])
	_check("... the boss point's still waits", boss.stage, "idle")
	_check("... both on their way", [boss.fight(tree).stage, boss.fight(keeper).stage], ["arriving", "arriving"])
	_check("... each arrival telegraphed", _world.enemy_attacks.casts.size(), 2)
	_tick(4.0)
	_check("both are there", [boss.fight(tree).stage, boss.fight(keeper).stage, _world.enemies.alive_count],
		["fight", "fight", 2])
	var tree_slot: int = boss.fight(tree).slot
	var keeper_slot: int = boss.fight(keeper).slot
	_check("... each in its first phase", [boss.fight(tree).phase, boss.fight(keeper).phase], [1, 1])
	_check("... told apart by slot", [boss.fight_of(tree_slot), boss.fight_of(keeper_slot), boss.is_boss(keeper_slot)],
		[tree, keeper, true])
	_check("... health for as many as asked", _world.enemies.max_hp[keeper_slot], 3300.0 * 0.5, 1.0)
	_check("... for the two by default", _world.enemies.max_hp[tree_slot], 3000.0 * 1.8, 1.0)
	_check("... the director holds back", boss.director_scale(), 0.25)
	_heard.clear()
	_world.enemies.hp[keeper_slot] = _world.enemies.max_hp[keeper_slot] * 0.5
	_tick(0.2)
	_check("one's phase is its own", [boss.fight(keeper).phase, boss.fight(tree).phase], [2, 1])
	_check("... and its hook names the fight", _heard, [["boss.phase", keeper, "drowned_keeper"]])
	_check("... its attacks too", "keeper_surge" in _world.enemy_attacks.attacks_of(keeper_slot), true)
	_quiet()
	_cast("treant_slam", tree_slot)
	_cast("keeper_claw", keeper_slot)
	_heard.clear()
	_finales.clear()
	_kill(keeper_slot)
	_check("one falls", [boss.fights(), boss.fight(keeper)], [[tree] as Array[int], {}])
	_check("... heard with its fight", _heard, [["boss.killed", keeper, "drowned_keeper"]])
	_check("... nothing follows a called fight", [_finales, _world.run_over], [[], false])
	_check("... the other's attack goes on", _world.enemy_attacks.casts.map(func(c: Dictionary) -> String:
		return c.def.id), ["treant_slam"])
	_check("... its reward is thrown", _world.pickups.list.values().filter(
		func(p: Dictionary) -> bool: return p.item == "keeper_chain").size(), 2)
	_check("... and a shard of a dead star for each player", _world.pickups.list.values().filter(
		func(p: Dictionary) -> bool: return p.item == "dead_star_shard").map(func(p: Dictionary) -> int: return int(p.get("owner", 0))).size(), 2)


func _check_main_beside() -> void:
	var boss := _world.boss_fight
	var tree: int = boss.fights()[0]
	_place(_a, boss.point() + Vector3(2.0, 0.0, 0.0))
	_heard.clear()
	_world.player_interact(_a)
	_tick(4.0)
	_check("the boss point beside a called fight", [boss.stage, boss.fights()], ["fight", [0, tree] as Array[int]])
	_check("... its hooks say fight 0", _heard.map(func(h: Array) -> Array: return [h[0], h[1]]),
		[["boss.activate", 0], ["boss.spawned", 0], ["boss.phase", 0]])
	_finales.clear()
	_kill(boss.slot)
	_check("the main one falls: its finale", [_finales, _world.evacuation.stage], [[["evacuation", 0]], "charge"])
	_check("... the other fight goes on", boss.fights(), [tree] as Array[int])
	var charge := _world.evacuation.stage
	_check("the point is rearmed", [boss.rearm(), boss.stage], [true, "idle"])
	_check("... the evacuation stays", _world.evacuation.stage, charge)
	_check("... and it calls again", boss.activate({"kind": "none", "id": 0}), true)
	_check("... not rearmed while that is on", boss.rearm(), false)
	_kill(boss.fight(tree).slot)
	_clear()


func _check_group() -> void:
	var boss := _world.boss_fight
	var at := boss.point()
	var one := boss.call_boss("rotten_treant", at + Vector3(12.0, 0.0, 0.0), {"group": "twins"})
	var two := boss.call_boss("rotten_treant", at + Vector3(-12.0, 0.0, 0.0), {"group": "twins", "finale": "mine"})
	_tick(4.0)
	_finales.clear()
	_cancel_finale = true
	_kill(boss.fight(one).slot)
	_check("a twin's death is not the end", [_finales, boss.fight(one).stage], [[], "dead"])
	_check("... its bar still counts it", [boss.fight(one).hp, boss.fight(one).max_hp], [0.0, 5400.0])
	_kill(boss.fight(two).slot)
	_check("the last of the group brings its finale", _finales, [["mine", two]])
	_check("... and both are gone", [boss.fight(one), boss.fight(two)], [{}, {}])
	# The boss point's boss can be one of a group too; once the group has fallen it is not counted again.
	var join := func(ctx: Dictionary) -> void: ctx.group = "pack"
	Hooks.on("boss.activate", join)
	boss.activate({"kind": "none", "id": 0})
	var mate := boss.call_boss("rotten_treant", at + Vector3(12.0, 0.0, 0.0), {"group": "pack"})
	_tick(4.0)
	_finales.clear()
	_kill(boss.slot)
	_check("the point's boss waits for its group", [_finales, boss.stage], [[], "dead"])
	_kill(boss.fight(mate).slot)
	_check("... then its finale comes", _finales, [["evacuation", 0]])
	Hooks.off("boss.activate", join)
	var later := boss.call_boss("rotten_treant", at, {"group": "pack"})
	_tick(3.0)
	_finales.clear()
	_kill(boss.fight(later).slot)
	_check("... and only once", _finales, [])
	_cancel_finale = false
	_clear()


func _check_end_and_loss() -> void:
	var boss := _world.boss_fight
	var at := boss.point()
	var coming := boss.call_boss("rotten_treant", at)
	_check("a fight ends while arriving", [boss.end_fight(coming), boss.fights(), _world.enemy_attacks.casts.size()],
		[true, [] as Array[int], 0])
	var one := boss.call_boss("rotten_treant", at)
	var two := boss.call_boss("drowned_keeper", at + Vector3(12.0, 0.0, 0.0))
	_tick(4.0)
	_world.pickups.clear()
	_heard.clear()
	_check("... or while fought, with no reward", [boss.end_fight(one), boss.fights(), _world.enemies.alive_count,
		_heard, _world.pickups.list.size()], [true, [two] as Array[int], 1, [], 0])
	_check("... once", boss.end_fight(one), false)
	_world.enemies.kill(boss.fight(two).slot)
	_tick(0.1)
	_check("a boss taken off the map ends its fight", [boss.fights(), boss.director_scale()], [[] as Array[int], 1.0])
	boss.activate({"kind": "none", "id": 0})
	_tick(4.0)
	_world.enemies.kill(boss.slot)
	_tick(0.1)
	_check("... the point's can be activated again", [boss.stage, _world.evacuation.stage], ["idle", "none"])
	_clear()


func _check_mini() -> void:
	var boss := _world.boss_fight
	_heard.clear()
	_finales.clear()
	_world.difficulty = 50.0
	_world.director.forced_enemies = ["test_brute"]
	_check("the director picks a mini-boss", _world.director._pick().id, "test_brute")
	_world.director.forced_enemies = []
	_world.difficulty = 1.0
	# As a camp or the director puts it on the map.
	var slot := _world.director.put("test_brute", boss.point() + Vector3(8.0, 0.0, 0.0))
	var fight := boss.fight_of(slot)
	_check("a mini-boss begins its own fight", [fight > 0, boss.fights()], [true, [fight] as Array[int]])
	_check("... in its first phase, with its items", [boss.fight(fight).phase,
		_world.enemies.items[slot].has("treant_limbs")], [1, true])
	_check("... without ceremony", [boss.fight(fight).mini, boss.fight(fight).warning, boss.fight(fight).music,
		boss.director_scale(), boss.stage], [true, false, "", 1.0, "idle"])
	_world.enemies.hp[slot] = _world.enemies.max_hp[slot] * 0.4
	_tick(0.1)
	_check("... its second phase", boss.fight(fight).phase, 2)
	_kill(slot)
	_check("... and it falls with its reward, no finale", [boss.fights(), _finales, _world.run_over],
		[[] as Array[int], [], false])
	_check("... its hooks name the fight", _heard.map(func(h: Array) -> Array: return [h[0], h[1]]),
		[["boss.spawned", fight], ["boss.phase", fight], ["boss.phase", fight], ["boss.killed", fight]])
	var called := boss.call_boss("test_brute", boss.point())
	_tick(0.1)
	_check("a called mini-boss has one fight, not two", boss.fights(), [called] as Array[int])
	_clear()


func _check_point_moves() -> void:
	var boss := _world.boss_fight
	boss.activate({"kind": "none", "id": 0})
	# As after a level change that the call came before (--test-boss does that).
	boss.main.position += Vector3(60.0, 0.0, 0.0)
	_tick(4.0)
	var at := _world.enemies.pos[boss.slot]
	_check("the point's boss comes where the point is now", Vector2(at.x - boss.point().x, at.z - boss.point().z).length(),
		0.0, 1.0)
	_clear()


func _check_checker() -> void:
	Content.register_enemy(EnemyDef.new({"id": "test_typo", "boss": {"health_per_playr": 1.0, "mini": "yes", "own_key": 1}}, "test"))
	var found := ModCheck.run([]).filter(func(line: String) -> bool: return line.contains("test_typo"))
	_check("the checker knows the boss's keys", found, [
		"test: enemy test_typo: unknown boss key \"health_per_playr\" (did you mean \"health_per_player\"?)",
		"test: enemy test_typo: \"mini\" of a boss is true or false"])
	Content.enemies.erase("test_typo")


func _check_example() -> void:
	var mod: ModBase = null
	for instance: ModBase in Mods._instances:
		if instance.api.mod.id == "example_boss_rush":
			mod = instance
	_check("the example loads without a complaint", Mods.problems.filter(
		func(p: String) -> bool: return p.begins_with("example_boss_rush")), [])
	if mod == null:
		return
	GameModeDef.select("boss_rush")
	_check("its mode has no boss point", [GameModeDef.now().id, BossFight.has_point()], ["boss_rush", false])
	Hooks.emit("run.started", {"world": _world, "seed": 1, "resumed": false})
	var boss := _world.boss_fight
	_finales.clear()
	_ended.clear()
	for wave in 3:
		_check("wave %d: a rest first" % (wave + 1), [boss.fights(), mod.rest > 0],
			[[] as Array[int], true])
		for i in int(mod.rest):
			mod._tick(_world)
		var want := 2 if wave == 2 else 1
		_check("... then %d called" % want, boss.fights().size(), want)
		_tick(4.0)
		for id: int in boss.fights():
			_kill(boss.fight(id).slot)
	_check("all three won: the run is won", [_ended, _finales], [[true], []])
	GameModeDef.select(GameModeDef.STORY)
	_clear()


func _check_client() -> void:
	var view := BossView.new()
	view.world = _world
	_world.add_child(view)
	_world.boss_view = view
	var fight := func(id: int, more: Dictionary) -> Dictionary:
		return {"id": id, "stage": "fight", "def_id": "rotten_treant", "slot": 100 + id, "phase": 1, "phases": 1,
			"hp": 50.0, "max_hp": 100.0, "position": Vector3(10.0 * id, 0.0, 0.0), "group": "", "mini": false,
			"name_key": "ENEMY_ROTTEN_TREANT", "music": "boss", "warning": true}.merged(more, true)
	view.apply(fight.call(0, {}))
	_check("one boss: one bar in full", view.bars().map(func(b: Dictionary) -> bool: return b.full), [true])
	var hud := Hud.new()
	add_child(hud)
	hud.world = _world
	var bars := hud._boss_bar
	bars.update(view, Vector3.ZERO)
	_check("... shown as it was", [bars.visible, bars._first.visible, bars._first.size_of],
		[true, true, BossBar.Size.FULL])
	view.apply(fight.call(4, {"def_id": "drowned_keeper", "name_key": "ENEMY_DROWNED_KEEPER"}))
	view.apply(fight.call(2, {"group": "twins"}))
	view.apply(fight.call(3, {"group": "twins", "hp": 100.0}))
	view.apply(fight.call(1, {}))
	view.apply(fight.call(5, {}))
	view.apply(fight.call(6, {"mini": true, "music": "", "warning": false, "position": Vector3(20.0, 0.0, 0.0)}))
	view.apply(fight.call(7, {"mini": true, "music": "", "position": Vector3(500.0, 0.0, 0.0)}))
	var told := view.bars(Vector3.ZERO)
	_check("the main one first, then the nearest, twins as one, a far mini-boss not at all",
		told.map(func(b: Dictionary) -> String: return b.key), ["f0", "f1", "g:twins", "f4", "f5", "f6"])
	_check("... three in full", told.map(func(b: Dictionary) -> bool: return b.full),
		[true, true, true, false, false, false])
	_check("... the twins' health together", [told[2].hp, told[2].max_hp, told[2].count], [150.0, 200.0, 2])
	view.apply(fight.call(2, {"group": "twins", "stage": "dead", "hp": 0.0}))
	told = view.bars(Vector3.ZERO)
	_check("... one twin down, the bar keeps its share", [told[2].hp, told[2].max_hp], [100.0, 200.0])
	view.apply(fight.call(3, {"group": "twins", "stage": "dead", "hp": 0.0}))
	_check("... both down, no bar", [view.fights.has(2), view.fights.has(3),
		view.bars().any(func(b: Dictionary) -> bool: return b.key == "g:twins")], [false, false, false])
	view.set_health(10.0, 100.0, 4)
	_check("health goes to its own fight", [view.fights[4].hp, view.state.hp], [10.0, 50.0])
	_check("the great ones lose their bars over the head", view.bar_slots(), [100, 104, 101, 105])
	_check("the boss music plays", Music._boss, true)

	# The smallest screen: the window's smallest canvas at the biggest interface scale.
	view.apply(fight.call(2, {}))
	view.apply(fight.call(3, {}))
	var was := get_tree().root.content_scale_factor
	var window := get_window().size
	get_window().size = Vector2i(1152, 648)
	get_tree().root.content_scale_factor = 1.5
	for i in 3:
		await get_tree().process_frame
	for i in 2:
		hud._update_boss_bars()
		await get_tree().process_frame
		await get_tree().process_frame
	var screen := hud.get_viewport().get_visible_rect()
	var rect := bars.get_global_rect()
	_check("many bars fit the smallest screen (%s in %s)" % [rect, screen.size], [screen.encloses(rect),
		rect.end.y <= screen.size.y * 0.45], [true, true])
	_check("... clear of the minimap", rect.intersects(hud._minimap.get_global_rect()), false)
	var told_hud: Array = []
	var changed: Array = []
	Hooks.on("hud.update", func(ctx: Dictionary) -> void: told_hud.assign([ctx.boss.get("fight"), ctx.bosses.size()]))
	Hooks.on("boss.changed", func(ctx: Dictionary) -> void: changed.append([ctx.fight, ctx.stage]))
	hud._emit_update(_a)
	_check("hud.update: the main boss, and all of them", told_hud, [0, 8])
	view.apply(fight.call(1, {"phase": 2}))
	_check("boss.changed names the fight", changed, [[1, "fight"]])
	_check("... compact ones two to a row", [bars._rows.visible, bars._rows.columns,
		bars._compact.filter(func(b: BossBar) -> bool: return b.visible).size() > 1], [true, 2, true])
	for id in range(8, 14):
		view.apply(fight.call(id, {}))
	bars.update(view, Vector3.ZERO)
	_check("... more than fit are counted", [bars._compact.filter(func(b: BossBar) -> bool: return b.visible).size(),
		bars._more.visible], [4, true])
	for id in range(8, 14):
		view.apply(fight.call(id, {"stage": "idle"}))
	get_tree().root.content_scale_factor = was
	get_window().size = window

	view.apply(fight.call(0, {"stage": "dead", "hp": 0.0}))
	for id in [1, 2, 3, 4]:
		view.apply(fight.call(id, {"stage": "dead", "hp": 0.0}))
	_check("the music goes on while a boss stands", Music._boss, true)
	view.apply(fight.call(5, {"stage": "dead", "hp": 0.0}))
	_check("... and stops with the last, mini-bosses aside", [Music._boss, view.fallen, view.any_running()],
		[false, 1, false])
	for id in [6, 7]:
		view.apply(fight.call(id, {"mini": true, "stage": "idle"}))
	view.apply(fight.call(0, {"stage": "idle"}))
	_check("... nothing left", [view.fights, view.bars()], [{}, []])
	hud.queue_free()


# --- Helpers -----------------------------------------------------------------

func _player(id: int) -> Player:
	var p := _world._create_player(id, "T%d" % id, false, _world.level.player_spawn_point(_world.rng))
	_world.set_character(p, "navij")
	p.hp = p.stats.max_health
	return p


func _place(p: Player, at: Vector3) -> void:
	at.y = _world.level.height_at(at.x, at.z) + 0.05
	p.position = at


## The fights and the attacks go on; the enemies themselves stay where they are.
func _tick(seconds: float) -> void:
	for i in ceili(seconds / DT):
		_world.boss_fight.step(DT)
		_world.enemy_attacks.step(DT)


func _cast(id: String, slot: int) -> void:
	_world.enemy_attacks.cast(Content.enemy_attacks[id], slot, _world.enemies.pos[slot])


func _kill(slot: int) -> void:
	_world.enemies.hp[slot] = 0.0
	_world.on_killed({"kind": "player", "id": 1}, {"kind": "enemy", "id": slot}, {})


func _quiet() -> void:
	_world.enemy_attacks.end_casts()


## A clean table for the next part.
func _clear() -> void:
	_world.enemies.clear()
	_world.boss_fight.reset()
	_world.pickups.clear()
	_world.run_over = false


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = got == want if tolerance == 0.0 else absf(float(got) - float(want)) <= tolerance
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
