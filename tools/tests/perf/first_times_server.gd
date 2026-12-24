extends Node
## The server of the city part of first_times.gd: the game's own server, which also does what no console command
## does, start a named attack of the boss, or shoot a watchtower's lamp out. The profile leaves the order in user://
## (both run in the same folder).

const ORDERS := "user://first_times_orders"
## Seconds before run.gd gives up on it: as long as the longest profile.
const TIME_LIMIT := 2400.0

var _main: Node


func _ready() -> void:
	_main = load("res://src/main.tscn").instantiate()
	_main.name = "Main"
	get_tree().root.add_child.call_deferred(_main)


func _physics_process(_delta: float) -> void:
	if not FileAccess.file_exists(ORDERS):
		return
	var words := FileAccess.get_file_as_string(ORDERS).split(" ", false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ORDERS))
	var world: World = _main.get("world")
	if world == null or words.size() < 2:
		return
	match words[0]:
		"cast":
			# Only the one asked for: what it is casting is called off, and it starts nothing of its own.
			var fight := world.boss_fight
			if fight.stage != "fight":
				printerr("[first] no boss to cast %s" % words[1])
				return
			world.enemy_attacks.end_casts()
			for carrier: Dictionary in world.enemy_attacks.carriers.values():
				carrier.wait = 1000.0
			world.enemy_attacks.cast(Content.enemy_attacks[words[1]], fight.slot, world.enemies.pos[fight.slot])
		"quiet":
			for carrier: Dictionary in world.enemy_attacks.carriers.values():
				carrier.wait = 1000.0
		"lamp":
			world.entities.hurt(int(words[1]), 1.0e6, {}, "pure")
