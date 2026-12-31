extends Node
## The shard of a dead star (Variations, mods/core/dead_star.gd) on a real server-side World: it turns an inborn ability
## into another working of it, with its level, its key and its place; and every one of those workings, five for each
## ability of every hero, does something to the enemies or to its owner, deals what its text says and grows. That a boss
## leaves the shards is boss_fights.gd's. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/dead_star.gd
##   [--hero=navij|ruda|hex|toll] [--only=id,id]

const Toll := preload("res://mods/core/toll.gd")
const SKY := Vector3(0.0, 300.0, 0.0)
const DT := 1.0 / 60.0
const HEROES := ["navij", "ruda", "hex", "toll"]
const EACH := 5
## Copies no player will ever have: every number with an end has to have reached it.
const FAR := 200
const HP := 100000.0
## What enemies stand round the hero while an ability is tried: metres ahead and to the side.
const CROWD: Array[Vector2] = [Vector2(2.6, 0.6), Vector2(4.0, 0.0), Vector2(7.0, 1.5), Vector2(10.0, 0.0), Vector2(14.0, -1.0), Vector2(6.0, -4.0),
	Vector2(-4.0, 2.0)]

var _world: World
var _frames := 0
var _failed := 0
var _checked := 0
var _peers := 1
var _only: PackedStringArray = []
var _hero := ""
## Whether there is a wall to hang on (_hanging_run), and how he goes along it.
var _wall := false
var _along := Vector3.ZERO
## What the hero under test has dealt with each item or ability: id -> the amounts before the target's defences.
var _dealt: Dictionary = {}
var _stage: Node3D


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Net.args["settings"] = "user://dead_star.cfg"
	Settings.load_file()
	Mods.load_all("server")
	_only = str(Net.args.get("only", "")).split(",", false)
	_hero = str(Net.args.get("hero", ""))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_stage = Node3D.new()
	_world.add_child(_stage)
	_world.ready_peers[1] = true  # events are only kept for someone
	Hooks.on("damage.before", func(ctx: Dictionary) -> void:
		if ctx.attacker.kind == "player" and ctx.attacker.id == _peers and ctx.amount < HP:
			(_dealt.get_or_add(str(ctx.tags.get("source", "")), []) as Array).append(ctx.amount), -100)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	for check: Callable in [_check_definitions, _check_prices, _check_words, _check_aboard, _check_change, _check_order, _check_reserve, _check_abilities, _check_rebirth, _check_passives,
			_check_movement]:
		check.call()
		_world.enemies.clear()
		_world.projectiles.clear()
		_world.events.clear()
	print("[test] dead_star: %d checked, %s" % [_checked, "ok" if _failed == 0 else "%d failed" % _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## The inborn items of the heroes that a shard can change.
func _roots() -> Array[String]:
	var out: Array[String] = []
	for hero: String in HEROES:
		var inborn := Content.innate_items(hero)
		inborn.merge((Content.characters[hero] as CharacterDef).items)
		for id: String in inborn:
			if id not in out:
				out.append(id)
	return out


static func _hero_of(root: String) -> String:
	return "toll" if root.begins_with("toll") else "ruda" if root.begins_with("ruda") else ("hex" if root.begins_with("hex") or root in ["surface_grip", "hot_swap"] else "navij")


# --- What there is ---------------------------------------------------------------

func _check_definitions() -> void:
	_check("the base game has no problems", Mods.problems, [])
	var roots := _roots()
	_check("every inborn ability of every hero has five others", roots.filter(func(id: String) -> bool: return Content.variations(id).size() != EACH), [])
	_check("... 29 of them", roots.size(), 29)
	_check("... with one more to spare in the table of effects", Effects.defs().size() < 63, true)
	for root in roots:
		var own: ItemDef = Content.items[root]
		var key: AbilityDef = Content.abilities.get(own.ability)
		for id in Content.variations(root):
			var def: ItemDef = Content.items[id]
			var ability: AbilityDef = Content.abilities.get(def.ability)
			_quiet("%s: is an ability like the one it was" % id, [def.levels, def.rarity, def.pack, def.hidden, def.chest_allowed, def.enemy_allowed, ability != null],
				[true, own.rarity, own.pack, true, false, false, key != null])
			if ability:
				_quiet("%s: on the same key, in the same place" % id, [ability.bind, ability.pad, ability.movement, ability.special, ability.primary, ability.root()],
					[key.bind, key.pad, key.movement, key.special, key.primary, key.id])
				_quiet("%s: it can be used and seen" % id, [ability.use.is_valid(), ability.play.is_valid() or ability.animation != ""], [true, true])
				_quiet("%s: its circle is its radius" % id, ability.zone, float(def.values.radius[0]) if ability.zone > 0.0 and def.values.has("radius") else ability.zone)
			var better := 0
			for name: String in def.values:
				var one := def.value(name, 1)
				var some := def.value(name, 9)
				better += int(not is_equal_approx(one, some))
				if name in ["cooldown", "reload", "delay", "mana_cost", "rest"] or id == "swap_inverse" and name == "count" or id == "sprint_rush" and name == "time":
					_quiet("%s: %s gets shorter" % [id, name], some <= one, true)
				else:
					_quiet("%s: %s gets no worse" % [id, name], some >= one, true)
				if name in ["count", "jumps"]:
					_quiet("%s: %s is a whole one" % [id, name], some, floorf(some))
				if name in ["radius", "range", "cooldown", "reload", "stun_time", "time", "distance"]:
					_quiet("%s: %s stops" % [id, name], def.value(name, FAR), def.value(name, FAR + 1))
			_quiet("%s: a level raises something" % id, better > 0 or not def.growth.is_empty(), true)


## Those that say themselves what they give up; the others that work by themselves name a price.
const PAID := ["tide_blood", "lev_ground", "grip_heavy", "field_mire", "field_close", "def_brittle", "def_link", "def_boil", "def_rage",
	"def_pull", "debt_eye"]


func _check_prices() -> void:
	for id: String in PASSIVES:
		var def: ItemDef = Content.items[id]
		_quiet("%s: takes something in return" % id, def.price.is_empty(), id in PAID)
		for stat: String in def.price:
			_quiet("%s: %s is a loss" % [id, stat], float(def.price[stat]) < 0.0, stat not in ["cooldown_pct", "mana_cost_pct"])
			_quiet("%s: %s is the same at every level" % [id, stat], def.gain(stat, 9), def.gain(stat, 1))
			_quiet("%s: %s is told once" % [id, stat], [Describe.price(def) in Describe.item_text(def, 3),
				" ".join(Describe.item_stats(def, 3)).contains(Describe.label(Content.stats[stat].name_key, stat))], [true, false])
	var p := _player("navij", {"skill_jump": 1})
	var health := float(p.stats.max_health)
	_world.variations.vary(p, "skill_jump", "jump_double")
	_check("twenty-five health for two more jumps", [float(p.stats.max_health) - health, p.stats.extra_jumps], [-25.0, 2.0])
	_world.variations.vary(p, "jump_double", "jump_slam")
	_check("... and back with the next one", float(p.stats.max_health), health)
	_away()


func _check_words() -> void:
	for locale: String in ["ru", "en"]:
		TranslationServer.set_locale(locale)
		for root in _roots():
			for id in Content.variations(root):
				var def: ItemDef = Content.items[id]
				var name := Describe.t(def.name_key)
				var text := Describe.item_text(def, 3)
				_quiet("%s %s: has a name and a text" % [locale, id], name == def.name_key or text.contains("ITEM_") or text.contains("UNIT_"), false)
				_quiet("%s %s: every number of it is filled in: %s" % [locale, id, text], text.contains("{") or text.contains("}"), false)
				var ability: AbilityDef = Content.abilities.get(def.ability)
				var lines := Describe.ability_upgrades(ability, {id: 1}) if ability else Describe.skill_upgrades(def, 1)
				var said := " | ".join(lines)
				_quiet("%s %s: a level says what it raises: %s" % [locale, id, said], lines.size() > 0 and not said.contains("UPGRADE_") and not said.contains("STAT_") \
					and not said.contains("UNIT_") and not said.contains("inf") and not said.contains("#"), true)
				if ability:
					_quiet("%s %s: its facts are words" % [locale, id], " | ".join(Describe.fact_parts(ability)).contains("FACT_"), false)
	TranslationServer.set_locale("ru")


# --- What a shard does -------------------------------------------------------------

## The way of a shard to its owner: owed at the boss's death, had once the planet is left, three variations offered.
func _check_aboard() -> void:
	var a := _player("navij")
	var gone := _player("hex")
	gone.alive = false
	_world.saved_players["Away"] = {}
	var info := _world.stages.info
	_world.variations.owe({"dead_star_shard": 1})
	_check("nothing while they are on the planet", [a.items.has("dead_star_shard"), a.owed, a.star_offer.size()],
		[false, {"dead_star_shard": 1}, 0])
	_check("... owed to the fallen and to who is gone for the moment too", [gone.owed, _world.saved_players.Away.owed],
		[{"dead_star_shard": 1}, {"dead_star_shard": 1}])
	var kept := _player("navij")
	kept.restore_state(a.save_state())
	_check("... and kept by who drops out", [kept.owed, kept.owed_stage], [a.owed, a.owed_stage])
	_world.stages.info = info.merged({"stage": int(info.get("stage", 0)) + 1}, true)
	_world.variations.deliver_due()
	_world.variations.deliver_due()
	_world.variations.entered(kept)
	_check("who comes back after the others have left has it at once", [kept.items.get("dead_star_shard"), kept.owed], [1, {}])
	_check("the planet left: exactly one each", [a.items.get("dead_star_shard"), gone.items.get("dead_star_shard"), a.owed],
		[1, 1, {}])
	var offer := a.star_offer.duplicate()
	var open := Variations.open_to(a)
	var roots := offer.map(func(id: String) -> String: return Content.root_of(id))
	_check("three variations are offered, none of them his", [offer.size(), offer.all(func(id: String) -> bool:
		return Content.root_of(id) != id and not a.items.has(id))], [3, true])
	_check("... of three abilities he has", [roots.all(func(id: String) -> bool: return id in open),
		roots[0] != roots[1] and roots[1] != roots[2] and roots[0] != roots[2]], [true, true])
	_world.variations.refresh(a)
	_check("... and stay the same until he has chosen", a.star_offer, offer)
	var back := _player("navij")
	back.restore_state(a.save_state())
	_check("... for who comes back too", back.star_offer, offer)
	var r := RunSave.Reader.new()
	var read := RunSave._player(r, JSON.parse_string(JSON.stringify(RunKeeper.player_entry(a.save_state()))))
	_check("a saved run keeps them", [r.ok, Array(read.star_offer), read.owed], [true, Array(offer), {}])
	var other: String = Content.variations(roots[0]).filter(func(id: String) -> bool: return id not in offer)[0]
	_check("one not offered is not to be had, nor an ability itself", [_world.variations.change(a, other),
		_world.variations.change(a, roots[0]), a.items.get("dead_star_shard")], ["", "", 1])
	var old: Dictionary = JSON.parse_string(JSON.stringify(RunKeeper.player_entry(a.save_state())))
	old.items.erase("dead_star_shard")
	old.star_offer = []
	old["star_change"] = ["spear", "spear_rain"]
	_check("a save in which a shard had made something not yet taken gives the shard back",
		RunSave._player(RunSave.Reader.new(), old).items.get("dead_star_shard"), 1)
	old = JSON.parse_string(JSON.stringify(RunKeeper.player_entry(a.save_state())))
	old.star_offer = ["spear", "ghost_hand", "skill_jump"]
	var late := _player("navij")
	late.star_offer.assign(RunSave._player(RunSave.Reader.new(), old).star_offer)
	_world.give_item(late, "dead_star_shard", 1)
	_check("... and abilities offered in an old save make room for variations", [late.star_offer.size(),
		late.star_offer.all(func(id: String) -> bool: return Content.root_of(id) != id)], [3, true])
	_world.variations.owe({"dead_star_shard": 1})
	_world.stages.info = info.merged({"stage": int(info.get("stage", 0)) + 2}, true)
	_world.variations.deliver_due()
	_check("another boss, another shard; the offer waits", [a.items.get("dead_star_shard"), a.star_offer], [2, offer])
	var became := _world.variations.change(a, offer[1])
	_check("the chosen one stands in for its ability, the others are as they were", [became, a.items.has(became),
		roots.map(func(id: String) -> bool: return a.items.has(id)), a.items.get("dead_star_shard")],
		[offer[1], true, [true, false, true], 1])
	_check("... and the next shard offers three he has not", [a.star_offer.size(), a.star_offer.any(func(id: String) -> bool:
		return a.items.has(id))], [3, false])
	var kept_offer := a.star_offer.duplicate()
	_world.variations.vary(a, a.variation_of(Content.root_of(kept_offer[0])), kept_offer[0])
	_check("one he has got another way makes room for another, the rest stay", [a.star_offer.size(),
		a.star_offer.slice(0, 2), kept_offer[0] in a.star_offer], [3, kept_offer.slice(1), false])
	for id: String in Variations.open_to(a).slice(2):
		_world.take_item(a, id, int(a.items[id]))
	_check("with two abilities two are offered", a.star_offer.size(), 2)
	_world.take_item(a, "dead_star_shard")
	_check("no shard, no offer", a.star_offer.size(), 0)
	_check("a shard of a mod comes aboard unless it says otherwise, other drops of a boss are thrown",
		[ItemDef.new({"id": "x", "reforges": true, "boss_drop": 1}).aboard, ItemDef.new({"id": "x", "boss_drop": 1}).aboard,
		ItemDef.new({"id": "x", "boss_drop": 1, "aboard": true}).aboard,
		ItemDef.new({"id": "x", "reforges": true, "aboard": false}).aboard], [true, false, true, false])
	var mode := GameModeDef.now().id
	Content.register_mode(GameModeDef.new({"id": "t_one_planet", "journey": false}))
	GameModeDef.select("t_one_planet")
	var alone := _player("navij")
	_world.variations.owe({"dead_star_shard": 1})
	_check("in a mode with no next planet it is had right after the boss",
		[Journey.on(), alone.items.get("dead_star_shard"), alone.star_offer.size()], [false, 1, 3])
	GameModeDef.select(mode)
	_world.saved_players.erase("Away")
	_world.stages.info = info


func _check_change() -> void:
	var p := _player("navij", {"spear": 4})
	_check("without a shard nothing changes", [_world.variations.change(p, "spear"), p.items.has("spear")], ["", true])
	_world.give_item(p, "dead_star_shard", 2)
	_check("a shard opens every ability he has, the passives and the ultimate too", Variations.open_to(p).size(), 9)
	_check("... but nothing he has not", _world.variations.change(p, "ruda_fire"), "")
	var order := p.ability_state.keys()
	p.star_offer.assign(["spear_rain", "hand_mine", _of("ghost_grasp")])
	var became := _world.variations.change(p, "spear_rain")
	_check("he takes the spear offered", [became, p.items.has("spear")], ["spear_rain", false])
	_check("... once", _world.variations.change(p, "spear_rain"), "")
	_check("... of the same level", p.items.get(became), 4)
	_check("... in the same place", p.ability_state.keys().find(became), order.find("spear_throw"))
	_check("... for one shard", p.items.get("dead_star_shard"), 1)
	_check("... and he knows whose it is", p.variation_of("spear"), became)
	_check("the clients are told", _events("varied").back(), [p.peer_id, became])
	var again := _of("spear", became)
	p.star_offer.assign([again])
	_check("a second shard makes yet another, of the same level", [_world.variations.change(p, again), p.items.get(again),
		p.items.has(became)], [again, 4, false])
	_check("... and is gone", [p.items.has("dead_star_shard"), p.star_offer.size()], [false, 0])
	_world.give_item(p, "dead_star_shard", 1)
	var held := p.items.duplicate()
	held.erase("dead_star_shard")
	_check("he may want none of the three", [_world.variations.refuse(p), p.items, p.star_offer.size()], [true, held, 0])
	_check("... with no shard there is nothing to refuse", _world.variations.refuse(p), false)
	# All of them come up, and never the one he has.
	var seen := {}
	for i in 120:
		var now := _world.variations.vary(p, p.variation_of("spear"))
		seen[now] = true
	_check("no variation is out of reach", seen.size(), EACH)
	_check("... and the ability he was born with does not come back", seen.has("spear"), false)
	var veto := func(ctx: Dictionary) -> void: ctx.cancel = true
	Hooks.on("ability.vary", veto)
	_check("a mod can hold it back", _world.variations.vary(p, "ghost_hand"), "")
	_world.give_item(p, "dead_star_shard", 1)
	_check("... and then a shard has nothing to offer", p.star_offer.size(), 0)
	_world.take_item(p, "dead_star_shard")
	Hooks.off("ability.vary", veto)
	_check("... and one can be asked for by name", _world.variations.vary(p, "ghost_hand", "hand_mine"), "hand_mine")
	var ruda := _player("ruda")
	_check("Ruda has no use for another jump", "skill_jump" in Variations.open_to(ruda), false)


## A variation of this ability other than `but`.
func _of(root: String, but: String = "") -> String:
	return Content.variations(root).filter(func(id: String) -> bool: return id != but)[0]


## The items keep their order, so the HUD and the keys do.
func _check_order() -> void:
	var p := _player("hex")
	var before := p.items.keys()
	_world.variations.vary(p, "hex_rail", "rail_nail")
	var after := p.items.keys()
	_check("the bag keeps its order", after.map(func(id: String) -> String: return Content.root_of(id)), before)
	_check("... and the bar", p.ability_state.keys().map(func(id: String) -> String: return (Content.abilities[id] as AbilityDef).root()),
		["twin_guns", "rail_shot", "mortar_shot", "wall_leap", "overrun"])
	_world.set_character(p, "navij", true)
	_check("another hero does not take it along", p.items.has("rail_nail"), false)
	_world.set_character(p, "hex", true)
	_check("... and it is there when he is back", p.items.has("rail_nail"), true)


func _check_reserve() -> void:
	var p := _player("hex")
	_world.variations.vary(p, "surface_grip", "grip_heavy")
	_check("it walks on walls still", SurfaceWalk.can(p.stats), true)
	_check("... and is armored", p.stats.armor >= 18.0, true)
	_world.variations.vary(p, "grip_heavy", "surface_grip")
	_check("... until it is the old one again", p.stats.armor < 18.0, true)


## Every blow of an item is one of the numbers its text tells, or so many of them at once.
func _check_told(id: String) -> void:
	var def: ItemDef = Content.items[id]
	var told := {}
	for name: String in ["damage", "blast", "shot", "wide_damage"]:
		if def.values.has(name):
			told[name] = def.value(name, 2)
	if told.is_empty() and def.values.has("share"):
		return  # a share of a blow of another
	var wrong: Array = []
	for amount: float in _dealt.get(id, []) + (_dealt.get(def.ability, []) if def.ability not in ["", id] else []):
		var known: bool = told.values().any(func(v: float) -> bool:
			var times := amount / v
			# "The longer the fall, the harder."
			return is_equal_approx(times, 1.0) or id in MANY and is_equal_approx(times, roundf(times)) or is_equal_approx(times, _share(id)) \
				or id == "debt_eye" and times < 1.0 \
				or id == "jump_slam" and times > 1.0 and times <= SLAM_MOST)
		if not known and amount not in wrong:
			wrong.append(amount)
	_quiet("%s: every blow is among %s" % [id, told], wrong, [])


## Where several of a kind meet one body at once, and where the text says what share of the number it can be.
const MANY := ["spear_orbit", "guns_shotgun", "sea_harvest", "def_boil"]
## The most a fall makes of the touchdown's blow.
const SLAM_MOST := 2.5
const SHARES := {"guns_ricochet": 0.8, "dash_trail": 0.5, "sea_rebirth": 1.4, "overrun_overload": 1.4,
	# Ruda's beams at two copies: a quarter of her full mana, not a fifth, so x1.0625 with 50 of it.
	"beam_scatter": 1.0625, "beam_anchor": 1.0625, "beam_orbit": 1.0625, "beam_rain": 1.0625, "beam_lance": 1.0625}


## What part of a number of its own a blow can be, where levels change that part.
func _share(id: String) -> float:
	var def: ItemDef = Content.items[id]
	match id:
		"hand_leash":  # what one of the bound takes goes on to the others
			return def.value("share", 2) / 100.0
		"rail_mark":  # its own shot hits what it has just marked
			return 1.0 + def.value("share", 2) / 100.0
		"guns_drone":  # a drone's shot goes through, as the guns' own do
			return def.value("through", 2) / 100.0
		"blade_echo":  # the ghost he leaves behind strikes for a part of his blow
			return def.value("share", 2) / 100.0
	return float(SHARES.get(id, 1.0))


## Ruda's rebirth makes blows on her a third weaker for as long as it runs, and she can die of them.
func _check_rebirth() -> void:
	if not _wanted("sea_rebirth"):
		return
	var p := _player("ruda", {"ruda_sea": 0, "sea_rebirth": 1})
	_ground(p)
	var foe := {"kind": "enemy", "id": _enemy(p, 12.0)}
	var blow := func(amount: float) -> float:
		p.hp = p.stats.max_health
		return float(Combat.deal(_world, foe, _ref(p), amount, "pure", 0.0, {}).amount)
	_check("before her rebirth a blow is whole", snappedf(blow.call(30.0), 0.01), 30.0)
	p.mana = p.stats.max_mana
	_tick(p, ["sea_rebirth"])
	_run(p, 1.0)
	_check("... a third weaker while it runs", snappedf(blow.call(30.0), 0.01), 20.1)
	_run(p, 9.0)
	_check("... and whole again after it", snappedf(blow.call(30.0), 0.01), 30.0)
	_run(p, 50.0)
	p.mana = p.stats.max_mana
	_tick(p, ["sea_rebirth"])
	_run(p, 1.0)
	blow.call(1000.0)
	_check("... and it does not keep her alive", p.alive, false)
	_away()


## Draws what the server told the clients of: a wrong argument is an error in the log, which fails the run.
func _draw(id: String) -> void:
	var drawn := {}
	for v: Array in _events("vfx"):
		var kind := "%s %s" % [v[0], (v[2] as Dictionary).get("kind", "")]
		if drawn.has(kind):
			continue
		drawn[kind] = true
		_quiet("%s: %s is an effect there is" % [id, v[0]], Content.vfx.has(v[0]) or Fx.BUILTIN.has(v[0]), true)
		Fx.show(v[0], _stage, (v[2] as Dictionary).merged({"position": v[1]}))
	for node in _stage.get_children():
		if node.has_method("moved"):
			for i in 3:
				node.call("_process", 0.1)
		if not node is FxMotes:
			node.free()


# --- What each of them does ----------------------------------------------------------

func _wanted(id: String) -> bool:
	return (_only.is_empty() or id in _only) and _hero in ["", _hero_of(Content.root_of(id))]


## Every active one, with enemies all round: it has to hurt, hold or turn them, or do its owner good.
func _check_abilities() -> void:
	for root in _roots():
		if (Content.items[root] as ItemDef).ability == "":
			continue
		for id in Content.variations(root) + ([root] as Array[String] if _only.is_empty() else [] as Array[String]):
			if _wanted(id):
				_try(root, id)


func _try(root: String, id: String) -> void:
	var p := _player(_hero_of(root), {root: 0, "ghost_tide": 0, "ghostliness": 0}.merged({id: 2}, true) if _hero_of(root) == "navij" else {root: 0}.merged({id: 2}, true))
	_ground(p)
	p.pitch = -0.2
	var crowd: Array[int] = []
	for at in CROWD:
		crowd.append(_enemy(p, at.x, at.y))
	# One where he aims, whatever the ground is like.
	crowd.append(_enemy(p, 5.0))
	_world.enemies.pos[crowd.back()] = p.eye() + PlayerMotor.aim_dir(p.yaw, p.pitch) * 5.0 + Vector3.DOWN * 0.4
	# Full Weight strikes where he comes down, past the crowd: one more keeps beside him, on the ground.
	var under := -1
	if id == "leap_slam":
		under = _enemy(p, 0.0, 2.0)
		crowd.append(under)
	_world.events.clear()
	_dealt.clear()
	var ability: AbilityDef = Content.abilities[(Content.items[id] as ItemDef).ability]
	var used := 0
	var best := {"lost": 0.0, "control": 0, "turned": 0, "shielded": 0.0, "unseen": false}
	var long := 12.0 if ability.special else 5.0
	var held: Array = [ability.id]
	for i in roundi(long / DT):
		p.mana = p.stats.max_mana
		p.hp = p.stats.max_health
		# A dash needs its key pressed anew, a cast is held down.
		var before := float(p.ability_state[ability.id][0]) if ability.weapon == null else 0.0
		var draws: bool = ability.weapon != null and ability.weapon.charge_time > 0.0  # lets go now and then
		if under >= 0:
			_world.enemies.pos[under] = _on_ground(p.position + Vector3(2.0, 0.0, 0.0))
		_tick(p, held if (i % 80 < 70 if draws else i % 20 < 10 or ability.hold) else [], Vector2(0.0, -1.0) if ability.movement else Vector2.ZERO, ability.movement and i < 120)
		if ability.weapon == null and float(p.ability_state[ability.id][0]) < before:
			used += 1
		best.shielded = maxf(best.shielded, Barriers.amount(_world, _ref(p), "any"))
		best.unseen = best.unseen or _hidden(p)
		for k in crowd.size():
			var e := crowd[k]
			best.lost = maxf(best.lost, _lost(e))
			best.control = maxi(best.control, Effects.stacks(_world, {"kind": "enemy", "id": e}, "stun") + Effects.stacks(_world, {"kind": "enemy", "id": e}, "freeze"))
			best.turned = maxi(best.turned, int(_world.enemies.sides.is_ally(e)))
	var allies := 0
	for i in _world.enemies.size:
		allies += int(_world.enemies.alive[i] == 1 and _world.enemies.sides.is_ally(i))
	var seen := _world.events.size()
	var all: float = crowd.reduce(func(sum: float, e: int) -> float: return sum + _lost(e), 0.0)
	if id == root or id in DUELS:  # the dash he was born with carries him and no more
		pass
	else:
		_quiet("%s: does something" % id, best.lost > 0.0 or best.turned > 0 or allies > 0 or best.shielded > 0.0 or best.unseen, true)
		_quiet("%s: is seen" % id, seen > 0, true)
		_check_told(id)
		_draw(id)
	if id in DUELS:  # what they are for comes with the win: toll_star.gd
		_quiet("%s: binds the strongest" % id, _events("vfx").any(func(v: Array) -> bool: return v[0] == "toll_grave"), true)
		_draw(id)
	print("       %-18s hurt %6.0f, all %6.0f  control %d  allies %d  barrier %3.0f  unseen %s  events %d" % [id, best.lost, all, best.control,
		maxi(allies, best.turned), best.shielded, best.unseen, seen])
	if _hero_of(root) == "ruda" and root == "ruda_beam":
		_quiet("%s: her blood still defiles" % id, crowd.any(func(e: int) -> bool: return Effects.stacks(_world, {"kind": "enemy", "id": e}, "defiled") > 0), true)
	if root == "ruda_fire":
		_quiet("%s: her fire still burns" % id, crowd.any(func(e: int) -> bool: return Effects.stacks(_world, {"kind": "enemy", "id": e}, "burn") > 0), true)
	_away()


## The passives, each brought to what it is about.
func _check_passives() -> void:
	for id: String in PASSIVES:
		if not _wanted(id):
			continue
		var root := Content.root_of(id)
		var p := _player(_hero_of(root), {root: 0, id: 2})
		_ground(p)
		_dealt.clear()
		var good: Variant = call("_try_" + id, p)
		_check_told(id)
		_draw(id)
		_quiet("%s: does what it says (%s)" % [id, good], good is bool and good, true)
		_away()
	for root in _roots():
		if (Content.items[root] as ItemDef).ability == "":
			for id in Content.variations(root):
				_quiet("%s: is tried here" % id, id in PASSIVES, true)


const PASSIVES: Array[String] = ["tide_ebb", "tide_blood", "tide_storm", "tide_still", "tide_undertow", "ghost_doom", "ghost_leak", "ghost_weight",
	"ghost_plague", "ghost_army", "sprint_rush", "sprint_fire", "sprint_ghost", "sprint_ram", "sprint_battery", "jump_double", "jump_slam",
	"jump_glide", "jump_rocket", "jump_ghost", "slide_ice", "slide_blades", "slide_shield", "slide_reload", "slide_magnet", "lev_comet",
	"lev_storm", "lev_ground", "lev_wings", "lev_anchor", "def_brittle", "def_link", "def_boil", "def_rage", "def_pull", "hoard_life",
	"hoard_spend", "hoard_shard", "hoard_servants", "hoard_gold", "field_return", "field_mire",
	"field_tithe", "field_limit", "field_close", "grip_ambush", "grip_web", "grip_heavy", "grip_sprinter", "grip_magnet",
	"swap_double", "swap_cooling", "swap_shield", "swap_rain", "swap_inverse", "run_reap", "run_bell", "run_shroud",
	"run_ambush", "run_rest", "debt_eye", "debt_pledge", "debt_respite", "debt_collector", "debt_anger",
	"debt_usury", "debt_install", "debt_ash", "levy_chalice", "levy_toll"]
## Those that do no more than the duel itself until it is won.
const DUELS := ["duel_tourney", "duel_vassal"]


func _strike(p: Player, e: int, amount := 20.0, type := "pure", tags: Dictionary = {}, proc := 1.0) -> Dictionary:
	return Combat.deal(_world, _ref(p), {"kind": "enemy", "id": e}, amount, type, proc, tags)


func _hurt_by(e: int, blow: Callable) -> float:
	var had := _world.enemies.hp[e]
	blow.call()
	return had - _world.enemies.hp[e]


func _marks(e: int, effect := "star_mark") -> int:
	return Effects.stacks(_world, {"kind": "enemy", "id": e}, effect)


func _try_tide_ebb(p: Player) -> bool:
	p.mana = 0.0
	for i in 30:
		p.mana = 0.0
		_tick(p)
	var empty := float(p.stats.attack_speed_pct)
	for i in 30:
		p.mana = p.stats.max_mana
		_tick(p)
	return empty > 40.0 and float(p.stats.attack_speed_pct) < 10.0


func _try_tide_blood(p: Player) -> bool:
	p.hp = 100.0
	p.mana = p.stats.max_mana
	_tick(p, ["hand_bolt"])
	return p.hp < 99.0 and float(p.stats.damage_pct) > 7.0


func _try_tide_storm(p: Player) -> bool:
	var e := _enemy(p, 4.0, 5.0)
	for i in 6:
		p.mana = p.stats.max_mana
		_tick(p, ["hand_bolt"])
		_run(p, 0.6)
	return _events("vfx").any(func(v: Array) -> bool: return v[0] == "shockwave") and _lost(e) > 0.0


func _try_tide_still(p: Player) -> bool:
	_run(p, 2.5)
	return float(p.stats.damage_pct) > 45.0


func _try_tide_undertow(p: Player) -> bool:
	var e := _enemy(p, 6.0, 2.0)
	p.mana = p.stats.max_mana
	_tick(p, ["hand_bolt"])
	return _world.enemies.vel[e].length() > 1.0 and _marks(e, "slow") > 0


func _try_ghost_doom(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	for i in 3:
		_strike(p, e)
	var before := _lost(e)
	_run(p, 0.8)
	return _lost(e) - before > 40.0 and _marks(e, "ghostly") == 0


func _try_ghost_leak(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	p.hp = 50.0
	p.mana = 5.0
	_strike(p, e)
	_run(p, 0.2)
	var hp := p.hp
	var mana := p.mana
	_strike(p, e)
	return p.hp > hp + 1.0 and p.mana > mana + 1.0


func _try_ghost_weight(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	for i in 3:
		_strike(p, e)
	_run(p, 0.1)
	return _marks(e, "slow") > 0 and _marks(e, "stun") > 0


func _try_ghost_plague(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	var other := _enemy(p, 8.0, 4.0)
	_strike(p, e)
	_strike(p, e, HP * 2.0)
	_run(p, 0.2)
	return _lost(other) > 18.0 and _marks(other) >= 3


func _try_ghost_army(p: Player) -> bool:
	for i in 30:
		var e := _enemy(p, 8.0)
		_strike(p, e)
		_strike(p, e, HP * 2.0)
		_run(p, 0.1)
	return _allies() > 0 and _allies() <= 3


func _allies() -> int:
	var n := 0
	for i in _world.enemies.size:
		n += int(_world.enemies.alive[i] == 1 and _world.enemies.sides.is_ally(i))
	return n


## Runs straight on over the ground.
func _sprint(p: Player, seconds: float, per_step := Callable()) -> void:
	for i in roundi(seconds / DT):
		_step(p, [], Vector2(0.0, -1.0), NetConst.BTN_SPRINT)
		if per_step.is_valid():
			per_step.call()


func _pace(p: Player) -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()


func _try_sprint_rush(p: Player) -> bool:
	_sprint(p, 1.0)
	var first := _pace(p)
	# Just past the time it takes to the top: a longer run at that speed meets the hills.
	_sprint(p, 2.5)
	return _pace(p) > first * 1.3


func _try_sprint_fire(p: Player) -> bool:
	_sprint(p, 1.5)
	var zones := _events("vfx").filter(func(v: Array) -> bool: return v[0] == "star_zone")
	if zones.is_empty():
		return false
	var e := _enemy(p, 5.0)
	_world.enemies.pos[e] = zones.back()[1]
	for i in 60:
		_tick(p)
	return _lost(e) > 0.0


func _hidden(p: Player) -> bool:
	return _world.enemies.sides.is_hidden(_world.encode_ref(_ref(p)))


func _try_sprint_ghost(p: Player) -> bool:
	_sprint(p, 0.6)
	var early := _hidden(p)
	_sprint(p, 1.6)
	var late := _hidden(p)
	var e := _enemy(p, 8.0)
	var first := _hurt_by(e, func() -> void: _strike(p, e))
	var second := _hurt_by(e, func() -> void: _strike(p, e))
	return not early and late and first > second * 1.8 and not _hidden(p)


func _try_sprint_ram(p: Player) -> bool:
	_sprint(p, 0.8)
	var e := _enemy(p, 2.0)
	_world.enemies.pos[e] = _on_ground(_world.enemies.pos[e])
	_sprint(p, 0.4)
	return _lost(e) > 12.0


func _try_sprint_battery(p: Player) -> bool:
	_sprint(p, 5.0)
	var e := _enemy(p, 5.0)
	var first := _hurt_by(e, func() -> void: _strike(p, e))
	return first > 60.0 and _hurt_by(e, func() -> void: _strike(p, e)) < 25.0


func _try_jump_double(p: Player) -> bool:
	return int(p.stats.extra_jumps) == 2


## Jumps and comes down again; the highest point.
func _hop(p: Player, held := false, most := 4.0) -> float:
	var from := p.position.y
	var top := 0.0
	_step(p, [], Vector2.ZERO, NetConst.BTN_JUMP | NetConst.BTN_JUMP_HELD)
	for i in roundi(most / DT):
		_step(p, [], Vector2.ZERO, NetConst.BTN_JUMP_HELD if held else 0)
		top = maxf(top, p.position.y - from)
		if p.motor.grounded:
			break
	return top


func _try_jump_slam(p: Player) -> bool:
	var e := _enemy(p, 3.0)
	_world.enemies.pos[e] = _on_ground(_world.enemies.pos[e])
	_hop(p)
	_run(p, 0.1)
	var hit := _lost(e) > 8.0 and _marks(e, "stun") > 0
	# A long fall beside the same one.
	p.position.y += 40.0
	for i in 240:
		_step(p)
		if i > 10 and p.motor.grounded:
			break
	_run(p, 0.1)
	var blows: Array = _dealt.get("jump_slam", [])
	return hit and blows.size() == 2 and blows[1] > blows[0] * 1.3


func _try_jump_glide(p: Player) -> bool:
	var t0 := _world.run_time
	_hop(p)
	var plain := _world.run_time - t0
	t0 = _world.run_time
	_hop(p, true)
	return _world.run_time - t0 > plain * 1.2


func _try_jump_rocket(p: Player) -> bool:
	var e := _enemy(p, 2.0)
	_world.enemies.pos[e] = _on_ground(_world.enemies.pos[e])
	var top := _hop(p)
	return _lost(e) > 12.0 and top > 4.0


func _try_jump_ghost(p: Player) -> bool:
	_step(p, [], Vector2.ZERO, NetConst.BTN_JUMP | NetConst.BTN_JUMP_HELD)
	for i in 26:
		_step(p)
	var unseen := _hidden(p)
	for i in 120:
		_step(p)
	return unseen and not _hidden(p) and Barriers.amount(_world, _ref(p), "any") > 0.0


## Off a height and into a slide.
func _skid(p: Player, per_step := Callable()) -> void:
	p.position.y += 3.0
	p.velocity = Vector3(0.0, 0.0, -6.0)
	for i in 90:
		_step(p, [], Vector2(0.0, -1.0), NetConst.BTN_CROUCH)
		if per_step.is_valid():
			per_step.call()


func _try_slide_ice(p: Player) -> bool:
	_skid(p)
	var zones := _events("vfx").filter(func(v: Array) -> bool: return v[0] == "star_zone")
	if zones.is_empty():
		return false
	var e := _enemy(p, 5.0)
	_world.enemies.pos[e] = zones.back()[1]
	for i in 100:
		_tick(p)
	return _marks(e, "slow") > 0


## An enemy that is always so far ahead of a player.
func _beside(p: Player, e: int, off: Vector3) -> Callable:
	return func() -> void: _world.enemies.pos[e] = p.position + off


func _try_slide_blades(p: Player) -> bool:
	var e := _enemy(p, 2.0)
	_skid(p, _beside(p, e, Vector3(1.5, 0.0, 0.0)))
	return _lost(e) > 50.0 and _marks(e, "bleed") > 0


func _try_slide_shield(p: Player) -> bool:
	_skid(p)
	return Barriers.amount(_world, _ref(p), "any") > 20.0


func _try_slide_reload(p: Player) -> bool:
	p.mana = p.stats.max_mana
	_step(p, ["ghost_grasp"])
	var spent := int(p.ability_state.ghost_grasp[0])
	_skid(p)
	return spent == 0 and int(p.ability_state.ghost_grasp[0]) == 1


func _try_slide_magnet(p: Player) -> bool:
	var e := _enemy(p, 5.0)
	var pulled := {"by": 0.0}
	_skid(p, func() -> void:
		pulled.by = maxf(pulled.by, _world.enemies.vel[e].length())
		_world.enemies.pos[e] = p.position + Vector3(4.0, 0.0, 0.0)
		_world.enemies.vel[e] = Vector3.ZERO)
	return pulled.by > 2.0


func _try_lev_comet(p: Player) -> bool:
	p.position.y += 25.0
	var e := _enemy(p, 1.0)
	_world.enemies.pos[e] = _on_ground(p.position + Vector3(2.0, 0.0, 0.0))
	for i in 180:
		_step(p, [], Vector2.ZERO, NetConst.BTN_CROUCH)
	return _lost(e) > 18.0


func _try_lev_storm(p: Player) -> bool:
	var e := _enemy(p, 3.0)
	_world.enemies.pos[e] = _on_ground(p.position + Vector3(2.0, 0.0, 0.0))
	_run(p, 1.0)
	var low := _lost(e)
	p.position.y += 10.0
	_run(p, 1.2)
	return low == 0.0 and _lost(e) > 15.0


func _try_lev_ground(p: Player) -> bool:
	return is_equal_approx(p.stats.flight_ceiling, 2.0) and float(p.stats.damage_pct) >= 25.0 and float(p.stats.move_speed_pct) >= 45.0


func _try_lev_wings(p: Player) -> bool:
	p.position.y += 12.0
	for i in 60:
		_step(p, [], Vector2(0.0, -1.0))
	var first := _pace(p)
	var e := _enemy(p, 3.0)
	for i in 300:
		_step(p, [], Vector2(0.0, -1.0))
		_world.enemies.pos[e] = p.position + Vector3(1.5, 0.0, 0.0)
	return _pace(p) > first * 1.2 and _lost(e) > 20.0


func _try_lev_anchor(p: Player) -> bool:
	_run(p, 3.0)
	return float(p.stats.damage_pct) > 35.0 and Barriers.amount(_world, _ref(p), "any") > 4.0


## Defiles a body with so many blows, far enough apart to count.
func _defile(p: Player, e: int, times: int) -> void:
	for i in times:
		_strike(p, e, 5.0, "blood", {}, 0.0)
		_run(p, 2.1)


func _try_def_brittle(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	_defile(p, e, 5)
	return _lost(e) > 100.0


func _try_def_link(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	var other := _enemy(p, 8.0, 4.0)
	for i: int in [e, other]:
		_strike(p, i, 5.0, "blood", {}, 0.0)
	var before := _lost(other)
	_strike(p, e, 100.0)
	return _lost(other) - before > 30.0


func _try_def_boil(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	_strike(p, e, 5.0, "blood", {}, 0.0)
	var before := _lost(e)
	Effects.apply(_world, _ref(p), {"kind": "enemy", "id": e}, "burn")
	_run(p, 0.1)
	return _lost(e) - before > 28.0


func _try_def_rage(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	_defile(p, e, 4)
	return _world.enemies.sides.is_ally(e)


func _try_def_pull(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	var other := _enemy(p, 8.0, 5.0)
	_strike(p, other, 5.0, "blood", {}, 0.0)
	var before := _lost(other)
	_strike(p, e, 5.0, "blood", {}, 0.0)
	_run(p, 0.1)
	return _lost(other) - before > 8.0


## Kills defiled enemies one by one.
func _reap(p: Player, times: int) -> void:
	for i in times:
		var e := _enemy(p, 8.0)
		_strike(p, e, 5.0, "blood", {}, 0.0)
		_strike(p, e, HP * 2.0)
		_run(p, 0.3)


func _try_hoard_life(p: Player) -> bool:
	var before := float(p.stats.max_health)
	_reap(p, 10)
	return float(p.stats.max_health) >= before + 8.0


func _try_hoard_spend(p: Player) -> bool:
	_reap(p, 5)
	var e := _enemy(p, 5.0)
	var plain := _hurt_by(e, func() -> void: _strike(p, e))
	_tick(p, ["ignition"])
	return _hurt_by(e, func() -> void: _strike(p, e)) > plain * 1.5


func _try_hoard_shard(p: Player) -> bool:
	var other := _enemy(p, 8.0, 5.0)
	_reap(p, 1)
	_run(p, 0.6)
	return _lost(other) > 30.0


func _try_hoard_servants(p: Player) -> bool:
	_reap(p, 25)
	return _allies() > 0 and _allies() <= 4


func _try_hoard_gold(p: Player) -> bool:
	var before := p.gold
	_reap(p, 5)
	var paid := p.gold - before
	return paid > 0


## Enemy shots that hang in the air `off` metres from her, and who fired them.
func _shots_at(p: Player, off: float, times := 1) -> int:
	var e := _enemy(p, 8.0)
	for i in times:
		_world.projectiles.spawn("fireball", {"kind": "enemy", "id": e}, p.middle() + Vector3(off, 0.5 * i, 0.0), Vector3.UP * 0.01, 10.0)
	return e


func _try_field_return(p: Player) -> bool:
	var e := _shots_at(p, 5.0, 2)
	_run(p, 1.0)
	return _world.projectiles.count == 1 and _lost(e) > 40.0


func _try_field_mire(p: Player) -> bool:
	var e := _shots_at(p, 5.0)
	_run(p, 1.5)
	var held := _marks(e, "slow") == 1 and is_equal_approx(_world.projectiles.pace[0], 0.725)
	_run(p, 2.0)
	# "... health a second": three of them or four in three and a half.
	var blows: Array = _dealt.get("field_mire", [])
	return held and blows.size() in [3, 4] and _lost(e) >= (Content.items["field_mire"] as ItemDef).value("damage", 2) * 3.0


func _try_field_tithe(p: Player) -> bool:
	p.mana = 0.0
	_run(p, 1.0)
	var alone := p.mana
	p.mana = 0.0
	_shots_at(p, 5.0, 3)
	_run(p, 1.0)
	var barrier := Barriers.amount(_world, _ref(p), "any")
	return p.mana - alone > 19.5 and p.mana - alone < 21.0 and barrier > 48.0 and barrier < 49.5


func _try_field_limit(p: Player) -> bool:
	var e := _shots_at(p, 5.0, 4)
	_run(p, 0.5)
	var gone := _world.projectiles.count == 0
	_shots_at(p, 5.0)
	_run(p, 1.0)
	return gone and _world.projectiles.count == 1 and _lost(e) > 30.0


func _try_field_close(p: Player) -> bool:
	_shots_at(p, 4.0)
	_shots_at(p, 7.0)
	_run(p, 0.1)
	return is_equal_approx(_world.projectiles.pace[0], 0.1) and _world.projectiles.pace[1] == 1.0


## Holds on to a wall that is not there.
func _hang(p: Player) -> void:
	var g := SurfaceWalk.fresh()
	g[SurfaceWalk.NORMAL] = Vector3.RIGHT
	p.motor.grip = g


func _hanging_run(p: Player, seconds: float, v := Vector3.ZERO) -> void:
	_wall = true
	_along = v
	_run(p, seconds)
	_wall = false


func _try_grip_ambush(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	var plain := _hurt_by(e, func() -> void: _strike(p, e))
	_hanging_run(p, 2.0)
	var unseen := _hidden(p)
	return unseen and _hurt_by(e, func() -> void: _strike(p, e)) > plain * 2.0 and not _hidden(p)


func _try_grip_web(p: Player) -> bool:
	var e := _enemy(p, 5.0)
	_world.enemies.pos[e] = _on_ground(p.position + Vector3(3.0, 0.0, 0.0))
	p.position.y += 8.0
	_hanging_run(p, 1.5)
	return _lost(e) > 4.0 and _marks(e, "slow") > 0


func _try_grip_heavy(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	var plain := _hurt_by(e, func() -> void: _strike(p, e))
	_hang(p)
	return _hurt_by(e, func() -> void: _strike(p, e)) > plain * 1.5


func _try_grip_sprinter(p: Player) -> bool:
	_hanging_run(p, 5.0, Vector3(0.0, 0.0, -6.0))
	return float(p.stats.attack_speed_pct) > 60.0


func _try_grip_magnet(p: Player) -> bool:
	var e := _enemy(p, 8.0)
	p.position.y += 6.0
	_hang(p)
	_world.projectiles.spawn("fireball", {"kind": "enemy", "id": e}, p.middle() + Vector3(5.0, 0.0, 0.0), Vector3.UP * 0.01, 10.0)
	var before := _world.projectiles.count
	_hanging_run(p, 0.6)
	return before == 1 and _world.projectiles.count == 0 and Barriers.amount(_world, _ref(p), "any") > 0.0


## What one shot of the rail does to one enemy.
func _rail(p: Player, e: int, wait := 1.0) -> float:
	p.mana = p.stats.max_mana
	return _hurt_by(e, func() -> void:
		_tick(p, ["rail_shot"])
		_run(p, wait))


func _try_swap_double(p: Player) -> bool:
	return _rail(p, _enemy(p, 10.0)) > 50.0 * 1.4


func _try_swap_cooling(p: Player) -> bool:
	p.mana = p.stats.max_mana
	_tick(p, ["overrun"])
	var left := float(p.ability_state.overrun[1])
	_rail(p, _enemy(p, 10.0), 0.5)
	return left - float(p.ability_state.overrun[1]) > 1.5


func _try_swap_shield(p: Player) -> bool:
	_rail(p, _enemy(p, 10.0), 0.4)
	return Barriers.amount(_world, _ref(p), "any") > 10.0


func _try_swap_rain(p: Player) -> bool:
	return _rail(p, _enemy(p, 10.0), 1.5) > 50.0 + 7.0 * 3.0


func _try_swap_inverse(p: Player) -> bool:
	var e := _enemy(p, 10.0)
	var plain := _rail(p, e)
	_run(p, 1.0)
	for i in 20:
		_strike(p, e, 1.0, "pure", {"source": "hex_guns"})
	var loaded := _rail(p, e)
	_run(p, 1.0)
	return loaded > plain * 1.6 and is_equal_approx(_rail(p, e), plain)


# --- The dashes --------------------------------------------------------------------

## How far the five strafes and leaps carry, and that they end.
func _check_movement() -> void:
	for id in Content.variations("skill_dash") + Content.variations("hex_leap"):
		var def: ItemDef = Content.items[id]
		var ability: AbilityDef = Content.abilities[def.ability]
		if not _wanted(id):
			continue
		var p := _player("navij" if Content.root_of(id) == "skill_dash" else "hex", {Content.root_of(id): 0, id: 1})
		p.position.y += 40.0  # nothing in the way
		p.pitch = 0.0
		p.mana = p.stats.max_mana
		var from := p.position
		_step(p, [ability.id], Vector2(0.0, -1.0))
		var gone := 0.0
		for i in 60:
			_step(p)
			if float(p.motor.burst_time) > 0.0 or SurfaceWalk.leaping(p.motor) or gone == 0.0:
				gone = Vector2(p.position.x - from.x, p.position.z - from.z).length()
		_quiet("%s: carries about as far as it says (%.1f of %.1f)" % [id, gone, ability.upgrade("distance", 1)],
			absf(gone - ability.upgrade("distance", 1)) < 0.3 * ability.upgrade("distance", 1) + 0.8, true)
		_away()


## Toll at a run until he is a ghost, and on for so long.
func _haunt(p: Player, seconds: float) -> void:
	for i in roundi((2.3 + seconds) / DT):
		_step(p, [], Vector2(0.0, -1.0), NetConst.BTN_SPRINT)


func _try_run_reap(p: Player) -> bool:
	_haunt(p, 0.0)
	var e := _enemy(p, 3.0)
	_haunt(p, -1.0)
	return _lost(e) >= 25.0


func _try_run_bell(p: Player) -> bool:
	_haunt(p, 0.0)
	var e := _enemy(p, 3.0)
	_run(p, 0.4)
	return _lost(e) >= 35.0 and _marks(e, "stun") > 0


func _try_run_shroud(p: Player) -> bool:
	var before := float(p.stats.move_speed_pct)
	_haunt(p, 0.5)
	var on := _hidden(p) and float(p.stats.move_speed_pct) >= before + 40.0
	_run(p, 0.4)
	return on and not _hidden(p) and is_equal_approx(float(p.stats.move_speed_pct), before)


func _try_run_ambush(p: Player) -> bool:
	_haunt(p, 0.0)
	var e := _enemy(p, 3.0)
	var other := _enemy(p, 3.0, 1.5)
	_run(p, 0.8, ["toll_blade"])
	_dealt.clear()
	var first := _lost(e)
	_run(p, 2.0, ["toll_blade"])
	return first > 150.0 and is_equal_approx(first, minf(first, _lost(other))) and _lost(e) - first < 150.0


func _try_run_rest(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	p.hp = 20.0
	_haunt(p, 1.5)
	return p.hp > 30.0


## Hurts Toll and lets him strike once at whoever is before him.
func _owed(p: Player, e: int, amount := 30.0) -> void:
	Combat.deal(_world, {"kind": "enemy", "id": e}, _ref(p), amount, "pure", 1.0, {})


func _try_debt_eye(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	var e := _enemy(p, 3.0)
	_owed(p, e, 60.0)
	var health := p.hp
	_run(p, 0.6, ["toll_blade"])
	return absf(_lost(e) - 48.0 - (Content.items.debt_eye as ItemDef).value("damage", 2)) < 0.1 and p.hp < health + 1.0


func _try_debt_pledge(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	var e := _enemy(p, 3.0)
	_owed(p, e, 95.0)
	var health := p.hp
	_run(p, 0.6, ["toll_blade"])
	return p.hp > health + 5.0 and Barriers.amount(_world, _ref(p), "any") > 5.0


func _try_debt_respite(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	var e := _enemy(p, 8.0)
	_owed(p, e, 500.0)
	var left := p.hp
	_run(p, 0.1)
	_owed(p, e, 500.0)
	var spared := p.alive and is_equal_approx(p.hp, left) and left < float(p.stats.max_health) * 0.3
	_run(p, 2.5)
	_owed(p, e, 500.0)
	return spared and not p.alive


func _try_debt_collector(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	var e := _enemy(p, 8.0)
	_owed(p, e, 60.0)
	var health := p.hp
	_strike(p, e, HP * 2.0)
	_run(p, 0.1)
	return p.hp > health + 25.0 and Toll.owed_to(p) == 0


func _try_debt_anger(p: Player) -> bool:
	var before := float(p.stats.attack_speed_pct)
	var e := _enemy(p, 8.0)
	_owed(p, e, 90.0)
	_run(p, 0.5)
	var angry := float(p.stats.attack_speed_pct)
	for i in 60:
		_tick(p)
		Hooks.emit("run.tick", {"world": _world, "delta": 0.2})
	return angry >= before + 50.0 and is_equal_approx(float(p.stats.attack_speed_pct), before)


func _try_debt_usury(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	var e := _enemy(p, 8.0)
	var health := p.hp
	_owed(p, e, 60.0)
	return Toll.owed_to(p) > roundi((health - p.hp) * 0.7)


func _try_debt_install(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	var e := _enemy(p, 8.0)
	_owed(p, e, 60.0)
	var owed := Toll.owed_to(p)
	for i in 10:
		Hooks.emit("run.tick", {"world": _world, "delta": 0.2})
	return owed - Toll.owed_to(p) <= ceili(float(p.stats.max_health) * 0.05) + 1


func _try_debt_ash(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	var e := _enemy(p, 3.0)
	_owed(p, e)
	_run(p, 0.5)
	return _lost(e) > 0.0


func _try_levy_chalice(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	var e := _enemy(p, 3.0)
	_owed(p, e, 60.0)
	var friend := _player("navij")
	friend.position = p.position + Vector3(2.0, 0.0, 0.0)
	friend.stats["health_regen"] = 0.0
	friend.hp = 50.0
	_run(p, 0.6, ["toll_blade"])
	return friend.hp > 51.0


func _try_levy_toll(p: Player) -> bool:
	p.stats["health_regen"] = 0.0
	p.stats["mana_regen"] = 0.0
	var e := _enemy(p, 3.0)
	_owed(p, e, 60.0)
	p.mana = 0.0
	_run(p, 0.8, ["toll_blade"])
	return p.mana > 1.0


# --- Helpers -----------------------------------------------------------------------

func _away() -> void:
	_world._delayed.clear()
	_world.enemies.clear()
	_world.projectiles.clear()
	_world.thrown.clear()
	_world.item_triggers.clear()
	_world.events.clear()
	_world.enemies.sides.clear_targeting()
	for peer: int in _world.players.keys():
		if peer != 1:
			_world.players[peer].free()
			_world.players.erase(peer)


## `more`: item id -> copies in place of what the hero has; 0 takes it away.
func _player(hero: String, more: Dictionary = {}) -> Player:
	_peers += 1
	var p := _world._create_player(_peers, "Nobody", false, SKY)
	_world.set_character(p, hero)
	for id: String in more:
		var have := int(p.items.get(id, 0))
		if int(more[id]) > have:
			_world.give_item(p, id, int(more[id]) - have)
		elif int(more[id]) < have:
			_world.take_item(p, id, have - int(more[id]))
	p.hp = p.stats.max_health
	return p


func _ref(p: Player) -> Dictionary:
	return {"kind": "player", "id": p.peer_id}


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, _world.level.height_at(at.x, at.z), at.z)


func _ground(p: Player) -> void:
	p.position = _on_ground(_world.level.spawn_points[0] if "spawn_points" in _world.level and not _world.level.spawn_points.is_empty() else Vector3.ZERO)
	p.velocity = Vector3.ZERO
	for i in 20:
		_step(p)


## An enemy, `ahead` metres before him and `aside` to the right.
func _enemy(p: Player, ahead: float, aside := 0.0) -> int:
	var id := _world.enemies.spawn("spider", p.position)
	var turn := Basis(Vector3.UP, p.yaw)
	_world.enemies.pos[id] = p.position + turn * Vector3(aside, 0.0, -ahead)
	_world.enemies.vel[id] = Vector3.ZERO
	_world.enemies.appearing[id] = 0.0
	_world.enemies.hp[id] = HP
	_world.enemies.max_hp[id] = HP
	_world.enemies.stats[id].armor = 0.0
	return id


func _lost(id: int) -> float:
	return HP - _world.enemies.hp[id]


func _events(kind: String) -> Array:
	return _world.events.filter(func(e: Array) -> bool: return e[0] == kind).map(func(e: Array) -> Array: return e.slice(1))


## A tick of the server with these abilities held; the player stays where he is, unless `goes`.
func _tick(p: Player, abilities: Array = [], move := Vector2.ZERO, goes := false) -> void:
	var at := p.position
	_step(p, abilities, move)
	if not goes:
		p.position = at
		p.velocity = Vector3.ZERO


func _step(p: Player, abilities: Array = [], move := Vector2.ZERO, buttons := 0) -> void:
	p.last_received_seq += 1
	p.input_queue.append([p.last_received_seq, move.x, move.y, p.yaw, p.pitch, buttons,
		abilities.map(func(id: String) -> int: return Abilities.index_of(id)), 0])
	p.server_tick(DT)
	if _wall:
		_hang(p)
		p.velocity = _along
	p.stats["crit_chance"] = 0.0
	_world._run_delayed(DT)
	_world.run_time += DT
	_world.tick += 1
	Hooks.emit("run.tick", {"world": _world, "delta": DT})
	if _world.tick % 2 == 0:
		_world.projectiles.step(DT * 2.0)
		_world.thrown.step(DT * 2.0)


func _run(p: Player, seconds: float, abilities: Array = []) -> void:
	for i in roundi(seconds / DT):
		_tick(p, abilities)


## A check that is only told of when it fails: there are thousands.
func _quiet(what: String, got: Variant, want: Variant) -> void:
	_checked += 1
	if got != want:
		print("FAILED %s (got %s, want %s)" % [what, got, want])
		_failed += 1


func _check(what: String, got: Variant, want: Variant) -> void:
	_checked += 1
	var ok: bool = got == want
	print("%s %s%s" % ["  ok  " if ok else "FAILED", what, "" if ok else " (got %s, want %s)" % [got, want]])
	if not ok:
		_failed += 1
