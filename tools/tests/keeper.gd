extends Node
## The second planet's boss, the Keeper of the Drowned Harbour, on a real server-side World on the Ashen Coast: which
## boss waits on which planet, the sea it calls phase by phase, its lanes, spouts, ninth wave, maelstrom and beams, that
## one player or eight can get out of them, what it leaves behind. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/keeper.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const Keeper := preload("res://mods/core/keeper.gd")
const DT := NetConst.PHYS_DT
const NOBODY := {"kind": "none"}
const PLANET := "ashen_coast"
## What a player wading in the Keeper's sea walks, m/s, and how far their dash carries: what an escape is measured with.
const WADING := 3.0

var _world: World
var _players: Array[Player] = []
var _a: Player
var _b: Player
var _boss := -1
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0
var _ended: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("level.choose", func(ctx: Dictionary) -> void: ctx.planet = PLANET)
	Hooks.on("run.ended", func(ctx: Dictionary) -> void: _ended.append(ctx.won))
	# Each blow is checked where it is meant to land; with their heads bosses lead them (warband.gd).
	Heads.off()
	_world = World.new()
	add_child(_world)
	_world.setup_server(7)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_a = _player(1)
	_b = _player(2)
	_check_data()
	_check_arenas()
	_check_arrival_and_tides()
	_check_claw()
	_check_anchor()
	_check_spouts()
	_check_surge()
	_check_maelstrom()
	_check_beacon()
	_check_crowd()
	_check_drop_effect()
	_check_death()
	print("[test] keeper: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_data() -> void:
	_check("on the Ashen Coast waits the Keeper", BossFight.bosses(PLANET), ["drowned_keeper"] as Array[String])
	_check("on the first planet the Rotten Tree", BossFight.bosses(""), ["rotten_treant"] as Array[String])
	_check("this level has a tide", _world.level.tide != null, true)
	var def: EnemyDef = Content.enemies.drowned_keeper
	_check("its name and line", [tr(def.name_key), tr(def.boss.line_key) != def.boss.line_key], ["Бакенщик", true])
	_check("it resists control", def.control_resist >= 80.0, true)
	_check("three phases", (def.boss.phases as Array).size(), 3)
	for phase: Dictionary in def.boss.phases:
		_check("phase %s is named" % phase.name_key, tr(phase.name_key) != phase.name_key, true)
		for item: String in phase.items:
			var item_def: ItemDef = Content.items[item]
			_check("%s is a yellow item of its own" % item, [item_def.rarity, item_def.hidden, item_def.enemy_allowed],
				["yellow", true, false])
			for id: String in item_def.enemy_attacks:
				_check("... its attack %s" % id, Content.enemy_attacks.has(id), true)
	var drop: ItemDef = Content.items[Keeper.DROP]
	_check("what it leaves: yellow, for players alone", [drop.rarity, drop.hidden, drop.chest_allowed, drop.enemy_allowed],
		["yellow", false, false, false])
	_check("its short text has numbers", "%" in Describe.short(drop, 1), true)
	_check("the mods are in order", ModCheck.run([]).filter(func(s: String) -> bool: return "keeper" in s), [])


## Its arena on many seeds: the Keeper fits, the ground is flat enough to dodge on, the natural sea never covers it and
## the sea it calls is waded, not swum. (That the site is walked to from the spawn is checked by ashen_coast.gd.)
func _check_arenas() -> void:
	var rules: Dictionary = Content.planets[PLANET].tide
	var sizes: Array = []
	var uneven := 0.0
	var natural := 0.0
	var called := 0.0
	for s in range(1, 13):
		var level := Level.new()
		add_child(level)
		level.build(s, false, {"planet": PLANET})
		var c := level.target_center()
		c.y = level.height_at(c.x, c.z)
		sizes.append(minf(level.target_rect.size.x, level.target_rect.size.y))
		for i in range(-14, 15):
			for j in range(-14, 15):
				if i * i + j * j > 196:
					continue
				var y := level.height_at(c.x + i, c.z + j)
				uneven = maxf(uneven, absf(y - c.y))
				natural = maxf(natural, float(rules.high) - y)
				called = maxf(called, c.y + Keeper.DEAD_WATER - y)
		level.free()
	_check("twelve seeds: a site wide enough for it", sizes.min() >= 28.0, true)
	_check("... flat for 14 m round", uneven <= 0.5, true)
	_check("... dry when the sea is left to itself", natural <= 0.0, true)
	_check("... waded, not swum, in the sea it calls", called <= 1.0, true)


func _check_arrival_and_tides() -> void:
	var fight := _world.boss_fight
	var tide := _world.level.tide
	_at = fight.point()
	_place(_a, _at + Vector3(2.0, 0.0, 0.0))
	_place(_b, _at + Vector3(30.0, 0.0, 0.0))
	_check("activated", fight.try_activate(_a), true)
	_check("its own boss was called", fight.def_id, "drowned_keeper")
	_check("the sea is called out as it comes", [tide.called.is_empty(), tide.called.get("height", 0.0)],
		[false, float(tide.clock.rules.low)])
	_tick_for(4.0)
	_check("it has arrived, phase 1", [fight.stage, fight.phase], ["fight", 1])
	_boss = fight.slot
	_at = _world.enemies.pos[_boss]
	_check("... the sea is out", tide.height, float(tide.clock.rules.low), 0.01)
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss] * 0.6
	fight.step(DT)
	_check("phase 2", fight.phase, 2)
	_tick_for(2.0)
	_check("... the sea comes in, not at once", tide.phase, TideClock.RISING)
	_tick_for(6.0)
	_check("... over the arena", tide.height, fight.point().y + Keeper.FLOOD, 0.01)
	_check("... where whoever stands is slowed", tide.share_at(fight.point()) < 0.7, true)
	_check("... but not the Keeper", (Content.enemies.drowned_keeper as EnemyDef).tide_proof, true)
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss] * 0.2
	fight.step(DT)
	_tick_for(6.0)
	_check("phase 3, higher still", [fight.phase, snappedf(tide.height - fight.point().y, 0.01)], [3, Keeper.DEAD_WATER])
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss]
	_quiet()
	var joining := LevelTide.new(_world.level, TideClock.new(7, 0.0, Content.planets[PLANET].tide), _world.run_time)
	joining.answer(tide.called)
	joining.advance(_world.run_time)
	_check("a player joining has the same sea", joining.height, tide.height, 0.001)


