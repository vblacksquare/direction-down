extends "res://tools/tests/lib/level_test.gd"
## The level generator (docs/level-blocks.md): the same seed gives the same level, and the level obeys the
## rules (no overlaps, every cell covered, flat spawn and target, water, structures, rivers, craters).
## level_seeds_more.gd does the same for other seeds. Exits with code 1 if a check fails.

func _ready() -> void:
	_load_pieces()
	_check_seeds([1, 42])
	_finish("level_seeds")
