extends "res://tools/tests/new_packs.gd"
## The eight cards more that each pack got at the end of December 2026, on the same world as new_packs: what each does,
## what it does not, and how each is drawn. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/bigger_packs.gd

const CardLooks := preload("res://mods/core/card_looks.gd")

var _p: Player
var _calls := false


func _checks() -> void:
	_p = _player(1, {})
	# In the place of the one that keeps the map empty: a card's own call goes through while _calls is on.
	Hooks._handlers.erase("director.spawn")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = not _calls)
	_step(0.1)  # the run has begun
	_clear()
	_world.director.forced_enemies = ["golem"] as Array[String]
	for part: Callable in [_check_base, _check_harvest, _check_brink, _check_arsenal, _check_requiem, _check_bastion, _check_relics,
			_check_vows, _check_looks]:
		part.call()
		_clear()
		_world._delayed.clear()
		_world.projectiles.count = 0


# --- Base --------------------------------------------------------------------

func _check_base() -> void:
	_check("kinetic_heart: 3.8% damage for each 1% of speed", _stat({"kinetic_heart": 1, "leg_servos": 3}, "damage_pct"),
		3.8 * _stat({"kinetic_heart": 1, "leg_servos": 3}, "move_speed_pct"), 0.01)
	_check("... twice that with two", _stat({"kinetic_heart": 2}, "damage_pct"), 2.0 * 152.0, 0.01)
	_check("... and nothing taken from who is slow", _stat({"kinetic_heart": 1, "vow_weight": 5}, "damage_pct"), 0.0, 0.01)
	var health := _stat({"heavy_blood": 1}, "max_health")
	_check("heavy_blood: 5% for every 10 health over 100", _stat({"heavy_blood": 1}, "damage_pct"), floorf((health - 100.0) / 10.0) * 5.0, 0.01)
	_check("... and it is worth having alone", _stat({"heavy_blood": 1}, "damage_pct") >= 20.0, true)
	_check("mirror_nerves: attack speed +115% makes abilities 2.15 times as quick", _stat({"mirror_nerves": 1, "reflex_booster": 0,
		"overclocked_nerves": 0}, "cooldown_pct"), 100.0 / (1.0 + 1.15 * 1.0) - 100.0, 0.01)
	_check("... never below the floor", _stat({"mirror_nerves": 40, "heat_sink": 9}, "cooldown_pct"), -75.0, 0.01)
	_check("hundred_faces: three percent for each different card", _stat({"hundred_faces": 1, "ember_round": 5, "arc_coil": 1}, "damage_pct"), 20.0 + 9.0, 0.01)
	var all := {}
	for def: ItemDef in Content.items.values():
		if def.pack == "harvest" or def.pack == "arsenal":
			all[def.id] = 1
	_check("... forty at the most", _stat(all.merged({"hundred_faces": 1}), "damage_pct"), 20.0 + 120.0 + 10.0, 0.01)
	_check("heat_sink and clear_head: abilities sooner", _stat({"heat_sink": 1, "clear_head": 1}, "cooldown_pct"), -28.0, 0.01)


# --- Harvest -----------------------------------------------------------------

