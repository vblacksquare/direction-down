extends "res://tools/tests/perf/client.gd"
## The client's scripts a frame with a pack of spiders after the player (tools/tests/perf.sh horde_client).

const Pack := preload("res://tools/tests/perf/pack.gd")


func _setup_match(enemies: int) -> void:
	super(0)
	Pack.begin(self)
	_move_players()
	Pack.grow(self, enemies)


func _move_players() -> void:
	Pack.run(self)
