extends Node
## The second planet's boss, the Keeper of the Drowned Harbour, on a real server-side World on the Ashen Coast: which
## boss waits on which planet, one fight from full health to none with all six of its abilities, each striking and each
## dodged, the anchor hauled home, the flares on the move, the whirlpools, the lamp that only pilings stop, the ninth
## wave and the sea it leaves, what ends with it and what it leaves behind. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/keeper.gd

const Heads := preload("res://tools/tests/lib/heads.gd")
const Keeper := preload("res://mods/core/keeper.gd")
const DT := NetConst.PHYS_DT
const PLANET := "ashen_coast"
## What a player wading in the Keeper's sea walks, m/s: what an escape is measured with.
const WADING := 3.0
## The six it picks from; the haul is not one, the throw casts it.
const ABILITIES: Array[String] = ["keeper_claw", "keeper_anchor", "keeper_flares", "keeper_spout", "keeper_lamp",
	"keeper_surge"]

var _world: World
var _players: Array[Player] = []
var _a: Player
var _b: Player
var _boss := -1
var _at := Vector3.ZERO
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("level.choose", func(ctx: Dictionary) -> void: ctx.planet = PLANET)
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
	_check_one_fight()
	_check_claw()
	_check_anchor()
	_check_flares()
	_check_spouts_and_pools()
	_check_lamp()
	_check_surge_and_sea()
	_check_choice()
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
	var phases: Array = def.boss.phases
	_check("one phase, without a name", [phases.size(), float(phases[0].below), phases[0].has("name_key")],
		[1, 1.0, false])
	var held: Array = []
	for item: String in phases[0].items:
		var item_def: ItemDef = Content.items[item]
		_check("%s is a yellow item of its own" % item, [item_def.rarity, item_def.hidden, item_def.enemy_allowed],
			["yellow", true, false])
		_check("... described", tr(item_def.desc_key) != item_def.desc_key, true)
		held.append_array(item_def.enemy_attacks)
	held.sort()
	var want: Array = ABILITIES.duplicate()
	want.sort()
	_check("all six abilities from the first second, and no haul of its own", held, want)
	var limits: Array = []
	for id: String in ABILITIES + ["keeper_haul"]:
		var attack: EnemyAttackDef = Content.enemy_attacks[id]
		if attack.damage > (25.0 if attack.windup <= 1.1 else 32.0):
			limits.append(id)
	_check("no blow above what a blow may be", limits, [])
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
				called = maxf(called, c.y + Keeper.FLOOD - y)
		level.free()
	_check("twelve seeds: a site wide enough for it", sizes.min() >= 28.0, true)
	_check("... flat for 14 m round", uneven <= 0.5, true)
	_check("... dry when the sea is left to itself", natural <= 0.0, true)
	_check("... waded, not swum, in the sea it calls", called <= 1.0, true)


func _check_one_fight() -> void:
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
	_check("it has arrived", [fight.stage, fight.phase], ["fight", 1])
	_boss = fight.slot
	_at = _world.enemies.pos[_boss]
	var called: Dictionary = tide.called.duplicate()
	var seen: Array = []
	for health: float in [0.7, 0.45, 0.1]:
		_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss] * health
		fight.step(DT)
		seen.append(fight.phase)
	_check("one phase from full health to none", seen, [1, 1, 1])
	_check("... and its health moves no sea", tide.called, called)
	_world.enemies.hp[_boss] = _world.enemies.max_hp[_boss]
	_check("it walks at a hero far off", _walked(Vector3(25.0, 0.0, 0.0), 1.0).x > 1.0, true)


func _check_claw() -> void:
	_fresh(Vector3(6.0, 0.0, 0.0), Vector3(-8.0, 0.0, 0.0))
	_cast("keeper_claw")
	_until("keeper_claw", 0.1)
	_check("shown before it lands", [_hurt(_a), _hurt(_b)], [false, false])
	_check("... and it stands for it", _world.enemy_attacks.is_striding(_boss), false)
	_until("keeper_claw")
	_check("the claw takes who is in front, not who is behind", [_hurt(_a), _hurt(_b)], [true, false])
	_check("... and flings him", _a.velocity.length() > 8.0, true)


