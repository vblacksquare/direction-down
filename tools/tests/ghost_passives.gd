extends Node
## The spearman's passives on a real server-side World: the bonus that follows his mana (ItemDef.mana_stats), and
## the stacks of ghostliness his damage leaves on enemies. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ghost_passives.gd

const NOBODY := {"kind": "none", "id": 0}
const InnatePack := preload("res://mods/core/innate_pack.gd")

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_mana()
	_check_stacks()
	_check_resist()
	_check_texts()
	print("[test] ghost_passives: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_mana() -> void:
	var p := _player(1, "navij")
	_check("full mana: the whole bonus", _bonus(p, 1.0), [25.0, 25.0, 30.0])
	_check("65%: half of it", _bonus(p, 0.65), [12.5, 12.5, 15.0])
	_check("30%: none", _bonus(p, 0.3), [0.0, 0.0, 0.0])
	_check("empty: a penalty, the crit chance stops at 0", _bonus(p, 0.0), [-10.71, -10.71, 0.0])
	_check("attacks are slower with it", p.attack_speed(), 1.0 - 0.1071, 0.001)
	p.items["leg_servos"] = 1
	p.items["targeting_module"] = 2
	p.recompute_stats()
	_check("it adds to the items' own stats", _bonus(p, 0.3), [14.0, 0.0, 20.0])
	_check("... the penalty too", _bonus(p, 0.0), [3.29, -10.71, 7.14])
	_check("... and does not pile up", _bonus(p, 1.0), [39.0, 25.0, 50.0])
	var other := _player(2, "archer")
	_check("others have none", _bonus(other, 1.0), [0.0, 0.0, 0.0])


func _check_stacks() -> void:
	var p := _player(3, "navij")
	var me := {"kind": "player", "id": 3}
	var e := _enemy()
	Combat.deal(_world, me, e, 1.0, "pure", 0.0)
	_check("damage of 1 leaves nothing", Effects.stacks(_world, e, "ghostly"), 0)
	Combat.deal(_world, me, e, 1.5, "magical", 0.0)
	_check("more than 1 leaves a stack, whatever its type", Effects.stacks(_world, e, "ghostly"), 1)
	for i in 5:
		Combat.deal(_world, me, e, 5.0, "pure", 0.0)
	_check("three at most", Effects.stacks(_world, e, "ghostly"), 3)
	_world.enemies._step_effects(e.id, 19.0)
	_check("they last", Effects.stacks(_world, e, "ghostly"), 3)
	Combat.deal(_world, me, e, 5.0, "pure", 0.0)
	_world.enemies._step_effects(e.id, 19.0)
	_check("a hit starts their time anew", Effects.stacks(_world, e, "ghostly"), 3)
	_world.enemies._step_effects(e.id, 1.5)
	_check("20 seconds later they are gone", [Effects.stacks(_world, e, "ghostly"), _world.enemies.fx_resist[e.id]], [0, 0.0])
	_player(4, "archer")
	Combat.deal(_world, {"kind": "player", "id": 4}, e, 5.0, "pure", 0.0)
	_check("others leave none", Effects.stacks(_world, e, "ghostly"), 0)
	p.items.erase("ghostliness")
	Combat.deal(_world, me, e, 5.0, "pure", 0.0)
	_check("nor does he without the second passive", Effects.stacks(_world, e, "ghostly"), 0)


func _check_resist() -> void:
	var e := _enemy()
	# Nobody's stacks go to the most the effect has; a hero's own stop at what his passive's level gives.
	var each := InnatePack.GHOSTLY_RESIST
	for i in InnatePack.GHOSTLY_MOST + 1:
		_check("physical damage with %d stacks" % i, _hit(e, "physical"), 100.0 + each * i, 0.01)
		Effects.apply(_world, NOBODY, e, "ghostly")
	_check("no more than the most of them", Effects.stacks(_world, e, "ghostly"), InnatePack.GHOSTLY_MOST)
	_check("magical damage is the same", _hit(e, "magical"), 100.0, 0.01)
	_world.enemies.stats[e.id].armor = 10.0
	var less := each * InnatePack.GHOSTLY_MOST
	_check("armor blocks %d points less" % less, _hit(e, "physical"),
		100.0 * (1.0 - StatBlock.armor_reduction(10.0)) + less, 0.01)
	var p := _player(5, "archer")
	Effects.apply(_world, NOBODY, {"kind": "player", "id": 5}, "ghostly", -1.0, 1.0, 2)
	_check("the effect works on players too", p.resist_from_effects(), -20.0)


func _check_texts() -> void:
	var tide := Describe.item(Content.items["ghost_tide"], 1)
	for part: String in ["Бонус скорости +25% при полной мане", "Бонус скорости атаки +25%", "Шанс крита +30%", "При 30% маны"]:
		_check("the card says: " + part, part in tide, true)
	var ghost := Describe.item(Content.items["ghostliness"], 1)
	for part: String in ["на 10%", "До 3 зарядов", "20 с"]:
		_check("the card says: " + part, part in ghost, true)


# --- Helpers -------------------------------------------------------------------

## [move speed, attack speed, crit chance] after an input frame that starts with this share of the mana.
func _bonus(p: Player, full: float) -> Array:
	p.mana = p.stats.max_mana * full
	p._simulate([0, 0.0, 0.0, 0.0, 0.0, 0, [], 0], NetConst.PHYS_DT)
	return ["move_speed_pct", "attack_speed_pct", "crit_chance"].map(
		func(id: String) -> float: return snappedf(p.stats[id], 0.01))


func _player(peer: int, character: String) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(peer * 3.0, 0.0, 0.0))
	_world.set_character(p, character)
	p.items = (Content.characters[character] as CharacterDef).items.duplicate()
	p.recompute_stats()
	return p


## A spider with a lot of health, so hits never kill it.
func _enemy() -> Dictionary:
	return {"kind": "enemy", "id": _world.enemies.spawn("spider", Vector3(0.0, 0.0, 20.0), {}, 250.0)}


func _hit(target: Dictionary, dtype: String) -> float:
	return Combat.deal(_world, NOBODY, target, 100.0, dtype, 0.0).amount


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance > 0.0 else got == want
	if got is Array and want is Array and want.all(func(v: Variant) -> bool: return v is float):
		ok = range(want.size()).all(func(i: int) -> bool: return absf(got[i] - want[i]) < 0.006)
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