func _check_claw() -> void:
	_fresh(Vector3(6.0, 0.0, 0.0), Vector3(-8.0, 0.0, 0.0))
	_cast("keeper_claw")
	_strike()
	_check("the claw takes who is in front", [_hurt(_a), _hurt(_b)], [true, false])
	_check("... and flings him", _a.velocity.length() > 8.0, true)


func _check_anchor() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	_cast("keeper_anchor")
	var t: Dictionary = _world.enemy_attacks.casts[0].telegraph
	_check("one lane for two players, at the nearer", (t.values.angles as Array).size(), 1)
	_strike()
	_check("whoever stands in the lane is hit", [_hurt(_a) or _hurt(_b), _hurt(_a) and _hurt(_b)], [true, false])
	var caught := _a if _hurt(_a) else _b
	var pull := caught.velocity
	pull.y = 0.0
	_check("... and dragged towards the Keeper", pull.normalized().dot((_at - caught.position).normalized()) > 0.9, true)
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-9.0, 0.0, 9.0))
	_cast("keeper_anchor")
	_place(_a, _a.position + Vector3(0.0, 0.0, 4.0))
	_strike()
	_check("a step off the lane is enough", [_hurt(_a), _a.velocity.length() < 0.1], [false, true])


func _check_spouts() -> void:
	_fresh(Vector3(12.0, 0.0, 0.0), Vector3(-15.0, 0.0, 0.0))
	_cast("keeper_spout")
	var t: Dictionary = _world.enemy_attacks.casts[0].telegraph
	_check("water under each player, and elsewhere", (t.points as Array).size(), 2 + 2 + 1)
	_check("... under them", [(t.points[0] as Vector3).distance_to(_a.position) < 0.5,
		(t.points[1] as Vector3).distance_to(_b.position) < 0.5], [true, true])
	# The extra spouts fall at random: step to a side none of them covers.
	for k in 8:
		var to := _a.position + Vector3(0.0, 0.0, 4.0).rotated(Vector3.UP, TAU * k / 8.0)
		if (t.points as Array).all(func(at: Vector3) -> bool: return Vector2(at.x - to.x, at.z - to.z).length() > 3.6):
			_place(_a, to)
			break
	_strike()
	_check("stepping out is enough", [_hurt(_a), _hurt(_b)], [false, true])
	_check("... who stays is thrown up", _b.velocity.y > 9.0, true)


