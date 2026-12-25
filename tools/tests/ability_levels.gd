extends Node
## The levels of the inborn abilities on a real server-side World: what a further copy raises for every hero, where a number
## stops, that server and client read the same ones, that nothing but numbers grows, and how copies are found: chests give
## them only to who has the first, nobody else can take them, and the HUD says what has risen. Exits with code 1 if a check
## fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ability_levels.gd

const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
const HEROES := ["navij", "ruda", "hex"]
const DRAWS := 4000
## Copies no player will ever find: every number with an end has to have reached it.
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
			_check_passives, _check_ruda, _check_hoard, _check_hex, _check_enemy, _check_draws, _check_terminal, _check_taking,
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
			_check("%s: %s can be found again" % [hero, id], float(Content.rarities[def.duplicates].weight) > 0.0 if def.duplicates != "" else false, true)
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
				var better: bool = (def.upgrade(name, 2) < def.upgrade(name, 1)) == (name in ["cooldown", "reload"])
				_check("%s: %s gets better" % [id, name], better, true)
				if "damage" not in name and name != "burn":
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
		_check_near("level %d: a spear deals" % level, _lost(e), 60.0 + 12.0 * (level - 1), 0.01)
		_check("... one of them, as ever", p.ability_state.spear_throw[WeaponDef.TOP], 1)
		_world.enemies.clear()
		_run(p, 6.0)
		_tick(p, ["spear_throw"])
		var longest := 0.0
		for i in 60:
			_tick(p)
			longest = maxf(longest, float(p.ability_state.spear_throw[WeaponDef.RELOAD]))
		_check_near("... its reload takes", longest, 3.0 - 0.2 * (level - 1), 0.03)
	_check("however high the level, it has the time to fly back", def.reload_at(FAR) >= def.weapon.recall_at(def.reload_at(FAR)), true)
	_check_near("... all of it", def.weapon.recall_at(def.reload_at(FAR)), def.weapon.recall_at(), 0.001)


func _check_bolt() -> void:
	for level: int in [1, 4]:
		var p := _player("navij", {"ghost_hand": level, "ghostliness": 0})
		p.mana = p.stats.max_mana
		var first := _enemy(p, 10.0)
		var beside := _enemy(p, 10.0)
		_world.enemies.pos[beside].x += 9.5  # past the leap of the first level
		_tick(p, ["hand_bolt"])
		_check_near("level %d: the bolt is ready again in" % level, float(p.ability_state.hand_bolt[1]), 0.5 - 0.02 * (level - 1), 0.02)
		_run(p, 0.4)
		_check_near("... it deals", _lost(first), 40.0 + 8.0 * (level - 1), 0.01)
		_check_near("... along the chain, as far as it leaps", _lost(beside), 0.0 if level == 1 else 32.0, 0.01)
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
		_check_near("level %d: the grasp comes back in" % level, float(p.ability_state.ghost_grasp[1]), 20.0 - 1.5 * (level - 1), 0.05)
		var seen: Array = _events("grasp")[0]
		_check("... the clients draw it as wide and as long", [seen[1], seen[2]], [14.0 + 1.5 * (level - 1), 5.0 + 0.5 * (level - 1)])
		for i in 90:
			if Effects.stacks(_world, {"kind": "enemy", "id": inside}, "grasped") == 0:
				_tick(p)
		var held := _effect_time(inside, "grasped")
		_check_near("... it holds", held, GhostGrasp.CLOSE + 5.0 + 0.5 * (level - 1), 0.05)
		_check("... and reaches as far", Effects.stacks(_world, {"kind": "enemy", "id": edge}, "grasped"), 0 if level == 1 else 1)
		_world.enemies.clear()
		_world.events.clear()


## The dash goes further in the same time, on the server and in the prediction alike: both run this very code.
func _check_dash() -> void:
	for level: int in [1, 3]:
		var p := _player("navij", {"skill_dash": level})
		p.mana = p.stats.max_mana
		var from := p.position
		_tick(p, ["dash"], Vector2(0.0, -1.0))
		_check_near("level %d: the strafe is back in" % level, float(p.ability_state.dash[1]), 3.0 - 0.2 * (level - 1), 0.03)
		var speed := (p.motor["burst_vel"] as Vector3).length()
		_check_near("... it carries", speed * 0.18, 5.4 + 0.6 * (level - 1), 0.01)
		_check_near("... in the same time", float(p.motor["burst_time"]), 0.18, 0.02)
		_check("... from where he stood", from.is_finite(), true)