func _check_harvest() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"crimson_tally": 1})
	var bare := float(_p.stats.max_health)
	_slay(30, Vector3(0.0, 0.0, 8.0))
	_check("crimson_tally: a point for a kill, 25 a copy", float(_p.stats.max_health) - bare, 25.0)
	_give(_p, {"crimson_tally": 2})
	_slay(1, Vector3(0.0, 0.0, 8.0))
	_check("... it goes on with the next copy", float(_p.stats.max_health) - bare, 26.0)
	_give(_p, {})
	_check("... and is nothing without the card", float(_p.stats.max_health), bare)

	_give(_p, {})
	var plain := Combat.deal(_world, _ref(_p), foe, 100.0, "pure", 0.0, {"dot": true}).amount as float
	_give(_p, {"oil_flask": 1})
	_check("oil_flask: what burns, burns a quarter hotter", Combat.deal(_world, _ref(_p), foe, 100.0, "pure", 0.0, {"dot": true}).amount / plain, 1.25, 0.001)
	_check("... a blow stays as it was", _hit(_p, foe, 100.0, 0.0) / plain, 1.0, 0.001)
	_hit(_p, foe, 5.0, SURE)
	_check("... and sets fire", _stacks(foe, "burn") > 0, true)

	_give(_p, {"red_harvest": 1})
	var full := _enemy(Vector3(1.0, 0.0, 5.0), 1.0)
	var before := _hp(foe)
	_kill(_p, full)
	_tick()
	_check("red_harvest: nothing for one who did not bleed", _hp(foe), before)
	full = _enemy(Vector3(1.0, 0.0, 5.0), 1.0)
	_hit(_p, full, 1.0, SURE)
	_check("... a hit makes bleed", _stacks(full, "bleed") > 0, true)
	before = _hp(foe)
	_cure(foe)
	_kill(_p, full)
	_tick()
	_check("... and who bled bursts for 60% of his health", before - _hp(foe), _world.enemies.max_hp[full.id] * 0.6 * _through(foe), 1.0)
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 4.0))
	var far := _enemy(Vector3(0.0, 0.0, 20.0))
	_give(_p, {"leech_vines": 2})
	_p.hp = 50.0
	before = _hp(foe)
	var far_before := _hp(far)
	_wait(1.05)
	_check("leech_vines: drink who is near", before - _hp(foe) >= 11.0 * _resisted(foe), true)
	_check("... and give it to the owner", _p.hp > 52.0, true)
	_check("... not from afar", _hp(far), far_before)

	_give(_p, {"winter_heart": 1})
	before = _hp(foe)
	_wait(1.0)
	_check("winter_heart: no kill, no winter", _hp(foe), before)
	_slay(4, Vector3(0.0, 0.0, 30.0))
	_world.events.clear()
	var colds := int(_world.counters.effects.get("slow", 0))
	_wait(1.1)
	_check("... four kills widen the ring: 11 a beat", before - _hp(foe) >= 21.0 * _resisted(foe), true)
	# The cold is shorter than the beat, so it may be off at this moment: count that it was put.
	_check("... cold", int(_world.counters.effects.get("slow", 0)) > colds, true)
	_check("... and it is seen", _sent("frost_ring") > 0, true)
	_wait(12.0)
	before = _hp(foe)
	_wait(1.0)
	_check("... and melts when nobody dies", _hp(foe), before)
	_clear()

	_give(_p, {"moon_sickle": 1})
	_p.yaw = 0.0
	_p.pitch = 0.0
	var ahead := PlayerMotor.aim_dir(0.0, 0.0)
	foe = _enemy(ahead * 8.0)
	var aside := _enemy(ahead * -8.0)
	_slay(2, Vector3(30.0, 0.0, 30.0))
	_world.events.clear()
	before = _hp(foe)
	_wait(0.2)
	_check("moon_sickle: two kills are too few", [_sent("sickle"), _hp(foe)], [0, before])
	_slay(1, Vector3(30.0, 0.0, 30.0))
	_wait(2.0)
	_check("... the third throws it: 67 there and 67 back", [_sent("sickle"), snappedf((before - _hp(foe)) / _through(foe), 1.0)], [1, 134.0])
	_check("... past those behind", _hp(aside), _world.enemies.max_hp[aside.id] as float)
	_clear()

	_give(_p, {"corpse_flower": 1})
	_p.hp = 40.0
	foe = _enemy(Vector3(1.0, 0.0, 2.0))
	_slay(1, Vector3(0.0, 0.0, 2.0))
	_wait(2.05)
	_check("corpse_flower: heals who stands by", _p.hp - 40.0 >= float(_p.stats.max_health) * 0.055, true)
	_check("... and poisons the rest", _stacks(foe, "poison") > 0, true)
	_check("... seen", _sent("corpse_flower") > 0, true)
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 5.0))
	var bound := _enemy(Vector3(3.0, 0.0, 5.0))
	far = _enemy(Vector3(30.0, 0.0, 5.0))
	_give(_p, {"shared_agony": 1})
	_hit(_p, foe, 10.0, 1.0)
	before = _hp(bound)
	far_before = _hp(far)
	_hit(_p, foe, 200.0, 1.0)
	_wait(1.1)
	_check("shared_agony: more than half of it to who is bound", before - _hp(bound), 210.0 * 1.05 * _resisted(bound), 8.0)
	_check("... not to who is far", _hp(far), far_before)


# --- The Brink ---------------------------------------------------------------