func _check_surge() -> void:
	for attempt in 4:
		_fresh(Vector3(10.0 + attempt * 2.0, 0.0, 3.0), Vector3(-14.0, 0.0, -6.0 + attempt * 3.0))
		_cast("keeper_surge")
		var t: Dictionary = _world.enemy_attacks.casts[0].telegraph
		_check("the ninth wave leaves dry circles", (t.safe as Array).size() >= 3, true)
		for p: Player in [_a, _b]:
			var away := _to_dry(t, p.position)
			_check("... one a wading player can reach in time (%.1f m)" % away,
				away <= WADING * float(t.windup) - 1.0, true)
	var last: Dictionary = _world.enemy_attacks.casts[0].telegraph
	var island: Vector3 = last.safe[0][0]
	_place(_a, island)
	_strike()
	_check("dry on an island, not dry outside", [_hurt(_a), _hurt(_b)], [false, true])


func _check_maelstrom() -> void:
	_fresh(Vector3(15.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_cast("keeper_maelstrom")
	var from := _a.position
	var carried := _world.current_at(from)
	_check("the water drags to the middle", carried.normalized().dot((_at - from).normalized()) > 0.99, true)
	_check("... slower than one wades", carried.length() < WADING, true)
	_check("... not far off", _world.current_at(_b.position), Vector3.ZERO)
	for k in int(1.0 / DT):
		_a._simulate(_frame(), DT)
	_check("... a standing player is carried", _flat(_a.position - from) > 1.2 and _a.position.distance_to(_at) < from.distance_to(_at), true)
	var view := BossView.new()
	view.world = _world
	view.telegraphs[1] = {"data": _world.enemy_attacks.casts[0].telegraph, "time": 0.0}
	_check("... and a client predicts the same", view.current_at(from), carried)
	view.free()
	_strike()
	_check("over when it breaks", _world.current_at(from), Vector3.ZERO)
	# Out of it in time, walking against it from the middle of the blow.
	var radius := float(Content.enemy_attacks.keeper_maelstrom.radius) + 0.4
	var windup := float(Content.enemy_attacks.keeper_maelstrom.windup)
	_check("a wading player caught deep can walk and dash out", (WADING - 1.8) * windup + 5.4 > radius - 2.0, true)


func _check_beacon() -> void:
	_fresh(Vector3(9.0, 0.0, 0.0), Vector3(-9.0, 0.0, 0.0))
	_cast("keeper_beacon")
	_strike()
	var hurt_a := false
	var jumping := true
	for k in int(4.5 / DT):
		_b.position.y = _world.level.height_at(_b.position.x, _b.position.z) + 1.4
		_world.enemy_attacks.step(DT)
		hurt_a = hurt_a or _hurt(_a)
		jumping = jumping and not _hurt(_b)
	_check("the beams find who stands", hurt_a, true)
	_check("... and pass under who jumps", jumping, true)


## With eight players every one still has a way out.
func _check_crowd() -> void:
	_quiet()
	for i in range(3, 9):
		_player(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for attempt in 6:
		for p in _players:
			var away := rng.randf_range(4.0, 20.0)
			var a := rng.randf() * TAU
			_place(p, _at + Vector3(sin(a) * away, 0.0, cos(a) * away))
		_cast("keeper_surge")
		var t: Dictionary = _world.enemy_attacks.casts[0].telegraph
		var worst := 0.0
		for p in _players:
			worst = maxf(worst, _to_dry(t, p.position))
		_check("eight players: everyone can reach dry ground (%.1f m at worst)" % worst,
			worst <= WADING * float(t.windup) - 1.0, true)
		_quiet()
		_cast("keeper_anchor")
		t = _world.enemy_attacks.casts[0].telegraph
		_check("... and there are up to three lanes", (t.values.angles as Array).size() >= 1
			and (t.values.angles as Array).size() <= 3, true)
		_quiet()
	for p in _players.slice(2):
		p.alive = false


func _check_drop_effect() -> void:
	_fresh(Vector3(30.0, 0.0, 0.0), Vector3(30.0, 0.0, 6.0))
	var e := _world.enemies
	var near: Array[int] = []
	for offset: Vector3 in [Vector3(0.0, 0.0, 0.0), Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 1.0)]:
		var p := _at + Vector3(18.0, 0.0, 0.0) + offset
		near.append(e.spawn("golem", Vector3(p.x, _world.level.height_at(p.x, p.z), p.z), {}, 1.0))
	_a.items[Keeper.DROP] = 1
	var hp := [e.hp[near[1]], e.hp[near[2]]]
	var tries := 0
	while e.hp[near[1]] == hp[0] and tries < 200:
		tries += 1
		Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": near[0]}, 0.1, "physical")
	_check("the chain drags the others in and hurts them", [e.hp[near[1]] < hp[0], e.hp[near[2]] < hp[1],
		e.tossed[near[1]] != 0], [true, true, true])
	_a.items.erase(Keeper.DROP)
	for i in near:
		e.kill(i)


func _check_death() -> void:
	var fight := _world.boss_fight
	_quiet()
	_a.alive = true
	_b.alive = true
	_world.pickups.list.clear()
	_boss = fight.slot
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _boss}, 1e9, "pure")
	_check("dead", fight.stage, "dead")
	var tide := _world.level.tide
	_check("the sea is let go", tide.called.get("release", false), true)
	var drops: Array = _world.pickups.list.values().filter(func(p: Dictionary) -> bool: return p.item == Keeper.DROP)
	_check("every living player is thrown a chain", drops.size(), 2)
	_tick_for(11.0)
	_check("... and it goes back to its own clock", tide.called.is_empty(), true)


