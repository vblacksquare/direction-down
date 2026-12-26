extends "res://tools/showcase/boss_film.gd"
## The Salt Waste's creatures in a running game, seen from a player's camera (FILM=salt_film boss_film.sh out.mp4
## --film-mode=gazer). --film-out=DIR: where stills are saved (the "shot" steps).

## A gazer comes up, looks, marks and comes with the mace; then a pincertail strikes.
const GAZER := [
	[0.0, "near", 24.0],
	[0.2, "spawn", ["salt_watcher", 11.0, 5.0]],
	[1.2, "shot", "gazer_appear"],
	[2.6, "shot", "gazer_look"],
	[3.4, "shot", "gazer_red"],
	[4.3, "shot", "gazer_marked"],
	[6.0, "shot", "gazer_march"],
	[8.2, "shot", "gazer_mace"],
	[9.5, "clear", 0],
	[10.0, "spawn", ["salt_pincer", 5.5, 2.5]],
	[11.2, "shot", "pincer_up"],
	[12.0, "shot", "pincer_rear"],
	[12.7, "shot", "pincer_down"],
	[13.6, "shot", "pincer_stuck"],
	[15.0, "end", 0],
]

var _shot := 0


func _ready() -> void:
	super()
	if _role != "":
		_steps = GAZER


func _direct() -> void:
	var w := world()
	if w and tick >= PREROLL and not w.players.is_empty():
		while _next < _steps.size() and seconds() >= float(_steps[_next][0]) and str(_steps[_next][1]) == "spawn":
			_spawn(w, _steps[_next][2])
			_next += 1
	super()


## [enemy, how many metres ahead of the player, how far to the right].
func _spawn(w: World, spec: Array) -> void:
	var player: Player = w.players.values()[0]
	var at := player.position + Vector3(float(spec[2]), 0.0, -float(spec[1]))
	at.y = w.level.height_at(at.x, at.z)
	var slot := w.enemies.spawn(str(spec[0]), at, {}, 1.0)
	w.enemies.yaw[slot] = PI


func _follow() -> void:
	super()
	if tick < PREROLL:
		return
	var shots: Array = _steps.filter(func(s: Array) -> bool: return s[1] == "shot")
	while _shot < shots.size() and seconds() >= float(shots[_shot][0]):
		_still(str(shots[_shot][2]))
		_shot += 1


func _still(name: String) -> void:
	var folder := Net.arg("film-out", "")
	if folder == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, name])
	print("[film] still %s" % name)
