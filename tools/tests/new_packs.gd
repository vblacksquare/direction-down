extends Node
## The arsenal, requiem, bastion and relics packs on a real World: what each card does, what it does not, and that a
## horde with every card in play still fits into a server's tick. Their texts and numbers: effect_packs. Exits with
## code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/new_packs.gd

const DT := NetConst.PHYS_DT
## A proc that makes every chance certain.
const SURE := 40.0
## Bags so full take hours; enemies have grown to about this health by then.
const CROWD_HEALTH := 20.0
## Basic attacks that are abilities with no weapon: to cards they are no more a spell than a thrown spear is.
const BASIC_ATTACKS: Array[String] = ["pistol_shot", "knife_combo", "twin_guns"]

var _world: World
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # nobody listening, but events are kept
	_checks()
	print("[test] %s: %s" % [get_script().resource_path.get_file().get_basename(), "ok" if _failed == 0 else "%d failed" % _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## pack_cards.gd has others on the same world.
func _checks() -> void:
	_check_arsenal()
	_check_requiem()
	_check_bastion()
	_check_relics()
	_check_looks()
	_world.ready_peers.clear()
	_check_crowd()


func _check_arsenal() -> void:
	var p := _player(1, {"shoulder_launcher": 1})
	var target := _enemy(Vector3(0.0, 0.0, 12.0))
	var near := _enemy(Vector3(1.8, 0.0, 12.0))
	var far := _enemy(Vector3(25.0, 0.0, 12.0))
	var before := _hp(near)
	var far_before := _hp(far)
	_world.events.clear()
	var dealt := _hit(p, target, 20.0, 10.0)
	_check("shoulder_launcher: a rocket is one event", _sent("seeker_rocket"), 1)
	_check("... and hurts nobody before it lands", _hp(near), before)
	_wait(1.5)
	_check("... then 120% of the hit to those round its target", (before - _hp(near)) / dealt, 1.2, 0.05)
	_check("... and to nobody far away", _hp(far), far_before)
	_hit(p, target, 20.0, 0.0)
	_check("damage that is no attack sends none", _world.item_triggers._seeking, 0)
	var gone := _enemy(Vector3(-20.0, 0.0, 12.0), 1.0)
	_hit(p, gone, 1.0, 10.0)
	_kill(_player(2, {}, Vector3(-60.0, 0.0, 0.0)), gone)
	before = _hp(target)
	_wait(1.5)
	_check("a rocket whose target is gone lands where it was", [_world.item_triggers._seeking, _hp(target)], [0, before])

	_give(p, {"sticky_charge": 2})
	before = _hp(near)
	dealt = _hit(p, target, 20.0, 10.0)
	_wait(0.8)
	_check("sticky_charge waits", _hp(near), before)
	_wait(0.4)
	_check("... and goes off: 50% a copy", (before - _hp(near)) / dealt, 1.0, 0.05)

	_give(p, {"opening_shot": 1})
	_world.enemies.hp[target.id] = _world.enemies.max_hp[target.id]
	var fresh := _hit(p, target, 100.0, 0.0)
	_world.enemies.hp[target.id] = _world.enemies.max_hp[target.id] * 0.8
	_check("opening_shot: +30% on the unhurt", fresh / _hit(p, target, 100.0, 0.0), 1.3, 0.001)

	_give(p, {"behemoth_barrel": 1})
	before = _hp(near)
	dealt = _hit(p, target, 100.0, 1.0)
	_check("behemoth_barrel: every hit bursts for 30%", (before - _hp(near)) / dealt, 0.3, 0.02)
	before = _hp(near)
	dealt = 0.0
	for i in 1200:
		dealt += _hit(p, target, 10.0, 0.25)
	_check("... a beam as much in all, in fewer bursts", (before - _hp(near)) / dealt, 0.3, 0.05)

	_give(p, {"shrapnel_jacket": 1, "targeting_module": 30})
	before = _hp(near)
	dealt = _hit(p, target, 50.0, 1.0)
	_check("shrapnel_jacket: a crit always scatters shards", (before - _hp(near)) / dealt, 1.0, 0.03)

	_give(p, {"swarm_command": 1})
	_world.events.clear()
	for i in 5:
		_hit(p, target, 5.0, 1.0)
		_wait(0.1)
	_wait(1.0)
	_check("swarm_command: five rockets, not again at once", _sent("seeker_rocket"), 5)
	_wait(2.5)

	_give(p, {"salvo_rack": 1})
	_world.events.clear()
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": "ghost_grasp", "stacks": 1})
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": "spear_throw", "stacks": 1})
	_wait(1.5)
	_check("salvo_rack: two for a spell, none for a throw", _sent("seeker_rocket"), 2)
	_world.events.clear()
	for attack: String in BASIC_ATTACKS:
		Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": attack, "stacks": 1})
	_wait(1.5)
	_check("... none for a basic attack", _sent("seeker_rocket"), 0)

	_give(p, {"tripwire": 1})
	var close := _enemy(Vector3(1.5, 0.0, 0.0))
	before = _hp(close)
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(p), "ability": "dash", "stacks": 1})
	_wait(1.0)
	_check("tripwire: a dash leaves a mine", before - _hp(close) > 20.0, true)

	_give(p, {"chest_salute": 1})
	_world.events.clear()
	_open_chest(p)
	_wait(2.0)
	_check("chest_salute: six rockets for a chest", _sent("seeker_rocket"), 6)
	_clear()