func _check_brink() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"emergency_flask": 1})
	_p.hp = 60.0
	_struck(_p, foe, 5.0)
	_check("emergency_flask waits for need", _p.hp < 60.0, true)
	_p.hp = 36.0
	_struck(_p, foe, 10.0)
	var after := _p.hp
	_check("... then gives 75", after > 50.0, true)
	_p.hp = 36.0
	_struck(_p, foe, 10.0)
	_check("... once", _p.hp < 36.0, true)

	_give(_p, {})
	var plain := _hit(_p, foe, 100.0, 0.0)
	_give(_p, {"high_ground": 1})
	_check("high_ground: nothing on the level", _hit(_p, foe, 100.0, 0.0) / plain, 1.0, 0.001)
	_p.position.y += 4.0
	_check("... +40% from above", _hit(_p, foe, 100.0, 0.0) / plain, 1.4, 0.001)
	_p.position.y -= 4.0

	_give(_p, {"static_soles": 1})
	var before := _hp(foe)
	var dealt := _hit(_p, foe, 10.0, 1.0)
	_check("static_soles: no charge at first", before - _hp(foe), dealt, 0.1)
	_p.velocity = Vector3(8.0, 0.0, 0.0)
	_wait(2.8)
	_p.velocity = Vector3.ZERO
	before = _hp(foe)
	dealt = _hit(_p, foe, 10.0, 1.0)
	_check("... after twenty metres it goes off", before - _hp(foe), dealt + _number("static_soles", "damage") * _resisted(foe), 1.0)
	before = _hp(foe)
	dealt = _hit(_p, foe, 10.0, 1.0)
	_check("... once", before - _hp(foe), dealt, 0.1)

	_clear()
	foe = _enemy(Vector3(0.0, 0.0, 2.0))
	_give(_p, {"undertow": 1})
	before = _hp(foe)
	_wait(0.5)
	_check("undertow: nothing for who stands", _hp(foe), before)
	_p.motor["slide_vel"] = Vector3(9.0, 0.0, 0.0)
	_p.velocity = Vector3(9.0, 0.0, 0.0)
	_wait(0.5)
	_check("... a slide sweeps him, once", before - _hp(foe), 60.0 * _through(foe), 0.5)
	_p.motor["slide_vel"] = Vector3.ZERO
	_p.velocity = Vector3.ZERO

	_clear()
	_give(_p, {"open_throttle": 1})
	_slay(5, Vector3(0.0, 0.0, 30.0))
	_tick()
	_check("open_throttle: five kills are too few", _own(_p, "open_throttle"), 0)
	_slay(1, Vector3(0.0, 0.0, 30.0))
	_check("... the sixth opens it", _own(_p, "open_throttle"), 1)
	var spell: Array = [0, 20.0, 1]
	_p.ability_state["ghost_grasp"] = spell
	_p.mana = 0.0
	_wait(1.0)
	_check("... abilities are back within the second, the mana is full", [int(spell[0]) >= 1, _p.mana], [true, float(_p.stats.max_mana)])
	_wait(11.0)
	spell[0] = 0
	spell[1] = 20.0
	_wait(1.0)
	_check("... and it closes again", int(spell[0]), 0)

	_clear()
	foe = _enemy(Vector3(0.0, 0.0, 2.0))
	_give(_p, {"afterburner": 1})
	var dash: Array = [0, 3.0, 2]
	_p.ability_state["dash"] = dash
	before = _hp(foe)
	_use("dash")
	_check("afterburner: the charge comes back and the place goes off", [dash[0], snappedf((before - _hp(foe)) / _through(foe), 1.0)], [1, _number("afterburner", "damage")])
	_use("dash")
	dash[0] = 0
	_use("dash")
	_check("... twice in six seconds", dash[0], 0)
	dash[0] = dash[2]

	_give(_p, {"falling_star": 1})
	before = _hp(foe)
	_fall(0.3)
	var small := before - _hp(foe)
	before = _hp(foe)
	_fall(2.0)
	_check("falling_star: the longer the flight, the harder", [small < 60.0, before - _hp(foe) > 150.0 * _through(foe)], [true, true])
	before = _hp(foe)
	_fall(8.0)
	_check("... three seconds count at the most", before - _hp(foe), 690.0 * _through(foe), 14.0)

	_give(_p, {})
	var whole := _struck(_p, foe, 20.0)
	_give(_p, {"stopped_heart": 1})
	_check("stopped_heart: 40% of the blow at once", _struck(_p, foe, 20.0) / whole, 0.4, 0.01)
	before = _p.hp
	_wait(3.5)
	_check("... half of the rest halfway", (before - _p.hp) / whole, 0.3, 0.03)
	_wait(5.0)
	_check("... and then all of it, no more", (before - _p.hp) / whole, 0.6, 0.01)
	_struck(_p, foe, 20.0)
	before = _p.hp
	_slay(1, Vector3(0.0, 0.0, 30.0))
	_wait(6.0)
	_check("... a kill forgives it", before - _p.hp, maxf(whole * 0.6 - 30.0, 0.0), 0.5)
	_struck(_p, foe, 60.0)
	_p.hp = 1.0
	_wait(6.0)
	_check("... it can kill", _p.alive, false)
	_revive(_p)


# --- Arsenal -----------------------------------------------------------------

