extends Node
## Elite enemies on a real server-side World with the base game: what the director buys at which difficulty
## and for how much, how big an elite is (and that it is hit as big as it looks), what each modifier does, rewards, slot
## reuse, replication (also to a client that joins late), what a client draws of them and the end screen's killer. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/elites.gd

const DT := 1.0 / 30.0
const IDS := ["fiery", "shielded", "fast", "splitting", "mending", "grasping", "frosty", "blinking", "mirrored",
	"bloated", "leeching"]

var _world: World
var _flat_at := Vector3.INF
var _frames := 0
var _failed := 0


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
	_check_content()
	_check_spawn()
	_check_director()
	_check_fiery()
	_check_shielded()
	_check_fast()
	_check_sizes()
	_check_hit_size()
	_check_room()
	_check_splitting()
	_check_mending()
	_check_grasping()
	_check_frost()
	_check_blinking()
	_check_mirrored()
	_check_bloated()
	_check_leeching()
	_check_looks()
	_check_rewards()
	_check_reuse_and_replication()
	_check_killer()
	print("[test] elites: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_content() -> void:
	_check("eleven modifiers, within the table", [EliteDef.table().size(), EliteDef.table().size() <= EliteDef.MAX],
		[11, true])
	var seen_colors: Array = []
	for id: String in IDS:
		var def: EliteDef = Content.elites[id]
		_check("%s is registered with a name" % id, Describe.label(def.name_key, "") != "", true)
		for item_id: String in def.items:
			var item: ItemDef = Content.items.get(item_id)
			_check("... %s exists, never from chests or the plain roll" % item_id,
				item != null and not item.chest_allowed and not item.enemy_allowed, true)
		var red := Vector3(def.color.r - Palette.DANGER.r, def.color.g - Palette.DANGER.g,
			def.color.b - Palette.DANGER.b)
		_check("... its colour is not the danger red", red.length() > 0.3, true)
		_check("... told apart also without colour, and by its own colour", [def.mark in Access.MARKS,
			def.blind_colors.size(), def.color.to_html() in seen_colors], [true, 3, false])
		seen_colors.append(def.color.to_html())
		_check("... wearing something", def.feature in EliteFeatures.BUILTIN, true)
		_check("... named in both languages", _both_named("ELITE_%s_NAME" % id.to_upper()), true)
		_check("... pays as much as it costs (a split one with its pieces)",
			def.gold_mult + (3.0 if id == "splitting" else 0.0), def.cost_mult)
	_check("enemies are not given the jump implant", (Content.items["jump_implant"] as ItemDef).enemy_allowed, false)
	# What the director may hand out must do something for an enemy: a stat it reads.
	var reads := ["max_health", "move_speed", "move_speed_pct", "health_regen", "control_resist", "armor",
		"magic_resist", "evasion", "damage_pct", "attack_speed_pct", "crit_chance", "crit_mult", "lifesteal",
		"spell_lifesteal", BarrierPulse.STAT]
	var useless: Array = []
	for item: ItemDef in Content.items.values():
		# Of the things an item can do by itself, these are called for enemies too (ItemTriggers).
		if item.enemy_allowed and item.enemy_attacks.is_empty() \
				and not item.stats.keys().any(func(s: String) -> bool: return s in reads) \
				and not item.triggers.keys().any(func(s: String) -> bool: return s in ["hit", "damage_bonus", "tick"]):
			useless.append(item.id)
	_check("no item enemies can get is useless to them", useless, [])


func _check_spawn() -> void:
	var e := _world.enemies
	var plain := e.spawn("golem", Vector3.ZERO, {"armor_plate": 1}, 1.5)
	var elite := e.spawn("golem", Vector3.ZERO, {"armor_plate": 1}, 1.5, "fiery")
	var def: EliteDef = Content.elites["fiery"]
	_check("an ordinary enemy has no modifier", e.elite_of(plain), null)
	_check("the elite has its modifier", e.elite_of(elite).id, "fiery")
	_check("... its items on top of the rolled ones, its own first", e.items[elite].keys(),
		["ember_heart", "armor_plate"])
	_check("... more health", e.max_hp[elite], e.max_hp[plain] * def.health_mult)
	_check("... more control resistance", float(e.stats[elite]["control_resist"]),
		float(e.stats[plain]["control_resist"]) + def.control_resist)
	e.add_items(elite, {"nanobots": 1})
	_check("... which it keeps when it gains items", float(e.stats[elite]["control_resist"]), 80.0)
	var boss := e.spawn("rotten_treant", Vector3.ZERO, {}, 1.0, "fiery")
	_check("a boss is never elite", [e.elite[boss], e.items[boss]], [0, {}])
	e.clear()


func _check_director() -> void:
	var d := _world.director
	var by_difficulty: Dictionary = {}
	for difficulty: float in [1.0, 1.35, 1.8, 6.0]:
		_world.difficulty = difficulty
		var counts := {"": 0}
		for i in 4000:
			var mod := d._pick_elite()
			var id := mod.id if mod else ""
			counts[id] = int(counts.get(id, 0)) + 1
		by_difficulty[difficulty] = counts
	_check("no elites at difficulty 1", by_difficulty[1.0].keys(), [""])
	_check("at 1.35 only the fast ones", _sorted(by_difficulty[1.35].keys()), ["", "fast"])
	_check("at 1.8 not yet the shielded or the mirrored", _sorted(by_difficulty[1.8].keys()),
		["", "blinking", "bloated", "fast", "fiery", "frosty", "splitting"])
	_check("later all of them", by_difficulty[6.0].size(), IDS.size() + 1)
	_check("... at most about one in eight, where it was three in ten", 4000 - by_difficulty[6.0][""], 480.0, 90.0)
	_check("... and one in twenty a point of difficulty", [Dials.of("elite_chance_per_difficulty"),
		Dials.of("elite_chance_max")], [0.05, 0.12])

	# The price: a forced elite spider costs its multiple of a spider.
	_player(1, Vector3(5.0, 0.0, 5.0))
	_world.difficulty = 1.0
	d.forced_enemies.assign(["spider"])
	d.forced_elite = "shielded"
	var price: float = (Content.enemies["spider"] as EnemyDef).cost * (Content.elites["shielded"] as EliteDef).cost_mult
	d._next = null
	d.credits = price - 3.0
	d.step(0.0)
	_check("not bought below its price", _world.enemies.alive_count, 0)
	d.credits = price + 1.0
	d.step(0.0)
	_check("bought at it", _world.enemies.alive_count, 1)
	_check("... and paid for", d.credits, 1.0, 0.001)
	_check("... as the elite chosen", _world.enemies.elite_of(_only()).id, "shielded")
	# The hook sees the choice and may change it.
	var seen: Array = []
	var change := func(ctx: Dictionary) -> void:
		seen.append(ctx.elite)
		ctx.elite = "fast"
	Hooks.on("director.spawn", change)
	_world.enemies.clear()
	d.credits = price
	d.step(0.0)
	Hooks.off("director.spawn", change)
	_check("director.spawn sees the elite", seen, ["shielded"])
	_check("... and may change it", _world.enemies.elite_of(_only()).id, "fast")
	d.forced_elite = ""
	d._next = Content.enemies["spider"]
	d._next_elite = Content.elites["shielded"]
	_world.enemies.clear()
	d.credits = 1000.0
	d.step(0.0)
	_check("an elite saved up for is dropped when the difficulty no longer allows it",
		range(_world.enemies.size).all(func(i: int) -> bool: return _world.enemies.elite[i] == 0 or _world.enemies.alive[i] == 0), true)
	d.forced_enemies.clear()
	d.credits = 0.0
	_reset()


func _check_fiery() -> void:
	var p := _player(1, Vector3(5.0, 0.0, 5.0))
	var i := _world.enemies.spawn("spider", Vector3(5.0, 0.0, 6.0), {}, 1.0, "fiery")
	var me := {"kind": "enemy", "id": i}
	var them := {"kind": "player", "id": 1}
	Combat.deal(_world, me, them, 5.0, "physical")
	_check("a fiery enemy's attack sets alight", Effects.stacks(_world, them, "burn"), 1)
	p.effects.clear()
	var plain := _world.enemies.spawn("spider", Vector3(5.0, 0.0, 6.0), {}, 1.0)
	Combat.deal(_world, {"kind": "enemy", "id": plain}, them, 5.0, "physical")
	_check("an ordinary one's does not", Effects.stacks(_world, them, "burn"), 0)
	_reset()


func _check_shielded() -> void:
	var e := _world.enemies
	var i := e.spawn("golem", Vector3.ZERO, {}, 1.0, "shielded")
	var plain := e.spawn("golem", Vector3.ZERO, {}, 1.0)
	var body := {"kind": "enemy", "id": i}
	_pulse(BarrierPulse.CHECK)
	var amount := Barriers.amount(_world, body)
	_check("a shielded enemy gets a barrier at once", amount, e.max_hp[i] * 0.3, 0.01)
	_check("... an ordinary one none", Barriers.amount(_world, {"kind": "enemy", "id": plain}), 0.0)
	var hp := e.hp[i]
	Combat.deal(_world, {"kind": "none", "id": 0}, body, 10.0, "pure", 0.0)
	_check("... which soaks up damage", e.hp[i], hp)
	for t in int(Dials.of("barrier_pulse_time") / DT) + 2:
		e._step_barriers(i, DT)
	_check("... runs out", Barriers.amount(_world, body), 0.0)
	_pulse(Dials.of("barrier_pulse_period") - Dials.of("barrier_pulse_time"))
	_check("... and is not back before the period", Barriers.amount(_world, body), 0.0)
	_pulse(Dials.of("barrier_pulse_time") + 1.0)
	_check("... comes back after it", Barriers.amount(_world, body) > 0.0, true)
	_reset()


func _check_fast() -> void:
	var e := _world.enemies
	var i := e.spawn("spider", Vector3.ZERO, {}, 1.0, "fast")
	var plain := e.spawn("spider", Vector3.ZERO, {}, 1.0)
	_check("a fast enemy runs faster", e.speed[i], e.speed[plain] * 1.45, 0.001)
	_check("... and attacks faster", e.fx_attack[i], e.fx_attack[plain] * 1.35, 0.001)
	_reset()


func _check_sizes() -> void:
	var e := _world.enemies
	for type: String in ["spider", "wisp", "golem", "coast_hopper"]:
		var plain := e.spawn(type, Vector3.ZERO)
		var least := INF
		var most := 0.0
		for n in 60:
			var i := e.spawn(type, Vector3.ZERO, {}, 1.0, "fast")
			least = minf(least, e.scale_of(i) / e.scale_of(plain))
			most = maxf(most, e.scale_of(i) / e.scale_of(plain))
			e.kill(i)
		# 1.5 to 2 times the 1.2 they were drawn at; a size is a byte on the wire, 1.1% from what was rolled.
		_check("%s: elites are %.2f to %.2f times an ordinary body" % [type, least, most],
			[least > 1.78, most < 2.43, most - least > 0.3], [true, true, true])
		e.clear()
	var elite := e.spawn("golem", Vector3.ZERO, {}, 1.0, "fiery")
	var plain := e.spawn("golem", Vector3.ZERO)
	var big := e.scale_of(elite)
	_check("... its radius, height and reach with it", [e.radius_of(elite), e.height_of(elite)],
		[e.radius_of(plain) * big, e.height_of(plain) * big])
	var spider := e.spawn("spider", Vector3.ZERO, {}, 1.0, "fiery")
	_check("... and how far it bites", e.attack_range_of(spider),
		(Content.enemies["spider"] as EnemyDef).attack_range * e.scale_of(spider), 0.001)
	e.set_body(elite, 0.5, 1.0)
	_check("... which a size set by a mod multiplies", e.scale_of(elite) / big, 0.5, 0.02)
	# A mod's modifier that only says `scale` is drawn bigger and no more, as before.
	var looks := EliteDef.new({"id": "looks_only", "items": {}, "scale": 1.6}, "t")
	_check("an elite with only a scale is not sized", [looks.sized(), looks.scale], [false, 1.6])
	var own := EliteDef.new({"id": "own_size", "items": {}, "size": [2.0, 3.0]}, "t")
	_check("... one with a range is", [own.sized(), own.size_min, own.size_max], [true, 2.0, 3.0])
	_reset()


func _check_hit_size() -> void:
	var e := _world.enemies
	var at := _flat()
	var plain := e.spawn("golem", at, {}, 1.0)
	var elite := e.spawn("golem", at + Vector3(20.0, 0.0, 0.0), {}, 1.0, "fiery")
	var high := e.height_of(plain) + 0.4
	for pair: Array in [[plain, false], [elite, true]]:
		var i: int = pair[0]
		var from := e.pos[i] + Vector3(0.0, high, 12.0)
		var hit := e.raycast(from, Vector3(0.0, 0.0, -1.0), 30.0)
		_check("a shot over an ordinary head %s" % ("strikes the elite" if pair[1] else "misses"),
			not hit.is_empty() and hit[0] == i, pair[1])
		var aside := e.pos[i] + Vector3(e.radius_of(plain) + 0.5, 1.0, 12.0)
		hit = e.raycast(aside, Vector3(0.0, 0.0, -1.0), 30.0)
		_check("... and one past an ordinary side", not hit.is_empty() and hit[0] == i, pair[1])
	_reset()


## An elite spawned against a wall is moved off it; an ordinary body stays where it was put.
func _check_room() -> void:
	var e := _world.enemies
	var level := _world.level
	var at := _flat()
	var was := level.heights.duplicate()
	var wall := at + Vector3(1.6, 4.0, 0.0)
	level.write_box(LevelStamps.cells(level, wall, Vector3(1.0, 8.0, 12.0), 0.0), wall, Vector3(1.0, 8.0, 12.0), 0.0, true)
	var plain := e.spawn("golem", at, {}, 1.0)
	_check("an ordinary body is put where told", Vector2(e.pos[plain].x - at.x, e.pos[plain].z - at.z).length(), 0.0, 0.01)
	var elite := e.spawn("golem", at, {}, 1.0, "fiery")
	_check("an elite by a wall is put where it has room", e.pos[elite].x < at.x - 0.5, true)
	level.heights = was
	_reset()


func _check_splitting() -> void:
	var e := _world.enemies
	var p := _player(1, Vector3(40.0, 0.0, 40.0))
	var i := e.spawn("spider", _flat(), {}, 1.0, "splitting")
	e.settle(i)
	Combat.deal(_world, {"kind": "player", "id": p.peer_id}, {"kind": "enemy", "id": i}, 100000.0, "pure", 0.0)
	_check("a split one dies", e.alive_count, 0)
	_run(0.3)
	var left := _living()
	_check("... and leaves three", left.size(), 3)
	var weak: float = (Content.enemies["spider"] as EnemyDef).health * 0.6
	var is_piece := func(k: int) -> bool:
		return e.elite[k] == 0 and e.def_of(k).id == "spider" and e.scale_of(k) < 0.65 and e.max_hp[k] < weak \
			and e.appearing[k] > 0.0
	_check("... ordinary ones of its kind, smaller and weaker", left.all(is_piece), true)
	Combat.deal(_world, {"kind": "player", "id": p.peer_id}, {"kind": "enemy", "id": left[0]}, 100000.0, "pure", 0.0)
	_run(0.3)
	_check("... which leave nothing", e.alive_count, 2)
	_reset()


func _check_mending() -> void:
	var e := _world.enemies
	var at := _flat()
	var i := e.spawn("golem", at, {}, 1.0, "mending")
	var near := e.spawn("golem", at + Vector3(6.0, 0.0, 0.0), {}, 1.0)
	var far := e.spawn("golem", at + Vector3(16.0, 0.0, 0.0), {}, 1.0)
	for k: int in [i, near, far]:
		e.settle(k)
		e.hp[k] = e.max_hp[k] * 0.5
	e._rebuild_grid()
	_run(3.5)
	_check("nothing is mended before its time", e.hp[near], e.max_hp[near] * 0.5, 0.01)
	_run(1.0)
	_check("a mending one heals those near, not itself nor the far",
		[e.hp[near] / e.max_hp[near], e.hp[i] / e.max_hp[i], e.hp[far] / e.max_hp[far]].map(
			func(v: float) -> int: return roundi(v * 100.0)), [62, 50, 50])
	e.kill(i)
	_run(9.0)
	_check("... until it dies", e.hp[near] / e.max_hp[near], 0.62, 0.01)
	_reset()


func _check_grasping() -> void:
	var e := _world.enemies
	var at := _flat()
	var i := e.spawn("golem", at, {}, 1.0, "grasping")
	e.settle(i)
	var p := _player(1, at + Vector3(7.0, 0.0, 0.0))
	for case: Array in [[Vector3(7.0, 0.0, 0.0), true, "on the ground"], [Vector3(6.0, 6.0, 0.0), true, "up in the air"],
			[Vector3(14.0, 0.0, 0.0), false, "outside the ring"]]:
		p.position = at + case[0]
		p.velocity = Vector3.ZERO
		p.hp = p.stats.max_health
		_check("a grasping one shows its ring", _world.enemy_attacks.cast(Content.enemy_attacks["elite_grasp"], i,
			e.pos[i]), true)
		var t: Dictionary = _world.enemy_attacks.casts[-1].telegraph
		_check("... as large as said however big it is", t.radius, 9.0)
		_check("... before anyone is moved", p.velocity, Vector3.ZERO)
		for k in int(1.8 / DT):
			_world.enemy_attacks.step(DT)
		_check("... and pulls in a player %s: %s" % [case[2], case[1]], p.velocity.x < -5.0, case[1])
		_world.enemy_attacks.end_casts()
	_reset()


func _check_frost() -> void:
	var e := _world.enemies
	var at := _flat()
	var i := e.spawn("spider", at, {}, 1.0, "frosty")
	e.settle(i)
	var p := _player(1, at)
	p.position = at
	p.hp = p.stats.max_health
	var me := {"kind": "player", "id": 1}
	_run(0.3)
	_check("a patch of frost is laid and does not bite at once", Effects.stacks(_world, me, "slow"), 0)
	_run(1.0)
	_check("... then slows who stands in it", Effects.stacks(_world, me, "slow"), 2)
	_check("... and hurts a little", p.hp < p.stats.max_health, true)
	p.effects.clear()
	p.position = at + Vector3(0.0, 3.0, 0.0)
	_run(1.0)
	_check("... not one in the air over it", Effects.stacks(_world, me, "slow"), 0)
	p.position = at
	e.kill(i)
	_run(8.0)
	p.effects.clear()
	_run(1.0)
	_check("... and it thaws", Effects.stacks(_world, me, "slow"), 0)
	_reset()


func _check_blinking() -> void:
	var e := _world.enemies
	var at := _flat()
	var i := e.spawn("golem", at, {}, 1.0, "blinking")
	e.settle(i)
	var p := _player(1, at + Vector3(20.0, 0.0, 0.0))
	p.position = at + Vector3(20.0, 0.0, 0.0)
	var was := e.pos[i]
	var shown := 0.0
	var moved_after := -1.0
	for k in int(8.0 / DT):
		_run(DT)
		if shown == 0.0 and not _world.enemy_attacks.casts.is_empty():
			shown = _world.run_time
		if moved_after < 0.0 and e.pos[i].distance_to(was) > 5.0:
			moved_after = _world.run_time - shown
			break
	_check("a blinking one shows where it will come out first", shown > 0.0 and moved_after >= 0.9, true)
	_check("... and comes out beside its target", Vector2(e.pos[i].x - p.position.x, e.pos[i].z - p.position.z).length(),
		2.4, 0.2)
	p.position = e.pos[i] + Vector3(3.0, 0.0, 0.0)
	was = e.pos[i]
	_run(9.0)
	_check("... never from nearby", e.pos[i], was)
	_reset()


func _check_mirrored() -> void:
	var e := _world.enemies
	var at := _flat()
	var i := e.spawn("golem", at, {}, 1.0, "mirrored")
	e.settle(i)
	e.yaw[i] = 0.0  # looking towards -z
	var p := _player(1, at + Vector3(0.0, 0.0, -15.0))
	var body := {"kind": "enemy", "id": i}
	var shoot := func(from: Vector3) -> Array:
		p.position = from
		p.hp = p.stats.max_health
		e.hp[i] = e.max_hp[i]
		e.memories[i].erase("elite_mirror_back")
		Combat.deal(_world, {"kind": "player", "id": 1}, body, 100.0, "pure", 1.0)
		return [roundi(e.max_hp[i] - e.hp[i]), p.hp < p.stats.max_health]
	_run(0.3)
	_check("a mirrored one raises its shield", e.memories[i].get("elite_mirror_up", false), true)
	_check("... a shot from the front loses most of itself and comes partly back",
		shoot.call(at + Vector3(0.0, 0.0, -15.0)), [35, true])
	_check("... from behind it is whole", shoot.call(at + Vector3(0.0, 0.0, 15.0)), [100, false])
	_check("... from the side too", shoot.call(at + Vector3(15.0, 0.0, 0.0)), [100, false])
	_check("... and from close by", shoot.call(at + Vector3(0.0, 0.0, -4.0)), [100, false])
	shoot.call(at + Vector3(0.0, 0.0, -15.0))
	var hp_after := p.hp
	Combat.deal(_world, {"kind": "player", "id": 1}, body, 100.0, "pure", 1.0)
	_check("... what comes back comes no oftener than twice a second", p.hp, hp_after, 0.001)
	_check("... and never much", p.stats.max_health - hp_after <= p.stats.max_health * 0.061, true)
	_run(4.5)
	_check("... then the shield comes down", e.memories[i].get("elite_mirror_up", true), false)
	_check("... and lets everything through", shoot.call(at + Vector3(0.0, 0.0, -15.0)), [100, false])
	_reset()


func _check_bloated() -> void:
	var e := _world.enemies
	var at := _flat()
	var i := e.spawn("golem", at, {}, 1.0, "bloated")
	e.settle(i)
	var p := _player(1, at + Vector3(2.0, 0.0, 0.0))
	p.position = at + Vector3(2.0, 0.0, 0.0)
	p.hp = p.stats.max_health
	var big := e.scale_of(i)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": i}, 100000.0, "pure", 0.0)
	_run(0.2)
	_check("a bloated one swells where it fell: the ground shows it", _world.enemy_attacks.casts.size(), 1)
	_check("... as far as its body is big", _world.enemy_attacks.casts[0].telegraph.radius, 2.4 * big, 0.01)
	_check("... and nobody is hurt yet", p.hp, p.stats.max_health)
	_run(1.4)
	_check("... then it bursts", p.hp < p.stats.max_health, true)
	_reset()


func _check_leeching() -> void:
	var e := _world.enemies
	var at := _flat()
	var i := e.spawn("golem", at, {}, 1.0, "leeching")
	e.settle(i)
	var p := _player(1, at + Vector3(8.0, 0.0, 0.0))
	p.position = at + Vector3(8.0, 0.0, 0.0)
	p.mana = p.stats.max_mana
	e.hp[i] = e.max_hp[i] * 0.5
	_run(2.0)
	_check("a leeching one drinks the mana of whoever is near", p.stats.max_mana - p.mana, 20.0, 3.0)
	_check("... and heals by it", e.hp[i] > e.max_hp[i] * 0.53, true)
	p.position = at + Vector3(20.0, 0.0, 0.0)
	var left := p.mana
	_run(2.0)
	_check("... not from far off", p.mana, left, 0.001)
	_reset()


## What a client draws: a node for each kind of elite, hears what the server tells of it, gone when it is.
func _check_looks() -> void:
	var features := EliteFeatures.new(_world)
	add_child(features)
	var table := EliteDef.table()
	for k in table.size():
		features.show_one(k, 1, k + 1, table[k], Vector3.ZERO, 0.0, 1.0, 2.0, 0.5, DT)
		_check("%s is worn" % table[k].id, features.worn_by(k) != null and features.worn_by(k).get_child_count() > 0, true)
	var mirror: int = IDS.find("mirrored")
	features.told(mirror, 1, "mirror", 4.0)
	features.show_one(mirror, 1, mirror + 1, table[mirror], Vector3.ZERO, 0.0, 1.0, 2.0, 1.0, 1.0)
	var plate := features.worn_by(mirror).get_child(0) as Node3D
	_check("the shield is raised when the server says so", plate.position.y > 0.5, true)
	features.end(DT)
	features.end(3.0)
	_check("... and it all goes with the enemy", features.worn_by(mirror), null)
	for id: String in ["elite_rime", "elite_step", "elite_mended"]:
		_check("%s is drawn" % id, Fx.show(id, features, {"position": Vector3.ZERO, "radius": 2.0}) != null, true)
	features.free()


func _check_rewards() -> void:
	var p := _player(1, Vector3(5.0, 0.0, 5.0))
	_world.difficulty = 2.0
	var i := _world.enemies.spawn("golem", Vector3.ZERO, {}, 1.0, "shielded")
	var killed: Array = []
	var on_kill := func(ctx: Dictionary) -> void: killed.append(ctx.elite)
	Hooks.on("enemy.killed", on_kill)
	Dials.set_rule("gold_income", 1.0, "console")
	Dials.set_rule("kill_gold_crowd_power", 0.0, "console")
	var before := p.gold
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": i}, 100000.0, "pure", 0.0)
	Hooks.off("enemy.killed", on_kill)
	_check("an elite pays its multiple of gold", p.gold - before,
		(Content.enemies["golem"] as EnemyDef).gold * (Content.elites["shielded"] as EliteDef).gold_mult, 0.001)
	_check("... and enemy.killed names it", killed, ["shielded"])
	_reset()


func _check_reuse_and_replication() -> void:
	var level := _world.level
	var e := _world.enemies
	var at := Vector3(3.0, level.height_at(3.0, 4.0), 4.0)
	var plain := EnemyCodec.encode_record(level, 0, 1, 2, at, 0.0, 1.0, 0)
	var marked := EnemyCodec.encode_record(level, 0, 1, 2, at, 0.0, 1.0, 0, 3)
	var high := EnemyCodec.encode_record(level, 0, 1, 2, at + Vector3.UP * 3.0, 0.0, 1.0, 0, 3)
	_check("an ordinary record costs what it did", plain.size(), EnemyCodec.RECORD_SIZE)
	_check("an elite one a byte more", [marked.size(), high.size()],
		[EnemyCodec.RECORD_SIZE + 1, EnemyCodec.RECORD_SIZE_WITH_Y + 1])
	var packet := PackedByteArray([0, 3, 0])
	packet.append_array(high)
	packet.append_array(marked)
	packet.append_array(plain)
	var records: Array = EnemyCodec.decode(level, packet).records
	_check("records decode side by side", records.map(func(r: Array) -> Array: return [r[2], r[7]]),
		[[2, 3], [2, 3], [2, 0]])

	var view := EnemyView.new()
	view.setup(false, level)
	var viewer := Player.new()
	var slot := e.spawn("golem", at, {}, 1.0, "fiery")
	var other := e.spawn("spider", at, {}, 1.0)
	_send(view, viewer, 1, 2)
	var fiery := EliteDef.table().map(func(d: EliteDef) -> String: return d.id).find("fiery") + 1
	_check("a client learns which enemy is elite", [view.cur[slot][12], view.cur[other][12]], [fiery, 0])
	for tick in range(4, 200, 2):
		_send(view, viewer, 1, tick)
	_check("... and keeps it", view.cur[slot][12], fiery)
	var late := EnemyView.new()
	late.setup(false, level)
	_send(late, viewer, 2, 200)
	_check("a client that joins late too", [late.cur[slot][12], late.cur[other][12]], [fiery, 0])
	e.kill(slot)
	var reused := e.spawn("golem", at, {}, 1.0)
	_check("the slot is used again", reused, slot)
	_check("... by an ordinary enemy", [e.elite[reused], e.items[reused]], [0, {}])
	_check("... with ordinary resistance", float(e.stats[reused]["control_resist"]), 50.0)
	_send(view, viewer, 1, 202)
	_check("... on the client as well", view.cur[reused][12], 0)

	# A crowd of elites still fits the packets.
	for i in 400:
		e.spawn("spider", Vector3(i % 40, 0.5, i / 40), {}, 1.0, "fiery")
	_world.replicator.budget = 100000
	_world.replicator.prepare()
	var biggest := 0
	for p in _world.replicator.packets_for(3, viewer, 2):
		biggest = maxi(biggest, p.size())
	_check("packets of elites stay under the limit (%d bytes)" % biggest, biggest <= EnemyReplicator.MAX_PACKET, true)
	_world.replicator.budget = EnemyReplicator.DEFAULT_BUDGET
	view.free()
	late.free()
	viewer.free()
	_reset()


func _check_killer() -> void:
	var p := _player(1, Vector3(5.0, 0.0, 5.0))
	var i := _world.enemies.spawn("spider", Vector3(5.0, 0.0, 6.0), {"armor_plate": 2}, 1.0, "fiery")
	Combat.deal(_world, {"kind": "enemy", "id": i}, {"kind": "player", "id": 1}, 100000.0, "pure", 0.0)
	var summary := _world.stats.summary(false)
	var killer: Array = summary.players[0].killer
	_check("the end screen's killer is named an elite, with its cards", killer,
		["spider", [["armor_plate", 2]], "fiery"])
	p.alive = true


func _send(view: EnemyView, viewer: Player, peer: int, tick: int) -> void:
	_world.replicator.prepare()
	for packet in _world.replicator.packets_for(peer, viewer, tick):
		view.push(packet, tick, tick / 60.0)


func _pulse(seconds: float) -> void:
	for t in ceili(seconds / BarrierPulse.CHECK):
		_world.barrier_pulse.step(BarrierPulse.CHECK)


## Runs what a server's ticks would for the powers of elites (not the enemies' own movement).
func _run(seconds: float) -> void:
	for k in maxi(roundi(seconds / DT), 1):
		_world.run_time += DT
		_world.enemies._rebuild_grid()
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})
		_world._run_delayed(DT)
		_world.enemy_attacks.step(DT)