func _check_requiem() -> void:
	var p := _player(1, {"three_knives": 1})
	var near := _enemy(Vector3(3.0, 0.0, 8.0))
	var before := _hp(near)
	_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_wait(2.0)
	_check("three_knives: all three find the one who is there", before - _hp(near), 45.0, 0.5)

	_give(p, {"black_ribbon": 2})
	for i in 3:
		_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
		_tick()
	_check("black_ribbon: +3% a copy for a kill", float(p.stats.damage_pct), 18.0)
	for i in 9:
		_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
		_tick()
	_check("... not past its cap", float(p.stats.damage_pct), 24.0)

	_give(p, {"grave_chill": 1})
	_cure(near)
	_kill(p, _enemy(Vector3(2.0, 0.0, 8.0), 1.0))
	_tick()
	_check("grave_chill slows those about", _stacks(near, "slow"), 1)

	_give(p, {"mourners_lyre": 1})
	_clear()
	var row: Array[Dictionary] = []
	for i in 6:
		row.append(_enemy(Vector3(-15.0 + i * 6.0, 0.0, 10.0)))
	var had := row.map(_hp)
	var dealt := _hit(p, row[0], 100.0, 4.0)
	_wait(1.0)
	var got: Array = range(6).map(func(i: int) -> int: return roundi((had[i] - _hp(row[i])) / dealt * 100.0))
	_check("mourners_lyre: from one to the next, each time louder, four in all", got, [100, 180, 225, 270, 315, 0])
	_hit(p, row[0], 100.0, 4.0)
	_wait(0.5)
	_check("... the last is stunned, not the one before", [_stacks(row[4], "stun"), _stacks(row[3], "stun")], [1, 0])

	_give(p, {"sorrow_seal": 1})
	var plain := _hit(p, row[5], 100.0, 0.0)
	for id: String in ["burn", "slow", "poison"]:
		Effects.apply(_world, _ref(p), row[5], id)
	_check("sorrow_seal: +60% with three ailments", _hit(p, row[5], 100.0, 0.0) / plain, 1.6, 0.001)

	_give(p, {"second_toll": 1})
	var lone := _enemy(Vector3(60.0, 0.0, 60.0))
	before = _hp(lone)
	dealt = _hit(p, lone, 100.0, 5.0)
	_wait(1.0)
	_check("second_toll: 80% of the hit once more", (before - _hp(lone)) / dealt, 1.8, 0.02)

	_give(p, {"wake_candle": 5})
	_clear()
	near = _enemy(Vector3(3.0, 0.0, 8.0))
	before = _hp(near)
	for i in 40:
		_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
		_wait(0.1)
	_wait(2.0)
	_check("wake_candle: some souls go for the living", before - _hp(near) >= 150.0, true)

	_clear()
	_give(p, {"death_mask": 15})
	_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_tick()
	var ghosts := _ghosts()
	_check("death_mask: the dead gets up on the owner's side", ghosts.size(), 1)
	if not ghosts.is_empty():
		var ghost := {"kind": "enemy", "id": ghosts[0]}
		_check("... as what it was, strong", [_world.enemies.defs[_world.enemies.etype[ghosts[0]]].id,
			float(_world.ref_stats(ghost).get("damage_pct", 0.0))], ["golem", 300.0])
		before = _hp(ghost)
		_hit(p, ghost, 100.0, 1.0)
		_check("... his owner does not hurt it", _hp(ghost), before)
	for i in 8:
		_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
		_tick()
	_check("... no more than six at once", _ghosts().size(), 6)
	_wait(42.5)
	_check("... and they fall when their time is over", _ghosts().size(), 0)
	_clear()