func _check_arsenal() -> void:
	var foe := _enemy(PlayerMotor.aim_dir(_p.yaw, 0.0) * 8.0)
	_give(_p, {})
	var plain := _hit(_p, foe, 100.0, 0.0)
	_give(_p, {"siege_rounds": 1})
	_check("siege_rounds: nothing on a common one", _hit(_p, foe, 100.0, 0.0) / plain, 1.0, 0.001)
	_world.enemies.elite[foe.id] = 1
	_check("... +50% on an elite", _hit(_p, foe, 100.0, 0.0) / plain, 1.5, 0.001)
	_world.enemies.elite[foe.id] = 0

	_give(_p, {"steel_star": 1})
	var before := _hp(foe)
	for i in 6:
		_use("spear_throw")
		_wait(0.25)
	_wait(0.5)
	_check("steel_star: three in the sleeve", (before - _hp(foe)) / _through(foe), 45.0, 0.5)
	before = _hp(foe)
	_use("ghost_grasp")
	_wait(6.0)
	_check("... a spell throws none", _hp(foe), before)
	_use("spear_throw")
	_wait(0.6)
	_check("... they come back", (before - _hp(foe)) / _through(foe), 15.0, 0.5)

	_give(_p, {"field_sentry": 1})
	_world.events.clear()
	before = _hp(foe)
	_use("spear_throw")
	_check("field_sentry: not for a throw", _sent("sentry"), 0)
	_use("ghost_grasp")
	_wait(13.0)
	_check("... a spell sets it up for 23 shots", [_sent("sentry"), snappedf((before - _hp(foe)) / _through(foe), 1.0)], [1, 23.0 * _number("field_sentry", "damage")])

	_give(_p, {"magma_lobber": 1})
	var crowd: Array = range(6).map(func(k: int) -> Dictionary: return _enemy(_world.ref_pos(foe) + Vector3(cos(k), 0.0, sin(k)) * 2.2))
	before = _sum(crowd)
	_world.events.clear()
	_hit(_p, foe, 100.0, SURE)
	_check("magma_lobber: three lumps", _sent("seeker_magma"), 3)
	_check("... not down yet", _sum(crowd), before)
	_wait(1.2)
	_check("... they hurt and burn those about", [_sum(crowd) < before, crowd.any(func(b: Dictionary) -> bool: return _stacks(b, "burn") > 0)], [true, true])
	_clear()

	foe = _enemy(PlayerMotor.aim_dir(_p.yaw, 0.0) * 8.0)
	_give(_p, {"rocket_mother": 1})
	_world.events.clear()
	_wait(0.4)
	_check("rocket_mother: one of her own, and two with it", _sent("seeker_rocket"), 3)
	_give(_p, {"shoulder_launcher": 1})
	_world.events.clear()
	_hit(_p, foe, 1.0, SURE)
	var alone := _sent("seeker_rocket")
	_give(_p, {"shoulder_launcher": 1, "rocket_mother": 2})
	_world.item_triggers._notes[[_world.encode_ref(_ref(_p)), "rocket_mother"]] = {"rest": INF}
	_world.events.clear()
	_hit(_p, foe, 1.0, SURE)
	_check("... two copies: four more with every rocket of another card", [alone, _sent("seeker_rocket")], [1, 5])
	_wait(2.0)

	_give(_p, {"orbital_lens": 1})
	_world.events.clear()
	var near := _enemy(_world.ref_pos(foe) + Vector3(1.5, 0.0, 0.0))
	before = _hp(near)
	var dealt := 0.0
	for i in 100:
		dealt = _hit(_p, foe, 500.0, 1.0)
	_check("orbital_lens: a heavy blow calls it six times in ten", _sent("orbital") / 100.0, 0.6, 0.15)
	_check("... it takes aim first", _hp(near), before)
	_world.enemies.hp[foe.id] = _world.enemies.max_hp[foe.id]
	var beams := _sent("orbital")
	_wait(1.0)
	_check("... then 470% to all about", (before - _hp(near)) / dealt / beams, 4.7 * _resisted(near), 0.8)

	_clear()
	foe = _enemy(PlayerMotor.aim_dir(_p.yaw, 0.0) * 8.0)
	near = _enemy(_world.ref_pos(foe) + Vector3(1.5, 0.0, 0.0))
	_give(_p, {"loyal_drone": 1})
	_world.events.clear()
	before = _hp(foe) + _hp(near)
	_wait(5.0)
	_check("loyal_drone: ten beats in five seconds, one of them a rocket", [_sent("sentry_shot"), _sent("seeker_rocket")], [9, 1])
	_check("... and it hurts", before - _hp(foe) - _hp(near) > 9.0 * _number("loyal_drone", "damage") * _through(foe), true)

	_give(_p, {"slow_star": 1})
	_world.events.clear()
	before = _hp(foe)
	_use("dash")
	_check("slow_star: not for a dash", _sent("slow_star"), 0)
	_use("ghost_grasp")
	_wait(4.5)
	_check("... a spell sends it, and it strikes on its way", [_sent("slow_star"), before - _hp(foe) > 24.0 * _resisted(foe)], [1, true])


# --- Requiem -----------------------------------------------------------------

