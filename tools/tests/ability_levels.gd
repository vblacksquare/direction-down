extends Node
## The levels of the inborn abilities on a real server-side World: what a further copy raises for every hero, where a number
## stops, that server and client read the same ones, that nothing but numbers grows, which of them a new level may raise, and
## what the HUD says of it. How levels are earned and chosen is experience.gd's. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ability_levels.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
const HEROES := ["navij", "ruda", "hex"]
const DRAWS := 4000
## Copies no player will ever have: every number with an end has to have reached it.
const FAR := 200

var _world: World
var _frames := 0
var _failed := 0
var _peers := 1


func _ready() -> void:
	TranslationServer.set_locale("ru")
	# The tips name the keys, which reads the settings.
	Net.args["settings"] = "user://ability_levels.cfg"
	Settings.load_file()
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.ready_peers[1] = true  # events are only kept for someone


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for check: Callable in [_check_numbers, _check_definitions, _check_growth, _check_spear, _check_bolt, _check_grasp, _check_dash,
			_check_passives, _check_ruda, _check_hoard, _check_hex, _check_enemy, _check_offered,
			_check_words, _check_saved]:
		check.call()
		_world.enemies.clear()
		_world.projectiles.clear()
		_world.events.clear()
		for p: Player in _world.players.values():
			p.items.clear()
	print("[test] ability_levels: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


# --- The numbers ---------------------------------------------------------------

func _check_numbers() -> void:
	var at := func(raw: Array, level: int) -> float: return ItemDef.value_at(ItemDef.read_values({"n": raw}).n, level)
	_check("a number without an end goes on", [at.call([10.0, 2.0], 1), at.call([10.0, 2.0], 6)], [10.0, 20.0])
	_check("one with an end stops there", [at.call([3.0, -0.5, "UNIT_SECONDS", 2.0], 2), at.call([3.0, -0.5, "UNIT_SECONDS", 2.0], 9),
		at.call([5.0, 2.0, "", 8.0], 9)], [2.5, 2.0, 8.0])
	var def := ItemDef.new({"id": "t", "stats": {"armor": 4.0, "jump_height": 1.5}, "mana_stats": {"crit_chance": 30.0},
		"growth": {"jump_height": 0.5, "crit_chance": 6.0, "luck": 1.0}})
	_check("without `growth` every copy adds the same", [1, 3].map(func(n: int) -> float: return def.gain("armor", n)), [4.0, 12.0])
	_check("with it the first is apart", [0, 1, 3].map(func(n: int) -> float: return def.gain("jump_height", n)), [0.0, 1.5, 2.5])
	_check("a stat of `growth` alone begins with the second", [1, 2].map(func(n: int) -> float: return def.gain("luck", n)), [0.0, 1.0])
	_check("what follows the mana as well", [1, 2].map(func(n: int) -> float: return def.mana_gain("crit_chance", n)), [30.0, 36.0])
	_check("... and is no plain stat", def.plain_stats(), ["armor", "jump_height", "luck"])


## Every inborn item of a hero that can be picked grows, and its ability's first numbers are the ones it is defined with.
func _check_definitions() -> void:
	_check("the base game has no problems", Mods.problems, [])
	for hero: String in HEROES:
		var inborn := Content.innate_items(hero)
		inborn.merge((Content.characters[hero] as CharacterDef).items)
		for id: String in inborn:
			var def: ItemDef = Content.items[id]
			_check("%s: %s grows with levels" % [hero, id], def.levels, true)
			_check("... enemies and mere chests never give it", [def.chest_allowed, def.enemy_allowed], [false, false])
			var ability: AbilityDef = Content.abilities.get(def.ability)
			var lines := Describe.ability_upgrades(ability, {id: 1}) if ability else Describe.skill_upgrades(def, 1)
			_check("... and a level of it says what it raises: %s" % " | ".join(lines), lines.size() > 0, true)
			for line in lines:
				_check("... in words", line.contains("UPGRADE_") or line.contains("STAT_") or line.contains("UNIT_") or line.contains("_UP_"), false)
			if ability == null:
				continue
			_check("... no more charges", [ability.charges_per_extra_copy, ability.max_charges(5)], [0, ability.max_charges(1)])
			for name: String in ability.upgrades:
				var first := ability.upgrade(name, 1)
				match name:
					"cooldown": _check("... its cooldown begins as its own", first, ability.cooldown)
					"reload": _check("... its reload begins as its own", first, ability.weapon.reload_time)
					"reach": _check("... its reach begins as its own", first, ability.weapon.reach)
					"damage" when ability.weapon: _check_near("... its damage begins as its own", first, ability.weapon.damage, 0.001)
				for fact in ability.facts:
					if fact.name == name:
						_check_near("... %s begins as the fact says" % name, first, float(fact.value), 0.001)
				if name == "radius" and ability.zone > 0.0:
					_check("... the circle on the ground is as wide", [ability.zone_at(1), ability.zone_at(4)], [ability.zone, ability.upgrade(name, 4)])


## A level only ever makes a number better, and cooldowns, radii and times have an end.
func _check_growth() -> void:
	for hero: String in HEROES:
		var p := _player(hero)
		for id: String in p.owned_abilities():
			var def: AbilityDef = Content.abilities[id]
			for name: String in def.upgrades:
				var better: bool = (def.upgrade(name, 2) < def.upgrade(name, 1)) == (name in ["cooldown", "reload", "mana_cost", "charge_time"])
				_check("%s: %s gets better" % [id, name], better, true)
				if "damage" not in name and name not in ["burn", "mana_share", "mana_hit", "pierce_bonus", "mark", "barrier", "blast",
						"crush", "dash_shield"]:
					_check("... and stops", def.upgrade(name, FAR), def.upgrade(name, FAR + 1))
			_check("%s: never at once, however many" % id, Abilities.cooldown_of(def, p.stats, FAR) >= minf(def.cooldown, 0.3), true)


# --- The spearman ----------------------------------------------------------------

func _check_spear() -> void:
	var def: AbilityDef = Content.abilities.spear_throw
	for level: int in [1, 3]:
		var p := _player("navij", {"spear": level, "ghostliness": 0})
		var e := _enemy(p, 10.0)
		_tick(p, ["spear_throw"])
		_run(p, 0.8)
		_check_near("level %d: a spear deals" % level, _lost(e), 60.0 + 3.0 * (level - 1), 0.01)
		_check_near("... charges in", def.charge_at(level), 1.2 - 0.125 * (level - 1), 0.001)
		_check("... one of them, as ever", p.ability_state.spear_throw[WeaponDef.TOP], 1)
		_world.enemies.clear()
		_run(p, 6.0)
		_tick(p, ["spear_throw"])
		var longest := 0.0
		for i in 60:
			_tick(p)
			longest = maxf(longest, float(p.ability_state.spear_throw[WeaponDef.RELOAD]))
		_check_near("... its reload takes", longest, 3.0 - 0.125 * (level - 1), 0.03)
	var quick := def.reload_at(FAR)
	_check("however high the level, it has the time to fly back", def.weapon.recall_at(quick) >= def.weapon.stowed_at(quick) + WeaponDef.QUICK_RETURN, true)
	var p := _player("navij", {"spear": 20, "ghostliness": 0})
	var e := _enemy(p, 30.0)
	_tick(p, ["spear_throw"])
	_run(p, 1.2)
	_check("... and is not called back before it is there", _lost(e) > 0.0, true)
	_world.enemies.clear()
	_run(p, 6.0)


func _check_bolt() -> void:
	for level: int in [1, 4]:
		var p := _player("navij", {"ghost_hand": level, "ghostliness": 0})
		p.mana = p.stats.max_mana
		var first := _enemy(p, 10.0)
		var beside := _enemy(p, 10.0)
		_world.enemies.pos[beside].x += 6.0  # a leap off
		_tick(p, ["hand_bolt"])
		_check_near("level %d: the bolt is ready again in" % level, float(p.ability_state.hand_bolt[1]), 0.5, 0.02)
		_check_near("... costs", Abilities.cost_of(Content.abilities.hand_bolt, p.stats, level), 8.0 - 0.4 * (level - 1), 0.001)
		_run(p, 0.4)
		_check_near("... it deals", _lost(first), 40.0 + 3.0 * (level - 1), 0.01)
		_check_near("... and less along the chain", _lost(beside), 20.0 + 4.0 * (level - 1), 0.01)
		_world.enemies.clear()


func _check_grasp() -> void:
	for level: int in [1, 3]:
		var p := _player("navij", {"ghost_grasp": level})
		p.mana = p.stats.max_mana
		_ground(p)
		var at := _world.zone_point(_ref(p), 40.0)
		var inside := _enemy(p, 5.0)
		var edge := _enemy(p, 5.0)
		_world.enemies.pos[inside] = at + Vector3(3.0, 0.0, 0.0)
		_world.enemies.pos[edge] = _on_ground(at + Vector3(15.5, 0.0, 0.0))
		_tick(p, ["ghost_grasp"])
		_check_near("level %d: the grasp comes back in" % level, float(p.ability_state.ghost_grasp[1]), 20.0 - 0.75 * (level - 1), 0.05)
		var seen: Array = _events("grasp")[0]
		_check("... the clients draw it as wide and as long", [seen[1], seen[2]], [14.0 + 2.5 * (level - 1), 5.0 + 0.3 * (level - 1)])
		for i in 90:
			if Effects.stacks(_world, {"kind": "enemy", "id": inside}, "grasped") == 0:
				_tick(p)
		var held := _effect_time(inside, "grasped")
		_check_near("... it holds", held, GhostGrasp.CLOSE + 5.0 + 0.3 * (level - 1), 0.05)
		_check("... and reaches as far", Effects.stacks(_world, {"kind": "enemy", "id": edge}, "grasped"), 0 if level == 1 else 1)
		for i in ceili(GhostGrasp.CLOSE / DT) + 2:
			_tick(p)
		_check_near("... and crushes as the fist closes", _lost(inside), 6.0 * (level - 1), 0.01)
		_world.enemies.clear()
		_world.events.clear()


## The dash goes further in the same time, on the server and in the prediction alike: both run this very code.
func _check_dash() -> void:
	for level: int in [1, 3]:
		var p := _player("navij", {"skill_dash": level})
		p.mana = p.stats.max_mana
		var from := p.position
		_tick(p, ["dash"], Vector2(0.0, -1.0))
		_check_near("level %d: the strafe is back in" % level, float(p.ability_state.dash[1]), 3.0, 0.03)
		var speed := (p.motor["burst_vel"] as Vector3).length()
		_check_near("... it carries", speed * 0.18, 5.4 + 1.5 * (level - 1), 0.01)
		_check_near("... in the same time", float(p.motor["burst_time"]), 0.18, 0.02)
		_check_near("... leaves a barrier", Barriers.amount(_world, _ref(p)), 5.0 * (level - 1), 0.01)
		_check("... and runs on faster", Effects.stacks(_world, _ref(p), "dash_haste"), level - 1)
		_check("... from where he stood", from.is_finite(), true)


func _check_passives() -> void:
	var stat := func(items: Dictionary, id: String) -> float: return _player("navij", items).stats[id]
	_check("jumps higher", [1, 3].map(func(n: int) -> float: return stat.call({"skill_jump": n}, "jump_height")), [1.5, 2.7])
	_check("runs faster", [1, 3].map(func(n: int) -> float: return stat.call({"skill_sprint": n}, "sprint_pct")), [0.0, 10.0])
	_check("slides longer, to an end", [1, 3, 99].map(func(n: int) -> float: return stat.call({"skill_slide": n}, "slide_duration_pct")), [0.0, 70.0, 350.0])
	_check("... and faster", [1, 3].map(func(n: int) -> float: return stat.call({"skill_slide": n}, "slide_speed")), [9.0, 10.5])
	_check("a jump in the air takes two copies", [1, 2, 3, 4].map(func(n: int) -> float: return stat.call({"skill_jump": n}, "extra_jumps")), [0.0, 0.0, 1.0, 1.0])
	_check("each number of a movement skill has its end", [stat.call({"skill_jump": FAR}, "jump_height"),
		stat.call({"skill_jump": FAR}, "extra_jumps"), stat.call({"skill_jump": FAR}, "air_speed_pct"),
		stat.call({"skill_slide": FAR}, "slide_speed"), stat.call({"skill_sprint": FAR}, "sprint_pct")], [6.3, 2.0, 105.0, 16.5, 100.0])
	var pace := func(level: int) -> float:
		var p := _player("navij", {"skill_sprint": level, "ghost_tide": 0})
		_ground(p)
		for i in 90:
			p._simulate([0, 0.0, -1.0, 0.0, 0.0, NetConst.BTN_SPRINT, [], 0], DT)
		return Vector2(p.velocity.x, p.velocity.z).length()
	_check_near("... at the speed the stat says", pace.call(3) / pace.call(1), 1.1, 0.01)
	var tide := func(level: int, full: float) -> Array:
		var p := _player("navij", {"ghost_tide": level})
		p.mana = p.stats.max_mana * full
		p._simulate([0, 0.0, 0.0, 0.0, 0.0, 0, [], 0], DT)
		return [p.stats.move_speed_pct, p.stats.attack_speed_pct, p.stats.crit_chance].map(func(v: float) -> float: return snappedf(v, 0.1))
	_check("the tide rises", [tide.call(1, 1.0), tide.call(3, 1.0)], [[25.0, 25.0, 30.0], [45.0, 40.0, 45.0]])
	_check("... and ebbs with the mana, from lower down", tide.call(3, 0.15), [0.0, 0.0, 0.0])
	var p := _player("navij", {"ghostliness": 3})
	var e := _enemy(p, 10.0)
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": e}, 5.0, "pure", 0.0)
	_check_near("a stack of ghostliness takes more resistance", _world.enemies.fx_resist[e], -13.0, 0.01)
	_check_near("... magic resistance too", _world.enemies.fx_magic_resist[e], -3.0, 0.01)
	_check("... and speed", Effects.stacks(_world, {"kind": "enemy", "id": e}, "ghostly_slow"), 4)
	_check_near("... for as long as ever", _effect_time(e, "ghostly"), 20.0, 0.05)
	for i in 4:
		Combat.deal(_world, _ref(p), {"kind": "enemy", "id": e}, 5.0, "pure", 0.0)
	_check("... four at most now", Effects.stacks(_world, {"kind": "enemy", "id": e}, "ghostly"), 4)


# --- The mage --------------------------------------------------------------------

func _check_ruda() -> void:
	var beam: AbilityDef = Content.abilities.artery
	for level: int in [1, 3]:
		var p := _player("ruda", {"ruda_beam": level, "ruda_fire": level, "ruda_sea": level, "ruda_defilement": level})
		_world.run_time += 60.0  # the sea of the one before is gone: it would burn too
		var share := (0.2 + 0.05 * (level - 1)) * float(p.stats.max_mana)
		var e := _enemy(p, 28.0)
		var pulse := 0.0  # the first: those after it meet a defiled body
		for i in 21:
			_tick(p, ["artery"])
			if pulse == 0.0:
				pulse = _lost(e)
		_check("level %d: the beam at 28 m" % level, pulse > 0.0, true)
		_check_near("... deals a second", pulse * 10.0, 50.0 + 3.0 * (level - 1) + share, 0.6)
		_check_near("... defiles for as long", _effect_time(e, "defiled"), 8.0, 0.5)
		_check_near("... and more", _world.enemies.fx_magic_resist[e], -10.0 - 1.0 * (level - 1), 0.01)
		var pace := _world.enemies.fx_speed[e] * (1.0 + float(_world.enemies.stats[e].get("move_speed_pct", 0.0)) / 100.0)
		_check_near("... slows by as much as the level says", pace, 1.0 - (12.0 + 1.5 * (level - 1)) / 100.0, 0.005)
		var bound := ["attack_speed_pct", "damage_pct"].map(func(stat: String) -> float: return float(_world.enemies.stats[e].get(stat, 0.0)))
		_check("... and it hits more seldom and weaker", bound, [0.0, 0.0] if level == 1 else [-2.0, -2.0])
		_ground(p)
		p.mana = p.stats.max_mana
		_check("... the clients draw it as long", beam.weapon_reach(level), 30.0)
		_world.enemies.clear()
		_world.events.clear()
		var near := _enemy(p, 5.0)
		var far := _enemy(p, 11.7)
		for i: int in [near, far]:
			_world.enemies.pos[i] = _on_ground(_world.enemies.pos[i])
		_tick(p, ["ignition"])
		_check_near("level %d: the fire is back in" % level, float(p.ability_state.ignition[1]), 3.75 - 0.2 * (level - 1), 0.03)
		var first := 0.0
		for i in 70:
			_tick(p)
			if first == 0.0:
				first = _lost(near)
		_check_near("... it deals", first, 8.0 + 1.25 * (level - 1), 0.01)
		_check("... that far", _lost(far) > 0.0, level > 1)
		var burn: int = Effects.index_of("burn")
		_check_near("... and leaves a burning so strong", _world.enemies.fx_power[near * _world.enemies._fx_n + burn], 5.0 * (0.2 + 0.02 * (level - 1)), 0.01)
		_world.enemies.clear()
		_world.events.clear()
		_run(p, 1.0)
		_tick(p, ["blood_sea"])
		_check_near("level %d: the sea is back in" % level, float(p.ability_state.blood_sea[1]), 45.0 - 2.5 * (level - 1), 0.05)
		_run(p, 0.7)
		var sea: Array = _events("vfx").filter(func(v: Array) -> bool: return v[0] == "ruda_sea")[0]
		_check("... as wide and as long", [sea[2].radius, sea[2].duration], [18.0, 15.0 + 1.0 * (level - 1)])
		var wading := _enemy(p, 5.0)
		_world.enemies.pos[wading] = _on_ground(_world.enemies.pos[wading])
		_run(p, 0.6)
		_check("... and whoever wades in it is slowed as the level says", Effects.stacks(_world, {"kind": "enemy", "id": wading}, "sea_drag"), level - 1)
		_world.enemies.clear()
		_world.events.clear()
	var stats := func(level: int) -> Array:
		var s := _player("ruda", {"ruda_levitation": level}).stats
		return [s.mana_regen, s.move_speed, s.flight_climb].map(func(v: float) -> float: return snappedf(v, 0.01))
	_check("levitation: more mana, faster", [stats.call(1), stats.call(3)], [[4.0, 6.0, 7.2], [4.5, 6.7, 7.2]])


func _check_hoard() -> void:
	var p := _player("ruda", {"ruda_hoard": 3})
	var before := float(p.stats.max_mana)
	p.hp = 1.0
	for round_of in 2:
		for i in 3:
			var e := {"kind": "enemy", "id": _enemy(p, 6.0)}
			Effects.apply(_world, _ref(p), e, "defiled")
			Combat.deal(_world, _ref(p), e, 1.0e6, "magical", 0.0, {"source": "ruda_fire"})
		_run(p, 1.2)
	_check_near("six burnt at 1.75 each with two levels more", float(p.stats.max_mana) - before, 10.0, 0.01)
	_check("... and each of them heals", float(p.hp) - 1.0 >= 6 * 4.0 - 0.01, true)


# --- The machine -----------------------------------------------------------------

func _check_hex() -> void:
	for level: int in [1, 3]:
		var p := _player("hex", {"hex_guns": level, "hex_rail": level, "hex_mortar": level, "hex_leap": level, "hex_overrun": level,
			"hot_swap": level, "surface_grip": level})
		var more := level - 1
		p.mana = p.stats.max_mana
		var e := _enemy(p, 10.0)
		_tick(p, ["twin_guns"])
		_check_near("level %d: a round of the guns" % level, _lost(e), 5.0 + 0.2 * more, 0.01)
		_world.enemies.hp[e] = 1000.0
		_tick(p, ["rail_shot"])
		_check_near("... the rail is back in", float(p.ability_state.rail_shot[1]), 1.6, 0.03)
		_run(p, 0.3)
		_check_near("... it deals", _lost(e), 50.0 + 4.5 * more, 0.01)
		_check_near("... and the guns stay faster for", float(p.effects[Effects.index_of("overdrive")][0]), minf(2.0 + 0.55 * more, 3.1), 0.1)
		_world.enemies.clear()

		p.mana = p.stats.max_mana
		_ground(p)
		p.pitch = -0.25
		var at := _world.zone_point(_ref(p), 45.0)
		var close := _enemy(p, 5.0)
		var aside := _enemy(p, 5.0)
		_world.enemies.pos[close] = at + Vector3(1.0, 0.0, 0.0)
		_world.enemies.pos[aside] = _on_ground(at + Vector3(5.5, 0.0, 0.0))
		_tick(p, ["mortar_shot"])
		_check_near("... the mortar is back in", float(p.ability_state.mortar_shot[1]), 6.0, 0.05)
		var slowed := 0.0
		for i in 240:
			_tick(p)
			slowed = maxf(slowed, _effect_time(close, "slow"))
			if _lost(close) > 0.0:
				break
		_check_near("... its shell deals", _lost(close), 30.0 + 3.5 * more, 0.01)
		_check("... as far as the level says", _lost(aside) > 0.0, level > 1)
		_check_near("... and slows for", slowed, 1.2 + 0.25 * more, 0.05)
		_world.enemies.clear()

		p = _player("hex", {"hex_leap": level, "hex_overrun": level, "hex_guns": 1})
		p.mana = p.stats.max_mana
		p.position.y += 40.0  # nothing in the way
		var from := p.position
		_tick(p, ["wall_leap"])
		p.position = from
		var gone := 0.0
		while SurfaceWalk.leaping(p.motor) and gone < 40.0:
			from = p.position
			_step(p)
			gone += from.distance_to(p.position)
		_check_near("... the lunge goes", gone, 14.4 + 1.8 * more, 1.0)
		_check_near("... and is back in", Abilities.cooldown_of(Content.abilities.wall_leap, {}, p.level_of("wall_leap")), 4.0, 0.001)
		p = _player("hex", {"hex_overrun": level})
		p.mana = p.stats.max_mana
		var by := _enemy(p, 4.0)
		var off := _enemy(p, 6.5)
		_tick(p, ["overrun"])
		_check_near("... the stomp is back in", float(p.ability_state.overrun[1]), 30.0 - 1.5 * more, 0.05)
		_run(p, 1.0)
		_check_near("... it deals", _lost(by), 30.0 + 12.5 * more, 0.01)
		_check("... that far", _lost(off) > 0.0, level > 1)
		_check_near("... the rotary turret stays", float(p.effects[Effects.index_of("rotary")][0]), 5.0, 1.0)
		_world.enemies.clear()
		var shot := _enemy(p, 10.0)
		_tick(p, ["twin_guns"])
		_run(p, 0.12)
		var rounds := _lost(shot) / (2.0 + 0.4 * more)
		# Three rounds, each harder than the last: every one breaks the armor a little more.
		_check_near("... and its rounds hurt as its own level says", rounds, 3.94, 0.05)
		_world.enemies.clear()
	var speed := func(level: int) -> float: return _player("hex", {"surface_grip": level}).stats.move_speed_pct
	_check("the legs run faster", [speed.call(1), speed.call(3)], [20.0, 34.0])
	var up := _player("hex", {"surface_grip": 3})
	var hung := SurfaceWalk.fresh()
	hung[SurfaceWalk.NORMAL] = Vector3.RIGHT
	up.motor.grip = hung
	var target := _enemy(up, 10.0)
	Combat.deal(_world, _ref(up), {"kind": "enemy", "id": target}, 100.0, "pure", 0.0, {})
	_check_near("... and hit harder from a wall", _lost(target), 115.0, 0.1)
	_world.enemies.clear()
	_check_hex_new()


## What starts at 0: the shot through, the rail's bonus and its mark, the shield of a leap.
func _check_hex_new() -> void:
	var p := _player("hex", {"hex_guns": 3, "hex_rail": 3, "hex_leap": 3})
	var near := _enemy(p, 10.0)
	var far := _enemy(p, 16.0)
	_tick(p, ["twin_guns"])
	_check_near("the guns go through to the one behind", _lost(far), 5.4 * 0.15, 0.01)
	_world.enemies.hp[near] = 1000.0
	_world.enemies.hp[far] = 1000.0
	_tick(p, ["rail_shot"])
	_run(p, 0.3)
	_check_near("the rail's second body takes more", _lost(far) - _lost(near), 59.0 * 0.35, 0.01)
	_world.enemies.hp[near] = 1000.0
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": near}, 100.0, "pure", 0.0, {})
	_check_near("... and the marked take more from everything", _lost(near), 108.0, 0.1)
	_world.enemies.clear()
	_tick(p, ["wall_leap"])
	_check_near("a leap puts up a shield", p.barrier.reduce(func(sum: float, v: float) -> float: return sum + v, 0.0), 10.0, 0.01)


## An ability in the hands of an enemy has its level too.
func _check_enemy() -> void:
	var id: int = _world.enemies.spawn("spider", SKY, {"hex_rail": 3}, 250.0)
	_check("the level of an enemy's ability", [_world.ref_level({"kind": "enemy", "id": id}, "rail_shot"),
		_world.ref_level({"kind": "enemy", "id": id}, "dash"), _world.ref_level({"kind": "none", "id": 0}, "dash")], [3, 1, 1])


# --- Which of them grow ------------------------------------------------------------

## A level is only offered where it makes something better (Builds.grows).
func _check_offered() -> void:
	for hero: String in HEROES:
		var p := _player(hero)
		var open := func() -> Array: return Content.items.keys().filter(func(id: String) -> bool: return _world.builds.grows(p, Content.items[id]))
		var mine: Array = p.items.keys().filter(func(id: String) -> bool: return (id != "skill_jump" or hero != "ruda"))
		var got: Array = open.call()
		got.sort()
		mine.sort()
		_check("%s: everything he has, and nothing else" % hero, got, mine)
	var full := _player("navij", {"skill_jump": 21, "skill_sprint": 21, "skill_slide": 21, "skill_dash": 21, "ghost_grasp": FAR, "spear": FAR})
	# The other movement skills and the grasp have a number without an end.
	_check("what has reached its last number is left out", ["skill_jump", "skill_sprint", "skill_slide", "skill_dash",
		"ghost_grasp", "spear"].map(func(id: String) -> bool: return _world.builds.grows(full, Content.items[id])),
		[false, true, true, true, true, true])
	_check("chests know nothing of them", _world.pickups.place("spear", full.position), -1)
	for i in DRAWS:
		var id := _world.objects.roll_item("", {"white": 1.0, "green": 1.0, "red": 1.0}, [], full)
		if (Content.items[id] as ItemDef).pack == "innate":
			_check("... and never draw one", id, "")
			return
	_check("... and never draw one", true, true)


# --- What the player reads -----------------------------------------------------------

func _check_words() -> void:
	var p := _player("navij", {"spear": 2, "ghost_tide": 2, "skill_jump": 2, "ghostliness": 2})
	var said := func(id: String, hero := {}) -> String:
		return Describe.short(Content.items[id], int(p.items[id]), hero).replace("\u00a0", " ")
	var spear: String = said.call("spear")
	_check("picking it up says what has risen", ["Урон 60 → 63" in spear, "Молния полного заряда 40 → 45" in spear,
		"Время полного заряда" in spear, "Мана за попадание" in spear], [true, true, true, true])
	_check("... with the damage bonus of who took it", said.call("spear", {"damage_pct": 50.0}).begins_with("Урон 90 → 94.5"), true)
	_check("... a passive", said.call("ghost_tide"),
		"Максимум маны 0 → 10 · Бонус скорости 25 → 35% · Бонус скорости атаки 25 → 32.5% · Шанс крита 30 → 37.5% · Мана, нужная для бонуса 30 → 22.5%")
	_check("... a movement skill", said.call("skill_jump"), "Высота прыжка 1.5 → 2.1 м · Скорость в воздухе 0 → 17.5%")
	_check("... its own numbers", said.call("ghostliness"),
		"Снижение физической защиты 10 → 11.5% · Снижение магической защиты 0 → 1.5% · Замедление за заряд 0 → 2%")
	var tip := HoverTip.of_ability(Content.abilities.spear_throw, p.items)
	_check("the tip has the level", tip.level, 2)
	_check("... the numbers of now", "Урон 63" in tip.stats, true)
	_check("... and those of the next", [Array(tip.upgrades).size(), "Урон: 63 → 66 (+3 за уровень)" in Array(tip.upgrades),
		"Молния полного заряда: 45 → 50 (+5 за уровень)" in Array(tip.upgrades)], [5, true, true])
	var grasp := HoverTip.of_ability(Content.abilities.ghost_grasp, {"ghost_grasp": 3}, {"cooldown_pct": -20.0})
	_check("the cooldown with the cards that shorten it", [grasp.cooldown, "Перезарядка: 14.8 с → 14.2 с (-0.6 с за уровень)" in Array(grasp.upgrades)], [14.8, true])
	_check("at its end a number is left out", Array(HoverTip.of_ability(Content.abilities.ghost_grasp, {"ghost_grasp": 50}).upgrades),
		["Урон сдавливания: 294 → 300 (+6 за уровень)"])
	var beam := HoverTip.of_ability(Content.abilities.artery, {"ruda_beam": 2})
	_check("a beam tells a second, not a pulse", Array(beam.upgrades)[0], "Урон: 53 → 56 (+3 за уровень)")
	_check("the text of a passive has the numbers of now", "на 11.5%" in HoverTip.of_skill(Content.items.ghostliness, 2).about, true)
	_check("... and no growth inside it", "за копию" in HoverTip.of_skill(Content.items.ghostliness, 2).about, false)


func _check_saved() -> void:
	var p := _player("hex", {"hex_rail": 4, "hot_swap": 2})
	var state := p.save_state()
	var back := _player("navij")
	back.restore_state(state)
	_check("a saved player has his abilities' levels", [back.level_of("rail_shot"), back.items.hot_swap], [4, 2])


# --- Helpers ---------------------------------------------------------------------------

## A player of this character high in the air. levels: item id -> copies, 0 takes it away.
func _player(character: String, levels: Dictionary = {}) -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "T%d" % _peers, false, SKY + Vector3(_peers % 5 * 60.0, 0.0, 0.0))
	_world.set_character(p, character)
	for id: String in levels:
		if levels[id] > 0:
			p.items[id] = levels[id]
		else:
			p.items.erase(id)
	p.recompute_stats()
	p.stats["crit_chance"] = 0.0
	p.mana = p.stats.max_mana
	p.yaw = 0.0
	p.pitch = 0.0
	return p


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


