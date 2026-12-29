extends Node
## Who strays to which planet (mods/core/creature_range.gd): every creature of the later planets lives on more than one,
## is met most at home, and no planet is overrun by guests. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/creature_range.gd

const CreatureRange := preload("res://mods/core/creature_range.gd")
## Creature -> the planet it belongs to.
const HOME := {
	"hollow_hanger": "hollow", "hollow_listener": "hollow", "roots_shaggy": "great_roots", "roots_imp": "great_roots",
	"salt_pincer": "salt_waste", "salt_watcher": "salt_waste", "storm_moth": "storm_roost",
	"fields_locust": "barren_fields", "fields_cockerel": "barren_fields", "mire_turtle": "warm_mire",
	"mire_fisher": "warm_mire", "frozen_hammer": "frozen_reach", "frozen_blades": "frozen_reach",
	"coast_spitter": "ashen_coast",
}
## Guests are at most this share of the weight of a planet's creatures.
const MOST := 0.4

var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	var route := Journey.route()
	_check("the journey has ten planets", route.size(), 10)
	_check("there are guests on every one", route.filter(func(id: String) -> bool: return not CreatureRange.GUESTS.has(id)), [])
	for id: String in HOME:
		var def: EnemyDef = Content.enemies[id]
		var at_home := Fauna.weight(def, HOME[id])
		var others := route.filter(func(p: String) -> bool: return p != HOME[id] and Fauna.weight(def, p) > 0.0)
		_check(id + " lives on more than one planet", others.is_empty(), false)
		_check(id + " weighs less than half as much away from home",
			others.filter(func(p: String) -> bool: return Fauna.weight(def, p) >= at_home * 0.5), [])
	for planet: String in CreatureRange.GUESTS:
		var guests: Dictionary = CreatureRange.GUESTS[planet]
		_check("the guests of '%s' are known, and none is at home there" % planet,
			guests.keys().filter(func(id: String) -> bool: return HOME.get(id, planet) == planet), [])
		var all := 0.0
		var strange := 0.0
		for id: String in Fauna.of(planet):
			if (Content.enemies[id] as EnemyDef).faction != Fauna.FACTION:
				continue
			var weight := Fauna.weight(Content.enemies[id], planet)
			all += weight
			strange += weight if guests.has(id) else 0.0
		print("[test] '%s': guests %.0f%%" % [planet, 100.0 * strange / all])
		_check("the guests of '%s' stay the fewer" % planet, strange / all <= MOST, true)
	print("[test] creature_range: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got == want:
		return
	_failed += 1
	print("[test] FAILED %s: got %s, want %s" % [what, got, want])