func _check_requiem() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"soul_jar": 1})
	_slay(9, Vector3(0.0, 0.0, 30.0))
	var before := _hp(foe)
	_struck(_p, foe, 1.0)
	_wait(2.0)
	_check("soul_jar: two souls for who hurt the owner", before - _hp(foe), 40.0 * _resisted(foe), 1.0)
	before = _hp(foe)
	_struck(_p, foe, 1.0)
	_wait(2.0)
	_check("... and it is empty", _hp(foe), before)

	_give(_p, {})
	var whole := _struck(_p, foe, 20.0)
	_give(_p, {"mourning_veil": 1})
	_slay(1, Vector3(0.0, 0.0, 30.0))
	_check("mourning_veil: a quarter off the next blow, not off the one after", [snappedf(_struck(_p, foe, 20.0) / whole, 0.01),
		snappedf(_struck(_p, foe, 20.0) / whole, 0.01)], [0.75, 1.0])

	_give(_p, {"shroud": 1})
	_p.hp = 36.0
	_struck(_p, foe, 10.0)
	_check("shroud: nobody sees the owner", [_world.enemies.sides.is_hidden(1), _own(_p, "haste") > 0], [true, true])
	_wait(8.2)
	_check("... for eight seconds", _world.enemies.sides.is_hidden(1), false)

	_give(_p, {"tear_vial": 1})
	_p.hp = 10.0
	_slay(11, Vector3(0.0, 0.0, 30.0))
	var had := _p.hp
	_slay(1, Vector3(0.0, 0.0, 30.0))
	_check("tear_vial: the twelfth dead heals 44", _p.hp - had, 44.0, 0.5)

	_give(_p, {"borrowed_face": 1})
	var elite := _enemy(Vector3(0.0, 0.0, 30.0), 1.0)
	_world.enemies.elite[elite.id] = 1
	_kill(_p, elite)
	_tick()
	_check("borrowed_face: an elite's power for its killer", _own(_p, "face_ember") + _own(_p, "face_ward") + _own(_p, "face_haste"), 1)
	_give(_p, {"borrowed_face": 1})
	Effects.apply(_world, _ref(_p), _ref(_p), "face_ember")
	_cure(foe)
	_hit(_p, foe, 1.0, 1.0)
	_check("... with the face of embers the blows burn", _stacks(foe, "burn") > 0, true)

	_give(_p, {"hungry_skulls": 1})
	before = _hp(foe)
	_world.events.clear()
	_world.ref_heal(_ref(_p), 5.0)
	_wait(1.5)
	_check("hungry_skulls: five points are too few", _sent("seeker_skull"), 0)
	_world.ref_heal(_ref(_p), 10.0)
	_wait(1.5)
	_check("... fifteen send one, needed or not", [_sent("seeker_skull"), snappedf((before - _hp(foe)) / _resisted(foe), 1.0)], [1, _number("hungry_skulls", "damage")])

	_give(_p, {"reprieve": 1})
	_p.hp = 5.0
	_struck(_p, foe, 50.0)
	_wait(0.05)
	_check("reprieve: death lends a whole life", [_p.alive, _p.hp, _own(_p, "reprieve")], [true, float(_p.stats.max_health), 4])
	_slay(3, Vector3(0.0, 0.0, 30.0))
	_check("... three are paid", _own(_p, "reprieve"), 1)
	_slay(1, Vector3(0.0, 0.0, 30.0))
	_wait(17.0)
	_check("... four buy it", _p.alive, true)
	_p.hp = 5.0
	_p.motor["invuln_time"] = 0.0
	_struck(_p, foe, 50.0)
	_check("... not twice in eighty seconds", _p.alive, false)
	_revive(_p)
	_give(_p, {"reprieve": 1})
	_p.hp = 5.0
	_struck(_p, foe, 50.0)
	_wait(0.05)
	_p.motor["invuln_time"] = 0.0
	_wait(17.0)
	_check("... who does not pay, dies", _p.alive, false)
	_revive(_p)
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 15.0))
	var near := _enemy(Vector3(8.0, 0.0, 15.0))
	_give(_p, {"ferrymans_chain": 1})
	before = _hp(near)
	var dealt := _hit(_p, foe, 100.0, SURE)
	_check("ferrymans_chain: its share of the blow to who is dragged", (before - _hp(near)) / dealt,
		_number("ferrymans_chain", "share") / 100.0 * _resisted(near), 0.05)
	_step(0.8)
	_check("... to the one who was struck", _world.ref_pos(near).distance_to(_world.ref_pos(foe)) < 3.5, true)


# --- Bastion -----------------------------------------------------------------