func _check_passives() -> void:
	var stat := func(items: Dictionary, id: String) -> float: return _player("navij", items).stats[id]
	_check("jumps higher", [1, 3].map(func(n: int) -> float: return stat.call({"skill_jump": n}, "jump_height")), [1.5, 2.1])
	_check("runs faster", [1, 3].map(func(n: int) -> float: return stat.call({"skill_sprint": n}, "sprint_pct")), [0.0, 10.0])
	_check("slides longer", [1, 3].map(func(n: int) -> float: return stat.call({"skill_slide": n}, "slide_duration_pct")), [0.0, 30.0])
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
	_check("the tide rises", [tide.call(1, 1.0), tide.call(3, 1.0)], [[25.0, 25.0, 30.0], [33.0, 35.0, 42.0]])
	_check("... and still ebbs with the mana", tide.call(3, 0.3), [0.0, 0.0, 0.0])
	var p := _player("navij", {"ghostliness": 3})
	var e := _enemy(p, 10.0)
	Combat.deal(_world, _ref(p), {"kind": "enemy", "id": e}, 5.0, "pure", 0.0)
	_check_near("a stack of ghostliness takes more resistance", _world.enemies.fx_resist[e], -14.0, 0.01)
	_check_near("... for longer", _effect_time(e, "ghostly"), 24.0, 0.05)
	for i in 4:
		Combat.deal(_world, _ref(p), {"kind": "enemy", "id": e}, 5.0, "pure", 0.0)
	_check("... three at most, as before", Effects.stacks(_world, {"kind": "enemy", "id": e}, "ghostly"), 3)


# --- The mage --------------------------------------------------------------------

func _check_ruda() -> void:
	var beam: AbilityDef = Content.abilities.artery
	for level: int in [1, 3]:
		var p := _player("ruda", {"ruda_beam": level, "ruda_fire": level, "ruda_sea": level, "ruda_defilement": level})
		_world.run_time += 60.0  # the sea of the one before is gone: it would burn too
		var share := 0.2 * float(p.stats.max_mana)
		var e := _enemy(p, 32.0)
		var pulse := 0.0  # the first: those after it meet a defiled body
		for i in 21:
			_tick(p, ["artery"])
			if pulse == 0.0:
				pulse = _lost(e)
		_check("level %d: the beam at 32 m" % level, pulse > 0.0, level > 1)
		if level > 1:
			_check_near("... deals a second", pulse * 10.0, 30.0 + 8.0 * (level - 1) + share, 0.6)
			_check_near("... defiles for longer", _effect_time(e, "defiled"), 10.0, 0.5)
			_check_near("... and more", _world.enemies.fx_magic_resist[e], -13.0, 0.01)
		_ground(p)
		p.mana = p.stats.max_mana
		_check("... the clients draw it as long", beam.weapon_reach(level), 30.0 + 2.0 * (level - 1))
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
		_check_near("... it deals", first, 15.0 + 3.0 * (level - 1), 0.01)
		_check("... that far", _lost(far) > 0.0, level > 1)
		var burn: int = Effects.index_of("burn")
		_check_near("... and leaves a burning so strong", _world.enemies.fx_power[near * _world.enemies._fx_n + burn], 2.0 * (1.0 + 0.2 * (level - 1)), 0.01)
		_world.enemies.clear()
		_world.events.clear()
		_run(p, 1.0)
		_tick(p, ["blood_sea"])
		_check_near("level %d: the sea is back in" % level, float(p.ability_state.blood_sea[1]), 45.0 - 3.0 * (level - 1), 0.05)
		_run(p, 0.7)
		var sea: Array = _events("vfx").filter(func(v: Array) -> bool: return v[0] == "ruda_sea")[0]
		_check("... as wide and as long", [sea[2].radius, sea[2].duration], [18.0 + 1.5 * (level - 1), 15.0 + 1.5 * (level - 1)])
		_world.events.clear()
	var stats := func(level: int) -> Array:
		var s := _player("ruda", {"ruda_levitation": level}).stats
		return [s.mana_regen, s.move_speed, s.flight_climb].map(func(v: float) -> float: return snappedf(v, 0.01))
	_check("levitation: more mana, faster", [stats.call(1), stats.call(3)], [[4.0, 6.0, 7.2], [5.2, 6.5, 8.0]])