func _check_anchor() -> void:
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 20.0))
	_cast("keeper_anchor")
	_until("keeper_anchor", 0.1)
	_check("shown before it lands", [_hurt(_a), _hurt(_b)], [false, false])
	_until("keeper_anchor")
	_check("the anchor takes who stands in its lane", [_hurt(_a), _hurt(_b)], [true, false])
	var haul := _cast_of("keeper_haul")
	_check("... and sticks there: the haul follows", haul.is_empty(), false)
	_check("... with the Keeper rooted to heave at it", _world.enemies.rooted[_boss] > 2.5, true)
	# Still in the lane, nearer: hauled.
	_place(_a, _at + Vector3(10.0, 0.0, 0.0))
	_until("keeper_haul", 0.1)
	_check("... shown before it comes home", _hurt(_a), false)
	_until("keeper_haul")
	_check("it comes home through who is in the lane", [_hurt(_a), _hurt(_b)], [true, false])
	var pull := _a.velocity
	pull.y = 0.0
	_check("... and drags them to the Keeper", pull.normalized().dot((_at - _a.position).normalized()) > 0.9, true)
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 20.0))
	_cast("keeper_anchor")
	_place(_a, _a.position + Vector3(0.0, 0.0, 5.0))
	_until("keeper_anchor")
	_until("keeper_haul")
	_check("a step off the lane is enough, both times", [_hurt(_a), _a.velocity.length() < 0.1], [false, true])
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(0.0, 0.0, 20.0))
	_cast("keeper_anchor")
	_until("keeper_anchor")
	_place(_a, _at + Vector3(Keeper.THROW * _size() + 3.0, 0.0, 0.0))
	_until("keeper_haul")
	_check("the flukes reach past where they lie", _hurt(_a), true)


