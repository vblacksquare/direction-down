extends RefCounted
## The creatures of the planets that came after the first three, a file for each planet: its enemies, its boss and what
## they do. Who lives where is said with ModApi.fauna, so a planet that is not in the game yet is no trouble.

const PLANETS: Array[GDScript] = [
	preload("hollow_fauna.gd"),
	preload("roots_fauna.gd"),
	preload("salt_fauna.gd"),
	preload("storm_fauna.gd"),
	preload("fields_fauna.gd"),
	preload("mire_fauna.gd"),
	preload("frozen_fauna.gd"),
]

## Kept: their behaviours belong to them.
var _planets: Array = []


func _init(api: ModApi) -> void:
	for planet in PLANETS:
		_planets.append(planet.new(api))


func register() -> void:
	for planet: RefCounted in _planets:
		planet.register()
