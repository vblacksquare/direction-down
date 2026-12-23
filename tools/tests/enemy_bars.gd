extends Node
## The bars over enemies: the server tells every enemy's full health and all its effects, up to two
## standing together have a bar each, more share one with their number and health in all, elites and the boss stay out
## of it, a crowd of fifty gathers from further, bars stay over their enemies, and harmful effects show. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/enemy_bars.gd

const NOBODY := {"kind": "none", "id": 0}
const FROM := Vector3(0.0, 2.0, 0.0)

var _world: World
var _bars: EnemyBars
var _frames := 0
var _tick := 0
var _failed := 0
var _viewer := Player.new()


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Ticked by hand.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	Settings.values = Settings.defaults()
	_world.enemy_view = EnemyView.new()
	_world.add_child(_world.enemy_view)
	_world.enemy_view.setup(false, _world.level)
	_world.replicator.budget = 100000
	_bars = EnemyBars.new()
	_bars.world = _world
	add_child(_bars)
	_check_health()
	_check_two_and_three()
	_check_crowd()
	_check_types()
	_check_big()
	_check_apart()
	_check_effects()
	_check_drawing()
	await _check_paint()
	_check_cost()
	_viewer.free()
	print("[test] enemy_bars: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_health() -> void:
	var slot := _spawn(1, "spider", Vector3(5.0, 0.0, 0.0), 7.0)[0]
	var full := _world.enemies.max_hp[slot]
	_send()
	_check("the client knows the full health", _world.enemy_view.living(FROM, 50.0)[slot][4], float(roundi(full)))
	var told := 0
	for i in EnemyWorld.HEALTH_ROUND:
		told += _world.enemies.health_events().size()
	_check("told again once a round", told, 1)
	_world.enemies.add_items(slot, {"vitality_gel": 5})
	_check("... and at once when it changes", _world.enemies.health_events().size() >= 1
		and _world.enemies.max_hp[slot] > full, true)
	_reset()


func _check_two_and_three() -> void:
	_spawn(2, "spider", Vector3(6.0, 0.0, 0.0))
	var bars := _build()
	_check("two have a bar each", bars.map(func(b: Dictionary) -> int: return b.count), [1, 1])
	_check("... with the name", bars[0].name, "ШКРЕБУНОК")
	var low: float = bars[0].position.y
	Dials.set_value("enemy_size", 3.0, "test")
	var height := _world.enemy_view.height_of(_world.enemy_view.cur.values()[0][1], 0)
	_check("... over the head of a bigger one too", is_equal_approx(_build()[0].position.y - low, 2.0 * height), true)
	Dials.clear("test")
	_spawn(1, "spider", Vector3(6.0, 0.0, 1.0))
	bars = _build()
	_check("three share one", bars.map(func(b: Dictionary) -> int: return b.count), [3])
	_check("... that says how many", bars[0].name, "×3  ШКРЕБУНОК")
	_reset()
	_spawn(2, "spider", Vector3(6.0, 0.0, 0.0))
	_spawn(1, "spider", Vector3(6.0, 0.0, 6.0))
	_check("... also when one stands six metres off", _build().map(func(b: Dictionary) -> int: return b.count), [3])
	_reset()


func _check_crowd() -> void:
	var slots := _spawn(10, "spider", Vector3(6.0, 0.0, 0.0))
	var e := _world.enemies
	var full := 0.0
	for s in slots:
		full += roundf(e.max_hp[s])
	var bar: Dictionary = _build()[0]
	_check("a crowd says how many it is", bar.name, "×10  ШКРЕБУНОК")
	_check("... and its health in all", bar.text, "%d / %d" % [ceili(full), ceili(full)])
	var key: String = bar.key
	e.hp[slots[9]] = 0.5 * e.max_hp[slots[9]]
	bar = _build()[0]
	_check("a wound takes from it", absf(bar.share - (full - 0.5 * e.max_hp[slots[9]]) / full) < 0.01, true)
	e.hp[slots[9]] = e.max_hp[slots[9]]
	var dead := e.max_hp[slots[0]]
	e.kill(slots[0])
	bar = _build()[0]
	_check("a death too", [bar.count, absf(bar.share - (full - dead) / full) < 0.01], [9, true])
	_check("... of the same crowd", bar.key, key)
	_spawn(1, "spider", Vector3(6.5, 0.0, 0.0))
	bar = _build()[0]
	_check("another takes the place of the dead", [bar.count, is_equal_approx(bar.share, 1.0)], [10, true])
	for s in slots.slice(1, 9):
		e.kill(s)
	_check("two left: a bar each again", _build().size(), 2)
	_reset()


## Ordinary enemies share a bar whatever their types.
func _check_types() -> void:
	_spawn(1, "spider", Vector3(6.0, 0.0, 0.0))
	_spawn(1, "golem", Vector3(6.0, 0.0, 0.5))
	var counts := func(b: Dictionary) -> int: return b.count
	_check("one and one of another type have a bar each", _build().map(counts), [1, 1])
	_spawn(1, "spider", Vector3(6.0, 0.0, 1.0))
	_check("a third: all share one", _build().map(counts), [3])
	_check("... with a name for them all", _build()[0].name, "×3  ОРДА")
	_spawn(2, "spider", Vector3(6.0, 0.0, 1.5), 1.0, "fiery")
	_check("... elites have a bar each", _build().map(counts), [3, 1, 1])
	_reset()


## A crowd of BIG_FROM gathers from twice as far, and does not let go of the far ones at the next death.
func _check_big() -> void:
	var near := EnemyCrowds.JOIN
	var counts := func(b: Dictionary) -> int: return b.count
	var slots := _pile(EnemyCrowds.BIG_FROM - 1)
	var far := _spawn(1, "golem", Vector3(6.0 + 1.7 * near, 0.0, 0.0))[0]
	_build()
	_check("a crowd below fifty leaves the far one out", _build().map(counts), [EnemyCrowds.BIG_FROM - 1, 1])
	slots.append_array(_pile(1))
	_build()
	_check("one of fifty takes it in", _build().map(counts), [EnemyCrowds.BIG_FROM + 1])
	for s in slots.slice(0, 5):
		_world.enemies.kill(s)
	_build()
	_check("... and keeps it as some die", _build().map(counts), [EnemyCrowds.BIG_FROM - 4])
	for s in slots.slice(5, 20):
		_world.enemies.kill(s)
	_build()
	_check("... until few are left", _build().map(counts), [EnemyCrowds.BIG_FROM - 20, 1])
	_check("... the far one", _bars.build(FROM, false)[1].slots, [far])
	_reset()


func _check_apart() -> void:
	_spawn(7, "spider", Vector3(6.0, 0.0, 0.0))
	_spawn(7, "spider", Vector3(-20.0, 0.0, 0.0))
	_check("two crowds apart are two", _build().map(func(b: Dictionary) -> int: return b.count), [7, 7])
	_spawn(1, "spider", Vector3(6.0, 0.0, 0.5), 1.0, "fiery")
	var elite: Dictionary = _build()[2]
	_check("an elite in a crowd keeps its own, its epithet in front", [elite.count, elite.name, elite.color],
		[1, "ПОДГОРЕВШИЙ ШКРЕБУНОК", _world.enemy_view.elites()[_world.enemies.elite[14] - 1].color])
	var fiery: EliteDef = Content.elites["fiery"]
	_check("... in the gender of the name", Describe.enemy_name(Content.enemies["wisp"], fiery), "Подгоревшая Огненная плотня")
	_check("... an ordinary one has none", Describe.enemy_name(Content.enemies["golem"], null), "Малыш булдыган")
	_spawn(1, "spider", Vector3(80.0, 0.0, 0.0))
	_check("none for the far away", _build().size(), 3)
	_world.boss_view = BossView.new()
	_world.boss_view.state = {"stage": "fight", "slot": 14}
	_check("none for the boss, it has its own", _build().size(), 2)
	_world.boss_view.free()
	_world.boss_view = null
	_reset()


func _check_effects() -> void:
	var slots := _spawn(1, "golem", Vector3(6.0, 0.0, 0.0))
	var golem := {"kind": "enemy", "id": slots[0]}
	Effects.apply(_world, NOBODY, golem, "poison", -1.0, 1.0, 3)
	Effects.apply(_world, NOBODY, golem, "burn")
	Effects.apply(_world, NOBODY, golem, "ghostly", -1.0, 1.0, 2)
	_check("all effects with their stacks, the strongest first", _build()[0].effects,
		[[Effects.index_of("burn"), 1], [Effects.index_of("poison"), 3], [Effects.index_of("ghostly"), 2]])
	_check("... each has a sign", Effects.defs().filter(func(d: EffectDef) -> bool:
		return d.mod_id == "core" and not d.buff and HudStyle.icon("core", "effect_" + d.id) == null).size(), 0)
	var burn := Effects.defs()[Effects.index_of("burn")]
	burn.buff = true
	_check("... but not what is good for it", _build()[0].effects.size(), 2)
	burn.buff = false
	_reset()
	slots = _spawn(6, "spider", Vector3(6.0, 0.0, 0.0))
	for s in slots.slice(0, 4):
		Effects.apply(_world, NOBODY, {"kind": "enemy", "id": s}, "slow", -1.0, 1.0, 2)
	_check("a crowd tells how many are under one", _build()[0].effects, [[Effects.index_of("slow"), 4]])
	_reset()


func _check_drawing() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	var ground := _world.level.height_at(0.0, 0.0)
	camera.look_at_from_position(Vector3(0.0, ground + 30.0, 0.0), Vector3(1.0, ground, 0.0))
	var slots := _spawn(2, "spider", Vector3(1.0, 0.0, 0.0)) + _spawn(1, "golem", Vector3(1.6, 0.0, 0.0), 1.0, "fiery")
	_send()
	for i in 60:
		_bars.update(_world, 0.05)
	_check("those in view are drawn", _bars._placed.size(), 3)
	_check("... and named", _bars.names(slots[0]), true)
	var over := func(bar: Dictionary) -> Vector2: return camera.unproject_position(bar.position).round()
	_check("... each right over its enemy", _bars._placed.all(func(p: Array) -> bool: return p[1] == over.call(p[0])), true)
	_check_glide(over)
	Hooks.on("enemy.bars", func(ctx: Dictionary) -> void: ctx.bars.clear())
	_bars.update(_world, 0.05)
	_check("a mod can take them away", _bars._placed.size(), 0)
	Settings.values.enemy_bars = false
	_bars.update(_world, 0.05)
	_check("off in the settings", _bars.bars.size(), 0)
	Settings.values.enemy_bars = true
	camera.free()
	_reset()


## The bar of a crowd goes to its new middle little by little, not at once.
func _check_glide(over: Callable) -> void:
	_reset()
	_spawn(3, "spider", Vector3(0.0, 0.0, 0.0))
	_send()
	for i in 60:
		_bars.update(_world, 0.05)
	var before: Vector2 = _bars._placed[0][1]
	_check("the bar of a crowd is right over its middle", before, over.call(_bars.bars[0]))
	_spawn(3, "spider", Vector3(4.0, 0.0, 0.0))
	_send()
	_bars._look_in = 0.0
	_bars.update(_world, 0.01)
	var goal: Vector2 = over.call(_bars.bars[0])
	var way := before.distance_to(goal)
	_check("more of them move the middle", [_bars.bars.size(), _bars.bars[0].count, way > 10.0], [1, 6, true])
	_check("... the bar does not jump there", before.distance_to(_bars._placed[0][1]) < 0.1 * way, true)
	for i in 100:
		_bars.update(_world, 0.05)
	_check("... but gets there", _bars._placed[0][1], goal)


## Draws a crowd, an elite and one under effects with and without a sign; an error fails the test.
func _check_paint() -> void:
	var one := {"key": "1/1", "slots": [1], "count": 1, "name": "ШКРЕБУНОК", "color": Ink.BONE, "share": 0.4, "text": "",
		"effects": [[0, 1], [1, 12]], "position": Vector3.ZERO, "wide": false}
	var crowd := one.merged({"name": "×12  ШКРЕБУНОК", "share": 0.0, "text": "0 / 600", "wide": true}, true)
	_bars._placed = [[one, Vector2(300.0, 200.0), 1.0, 1.0, 5.0], [crowd, Vector2(300.0, 400.0), 0.7, 0.5, 5.0]]
	var drawn := [0]
	_bars.draw.connect(func() -> void: drawn[0] += 1)
	var mod: String = Effects.defs()[1].mod_id
	Effects.defs()[1].mod_id = "no_such_mod"
	_bars.queue_redraw()
	for i in 3:
		await get_tree().process_frame
	Effects.defs()[1].mod_id = mod
	_check("they are painted", drawn[0] > 0, true)


## Not a check: how long a big horde takes.
func _check_cost() -> void:
	for i in 300:
		_spawn(1, "spider", Vector3(i % 20 - 10, 0.0, i / 20 - 7) * 2.5)
	_send()
	for regroup: bool in [true, true, false]:
		var t := Time.get_ticks_usec()
		var n := _bars.build(FROM, regroup).size()
		print("[test] 300 enemies, regroup %s: %d bars, %d us" % [regroup, n, Time.get_ticks_usec() - t])


## So many of two types in turn, close round one place.
func _pile(count: int) -> Array[int]:
	var out: Array[int] = []
	for i in count:
		out.append_array(_spawn(1, "golem" if i % 2 else "spider", Vector3(6.0 + 0.2 * (i % 7 - 3), 0.0, 0.2 * (i / 7 - 3))))
	return out


func _spawn(count: int, id: String, at: Vector3, hp := 1.0, elite := "") -> Array[int]:
	var out: Array[int] = []
	for i in count:
		out.append(_world.enemies.spawn(id, at + Vector3(0.3 * i, 0.0, 0.0), {}, hp, elite))
	return out


## What a snapshot brings the client.
func _send() -> void:
	_tick += 2
	var view := _world.enemy_view
	_world.replicator.forget(1)
	_world.replicator.prepare()
	for packet in _world.replicator.packets_for(1, _viewer, _tick):
		view.push(packet, _tick, Time.get_ticks_msec() / 1000.0 - 1.0)
	for e: Array in _world.enemies.effect_events():
		view.set_effects(e[1], e[2], e[3])
	for e: Array in _world.enemies.health_events():
		view.set_full_health(e[1])


func _build() -> Array:
	_send()
	return _bars.build(FROM, true)


func _reset() -> void:
	_world.enemies.clear()
	_world.enemies._free.sort()
	_world.enemies._free.reverse()
	_send()
	_bars.crowds.clear()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("[test] %s: %s" % [what, "ok" if ok else "FAILED (got %s, want %s)" % [got, want]])
	if not ok:
		_failed += 1