func _check_hoard() -> void:
	var p := _player("ruda", {"ruda_hoard": 3})
	var before := float(p.stats.max_mana)
	for round_of in 2:
		for i in 3:
			var e := {"kind": "enemy", "id": _enemy(p, 6.0)}
			Effects.apply(_world, _ref(p), e, "defiled")
			Combat.deal(_world, _ref(p), e, 1.0e6, "magical", 0.0, {"source": "ruda_fire"})
		_run(p, 1.2)
	_check_near("six burnt at 1.5 each, nothing lost on the way", float(p.stats.max_mana) - before, 9.0, 0.01)


# --- The machine -----------------------------------------------------------------

func _check_hex() -> void:
	for level: int in [1, 3]:
		var p := _player("hex", {"hex_guns": level, "hex_rail": level, "hex_mortar": level, "hex_leap": level, "hex_overrun": level,
			"hot_swap": level, "surface_grip": level})
		var more := level - 1
		p.mana = p.stats.max_mana
		var e := _enemy(p, 10.0)
		_tick(p, ["twin_guns"])
		_check_near("level %d: a round of the guns" % level, _lost(e), 9.0 + 1.8 * more, 0.01)
		_world.enemies.hp[e] = 1000.0
		_tick(p, ["rail_shot"])
		_check_near("... the rail is back in", float(p.ability_state.rail_shot[1]), 1.6 - 0.08 * more, 0.03)
		_run(p, 0.3)
		_check_near("... it deals", _lost(e), 70.0 + 14.0 * more, 0.01)
		_check_near("... and the guns stay faster for", float(p.effects[Effects.index_of("overdrive")][0]), 3.0 + 0.5 * more, 0.3)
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
		_check_near("... the mortar is back in", float(p.ability_state.mortar_shot[1]), 6.0 - 0.4 * more, 0.05)
		var slowed := 0.0
		for i in 240:
			_tick(p)
			slowed = maxf(slowed, _effect_time(close, "slow"))
			if _lost(close) > 0.0:
				break
		_check_near("... its shell deals", _lost(close), 60.0 + 12.0 * more, 0.01)
		_check("... as far as the level says", _lost(aside) > 0.0, level > 1)
		_check_near("... and slows for", slowed, 3.0 + 0.3 * more, 0.05)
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
		_check_near("... the lunge goes", gone, 14.4 + 1.2 * more, 1.0)
		_check_near("... and is back in", Abilities.cooldown_of(Content.abilities.wall_leap, {}, p.level_of("wall_leap")), 4.0 - 0.25 * more, 0.001)
		p = _player("hex", {"hex_overrun": level})
		p.mana = p.stats.max_mana
		var by := _enemy(p, 5.0)
		var off := _enemy(p, 7.8)
		_tick(p, ["overrun"])
		_check_near("... the stomp is back in", float(p.ability_state.overrun[1]), 30.0 - 2.0 * more, 0.05)
		_run(p, 1.0)
		_check_near("... it deals", _lost(by), 60.0 + 12.0 * more, 0.01)
		_check("... that far", _lost(off) > 0.0, level > 1)
		_check_near("... the rotary turret stays", float(p.effects[Effects.index_of("rotary")][0]), 7.0 + more, 1.0)
		_world.enemies.clear()
		var shot := _enemy(p, 10.0)
		_tick(p, ["twin_guns"])
		_run(p, 0.12)
		var rounds := _lost(shot) / (7.0 + 1.4 * more)
		# Three rounds, each harder than the last: every one breaks the armor a little more.
		_check_near("... and its rounds hurt as its own level says", rounds, 3.94, 0.05)
		_world.enemies.clear()
	var speed := func(level: int) -> float: return _player("hex", {"surface_grip": level}).stats.move_speed_pct
	_check("the legs run faster", [speed.call(1), speed.call(3)], [40.0, 48.0])
	var up := _player("hex", {"surface_grip": 3})
	var hung := SurfaceWalk.fresh()
	hung[SurfaceWalk.NORMAL] = Vector3.RIGHT
	up.motor.grip = hung
	var target := _enemy(up, 10.0)
	Combat.deal(_world, _ref(up), {"kind": "enemy", "id": target}, 100.0, "pure", 0.0, {})
	_check_near("... and hit harder from a wall", _lost(target), 135.0, 0.1)


## An ability in the hands of an enemy has its level too.
func _check_enemy() -> void:
	var id: int = _world.enemies.spawn("spider", SKY, {"hex_rail": 3}, 250.0)
	_check("the level of an enemy's ability", [_world.ref_level({"kind": "enemy", "id": id}, "rail_shot"),
		_world.ref_level({"kind": "enemy", "id": id}, "dash"), _world.ref_level({"kind": "none", "id": 0}, "dash")], [3, 1, 1])