func _check_flares() -> void:
	var def: EnemyAttackDef = Content.enemy_attacks.keeper_flares
	_fresh(Vector3(20.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_a.position.y += 12.0
	_b.alive = false
	_cast("keeper_flares")
	_run(def.windup - 0.1)
	_check("shown before the first flare", [_hurt(_a), _world.projectiles.count], [false, 0])
	_run(def.duration + 3.0)
	_check("the flares reach who hangs 12 m up", _hurt(_a), true)
	_fresh(Vector3(20.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_b.alive = false
	_cast("keeper_flares")
	_run(def.windup - 0.1)
	_a.motor.invuln_time = 60.0
	_run(def.duration + 3.0)
	_check("... and a dash through them is a dodge", _hurt(_a), false)
	_fresh(Vector3(14.0, 0.0, 0.0), Vector3(-14.0, 0.0, 0.0))
	_b.alive = false
	_cast("keeper_flares")
	_check("it walks while it fires", [_world.enemy_attacks.is_striding(_boss), _world.enemies.rooted[_boss] > 0.0],
		[true, false])
	var moved := _walked(Vector3(14.0, 0.0, 0.0), 1.0, false)
	# It faces +x, so its right is +z.
	_check("... sideways, to its right", [moved.z > 1.0, absf(moved.x) < 0.5], [true, true])


func _check_spouts_and_pools() -> void:
	_fresh(Vector3(12.0, 0.0, 0.0), Vector3(-15.0, 0.0, 0.0))
	_cast("keeper_spout")
	var t: Dictionary = _cast_of("keeper_spout").telegraph
	_check("water under each player, and elsewhere", (t.points as Array).size(), 2 + 2 + 1)
	_check("... under them", [(t.points[0] as Vector3).distance_to(_a.position) < 0.5,
		(t.points[1] as Vector3).distance_to(_b.position) < 0.5], [true, true])
	_until("keeper_spout", 0.1)
	_check("shown before it bursts", [_hurt(_a), _hurt(_b)], [false, false])
	# The extra spouts fall at random: step to a side none of them covers.
	for k in 8:
		var to := _a.position + Vector3(0.0, 0.0, 5.0).rotated(Vector3.UP, TAU * k / 8.0)
		if (t.points as Array).all(func(at: Vector3) -> bool: return Vector2(at.x - to.x, at.z - to.z).length() > 3.6):
			_place(_a, to)
			break
	_until("keeper_spout")
	_check("stepping out is enough", [_hurt(_a), _hurt(_b)], [false, true])
	_check("... who stays is thrown up", _b.velocity.y > 9.0, true)
	_check("a whirlpool is left for each hero", _casts_of("keeper_pool").size(), 2)
	_place(_b, _b.position)
	_run(0.5)
	_check("... shown before it bites", _hurt(_b), false)
	_run(0.5)
	_check("... then it bites who stands in it", _hurt(_b), true)
	var pull := _world.current_at(_b.position + Vector3(0.0, 0.0, 3.0))
	_check("... and draws towards its middle", pull.z < -0.5 and pull.length() < WADING, true)
	_place(_a, _at + Vector3(0.0, 0.0, 30.0))
	_run(1.5)
	_check("... not who is clear of it", _hurt(_a), false)
	_check("... while the Keeper goes about its business", _world.enemies.alive[_boss] == 1
		and not _casts_of("keeper_pool").is_empty(), true)
	_run(Keeper.POOL_TIME)
	_check("and they end", _casts_of("keeper_pool").size(), 0)


func _check_lamp() -> void:
	var def: EnemyAttackDef = Content.enemy_attacks.keeper_lamp
	var all := def.windup + def.duration + 0.1
	_quiet()
	_clear_solids()
	_fresh(Vector3(20.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_b.alive = false
	_cast("keeper_lamp")
	var t: Dictionary = _cast_of("keeper_lamp").telegraph
	var pilings := _pilings()
	_check("pilings come up as it takes aim", pilings.size() >= Keeper.PILINGS, true)
	_check("... one a few steps from the hero", pilings.any(func(s: Dictionary) -> bool:
		return _flat((s.center as Vector3) - _a.position) < 7.0), true)
	_check("... the same ones it counts as cover", (t.cover as Array).size(), pilings.size())
	_run(def.windup - 0.1)
	_check("shown before it burns", _hurt(_a), false)
	_run(def.duration + 0.2)
	_check("the beam finds a hero in the open", _hurt(_a), true)
	_check("... and goes out", _casts_of("keeper_lamp").size(), 0)
	ModTimers.advance(all + 1.0)
	_check("... and the pilings sink after it", _pilings().size(), 0)

	# Behind a piling.
	_fresh(Vector3(20.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_b.alive = false
	_cast("keeper_lamp")
	t = _cast_of("keeper_lamp").telegraph
	var box: Array = _cover_nearest(t, _a.position)
	var out: Vector3 = (box[0] as Vector3) - _at
	out.y = 0.0
	_place(_a, (box[0] as Vector3) + out.normalized() * 2.5)
	_run(all)
	_check("behind a piling is out of the light", _hurt(_a), false)
	ModTimers.advance(all + 1.0)

	# Under the lamp, and high up.
	_fresh(Vector3(6.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_b.alive = false
	_cast("keeper_lamp")
	_run(all)
	_check("it is dark under the lamp", _hurt(_a), false)
	ModTimers.advance(all + 1.0)
	_fresh(Vector3(20.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_b.alive = false
	_a.position.y += 12.0
	_cast("keeper_lamp")
	_run(all)
	_check("the beam reaches who hangs 12 m up", _hurt(_a), true)
	ModTimers.advance(all + 1.0)
	_fresh(Vector3(20.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0))
	_b.alive = false
	_a.position.y += Keeper.LIGHT_TOP + 4.0
	_cast("keeper_lamp")
	_run(all)
	_check("... and passes under who flies higher still", _hurt(_a), false)
	ModTimers.advance(all + 1.0)


func _check_surge_and_sea() -> void:
	var tide := _world.level.tide
	for attempt in 4:
		_fresh(Vector3(10.0 + attempt * 2.0, 0.0, 3.0), Vector3(-14.0, 0.0, -6.0 + attempt * 3.0))
		_cast("keeper_surge")
		var t: Dictionary = _cast_of("keeper_surge").telegraph
		_check("the ninth wave leaves dry circles", (t.safe as Array).size() >= 3, true)
		for p: Player in [_a, _b]:
			var away := _to_dry(t, p.position)
			_check("... one a wading player can reach in time (%.1f m)" % away,
				away <= WADING * float(t.windup) - 1.0, true)
	var island: Vector3 = _cast_of("keeper_surge").telegraph.safe[0][0]
	_place(_a, island)
	_until("keeper_surge", 0.1)
	_check("shown before it breaks", [_hurt(_a), _hurt(_b)], [false, false])
	_until("keeper_surge")
	_check("dry on an island, not dry outside", [_hurt(_a), _hurt(_b)], [false, true])
	_check("then the sea stays in", tide.called.get("height", 0.0), _at.y + Keeper.FLOOD, 0.01)
	_sea(3.0)
	_check("... over the arena", tide.height, _at.y + Keeper.FLOOD, 0.01)
	_check("... where whoever stands is slowed", tide.share_at(_at) < 0.7, true)
	_check("... but not the Keeper", (Content.enemies.drowned_keeper as EnemyDef).tide_proof, true)
	var joining := LevelTide.new(_world.level, TideClock.new(7, 0.0, Content.planets[PLANET].tide), _world.run_time)
	joining.answer(tide.called)
	joining.advance(_world.run_time)
	_check("a player joining has the same sea", joining.height, tide.height, 0.001)
	_sea(Keeper.FLOOD_TIME)
	_check("and it goes out again", [_casts_of("keeper_flood").size(), tide.called.get("height", 0.0)],
		[0, float(tide.clock.rules.low)])


func _check_choice() -> void:
	_fresh(Vector3(5.0, 0.0, 0.0), Vector3(30.0, 0.0, 0.0))
	var close := _scores()
	_check("under its legs: the claw, not the lamp or the anchor", close.keeper_claw > 1.0
		and close.keeper_lamp < 0.5 and close.keeper_anchor < 0.5, true)
	_fresh(Vector3(16.0, 0.0, 0.0), Vector3(30.0, 0.0, 0.0))
	var ground := _scores()
	_a.position.y += 10.0
	var air := _scores()
	_check("up in the air: the flares and the lamp", air.keeper_flares > ground.keeper_flares
		and air.keeper_lamp > ground.keeper_lamp, true)
	_place(_a, _at + Vector3(16.0, 0.0, 0.0))
	_a.velocity = Vector3(0.0, 0.0, 6.0)
	_check("running round it: the spouts", _scores().keeper_spout > ground.keeper_spout, true)
	var slow := ""
	for id: String in Content.abilities:
		if (Content.abilities[id] as AbilityDef).cooldown >= 4.0:
			slow = id
			break
	_a.velocity = Vector3.ZERO
	Hooks.emit("ability.used", {"world": _world, "caster": {"kind": "player", "id": 1}, "ability": slow, "stacks": 1})
	_check("a long ability just spent: the anchor", _scores().keeper_anchor > ground.keeper_anchor, true)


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
		var t: Dictionary = _cast_of("keeper_surge").telegraph
		var worst := 0.0
		for p in _players:
			worst = maxf(worst, _to_dry(t, p.position))
		_check("eight players: everyone can reach dry ground (%.1f m at worst)" % worst,
			worst <= WADING * float(t.windup) - 1.0, true)
		_quiet()
	_cast("keeper_spout")
	_until("keeper_spout")
	_check("... no more than three whirlpools", _casts_of("keeper_pool").size(), Keeper.POOLS)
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


## What lingers when it dies ends with it: the pools, the pilings and the sea.
func _check_death() -> void:
	var fight := _world.boss_fight
	var tide := _world.level.tide
	_clear_solids()
	_fresh(Vector3(16.0, 0.0, 0.0), Vector3(-16.0, 0.0, 0.0))
	_cast("keeper_spout")
	_until("keeper_spout")
	_cast("keeper_surge")
	_until("keeper_surge")
	_cast("keeper_lamp")
	_check("pools, the sea and the lamp all at once", [_casts_of("keeper_pool").size(),
		_casts_of("keeper_flood").size(), _pilings().is_empty()], [2, 1, false])
	_place(_a, _a.position)
	_place(_b, _b.position)
	_world.pickups.list.clear()
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": _boss}, 1e9, "pure")
	_check("dead", fight.stage, "dead")
	_run(0.1)
	_check("nothing of it is left", _world.enemy_attacks.casts.size(), 0)
	_check("... its pilings gone", _pilings().size(), 0)
	_check("... the sea let go", tide.called.get("release", false), true)
	var drops: Array = _world.pickups.list.values().filter(func(p: Dictionary) -> bool: return p.item == Keeper.DROP)
	_check("every living player is thrown a chain", drops.size(), 2)
	_tick_for(11.0)
	_check("... and the sea goes back to its own clock", tide.called.is_empty(), true)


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


## Both players at these offsets from the boss, whole and standing, and the boss at its place.
func _fresh(first: Vector3, second: Vector3) -> void:
	_quiet()
	_world.enemies.pos[_boss] = _at
	_world.enemies.rooted[_boss] = 0.0
	_place(_a, _at + first)
	_place(_b, _at + second)


func _size() -> float:
	return _world.enemies.scale_of(_boss)


func _cast(id: String) -> void:
	_world.enemy_attacks.cast(Content.enemy_attacks[id], _boss, _world.enemies.pos[_boss])


func _casts_of(id: String) -> Array:
	return _world.enemy_attacks.casts.filter(func(c: Dictionary) -> bool: return (c.def as EnemyAttackDef).id == id)


func _cast_of(id: String) -> Dictionary:
	var found := _casts_of(id)
	return found[0] if not found.is_empty() else {}


## Steps the attacks until `id` is `short` seconds from its strike; with none, until it has struck.
func _until(id: String, short: float = 0.0) -> void:
	var c := _cast_of(id)
	if c.is_empty():
		_check("there is a %s to wait for" % id, false, true)
		return
	while c.time > short and _world.enemy_attacks.casts.has(c):
		_world.enemy_attacks.step(DT)


## Attacks and shots as in a tick of the server.
func _run(seconds: float) -> void:
	for k in ceili(seconds / DT):
		_world.enemy_attacks.step(DT)
		_world.projectiles.step(DT)


## Calls off every attack and keeps the boss from starting one of its own.
func _quiet() -> void:
	_world.enemy_attacks.end_casts()
	_world.projectiles.clear()
	_hush()


## Keeps the boss from starting an attack of its own (a cast of the test sets its wait anew).
func _hush() -> void:
	for c: Dictionary in _world.enemy_attacks.carriers.values():
		c.wait = 1000.0


## The whole server ticks, attacks held still.
func _tick_for(seconds: float) -> void:
	_world.enemies_frozen = true
	for k in roundi(seconds / DT):
		_world._server_tick(DT)
	_world.enemies_frozen = false
	_quiet()


## The sea and what holds it go on, with the run's own clock; the Keeper is put back where it was.
func _sea(seconds: float) -> void:
	_hush()
	for k in roundi(seconds / DT):
		_world._server_tick(DT)
		_world.level.tide.advance(_world.run_time)
	_world.enemies.pos[_boss] = _at


## How far the Keeper walks in `seconds`, its hero at `off` from it.
func _walked(off: Vector3, seconds: float, quiet: bool = true) -> Vector3:
	if quiet:
		_fresh(off, off)
	_place(_a, _at + off)
	_b.alive = false
	var from := _world.enemies.pos[_boss]
	_hush()
	for k in roundi(seconds / DT):
		_world._server_tick(DT)
	var moved := _world.enemies.pos[_boss] - from
	_world.enemies.pos[_boss] = _at
	_b.alive = true
	_quiet()
	return moved


func _pilings() -> Array:
	return _world.solids.list.values().filter(func(s: Dictionary) -> bool: return s.data.get("keeper", "") == "piling")


func _clear_solids() -> void:
	for s: Dictionary in _pilings():
		_world.solids.remove(s.id)


func _cover_nearest(t: Dictionary, to: Vector3) -> Array:
	var best: Array = t.cover[0]
	for box: Array in t.cover:
		if _flat((box[0] as Vector3) - to) < _flat((best[0] as Vector3) - to):
			best = box
	return best


func _scores() -> Dictionary:
	var scores: Dictionary = {}
	var targets: Dictionary = {}
	for id: String in ABILITIES:
		scores[id] = 1.0
		targets[id] = 1
	Hooks.emit("boss.choose", {"world": _world, "enemy": _boss, "def_id": Keeper.ID, "last": "", "scores": scores,
		"targets": targets})
	return scores


## Metres from `feet` to the edge of the nearest dry circle, 0 inside one.
func _to_dry(t: Dictionary, feet: Vector3) -> float:
	var best := INF
	for s: Array in t.safe:
		best = minf(best, maxf(Vector2(feet.x - s[0].x, feet.z - s[0].z).length() - float(s[1]), 0.0))
	return best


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