func _check_bastion() -> void:
	var p := _player(1, {"safe_shell": 2})
	var foe := _enemy(Vector3(2.0, 0.0, 0.0))
	var hurts: Array = []
	for i in 3:
		hurts.append(_struck(p, foe, 20.0) > 0.0)
	_check("safe_shell: one blow comes to nothing, however many the copies", hurts, [false, true, true])
	_wait(30.1)
	_check("... and it is whole again later", _struck(p, foe, 20.0), 0.0)
	_check("... it does not stop poison", _dot(p, foe) > 0.0, true)

	_give(p, {"last_bastion": 1})
	_check("last_bastion: no more than 15% of a full life", _struck(p, foe, 5000.0), p.stats.max_health * 0.15, 0.01)
	_revive(p)
	var small := _struck(p, foe, 10.0)
	_give(p, {})
	_check("... a small blow as ever", small, _struck(p, foe, 10.0), 0.01)

	_give(p, {"thorn_plate": 1})
	var before := _hp(foe)
	_struck(p, foe, 10.0)
	_check("thorn_plate strikes back", before - _hp(foe) > 5.0, true)
	before = _hp(foe)
	_struck(p, foe, 10.0)
	_check("... not twice at once", _hp(foe), before)

	_give(p, {"second_breath": 1})
	_struck(p, foe, 30.0)
	p.hp = 40.0
	_wait(2.1)
	_check("second_breath: 20 health two seconds after", p.hp, 60.0, 0.01)

	_give(p, {"grudge_ledger": 1})
	_struck(p, foe, 10.0)
	var taken: float = p.stats.max_health - p.hp
	before = _hp(foe)
	var dealt := _hit(p, foe, 1.0, 1.0)
	_check("grudge_ledger: the next blow pays fourteen times what was taken",
		before - _hp(foe) - dealt, taken * 14.0 * _through(foe), 0.5)
	before = _hp(foe)
	dealt = _hit(p, foe, 1.0, 1.0)
	_check("... once", before - _hp(foe) - dealt, 0.0, 0.05)

	_give(p, {"cold_welcome": 1})
	_cure(foe)
	_struck(p, foe, 10.0)
	_check("cold_welcome slows those about", _stacks(foe, "slow"), 1)

	_give(p, {"quiet_wall": 2})
	_wait(1.5)
	_check("quiet_wall: a barrier while nobody strikes", Barriers.amount(_world, _ref(p), "any"), 30.0)
	_struck(p, foe, 40.0)
	_wait(3.0)
	_check("... not soon after a wound", Barriers.amount(_world, _ref(p), "any"), 0.0)

	_give(p, {"deep_roots": 1})
	p.hp = 40.0
	p.velocity = Vector3.ZERO
	_wait(4.0)
	_check("deep_roots heals who stands", p.hp > 44.0, true)
	p.hp = 40.0
	p.velocity = Vector3(4.0, 0.0, 0.0)
	_wait(3.0)
	_check("... not who walks", p.hp, 40.0)
	p.velocity = Vector3.ZERO

	_give(p, {"storm_ring": 1})
	before = _hp(foe)
	_wait(2.0)
	var zaps := roundi((before - _hp(foe)) / (17.0 * _resisted(foe)))
	_check("storm_ring: lightning once a second", zaps >= 2 and zaps <= 3, true)
	_clear()


