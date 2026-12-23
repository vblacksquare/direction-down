extends Node
## Elite enemies on a real server-side World with the base game: what the director buys at which difficulty
## and for how much, what each modifier does, rewards, slot reuse, replication (also to a client that joins
## late) and the end screen's killer. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/elites.gd

const DT := 1.0 / 30.0

var _world: World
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
	_check_rewards()
	_check_reuse_and_replication()
	_check_killer()
	print("[test] elites: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_content() -> void:
	for id: String in ["fiery", "shielded", "fast"]:
		var def: EliteDef = Content.elites[id]
		_check("%s is registered with a name" % id, Describe.label(def.name_key, "") != "", true)
		for item_id: String in def.items:
			var item: ItemDef = Content.items.get(item_id)
			_check("... %s exists, never from chests or the plain roll" % item_id,
				item != null and not item.chest_allowed and not item.enemy_allowed, true)
		var red := Vector3(def.color.r - Palette.DANGER.r, def.color.g - Palette.DANGER.g,
			def.color.b - Palette.DANGER.b)
		_check("... its colour is not the danger red", red.length() > 0.3, true)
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
	for difficulty: float in [1.0, 1.4, 1.8, 6.0]:
		_world.difficulty = difficulty
		var counts := {"": 0}
		for i in 4000:
			var mod := d._pick_elite()
			var id := mod.id if mod else ""
			counts[id] = int(counts.get(id, 0)) + 1
		by_difficulty[difficulty] = counts
	_check("no elites at difficulty 1", by_difficulty[1.0].keys(), [""])
	_check("at 1.4 only the fast ones", _sorted(by_difficulty[1.4].keys()), ["", "fast"])
	_check("at 1.8 not yet the shielded", _sorted(by_difficulty[1.8].keys()), ["", "fast", "fiery"])
	_check("later all of them", _sorted(by_difficulty[6.0].keys()), ["", "fast", "fiery", "shielded"])
	_check("... about three in ten", 4000 - by_difficulty[6.0][""], 1200.0, 100.0)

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


func _check_rewards() -> void:
	var p := _player(1, Vector3(5.0, 0.0, 5.0))
	_world.difficulty = 2.0
	var i := _world.enemies.spawn("golem", Vector3.ZERO, {}, 1.0, "shielded")
	var killed: Array = []
	var on_kill := func(ctx: Dictionary) -> void: killed.append(ctx.elite)
	Hooks.on("enemy.killed", on_kill)
	var before := p.gold
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": i}, 100000.0, "pure", 0.0)
	Hooks.off("enemy.killed", on_kill)
	_check("an elite pays its multiple of gold", p.gold - before,
		(Content.enemies["golem"] as EnemyDef).gold * 2.0 * (Content.elites["shielded"] as EliteDef).gold_mult, 0.001)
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