# --- Finding them ------------------------------------------------------------------

func _check_draws() -> void:
	var white := {"white": 1.0}
	for hero: String in HEROES:
		var p := _player(hero)
		var got := {}
		for i in DRAWS:
			var id := _world.objects.roll_item("small", {"white": 80.0, "green": 18.0, "red": 2.0}, [], p)
			if (Content.items[id] as ItemDef).pack == "innate":
				got[id] = int(got.get(id, 0)) + 1
		var strange := got.keys().filter(func(id: String) -> bool: return not p.items.has(id))
		_check("%s: only what he has comes again" % hero, strange, [])
		var share := 0.0
		for n: int in got.values():
			share += 100.0 * n / DRAWS
		_check("... as often as a card of any other pack (%.1f%%)" % share, absf(share - 100.0 / _packs()) < 3.0, true)
		var reds := {}
		for i in 400:
			var id := _world.objects.roll_item("rare", {"red": 1.0}, [], p)
			if (Content.items[id] as ItemDef).pack == "innate":
				reds[id] = true
		var special: Array = p.items.keys().filter(func(id: String) -> bool:
			var ability: AbilityDef = Content.abilities.get((Content.items[id] as ItemDef).ability)
			return ability != null and ability.special)
		_check("... from a red chest the special alone", reds.keys(), special)
	var ruda := _player("ruda")
	var full := _player("navij", {"skill_jump": 11, "skill_sprint": 11, "skill_slide": 11, "skill_dash": 11})
	var seen := {}
	for i in DRAWS:
		seen["ruda " + _world.objects.roll_item("", white, [], ruda)] = true
		seen["full " + _world.objects.roll_item("", white, [], full)] = true
	_check("the jump of one that flies is not worth a copy", seen.has("ruda skill_jump"), false)
	_check("what has reached its last copy stays away", ["skill_jump", "skill_sprint", "skill_slide", "skill_dash"].filter(
		func(id: String) -> bool: return seen.has("full " + id)), [])
	_check("... the rest still comes", seen.has("full spear") and seen.has("full ghost_hand"), true)


## Without a player (the terminal) whatever anybody here has may come, for the price of the rarity it is drawn by.
func _check_terminal() -> void:
	for p: Player in _world.players.values():
		p.items.clear()
	var draw := func() -> Dictionary:
		var got := {}
		for i in DRAWS:
			var id := _world.objects.roll_item("", {"white": 1.0}, [])
			if (Content.items[id] as ItemDef).pack == "innate":
				got[id] = true
		return got
	_check("nobody has any: none", (draw.call() as Dictionary).size(), 0)
	_player("ruda")
	_player("hex")
	var got: Dictionary = draw.call()
	_check("what the two have, and not the spear", [got.has("ruda_beam"), got.has("hex_guns"), got.has("spear")], [true, true, false])
	_check("drawn and paid for as", ["spear", "ghost_tide", "ruda_sea", "armor_plate"].map(
		func(id: String) -> String: return (Content.items[id] as ItemDef).drawn_as()), ["white", "green", "red", Content.items.armor_plate.rarity])


func _check_taking() -> void:
	var navij := _player("navij")
	var ruda := _player("ruda")
	_check("it may lie on the ground", _world.pickups.place("spear", navij.position) >= 0, true)
	_check("... what is given at once may not", _world.pickups.place("ruda_hoarded", navij.position), -1)
	var entry: Dictionary = _world.pickups.list.values()[-1]
	_world.events.clear()
	_check("another hero cannot take it", [_world.pickups.take(ruda, entry), ruda.items.has("spear")], [false, false])
	_check("... and is told why", _events("msg").map(func(e: Array) -> Array: return [e[0], e[1]]), [[ruda.peer_id, "HUD_ITEM_CHARACTER"]])
	_check("its owner can", [_world.pickups.take(navij, entry), navij.items.spear, navij.level_of("spear_throw")], [true, 2, 2])
	_check("... once", _world.pickups.list.has(entry.id), false)
	_check("he cannot drop it again", Pickups.can_drop("navij", "spear"), false)
	_check("nor pass it on", _world.pass_item(navij, ruda, "spear"), false)
	_check("the shop refuses it to others too", [_world.take_refusal(ruda, "spear"), _world.take_refusal(navij, "spear")], ["HUD_ITEM_CHARACTER", ""])
	_check("a mod may give anything", [_world.give_item(ruda, "spear"), ruda.ability_state.has("spear_throw")], [1, true])
	var jump := _player("navij", {"skill_jump": 11})
	_check("no more than the most", [_world.give_item(jump, "skill_jump"), _world.take_refusal(jump, "skill_jump")], [0, "HUD_ITEM_MAX"])
	# A chest throws it out like any other card.
	var chest: Dictionary = {}
	for o: Dictionary in _world.objects.list.values():
		if MapObjects.def_of(o).group == "chest" and not o.used:
			chest = o
	var without := Content.items.values().filter(func(d: ItemDef) -> bool: return d.id != "ghost_grasp").map(func(d: ItemDef) -> String: return d.id)
	_check("the only thing left to draw", _world.objects.roll_item("", {"red": 1.0}, without, navij), "ghost_grasp")
	var lying := _world.pickups.list.size()
	var only := func(ctx: Dictionary) -> void: ctx.item = "ghost_grasp"
	Hooks.on("chest.roll", only)
	_world.objects._reward_item(MapObjects.def_of(chest), {"red": 1.0}, chest, navij)
	Hooks.off("chest.roll", only)
	_check("it flies out of the chest, not into the pocket", [_world.pickups.list.size() - lying, navij.items.ghost_grasp], [1, 1])