## Puts a player on the ground near the middle of the map.
func _ground(p: Player) -> void:
	p.position = _on_ground(Vector3.ZERO)
	p.velocity = Vector3.ZERO
	p.motor["grounded"] = true


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, _world.level.height_at(at.x, at.z), at.z)


## A spider with a thousand health `ahead` of the player, at the height of his eyes.
func _enemy(p: Player, ahead: float) -> int:
	var id: int = _world.enemies.spawn("spider", p.position, {}, 100.0)
	_world.enemies.pos[id] = p.eye() + Vector3(0.0, -0.35, -ahead)
	_world.enemies.vel[id] = Vector3.ZERO
	_world.enemies.hp[id] = 1000.0
	_world.enemies.stats[id].armor = 0.0
	return id


func _lost(id: int) -> float:
	return 1000.0 - _world.enemies.hp[id]


func _effect_time(id: int, effect: String) -> float:
	var e: int = Effects.index_of(effect)
	return _world.enemies.fx_time[id * _world.enemies._fx_n + e] if Effects.stacks(_world, {"kind": "enemy", "id": id}, effect) > 0 else 0.0


func _events(kind: String) -> Array:
	return _world.events.filter(func(e: Array) -> bool: return e[0] == kind).map(func(e: Array) -> Array: return e.slice(1))