# --- Helpers ---------------------------------------------------------------

func _player(id: int) -> Player:
	var p := Player.new()
	p.setup(_world, id, "p%d" % id, false, false)
	_world.get_node("Players").add_child(p)
	_world.players[id] = p
	_players.append(p)
	return p


func _place(p: Player, at: Vector3) -> void:
	at = _world.level.clamp_inside(at)
	at.y = _world.level.height_at(at.x, at.z)
	p.teleport(at)
	p.velocity = Vector3.ZERO
	p.motor.grounded = true
	p.motor.invuln_time = 0.0
	p.hp = p.stats.max_health
	p.alive = true


## Both players at these offsets from the boss, whole and standing, and the boss at its place facing the first.
func _fresh(first: Vector3, second: Vector3) -> void:
	_quiet()
	_world.enemies.pos[_boss] = _at
	_place(_a, _at + first)
	_place(_b, _at + second)


func _cast(id: String) -> void:
	_world.enemy_attacks.cast(Content.enemy_attacks[id], _boss, _world.enemies.pos[_boss])


func _strike() -> void:
	var c: Dictionary = _world.enemy_attacks.casts[0]
	while c.time > 0.0:
		_world.enemy_attacks.step(DT)


## Calls off every attack and keeps the boss from starting one of its own.
func _quiet() -> void:
	_world.enemy_attacks.end_casts()
	for c: Dictionary in _world.enemy_attacks.carriers.values():
		c.wait = 1000.0


func _tick_for(seconds: float) -> void:
	_world.enemies_frozen = true
	for k in roundi(seconds / DT):
		_world._server_tick(DT)
	_world.enemies_frozen = false
	_quiet()


## Metres from `feet` to the edge of the nearest dry circle, 0 inside one.
func _to_dry(t: Dictionary, feet: Vector3) -> float:
	var best := INF
	for s: Array in t.safe:
		best = minf(best, maxf(Vector2(feet.x - s[0].x, feet.z - s[0].z).length() - float(s[1]), 0.0))
	return best


func _frame() -> Array:
	return [0, 0.0, 0.0, 0.0, 0.0, 0, [], 0]


func _hurt(p: Player) -> bool:
	return p.hp < p.stats.max_health - 0.5


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
