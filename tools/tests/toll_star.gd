extends "res://tools/tests/toll_kit.gd"
## What a dead star makes of Toll's active abilities (mods/core/star_toll.gd): the five swords, chains and duels, each at
## what is its own. That all of them hurt, are told and grow is dead_star.gd's. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/toll_star.gd


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for check: Callable in [_check_wave, _check_slab, _check_wounds, _check_leap, _check_echo, _check_net, _check_hook, _check_lash,
			_check_return, _check_return_jump, _check_leech, _check_chain_ready, _check_pit, _check_verdict, _check_hands, _check_tourney, _check_vassal, _check_prize]:
		check.call()
		_world.enemies.clear()
		_world.events.clear()
		_world._delayed.clear()
		for p: Player in _world.players.values():
			p.alive = false
	print("[test] toll_star: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _with(root: String, id: String) -> Player:
	var p := _player()
	_world.variations.vary(p, root, id)
	p.stats["crit_chance"] = 0.0
	p.stats["health_regen"] = 0.0
	_check("%s is his now" % id, [p.variation_of(root), p.ability_state.has(id)], [id, true])
	return p


## Seconds in which whoever flies goes on flying.
func _pass(p: Player, seconds: float, pressed: Array = [], stays := true) -> void:
	for i in maxi(roundi(seconds / DT), 1):
		if stays:
			_tick(p, pressed)
		else:
			_step(p, pressed)
		_world_tick()
		for slot in _world.enemies.size:
			if _world.enemies.alive[slot] == 1 and _world.enemies.tossed[slot] != 0:
				_world.enemies._sail(slot, _world.enemies.defs[_world.enemies.etype[slot]], DT)


# --- The sword ---------------------------------------------------------------

func _check_wave() -> void:
	var p := _with("toll_blade", "blade_wave")
	var far := _enemy(p, 12.0)
	var beyond := _enemy(p, 20.0)
	var aside := _enemy(p, 10.0, Vector3(6.0, 0.0, 0.0))
	_run(p, 3.2, ["blade_wave"])
	_check_near("the third blow at the air sends a wave that far", _lost(far) / _armor(far), 42.0, 0.5)
	_check("... no farther, and not aside", [_lost(beyond), _lost(aside)], [0.0, 0.0])


func _check_slab() -> void:
	var p := _with("toll_blade", "blade_slab")
	var one := _enemy(p, 3.0)
	var other := _enemy(p, 4.5, Vector3(1.0, 0.0, 0.0))
	var out := _enemy(p, 8.0)
	_tick(p, ["blade_slab"])
	_run(p, 0.6)
	_check("the slab is slow to come down", _lost(one), 0.0)
	_run(p, 0.3)
	_check_near("... and hits whoever is under it", _lost(one) / _armor(one), 75.0, 0.5)
	_check("... all of them, and no others", [_lost(other) > 0.0, _lost(out)], [true, 0.0])
	_check("... who are stunned", Effects.stacks(_world, {"kind": "enemy", "id": one}, "stun"), 1)
	var hits := 0
	var had := _world.enemies.hp[one]
	for i in roundi(5.7 / DT):
		_tick(p, ["blade_slab"])
		if _world.enemies.hp[one] < had:
			hits += 1
			had = _world.enemies.hp[one]
	_check("one every 1.9 s, never another blow", [hits, int(p.motor.combo)], [3, Toll.Blow.CUT])


func _check_wounds() -> void:
	var p := _with("toll_blade", "blade_wounds")
	var e := _enemy(p, 3.0)
	_tick(p, ["blade_wounds"])
	_run(p, 0.6)
	var foe := {"kind": "enemy", "id": e}
	_check("a blow leaves two wounds", Effects.stacks(_world, foe, "bleed"), 2)
	_check_near("... for thirty damage", _lost(e) / _armor(e), 30.0, 0.5)
	_run(p, 3.4, ["blade_wounds"])
	_check("five at most", Effects.stacks(_world, foe, "bleed"), 5)


func _check_leap() -> void:
	var p := _with("toll_blade", "blade_leap")
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	var e := _enemy(p, 9.0)
	var from := p.position
	_step(p, ["blade_leap"])
	_steps(p, 0.8)
	_check("the blow takes him along (%.1f m)" % p.position.distance_to(from), p.position.distance_to(from) > 5.0, true)
	_check("... and lands", _lost(e) > 0.0, true)
	from = p.position
	_steps(p, 0.5)
	_step(p, ["blade_leap"])
	_steps(p, 0.8)
	_check("whom he reaches he does not leap at (%.1f m)" % p.position.distance_to(from), p.position.distance_to(from) < 0.5, true)
	_world.enemies.clear()
	_enemy(p, 20.0)
	from = p.position
	_step(p, ["blade_leap"])
	_steps(p, 0.8)
	_check("nor at who is too far", p.position.distance_to(from) < 0.5, true)
	ground.free()


func _check_echo() -> void:
	var p := _with("toll_blade", "blade_echo")
	var e := _enemy(p, 3.0)
	_tick(p, ["blade_echo"])
	_run(p, 0.6)
	var first := _lost(e)
	p.position += Vector3(30.0, 0.0, 0.0)
	_run(p, 0.8)
	_check_near("his ghost strikes once more where he stood", (_lost(e) - first) / _armor(e), 40.0 * 0.30, 0.3)


# --- The chain ---------------------------------------------------------------

func _check_net() -> void:
	var p := _with("toll_chain", "chain_net")
	var one := _enemy(p, 15.0)
	var other := _enemy(p, 16.0, Vector3(1.5, 0.0, 0.0))
	var out := _enemy(p, 15.0, Vector3(9.0, 0.0, 0.0))
	_aim(p, one)
	_tick(p, ["chain_net"])
	_pass(p, 1.2)
	var far := [one, other, out].map(func(i: int) -> bool: return _world.enemies.pos[i].distance_to(p.position) < 5.0)
	_check("it brings those who stand together", far, [true, true, false])
	_check("... and hurts them", [_lost(one) > 0.0, _lost(other) > 0.0, _lost(out)], [true, true, 0.0])
	_check("... and holds him nowhere", float(p.motor.toll_hold), 0.0)


func _check_hook() -> void:
	var p := _with("toll_chain", "chain_hook")
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	_check("two in a row", int(p.ability_state.chain_hook[2]), 2)
	p.pitch = -0.12
	var from := p.position
	var e := _enemy(p, 13.0)
	_world.enemies.pos[e].x += 2.0
	_step(p, ["chain_hook"])
	_steps(p, 1.2)
	_check("the ground holds it (%.1f m)" % p.position.distance_to(from), p.position.distance_to(from) > 8.0, true)
	_check("... and shakes where he lands", _lost(e) > 0.0, true)
	p.pitch = 0.8
	from = p.position
	_step(p, ["chain_hook"])
	_steps(p, 0.8)
	_check("the sky does not", p.position.distance_to(from) < 1.0, true)
	ground.free()


func _check_lash() -> void:
	var p := _with("toll_chain", "chain_lash")
	var e := _enemy(p, 10.0)
	var beside := _enemy(p, 1.0, Vector3(8.0, 0.0, 0.0))
	var behind := _enemy(p, -6.0)
	var from := p.position
	_tick(p, ["chain_lash"])
	_run(p, 0.5)
	_check_near("the lash meets who is far", _lost(e) / _armor(e), 38.0, 0.5)
	_check("... and beside him, not behind", [_lost(beside) > 0.0, _lost(behind)], [true, 0.0])
	_check("... and takes him nowhere", [p.position, float(p.motor.toll_pull)], [from, 0.0])


func _check_return() -> void:
	var p := _with("toll_chain", "chain_return")
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	var e := _enemy(p, 18.0)
	var between := _enemy(p, 9.0)
	_world.enemies.pos[between].x += 0.9
	_aim(p, e)
	var from := p.position
	_step(p, ["chain_return"])
	_pass(p, 1.2, [], false)
	_check("he is there", p.position.distance_to(_world.enemies.pos[e]) < 4.0, true)
	var before := _lost(between)
	_pass(p, 2.6, [], false)
	_check("... and back again (%.1f m off)" % p.position.distance_to(from), p.position.distance_to(from) < 1.5, true)
	_check_near("... through whoever stood in the way", (_lost(between) - before) / _armor(between), 30.0, 0.5)
	ground.free()


func _check_return_jump() -> void:
	var p := _with("toll_chain", "chain_return")
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	var e := _enemy(p, 18.0)
	_aim(p, e)
	var from := p.position
	_step(p, ["chain_return"])
	_pass(p, 1.2, [], false)
	_step(p, [], NetConst.BTN_JUMP)
	_pass(p, 1.5, [], false)
	_check("a jump lets go and he stays (%.1f m off)" % p.position.distance_to(from), p.position.distance_to(from) > 10.0, true)
	ground.free()


func _check_leech() -> void:
	var p := _with("toll_chain", "chain_leech")
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	var e := _enemy(p, 12.0)
	_aim(p, e)
	p.hp = 50.0
	_step(p, ["chain_leech"])
	_pass(p, 3.5, [], false)
	var drunk := (_lost(e) / _armor(e) - 10.0) / 4.0
	_check("it drinks while it holds: eight times (%.2f)" % drunk, drunk > 6.5 and drunk < 9.5, true)
	_check_near("... and he gets it", p.hp - 50.0, drunk, 0.6)
	ground.free()


## What the chain gives back after a kill it gives back in every working that holds him.
func _check_chain_ready() -> void:
	var p := _with("toll_chain", "chain_leech")
	var ground := _floor(p, p.position.y)
	_steps(p, 0.3)
	var e := _enemy(p, 12.0)
	_aim(p, e)
	_step(p, ["chain_leech"])
	_pass(p, 0.9, [], false)
	_check("the chain is spent", int(p.ability_state.chain_leech[0]), 0)
	_world.enemies.hp[e] = 1.0
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": e}, 50.0, "physical", 1.0, {})
	_check("... and ready again after the kill", int(p.ability_state.chain_leech[0]), 1)
	ground.free()


# --- The duel ----------------------------------------------------------------

func _strong(p: Player, dist: float) -> int:
	var e := _enemy(p, dist)
	_world.enemies.max_hp[e] *= 5.0
	return e


func _kill(p: Player, e: int) -> void:
	_world.enemies.hp[e] = 1.0
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": e}, 50.0, "physical", 1.0, {})


func _check_pit() -> void:
	var p := _with("toll_duel", "duel_pit")
	_strong(p, 4.0)
	var far := [_enemy(p, 11.0), _enemy(p, 3.0, Vector3(9.0, 0.0, 0.0))]
	_tick(p, ["duel_pit"])
	_pass(p, 1.5)
	var middle := _middle_of_duel(p)
	var off := func(i: int) -> float: return Vector2(_world.enemies.pos[i].x - middle.x, _world.enemies.pos[i].z - middle.z).length()
	_check("they are dragged in (%s)" % [far.map(off)], far.all(func(i: int) -> bool: return off.call(i) < 7.0), true)
	_check("... and hurt", far.all(func(i: int) -> bool: return _lost(i) > 50.0), true)
	_world.enemies.pos[far[0]] = middle + Vector3(9.0, 0.0, 0.0)
	_pass(p, 0.2)
	_check("... and do not get out", off.call(far[0]) < 7.0, true)
	_pass(p, 5.0)
	_world.enemies.pos[far[0]] = middle + Vector3(9.0, 0.0, 0.0)
	_pass(p, 0.2)
	_check("after it they do", off.call(far[0]) > 8.5, true)


func _check_verdict() -> void:
	var p := _with("toll_duel", "duel_verdict")
	var e := _strong(p, 3.0)
	var other := _enemy(p, 12.0)
	_tick(p, ["duel_verdict"])
	_pass(p, 0.5)
	for i: int in [e, other]:
		Combat.deal(_world, _ref(p), {"kind": "enemy", "id": i}, 100.0, "pure", 1.0, {})
	_check("the bound one takes half as much again", [_lost(e), _lost(other)], [150.0, 100.0])
	_pass(p, 6.0)
	_check_near("the bell judges him", (_lost(e) - 150.0) / _armor(e), 250.0, 1.0)
	_check("... which is no win", p.items.has("toll_won"), false)
	var before := _lost(e)
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": e}, 100.0, "pure", 1.0, {})
	_check_near("... and it is over", _lost(e) - before, 100.0, 0.1)


func _check_hands() -> void:
	var p := _with("toll_duel", "duel_hands")
	var e := _strong(p, 3.0)
	var other := _enemy(p, 3.0, Vector3(2.0, 0.0, 0.0))
	var out := _enemy(p, 14.0)
	_tick(p, ["duel_hands"])
	_pass(p, 2.1)
	_check("nobody is thrown out", _world.enemies.pos[other].distance_to(p.position) < 5.0, true)
	var times := _lost(other) / _armor(other) / 14.0
	_check("hands strike twice a second (%.2f)" % times, times > 2.9 and times < 5.1, true)
	_check("... all who are there and no others", [_lost(e) > 0.0, _lost(out)], [true, 0.0])
	_check("... and hold them back", Effects.stacks(_world, {"kind": "enemy", "id": other}, "slow") >= 2, true)


func _check_tourney() -> void:
	var p := _with("toll_duel", "duel_tourney")
	var e := _strong(p, 3.0)
	_tick(p, ["duel_tourney"])
	_pass(p, 0.5)
	_check("the duel is spent", int(p.ability_state.duel_tourney[0]), 0)
	_kill(p, e)
	_check("a win brings the next at once, and its prize", [int(p.ability_state.duel_tourney[0]), int(p.items.get("toll_won", 0))], [1, 1])


func _check_vassal() -> void:
	var p := _with("toll_duel", "duel_vassal")
	var e := _strong(p, 3.0)
	_tick(p, ["duel_vassal"])
	_pass(p, 0.5)
	_kill(p, e)
	_pass(p, 0.8)
	var allies := func() -> int: return range(_world.enemies.size).filter(func(i: int) -> bool:
		return _world.enemies.alive[i] == 1 and _world.enemies.sides.is_ally(i)).size()
	_check("the beaten one serves", allies.call(), 1)
	_pass(p, 20.5)
	_check("... for twenty seconds", allies.call(), 0)


## The prize of a duel is in every sword, and its numbers are on the icon of every duel.
func _check_prize() -> void:
	var p := _with("toll_blade", "blade_echo")
	_world.variations.vary(p, "toll_duel", "duel_vassal")
	p.items["toll_won"] = 10
	var e := _enemy(p, 3.0)
	_tick(p, ["blade_echo"])
	_run(p, 0.6)
	_check_near("ten wins are two damage in another sword too", _lost(e) / _armor(e), 42.0, 0.3)
	_check("... and stand on the icon", (Content.abilities.duel_vassal as AbilityDef).tallied(p).size(), 2)