## A tick of the server with these abilities held; the player stays where he is.
func _tick(p: Player, abilities: Array = [], move := Vector2.ZERO) -> void:
	var at := p.position
	_step(p, abilities, move)
	p.position = at
	p.velocity = Vector3.ZERO


## The same, and he goes where it takes him.
func _step(p: Player, abilities: Array = [], move := Vector2.ZERO) -> void:
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, move.x, move.y, p.yaw, p.pitch, 0,
		abilities.map(func(id: String) -> int: return Abilities.index_of(id)), 0])
	p.server_tick(DT)
	p.stats["crit_chance"] = 0.0
	_world._run_delayed(DT)
	_world.run_time += DT
	_world.tick += 1
	if _world.tick % 2 == 0:
		_world.projectiles.step(DT * 2.0)
		_world.thrown.step(DT * 2.0)


func _run(p: Player, seconds: float, abilities: Array = []) -> void:
	for i in roundi(seconds / DT):
		_tick(p, abilities)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	if not ok and got is Array and want is Array and got.size() == want.size():
		ok = range(want.size()).all(func(i: int) -> bool:
			return got[i] == want[i] or (got[i] is float and want[i] is float and is_equal_approx(got[i], want[i])))
	elif not ok and got is float and want is float:
		ok = is_equal_approx(got, want)
	print("%s %s%s" % ["  ok  " if ok else "FAILED", what, "" if ok else " (got %s, want %s)" % [got, want]])
	if not ok:
		_failed += 1


func _check_near(what: String, got: float, want: float, tolerance: float) -> void:
	var ok := absf(got - want) <= tolerance
	print("%s %s (%.3f, want %.3f)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