func _check_relics() -> void:
	var p := _player(1, {"rusted_key": 2})
	Hooks.emit("level.changed", {"world": _world, "stage": 1, "seed": 1, "planet": "", "data": {}})
	var caches: Array = _world.objects.list.values().filter(func(o: Dictionary) -> bool: return o.kind == "key_cache")
	_check("rusted_key: a chest of its own for each", caches.size(), 2)
	var other := _player(2, {}, Vector3(5.0, 0.0, 0.0))
	_world.objects.use(other, caches[0])
	_check("... closed to those without", caches[0].used, false)
	_world.objects.use(p, caches[0])
	_check("... open to who has one", caches[0].used, true)
	for o: Dictionary in caches:
		_world.objects.remove(o.id)
	_give(p, {})
	Hooks.emit("level.changed", {"world": _world, "stage": 2, "seed": 1, "planet": "", "data": {}})
	_check("... none without a key", _world.objects.list.values().any(func(o: Dictionary) -> bool: return o.kind == "key_cache"),
		false)

	var foe := _enemy(Vector3(3.0, 0.0, 0.0))
	_give(p, {"glass_charm": 2})
	_check("glass_charm: +20% a copy", _hit(p, foe, 100.0, 0.0), 140.0, 0.01)
	_struck(p, foe, 10.0)
	_check("... a scratch leaves it whole", p.items.get("glass_charm", 0), 2)
	p.hp = 20.0
	_struck(p, foe, 1.0)
	_check("... a deep wound breaks it for good", p.items.has("glass_charm"), false)

	_give(p, {"rust_mite": 1})
	_cure(foe)
	for i in 2:
		_hit(p, foe, 1.0, 1.0)
	_check("rust_mite: twenty of armor with every hit", _world.ref_effect_armor(foe), -40.0)
	for i in 60:
		_hit(p, foe, 1.0, 1.0)
	_wait(5.0)
	_check("... sixty at most, and they stay", _world.ref_effect_armor(foe), -60.0)

	for ring: Array in [["ember_ring", 39.0], ["rime_ring", 42.0]]:
		_give(p, {ring[0]: 1})
		_clear()
		foe = _enemy(Vector3(3.0, 0.0, 0.0))
		var near := _enemy(Vector3(5.0, 0.0, 0.0))
		var before := _hp(near)
		_hit(p, foe, 30.0, 1.0)
		_wait(1.2)
		_hit(p, foe, 30.0, 1.0)
		_wait(0.2)
		_check("%s: two small hits far apart do nothing" % ring[0], _hp(near), before)
		_wait(1.2)
		_hit(p, foe, 30.0, 1.0)
		_hit(p, foe, 31.0, 1.0)
		_wait(1.5)
		_check("... as much within a second does", (before - _hp(near)) / _resisted(near), ring[1], 1.0)
		_hit(p, foe, 500.0, 1.0)
		_wait(1.5)
		_check("... then the ring rests", (before - _hp(near)) / _resisted(near), ring[1], 1.0)

	_give(p, {"false_bottom": 13})
	var lying: int = _world.pickups.list.size()
	_open_chest(p)
	_check("false_bottom: one more out of the same chest", _world.pickups.list.size() - lying >= 2, true)

	_give(p, {"ash_pouch": 34})
	for id: String in p.ability_state:
		if (Content.abilities[id] as AbilityDef).weapon == null:
			p.ability_state[id][0] = 0
			p.ability_state[id][1] = 9.0
	_kill(p, _enemy(Vector3(0.0, 0.0, 8.0), 1.0))
	_tick()
	_check("ash_pouch: every ability is back", p.ability_state.keys().filter(func(id: String) -> bool:
		return (Content.abilities[id] as AbilityDef).weapon == null and p.ability_state[id][0] < p.ability_state[id][2]), [])

	_clear()
	_give(p, {"hungry_moons": 1, "power_cell": 1})
	foe = _enemy(Vector3(8.0, 0.0, 0.0))
	var start := _hp(foe)
	_wait(4.9)
	_check("hungry_moons: two fall every six seconds", (start - _hp(foe)) / _resisted(foe) / 1.1, 100.0, 2.0)
	_wait(236.0)
	_check("... and after four minutes they have eaten a card", p.items, {"hungry_moons": 2})
	_clear()