func _check_bastion() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {})
	var whole := _struck(_p, foe, 20.0)
	var weak := _struck(_p, foe, 2.0)
	_give(_p, {"rivet_hide": 1})
	_check("rivet_hide: one and a half off a blow, half of it at most", [snappedf(whole - _struck(_p, foe, 20.0), 0.1), snappedf(_struck(_p, foe, 2.0) / weak, 0.01)],
		[1.5, 0.5])

	_give(_p, {"brickwork": 1})
	for i in 40:
		_hit(_p, foe, 1.0, 1.0)
	_check("brickwork: a brick a hit, fifteen at most", Barriers.amount(_world, _ref(_p)), 15.0, 0.1)

	_give(_p, {"oath_banner": 1})
	_p.velocity = Vector3.ZERO
	_world.events.clear()
	_wait(0.5)
	_check("oath_banner: not at once", _sent("banner"), 0)
	_wait(1.0)
	_check("... then it stands and helps", [_sent("banner"), _own(_p, "oath")], [1, 60])
	_p.position += Vector3(20.0, 0.0, 0.0)
	_step(1.2)
	_check("... only near it", _own(_p, "oath"), 0)
	_p.position -= Vector3(20.0, 0.0, 0.0)

	_give(_p, {"shattering_wall": 1})
	_tick(20)
	_check("shattering_wall: a wall of its own", Barriers.amount(_world, _ref(_p)), 22.0, 0.1)
	var before := _hp(foe)
	_struck(_p, foe, 5.0)
	_check("... nothing while it stands", _hp(foe), before)
	_struck(_p, foe, 40.0)
	_check("... broken, it hurts and stuns", [snappedf((before - _hp(foe)) / _through(foe), 1.0), _stacks(foe, "stun") > 0], [170.0, true])

	_give(_p, {"overflowing_chalice": 1})
	_world.ref_heal(_ref(_p), 30.0)
	_check("overflowing_chalice: what is too much stands about the owner", Barriers.amount(_world, _ref(_p)), 30.0, 0.1)
	_world.ref_heal(_ref(_p), 300.0)
	_check("... up to 55", Barriers.amount(_world, _ref(_p)), 55.0, 0.1)
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 12.0))
	_give(_p, {"point_defense": 1})
	_world.projectiles.spawn(Content.projectiles.keys()[0], foe, Vector3(0.0, 1.0, 10.0), Vector3(0.0, 0.0, -1.0), 10.0)
	_world.projectiles.spawn(Content.projectiles.keys()[0], foe, Vector3(1.0, 1.0, 10.0), Vector3(0.0, 0.0, -1.0), 10.0)
	before = _hp(foe)
	_tick(16)
	_check("point_defense: two shots go first", [_world.projectiles.hostile_near(_ref(_p), _p.position, 30.0, 9).size(), _hp(foe)], [0, before])
	_wait(1.6)
	_check("... then who might fire", before - _hp(foe) > _number("point_defense", "damage") * 0.8 * _resisted(foe), true)

	_give(_p, {"stone_guard": 1})
	_struck(_p, foe, 1.0)
	_check("stone_guard: one golem of the owner's side", _ghosts().size(), 1)
	_struck(_p, foe, 1.0)
	_check("... not two", _ghosts().size(), 1)
	_wait(50.5)
	_check("... for fifty seconds", _ghosts().size(), 0)

	foe = _enemy(Vector3(0.0, 0.0, 4.0))
	_give(_p, {"waxed_cloak": 1})
	Effects.apply(_world, foe, _ref(_p), "burn")
	_check("waxed_cloak: it burns who lit it", [_own(_p, "burn"), _stacks(foe, "burn") > 0, Barriers.amount(_world, _ref(_p)) > 0.0], [0, true, true])
	Effects.apply(_world, foe, _ref(_p), "burn")
	_check("... the next one sticks", _own(_p, "burn") > 0, true)


# --- Relics ------------------------------------------------------------------

