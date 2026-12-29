extends Node
## What the base game's enemies cost the director: whoever flies or strikes from afar costs more than anyone who comes
## up on foot. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/enemy_prices.gd

## Those who strike from afar without an EnemyDef.projectile: by an attack of their own mind.
const BY_MIND := ["army_mortar", "storm_moth", "mire_fisher"]
## Those who keep their distance and strike nobody from there.
const HELPERS := ["army_herald"]

var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	var dear: Array[EnemyDef] = []
	var on_foot: Array[EnemyDef] = []
	for def: EnemyDef in Content.enemies.values():
		# Bosses are not bought, nor is what only they call (no cost and no weight), and the heart of a camp stands
		# where it is.
		if not def.boss.is_empty() or def.speed <= 0.0 or (def.cost <= 0.0 and def.weight <= 0.0):
			continue
		if def.fly_height > 0.0 or def.projectile != "" or def.id in BY_MIND:
			dear.append(def)
		else:
			on_foot.append(def)
			_check("%s keeps its distance: it belongs to BY_MIND or HELPERS here" % def.id,
				def.preferred_range <= 0.0 or def.id in HELPERS, true)
	_check("those who strike by a mind of their own are all in the game",
		BY_MIND.filter(func(id: String) -> bool: return not Content.enemies.has(id)), [])
	_check("there are both kinds", [dear.is_empty(), on_foot.is_empty()], [false, false])
	var by_cost := func(a: EnemyDef, b: EnemyDef) -> bool: return a.cost < b.cost
	on_foot.sort_custom(by_cost)
	var dearest: EnemyDef = on_foot[-1]
	for def in dear:
		_check("%s (%s) costs more than %s (%s), the dearest of those on foot"
			% [def.id, def.cost, dearest.id, dearest.cost], def.cost > dearest.cost, true)
	print("[test] enemy_prices: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("[test] FAILED %s: got %s, want %s" % [what, got, want])