## Every look can be drawn, headless too, and leaves nothing behind.
func _check_looks() -> void:
	var stage := Node3D.new()
	add_child(stage)
	for id: String in ["seeker_rocket", "seeker_charge", "seeker_soul", "seeker_knife", "seeker_moon", "blast", "shards",
			"lyre_note", "fire_whirl"]:
		_check("%s is drawn" % id, Fx.show(id, stage, {"position": Vector3.ZERO, "to": Vector3(5.0, 0.0, 0.0), "enemy": -1,
			"seconds": 0.3, "targets": [Vector3.ONE], "radius": 2.0, "color": Color.WHITE}) != null, true)
	for child in stage.get_children():
		if child.has_method("setup"):
			for i in 30:
				if not child.is_queued_for_deletion():
					child._process(1.0 / 60.0)
			_check("... and is gone when it has landed", child.is_queued_for_deletion(), true)
	stage.queue_free()


func _check_crowd() -> void:
	var plain := _crowd(["base"])
	var full := _crowd(["base", "harvest", "brink", "arsenal", "requiem", "bastion", "relics", "vows"])
	for row: Array in [["stat cards only", plain], ["every card", full]]:
		print("  300 enemies, 4 players, %s: %.1f ms a tick on average, %.1f at worst, %d kills" % [
			row[0], row[1].average, row[1].worst, row[1].kills])
	# The usual tick, and on a busy machine beside what the same crowd costs with stat cards only.
	_check("the server keeps its tick with every card",
		full.median < 1000.0 / Engine.physics_ticks_per_second or full.median < plain.median * 4.0, true)