func _check_relics() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {})
	var plain := _hit(_p, foe, 100.0, 0.0)
	_give(_p, {"milestone": 1})
	var was: Dictionary = _world.stages.info
	_world.stages.info = was.merged({"stage": 0}, true)
	var first := _hit(_p, foe, 100.0, 0.0) / plain
	_world.stages.info = was.merged({"stage": 2}, true)
	var third := _hit(_p, foe, 100.0, 0.0) / plain
	_world.stages.info = was.merged({"stage": 20}, true)
	_check("milestone: 3% a planet, six at most", [first, third, _hit(_p, foe, 100.0, 0.0) / plain].map(
		func(x: float) -> int: return roundi(x * 100.0)), [103, 109, 118])
	_world.stages.info = was

	_give(_p, {"seventh_bead": 1})
	var beads: Array = range(14).map(func(_k: int) -> float: return snappedf(_hit(_p, foe, 100.0, 1.0) / plain, 0.1))
	var seventh := snappedf(1.7, 0.1)
	_check("seventh_bead: every seventh is stronger", beads, [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, seventh, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, seventh])

	_give(_p, {"lost_parcel": 2})
	_new_planet()
	_check("lost_parcel: two cards a copy on a new planet", _count(_p), 6)

	_give(_p, {"deep_bloom": 1, "ember_round": 1, "arc_coil": 1, "milestone": 1})
	var worth := _worth(_p)
	_new_planet()
	_check("deep_bloom: as many cards, two steps rarer", [_count(_p), _worth(_p) - worth], [4, 2])
	_give(_p, {"deep_bloom": 1})
	_new_planet()
	_check("... it leaves itself alone", _p.items, {"deep_bloom": 1})
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 15.0))
	var near := _enemy(Vector3(5.0, 0.0, 15.0))
	_give(_p, {"hollow_ring": 1})
	var before := _hp(near)
	_hit(_p, foe, 45.0, 1.0)
	_wait(1.0)
	_check("hollow_ring: not for a light blow", _hp(near), before)
	_hit(_p, foe, 200.0, 1.0)
	_step(1.0)
	_check("... a great one gathers them", _world.ref_pos(near).distance_to(_world.ref_pos(foe)) < 3.5, true)
	_check("... and closes on them", before - _hp(near), 150.0 * _resisted(near), 1.0)

	_give(_p, {"traitors_ring": 1})
	_hit(_p, foe, 1.0, SURE)
	_check("traitors_ring: the enemy changes sides", _world.enemies.sides.is_ally(foe.id), true)
	_wait(39.0)
	_check("... and dies of it", _world.ref_alive(foe) and _world.enemies.sides.is_ally(foe.id), false)

	_give(_p, {"mad_censer": 1})
	_p.hp = 40.0
	var seen := {}
	for i in 40:
		_world.events.clear()
		_use("ghost_grasp")
		for e: Array in _world.events:
			if e[0] == "vfx":
				seen[e[1]] = true
		_wait(1.2)
	_check("mad_censer: a spell a wonder, of several kinds", seen.size() >= 3, true)
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"coin_storm": 1})
	_p.gold = 1000000
	before = _hp(foe)
	var dealt := _hit(_p, foe, 100.0, 1.0)
	_check("coin_storm: 160% more for gold", [snappedf((before - _hp(foe)) / dealt, 0.01), _p.gold < 1000000], [snappedf(1.0 + 1.6 * _resisted(foe), 0.01), true])
	_p.gold = 3
	before = _hp(foe)
	dealt = _hit(_p, foe, 100.0, 1.0)
	_check("... never the last of it", [snappedf((before - _hp(foe)) / dealt, 0.01), int(_p.gold)], [1.0, 3])


# --- Vows --------------------------------------------------------------------

func _check_vows() -> void:
	var foe := _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"vow_fasting": 1})
	_p.hp = 20.0
	_world.ref_heal(_ref(_p), 10.0)
	_check("vow_fasting: 30% less of any healing", _p.hp, 27.0, 0.01)
	_give(_p, {"vow_fasting": 9})
	_p.hp = 20.0
	_world.ref_heal(_ref(_p), 10.0)
	_check("... and never less than nothing", _p.hp >= 20.0, true)
	_check("vow_prayer: both ways", [_stat({"vow_prayer": 1}, "cooldown_pct"), _stat({"vow_prayer": 1}, "attack_speed_pct")], [-37.5, -20.0])
	_check("vow_mountain: bigger and slower", [_stat({"vow_mountain": 1}, "move_speed_pct"), _stat({"vow_mountain": 1}, "size_pct")], [-12.0, 15.0])

	_give(_p, {"vow_hollow": 1})
	_check("vow_hollow: half the flesh", float(_p.stats.max_health), 50.0)
	_wait(1.5)
	_check("... in the shell", Barriers.amount(_world, _ref(_p)), 120.0, 1.0)
	_struck(_p, foe, 60.0)
	var left := Barriers.amount(_world, _ref(_p))
	_wait(3.0)
	_check("... a blow stays in it for a while", Barriers.amount(_world, _ref(_p)) <= left, true)
	_wait(2.5)
	_check("... quiet mends it", Barriers.amount(_world, _ref(_p)), 120.0, 1.0)
	_check("two of them leave a hero alive", StatBlock.compute({}, {"vow_hollow": 2}).max_health > 0.0, true)
	_clear()

	_give(_p, {"vow_challenge": 1})
	var drops := _drops()
	var alive := _world.enemies.alive_count
	_world.difficulty = 6.0
	_calls = true
	_open_chest(_p)
	_calls = false
	var called := _world.enemies.alive_count - alive
	_check("vow_challenge: the chest calls three, one an elite", [called, _elites()], [3, 1])
	_check("... and still gives its card", _drops() - drops, 1)
	drops = _drops()
	_wait(1.0)
	_check("... no more while they live", _drops(), drops)
	for i in _world.enemies.size:
		if _world.enemies.alive[i] == 1:
			_kill(_p, {"kind": "enemy", "id": i})
	_wait(1.0)
	_check("... four more when all have fallen", _drops() - drops, 4)
	_clear()

	foe = _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {})
	var plain := _hit(_p, foe, 100.0, 0.0)
	_give(_p, {"vow_ecstasy": 1})
	_use("ghost_grasp")
	_tick()
	_check("vow_ecstasy: +260%", _hit(_p, foe, 100.0, 0.0) / plain, 3.6, 0.001)
	_step(12.3)
	_check("... then -30%", _hit(_p, foe, 100.0, 0.0) / plain, 0.7, 0.001)
	_step(4.2)
	_check("... then as ever", _hit(_p, foe, 100.0, 0.0) / plain, 1.0, 0.001)

	_clear()
	foe = _enemy(Vector3(0.0, 0.0, 5.0))
	_give(_p, {"vow_arena": 1})
	var far := _enemy(Vector3(0.0, 0.0, 40.0))
	_tick(20)
	_check("vow_arena: both sides strike harder inside", [_own(_p, "arena"), _stacks(foe, "arena"), _stacks(far, "arena")], [58, 7, 0])