# --- What the player reads -----------------------------------------------------------

func _check_words() -> void:
	var p := _player("navij", {"spear": 2, "ghost_tide": 2, "skill_jump": 2, "ghostliness": 2})
	var said := func(id: String, hero := {}) -> String:
		return Describe.short(Content.items[id], int(p.items[id]), hero).replace("\u00a0", " ")
	_check("picking it up says what has risen", said.call("spear"),
		"Урон 60 → 72 · Перезарядка 3 → 2.8 с · Молния полного заряда 40 → 48 · Урон по цепи 20 → 24")
	_check("... with the damage bonus of who took it", said.call("spear", {"damage_pct": 50.0}).begins_with("Урон 90 → 108"), true)
	_check("... a passive", said.call("ghost_tide"), "Бонус скорости 25 → 29% · Бонус скорости атаки 25 → 30% · Шанс крита 30 → 36%")
	_check("... a movement skill", said.call("skill_jump"), "Высота прыжка 1.5 → 1.8 м")
	_check("... its own numbers", said.call("ghostliness"), "Снижение физической защиты 10 → 12% · Длительность 20 → 22 с")
	var tip := HoverTip.of_ability(Content.abilities.spear_throw, p.items)
	_check("the tip has the level", tip.level, 2)
	_check("... the numbers of now", ["Урон 72" in tip.stats, "Перезарядка 2.8 с" in tip.stats], [true, true])
	_check("... and those of the next", Array(tip.upgrades), ["Урон: 72 → 84 (+12 за уровень)", "Перезарядка: 2.8 с → 2.6 с (-0.2 с за уровень)",
		"Молния полного заряда: 48 → 56 (+8 за уровень)", "Урон по цепи: 24 → 28 (+4 за уровень)"])
	var grasp := HoverTip.of_ability(Content.abilities.ghost_grasp, {"ghost_grasp": 3}, {"cooldown_pct": -50.0})
	_check("the cooldown with the cards that shorten it", [grasp.cooldown, "Перезарядка: 8.5 с → 7.75 с (-0.75 с за уровень)" in Array(grasp.upgrades)], [8.5, true])
	_check("at its end a number is left out", Array(HoverTip.of_ability(Content.abilities.ghost_grasp, {"ghost_grasp": 50}).upgrades), [])
	var beam := HoverTip.of_ability(Content.abilities.artery, {"ruda_beam": 2})
	_check("a beam tells a second, not a pulse", Array(beam.upgrades)[0], "Урон: 38 → 46 (+8 за уровень)")
	_check("the text of a passive has the numbers of now", "на 12%" in HoverTip.of_skill(Content.items.ghostliness, 2).about, true)
	_check("... and no growth inside it", "за копию" in HoverTip.of_skill(Content.items.ghostliness, 2).about, false)


func _check_saved() -> void:
	var p := _player("hex", {"hex_rail": 4, "hot_swap": 2})
	var state := p.save_state()
	var back := _player("navij")
	back.restore_state(state)
	_check("a saved player has his levels", [back.level_of("rail_shot"), back.items.hot_swap], [4, 2])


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


## Packs a chest draws from.
func _packs() -> int:
	return Content.pack_weights([]).values().filter(func(w: float) -> bool: return w > 0.0).size()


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
