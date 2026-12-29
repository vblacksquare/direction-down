extends "res://tools/showcase/boss_film.gd"
## The third boss on film (FILM=guardian_film boss_film.sh out.mp4): its whole fight, or with --film-mode=lineup one
## frame of it beside the two other bosses. --film-out=DIR: where stills are saved (the "shot" steps).

const FIGHT := [
	[0.0, "near", 24.0],
	[5.0, "call", 0],
	[7.4, "shot", "arrival_breaking"],
	[10.4, "shot", "arrival_down"],
	[12.0, "home", 0],
	[12.0, "near", 15.0],
	[12.6, "cast", "guardian_lash"],
	[13.4, "shot", "lash_warning"],
	[14.1, "shot", "lash"],
	[15.6, "home", 0],
	[15.6, "near", 30.0],
	[16.0, "cast", "guardian_hurl"],
	[17.0, "shot", "hurl_warning"],
	[18.0, "shot", "hurl_flying"],
	[20.0, "home", 0],
	[20.0, "near", 30.0],
	[20.5, "cast", "guardian_leap"],
	[21.6, "shot", "leap_warning"],
	[22.2, "shot", "leap_landed"],
	[22.9, "shot", "leap_ring"],
	[25.5, "home", 0],
	[25.5, "near", 30.0],
	[26.0, "cast", "guardian_chains"],
	[27.3, "shot", "chains_warning"],
	[28.0, "shot", "chains_fallen"],
	[31.0, "shot", "chains_lying"],
	[38.5, "clear", 0],
	[39.0, "home", 0],
	[39.0, "near", 30.0],
	[39.5, "cast", "guardian_toll"],
	[40.8, "shot", "toll_warning"],
	[41.8, "shot", "toll_answered"],
	[43.0, "clear", 0],
	[43.0, "health", 0.28],
	[43.5, "home", 0],
	[43.5, "near", 30.0],
	[44.0, "cast", "guardian_furnace"],
	[45.2, "shot", "furnace_slabs"],
	[46.8, "shot", "furnace_opening"],
	[47.9, "shot", "furnace_wall"],
	[49.2, "shot", "furnace_round"],
	[50.6, "shot", "furnace_far"],
	[52.5, "shot", "furnace_open"],
	[55.0, "home", 0],
	[55.0, "near", 30.0],
	[55.5, "kill", 0],
	[61.0, "shot", "death"],
	[63.0, "end", 0],
]
## One frame: the Guardian, the Rotten Tree to its right hand, the Keeper to its left, and the hero before them.
const LINEUP := [
	[0.0, "near", 34.0],
	[0.5, "call", 0],
	[8.0, "lineup", 0],
	[10.5, "shot", "lineup"],
	[11.0, "near", 21.0],
	[13.5, "shot", "lineup_near"],
	[14.0, "end", 0],
]

## The city's square before the fight, from 100, 40 and 10 metres, and the waking (--film-mode=sleep with
## --test-planet=native_city). "stand": the player is put so many metres from the point, towards the landing.
const SLEEP := [
	[0.0, "stand", 100.0],
	[3.0, "shot", "sleep_100"],
	[3.5, "stand", 40.0],
	[6.5, "shot", "sleep_40"],
	[7.0, "stand", 11.0],
	[8.5, "shot", "sleep_10a"],
	[9.5, "shot", "sleep_10b"],
	[10.5, "shot", "sleep_10c"],
	[11.0, "stand", 24.0],
	[13.0, "call", 0],
	[13.3, "shot", "wake_00"],
	[14.1, "shot", "wake_01"],
	[14.6, "shot", "wake_02"],
	[15.1, "shot", "wake_03"],
	[15.6, "shot", "wake_04"],
	[16.1, "shot", "wake_05"],
	[16.6, "shot", "wake_06"],
	[17.2, "shot", "wake_07"],
	[17.9, "shot", "wake_08"],
	[18.4, "shot", "wake_09"],
	[19.5, "shot", "wake_10"],
	[21.0, "shot", "wake_11"],
	[24.0, "end", 0],
]

var _shot := 0
var _mine := 0


func _ready() -> void:
	super()
	if _role != "":
		_steps = {"lineup": LINEUP, "sleep": SLEEP}.get(Net.arg("film-mode", ""), FIGHT)
		# Only the script casts: a thinking boss would otherwise choose attacks of its own between them.
		Hooks.on("boss.choose", func(ctx: Dictionary) -> void: ctx.scores.clear())


func _direct() -> void:
	var w := world()
	if w and tick >= PREROLL:
		while _next < _steps.size() and seconds() >= float(_steps[_next][0]) \
				and str(_steps[_next][1]) in ["call", "lineup", "stand", "home"]:
			if _steps[_next][1] == "call":
				w.boss_fight.activate({"kind": "none", "id": 0}, "guardian")
			elif _steps[_next][1] == "home":
				_home(w)
			elif _steps[_next][1] == "stand":
				_stand(w, float(_steps[_next][2]))
			else:
				_line_up(w)
			_next += 1
	super()


## The boss back to its point, so that "near" never puts the hero past the edge of the map.
func _home(w: World) -> void:
	var fight := w.boss_fight
	if fight.stage != "fight":
		return
	var at := fight.point()
	at.y = w.level.height_at(at.x, at.z)
	w.enemies.pos[fight.slot] = at


func _stand(w: World, metres: float) -> void:
	var from := w.boss_fight.point()
	var at := from - Vector3(from.x, 0.0, from.z).normalized() * metres
	at.y = w.level.height_at(at.x, at.z) + 0.05
	for player: Player in w.players.values():
		player.teleport(at)


func _line_up(w: World) -> void:
	var fight := w.boss_fight
	if fight.stage != "fight":
		return
	w.enemy_attacks.end_casts()
	w.enemies_frozen = true
	# In front of the boss point, so that what stands on it is behind them.
	var point := fight.point() + Vector3(0.0, 0.0, 10.0)
	point.y = w.level.height_at(point.x, point.z)
	w.enemies.pos[fight.slot] = point
	w.enemies.yaw[fight.slot] = PI
	for spec: Array in [["rotten_treant", Vector3(-15.0, 0.0, 2.0)], ["drowned_keeper", Vector3(15.5, 0.0, 3.0)]]:
		var at: Vector3 = point + spec[1]
		at.y = w.level.height_at(at.x, at.z)
		var slot := w.enemies.spawn(spec[0], at, {}, 1.0)
		w.enemies.settle(slot)
		w.enemies.yaw[slot] = PI
	# The first three enemies, in front of them.
	for spec: Array in [["spider", Vector3(-6.0, 0.0, 9.0)], ["golem", Vector3(6.5, 0.0, 8.0)],
			["wisp", Vector3(-9.5, 0.0, 8.0)]]:
		var at: Vector3 = point + spec[1]
		at.y = w.level.height_at(at.x, at.z) + float(Content.enemies[spec[0]].fly_height)
		var slot := w.enemies.spawn(spec[0], at, {}, 1.0)
		w.enemies.settle(slot)
		w.enemies.yaw[slot] = PI


var _last_us := 0


## --film-measure: a frame that stalls says when it did.
func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	if Net.has_arg("film-measure") and _role == "client" and tick > PREROLL and _last_us > 0 and now - _last_us > 90000:
		print("[measure] stall %.0f ms at %.2f s" % [(now - _last_us) / 1000.0, seconds()])
	_last_us = now
	super(delta)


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