# --- How they are drawn ------------------------------------------------------

func _check_looks() -> void:
	var stage := Node3D.new()
	add_child(stage)
	var kinds: Array = CardLooks.LOOKS.keys() + ["vine", "agony_chain", "sentry_shot", "star_fall", "seeker_star", "seeker_magma", "seeker_skull"]
	for id: String in kinds:
		_check("%s is drawn" % id, Fx.show(id, stage, {"position": Vector3.ZERO, "to": Vector3(5.0, 0.0, 0.0), "enemy": -1, "seconds": 1.0,
			"targets": [Vector3.ONE], "radius": 2.0, "peer": 1, "color": Color.WHITE}) != null, true)
	_check("the drone is", Fx.show("sentry_shot", stage, {"position": Vector3.ZERO, "to": Vector3(5.0, 0.0, 0.0), "drone": true, "peer": 1,
		"color": Color.WHITE}) != null, true)
	var stands := stage.get_children().filter(func(n: Node) -> bool: return n is CardLooks.Standing)
	# The drone, the vine and the chain are no kinds of their own.
	_check("what stands is there", stands.size(), CardLooks.LOOKS.size() + 3)
	for i in 480:
		for child in stage.get_children():
			if (child is CardLooks.Standing or child.has_method("setup")) and not child.is_queued_for_deletion():
				child._process(1.0 / 60.0)
	_check("... and is gone when its time is over", stands.filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).map(
		func(n: Node) -> String: return n.name), [])
	stage.queue_free()


# --- Helpers -----------------------------------------------------------------

## With nothing left of the last check in the stats, or in the body.
func _give(p: Player, items: Dictionary) -> void:
	p.effects.clear()
	p.alive = true
	p.motor["invuln_time"] = 0.0
	super(p, items)


## One that has come into the world.
func _enemy(at: Vector3, hp_mult: float = 1000.0, items: Dictionary = {}) -> Dictionary:
	var body := super(at, hp_mult, items)
	_world.enemies.appearing[body.id] = 0.0
	return body


func _stat(items: Dictionary, stat: String) -> float:
	return float(StatBlock.compute({}, items)[stat])


func _use(ability: String) -> void:
	Hooks.emit("ability.used", {"world": _world, "caster": _ref(_p), "ability": ability, "stacks": 1})


## Kills so many common ones there, and lets the kills be told.
func _slay(n: int, at: Vector3) -> void:
	for i in n:
		_kill(_p, _enemy(at, 1.0))
		_tick()


func _own(p: Player, effect: String) -> int:
	return Effects.stacks(_world, _ref(p), effect)


func _sum(bodies: Array) -> float:
	return bodies.reduce(func(so_far: float, b: Dictionary) -> float: return so_far + _hp(b), 0.0)


## In the air for so long, then down.
func _fall(seconds: float) -> void:
	_p.motor["grounded"] = false
	_wait(seconds)
	_p.motor["grounded"] = true
	_tick()


## What one copy of a card says in its table: the checks follow the balance.
func _number(card: String, what: String) -> float:
	return (Content.items[card] as ItemDef).value(what, 1)


## The whole server's clock, for what moves and what wears off.
func _step(seconds: float) -> void:
	_world.run_over = false
	for i in ceili(seconds / DT):
		_world._server_tick(DT)


func _new_planet() -> void:
	Hooks.emit("level.changed", {"world": _world, "stage": 1, "seed": 1, "planet": "", "data": {}})


func _count(p: Player) -> int:
	return p.items.values().reduce(func(a: int, b: int) -> int: return a + b, 0)


## How rare the cards are, together.
func _worth(p: Player) -> int:
	var total := 0
	for id: String in p.items:
		total += ["white", "green", "epic", "red"].find((Content.items[id] as ItemDef).rarity) * int(p.items[id])
	return total


func _drops() -> int:
	return _world.pickups.list.size()


func _elites() -> int:
	return range(_world.enemies.size).filter(func(i: int) -> bool: return _world.enemies.alive[i] == 1 and _world.enemies.elite_of(i) != null).size()