func _crowd(packs: Array) -> Dictionary:
	# Every card is in play, and each player has half of them: four share out what they find.
	var bags: Array[Dictionary] = [{}, {}]
	var n := 0
	for def: ItemDef in Content.items.values():
		if def.pack in packs:
			bags[n % 2][def.id] = 2
			n += 1
	var players: Array[Player] = []
	for k in 4:
		players.append(_player(k + 1, bags[k % 2], Vector3(k * 2.0, 0.0, 0.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spent := 0
	var worst := 0
	var took_all := PackedInt64Array()
	var ticks := 600
	var kills: int = _world.counters.kills
	for t in ticks:
		while _world.enemies.alive_count < 300:
			_enemy(Vector3(rng.randf_range(-20.0, 20.0), 0.0, rng.randf_range(4.0, 40.0)), CROWD_HEALTH)
		for p in players:
			p.alive = true
			p.hp = p.stats.max_health
		var start := Time.get_ticks_usec()
		# Eight hits a tick: 480 a second, more than four players can land.
		for h in 8:
			var near := _world.enemies.nearest(Vector3(rng.randf_range(-10.0, 10.0), 0.0, 15.0), 30.0, 1)
			if not near.is_empty():
				Combat.deal(_world, _ref(players[h % 4]), {"kind": "enemy", "id": near[0]}, 30.0, "physical", 1.0)
		_world._server_tick(DT)
		var took := Time.get_ticks_usec() - start
		_world.events.clear()
		spent += took
		took_all.append(took)
		worst = maxi(worst, took)
	_clear()
	took_all.sort()
	return {"average": spent / 1000.0 / ticks, "median": took_all[ticks / 2] / 1000.0, "worst": worst / 1000.0, "kills": _world.counters.kills - kills}


# --- Helpers -----------------------------------------------------------------

func _player(peer: int, items: Dictionary, at: Vector3 = Vector3.ZERO) -> Player:
	var p: Player = _world.players.get(peer)
	if p == null:
		p = _world._create_player(peer, "T%d" % peer, false, at)
	_give(p, items)
	p.motor["grounded"] = true
	p.hp = p.stats.max_health
	return p


## Just these items, and nothing left over from the last check.
func _give(p: Player, items: Dictionary) -> void:
	p.items = items.duplicate()
	p.recompute_stats()
	p.hp = p.stats.max_health
	p.effects.clear()
	p.clear_barriers()
	_world.item_triggers.clear()


func _revive(p: Player) -> void:
	p.alive = true
	p.hp = p.stats.max_health


## A golem that stays where it is put; hp_mult 1000 lives through anything.
func _enemy(at: Vector3, hp_mult: float = 1000.0, items: Dictionary = {}) -> Dictionary:
	at.y = _world.level.height_at(at.x, at.z)
	var id := _world.enemies.spawn("golem", at, items.duplicate(), hp_mult)
	return {"kind": "enemy", "id": id}


func _clear() -> void:
	_world.enemies.clear()
	_world.item_triggers.clear()
	_world._delayed.clear()
	_world.events.clear()
	for p: Player in _world.players.values():
		_revive(p)


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _hit(p: Player, target: Dictionary, amount: float, proc: float) -> float:
	# No crit unless a check gave the player a chance of one.
	var res := Combat.deal(_world, _ref(p), target, amount, "pure", proc)
	return float(res.get("amount", 0.0))


func _kill(p: Player, target: Dictionary) -> void:
	_world.enemies.hp[target.id] = 1.0
	Combat.deal(_world, _ref(p), target, 100.0, "pure", 0.0)


func _tick(n: int = 1) -> void:
	for i in n:
		_world.run_time += DT
		Hooks.emit("run.tick", {"world": _world, "delta": DT, "time": _world.run_time})


func _hp(body: Dictionary) -> float:
	return _world.enemies.hp[body.id]


func _stacks(body: Dictionary, effect: String) -> int:
	return Effects.stacks(_world, body, effect)


func _power(body: Dictionary, effect: String) -> float:
	return _world.enemies.fx_power[body.id * Effects.defs().size() + Effects.index_of(effect)]


func _time(body: Dictionary, effect: String) -> float:
	return _world.enemies.fx_time[body.id * Effects.defs().size() + Effects.index_of(effect)]


func _cure(body: Dictionary) -> void:
	_world.enemies._clear_effects(body.id)


func _move_bonus(p: Player) -> float:
	var total := 0.0
	for e: int in p.effects:
		total += Effects.defs()[e].move_speed_pct * int(p.effects[e][1])
	return total


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance > 0.0 else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1


## Runs the clock with what waits (World.after) for so long.
func _wait(seconds: float) -> void:
	for i in ceili(seconds / DT):
		_tick()
		_world._run_delayed(DT)


func _sent(vfx: String) -> int:
	return _world.events.filter(func(e: Array) -> bool: return e[0] == "vfx" and e[1] == vfx).size()


## An enemy's blow; the health it took.
func _struck(p: Player, foe: Dictionary, amount: float) -> float:
	var before := p.hp
	Combat.deal(_world, foe, _ref(p), amount, "pure", 1.0)
	return before - p.hp


func _dot(p: Player, foe: Dictionary) -> float:
	var before := p.hp
	Combat.deal(_world, foe, _ref(p), 5.0, "pure", 0.0, {"dot": true})
	return before - p.hp


## What armor leaves of a physical blow, and resistance of a magical one.
func _through(foe: Dictionary) -> float:
	return 1.0 - StatBlock.armor_reduction(float(_world.ref_stats(foe).get("armor", 0.0)) + _world.ref_effect_armor(foe))


func _resisted(foe: Dictionary) -> float:
	return 1.0 - float(_world.ref_stats(foe).get("magic_resist", 0.0)) / 100.0


func _ghosts() -> Array:
	return range(_world.enemies.size).filter(func(i: int) -> bool: return _world.enemies.sides.is_ally(i))


func _open_chest(p: Player) -> void:
	var id := _world.objects.add("chest_small", p.position + Vector3(1.0, 0.0, 1.0))
	p.gold = 100000
	_world.objects.use(p, _world.objects.list[id])
