extends "res://tools/tests/lib/level_test.gd"
## The checks of level_seeds.gd on two more seeds. Exits with code 1 if a check fails.

func _ready() -> void:
	_load_pieces()
	_check_seeds([20260101, -7])
	_finish("level_seeds_more")