## A flat stretch of ground with nothing on it.
func _flat() -> Vector3:
	if _flat_at.is_finite():
		return _flat_at
	var level := _world.level
	for ring in range(0, 40):
		for turn in 24:
			var p := Vector3(ring * 3.0, 0.0, 0.0).rotated(Vector3.UP, TAU * turn / 24.0)
			var h := level.height_at(p.x, p.z)
			var even := true
			for dx in range(-18, 19, 2):
				for dz in range(-18, 19, 2):
					even = even and absf(level.height_at(p.x + dx, p.z + dz) - h) < 0.3 \
						and not level.is_water(p.x + dx, p.z + dz, 0.6)
			if even:
				_flat_at = Vector3(p.x, h, p.z)
				return _flat_at
	push_error("no flat ground found")
	return Vector3.ZERO


func _living() -> Array:
	return range(_world.enemies.size).filter(func(i: int) -> bool: return _world.enemies.alive[i] == 1)


func _both_named(key: String) -> bool:
	for lang: String in ["ru", "en"]:
		var texts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mods/core/lang/%s.json" % lang))
		if not texts.has(key):
			return false
	return true


func _player(peer: int, at: Vector3) -> Player:
	var old: Player = _world.players.get(peer)
	if old:
		return old
	var p := _world._create_player(peer, "T%d" % peer, false, at)
	p.recompute_stats()
	p.hp = p.stats.max_health
	return p


func _reset() -> void:
	_world.enemies.clear()
	_world.barrier_pulse.clear()
	_world.enemy_attacks.clear()
	_world.difficulty = 1.0
	for p: Player in _world.players.values():
		p.alive = true
		p.hp = p.stats.max_health
		p.effects.clear()


## The slot of the one living enemy.
func _only() -> int:
	return _world.enemies.alive.find(1)


func _sorted(a: Array) -> Array:
	a.sort()
	return a


func _check(what: String, got: Variant, want: Variant, tolerance: float = -1.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance >= 0.0 \
		else typeof(got) == typeof(want) and got == want
	print("[test] %s: %s" % [what, "ok" if ok else "FAILED (got %s, want %s)" % [got, want]])
	if not ok:
		_failed += 1
