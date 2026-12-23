extends Node
## A whole boss fight by a script, filmed from a player's own camera: a headless server that runs the fight and
## one client that draws it, in lockstep. boss_film.sh runs both on a copy of the game, where this is an
## autoload. Without "--boss-film=<port>" it does nothing.
##
## The server's side follows SCRIPT; the client only turns its player's head to the boss.

## [seconds, what, argument]. "near": the player is put this many metres from the boss (from the boss point
## before there is one). "cast": the boss starts that attack. "health": set to this share. "look": the player
## looks away from the boss (1) or at it (0). "clear": every other enemy goes, so that its death is seen.
const SCRIPT := [
	[0.0, "near", 26.0],
	[1.5, "activate", 0],
	[9.5, "near", 11.0],
	[9.6, "cast", "treant_swipe_right"],
	[12.0, "cast", "treant_swipe_left"],
	[14.5, "near", 14.0],
	[15.0, "cast", "treant_slam"],
	[19.5, "near", 22.0],
	[20.0, "cast", "treant_vines"],
	[27.0, "near", 17.0],
	[27.5, "health", 0.6],
	[31.0, "cast", "treant_slam"],
	[35.0, "near", 10.0],
	[35.2, "cast", "treant_swipe_right"],
	[37.5, "health", 0.3],
	[41.0, "cast", "treant_vines"],
	[47.5, "near", 15.0],
	[48.0, "cast", "treant_slam"],
	[52.5, "near", 42.0],
	[56.0, "near", 18.0],
	[56.5, "clear", 0],
	[57.0, "kill", 0],
	[65.0, "end", 0],
]
## Another, for a player far off who looks elsewhere while it arrives.
const SCRIPT_AWAY := [
	[0.0, "near", 45.0],
	[0.0, "look", 1],
	[1.0, "activate", 0],
	[5.5, "look", 0],
	[10.0, "end", 0],
]
## Ticks before the script starts: the grass grows in, the loading screen leaves.
const PREROLL := 540

var tick := -1
var _role := ""
var _listener: TCPServer
var _link: StreamPeerTCP
var _steps: Array = []
var _next := 0
var _away := false
var _waited := 0
var _crowd := 0
var _frame_us := 0
var _worst := 0.0
var _times: PackedFloat32Array = []
## Of the same frames, what does not depend on how busy the machine is: GPU time, draw calls, triangles.
var _gpu: PackedFloat32Array = []
var _draws: PackedFloat32Array = []
var _tris: PackedFloat32Array = []
var _mark := "start"


func _ready() -> void:
	if not Net.has_arg("boss-film"):
		set_physics_process(false)
		set_process(false)
		return
	process_physics_priority = 1000
	_role = "server" if Net.has_arg("server") else "client"
	_steps = SCRIPT_AWAY if Net.arg("film-mode", "") == "away" else SCRIPT
	_crowd = int(Net.arg("film-crowd", "0"))
	seed(7)
	if _role == "server":
		_listener = TCPServer.new()
		_listener.listen(int(Net.arg("boss-film")), "127.0.0.1")


func world() -> World:
	var main := get_tree().root.get_node_or_null("Main")
	return main.get("world") if main else null


func seconds() -> float:
	return (tick - PREROLL) / 60.0


func _physics_process(_delta: float) -> void:
	if _role == "server":
		_serve()
	else:
		_follow()


func _serve() -> void:
	if _link == null:
		if not _listener.is_connection_available():
			return
		_link = _listener.take_connection()
		_link.set_no_delay(true)
		Engine.max_fps = 0
	if not _wait(_link, 1):
		get_tree().quit()
		return
	_link.get_u8()
	tick += 1
	_direct()
	_link.put_32(tick)


func _follow() -> void:
	if _link == null:
		var w := world()
		if w == null or w.local_player == null:
			_waited += 1
			if _waited > 3600:
				printerr("[film] never got into the match")
				get_tree().quit(1)
			return
		_link = StreamPeerTCP.new()
		_link.connect_to_host("127.0.0.1", int(Net.arg("boss-film")))
		while _link.get_status() == StreamPeerTCP.STATUS_CONNECTING:
			OS.delay_usec(200)
			_link.poll()
		_link.set_no_delay(true)
	_link.put_u8(1)
	if not _wait(_link, 4):
		get_tree().quit()
		return
	tick = _link.get_32()
	if tick == PREROLL:
		print("[film] starts at movie frame %d" % Engine.get_process_frames())
	if tick >= PREROLL:
		while _next < _steps.size() and seconds() >= float(_steps[_next][0]):
			var step: Array = _steps[_next]
			if step[1] in ["activate", "cast", "health", "kill"]:
				_report()
				_mark = str(step[1]) + (" " + str(step[2]) if step[1] in ["cast", "health"] else "")
				print("[film] %.1f %s (movie frame %d)" % [seconds(), _mark, Engine.get_process_frames()])
			elif step[1] == "look":
				_away = int(step[2]) == 1
			elif step[1] == "end":
				_report()
				get_tree().quit()
			_next += 1


func _wait(c: StreamPeerTCP, bytes: int) -> bool:
	while c.get_available_bytes() < bytes:
		c.poll()
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return false
		OS.delay_usec(40)
	return true


# --- The server ---------------------------------------------------------------------

func _direct() -> void:
	var w := world()
	var fight := w.boss_fight
	if tick == 0:
		w.director.enabled = false
		w.run_time = 0.0
		for i in w.enemies.size:
			if w.enemies.alive[i] == 1:
				w.enemies.kill(i)
	var player: Player = w.players.values()[0] if not w.players.is_empty() else null
	if player == null or tick < PREROLL:
		if player and tick == 1:
			_near(w, player, float(_steps[0][2]))
		return
	player.hp = float(player.stats["max_health"])
	# Its own choice of blows is held back: the script casts them.
	if fight.stage == "fight" and w.enemy_attacks.carriers.has(fight.slot):
		w.enemy_attacks.carriers[fight.slot].wait = 1000.0
	while _next < _steps.size() and seconds() >= float(_steps[_next][0]):
		var step: Array = _steps[_next]
		_next += 1
		match str(step[1]):
			"near":
				_near(w, player, float(step[2]))
			"activate":
				fight.activate({"kind": "none", "id": 0})
				_fill(w)
			"cast":
				if fight.stage == "fight":
					var def: EnemyAttackDef = Content.enemy_attacks[step[2]]
					w.enemy_attacks.cast(def, fight.slot, w.enemies.pos[fight.slot])
			"health":
				if fight.stage == "fight":
					w.enemies.hp[fight.slot] = w.enemies.max_hp[fight.slot] * float(step[2])
			"clear":
				for i in w.enemies.size:
					if _crowd == 0 and w.enemies.alive[i] == 1 and i != fight.slot:
						w.enemies.kill(i)
			"kill":
				if fight.stage == "fight":
					w.enemies.hp[fight.slot] = 0.0
					w.on_killed({"kind": "player", "id": player.peer_id}, {"kind": "enemy", "id": fight.slot}, {})


## The player is put `metres` south of the boss, or of its point.
func _near(w: World, player: Player, metres: float) -> void:
	var fight := w.boss_fight
	var from: Vector3 = w.enemies.pos[fight.slot] if fight.stage == "fight" else fight.point()
	var at := from + Vector3(0.0, 0.0, metres)
	at.y = w.level.height_at(at.x, at.z) + 0.05
	player.teleport(at)


## A crowd round the fight, to see how it holds up (--film-crowd=N spiders).
func _fill(w: World) -> void:
	var at := w.boss_fight.point()
	for i in _crowd:
		var a := randf() * TAU
		var p := at + Vector3(cos(a), 0.0, sin(a)) * randf_range(12.0, 34.0)
		p.y = w.level.height_at(p.x, p.z)
		w.enemies.spawn("spider", p, {}, 1.0)


# --- The client ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if _role != "client" or tick < 0:
		return
	var now := Time.get_ticks_usec()
	if Net.has_arg("film-measure"):
		var view := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(view, true)
		if tick > PREROLL:
			_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			_draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			_tris.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if tick > PREROLL and _frame_us > 0:
		var ms := (now - _frame_us) / 1000.0
		_times.append(ms)
		_worst = maxf(_worst, ms)
	_frame_us = now
	var w := world()
	if w == null or w.local_player == null:
		return
	var me := w.local_player
	var at: Variant = w.boss_view.boss_position()
	var to: Vector3 = (at if at != null else w.boss_view.point()) - me.position
	var yaw := atan2(-to.x, -to.z) + (2.2 if _away else 0.0)
	var flat := Vector2(to.x, to.z).length()
	# At the middle of the figure, a little more up the nearer it is.
	var pitch := clampf(atan2(to.y + 3.6 - 2.4, maxf(flat, 4.0)), -0.2, 0.42)
	var weight := 1.0 - exp(-delta * 3.0) if tick > PREROLL else 1.0
	me.yaw = lerp_angle(me.yaw, yaw, weight)
	me.pitch = lerpf(me.pitch, pitch, weight)


## The frames of the last step, for --film-measure: how long they took.
func _report() -> void:
	if not Net.has_arg("film-measure") or _times.is_empty():
		return
	var sorted := _times.duplicate()
	sorted.sort()
	print("[measure] %-28s frames %4d  median %.1f ms  p95 %.1f ms  worst %.1f ms" % [_mark, sorted.size(),
		sorted[sorted.size() / 2], sorted[int(sorted.size() * 0.95)], _worst])
	if not _gpu.is_empty():
		for values: PackedFloat32Array in [_gpu, _draws, _tris]:
			values.sort()
		print("[measure] %-28s gpu median %.2f p95 %.2f worst %.2f ms  draws %d max %d  triangles %dk max %dk" % [_mark,
			_gpu[_gpu.size() / 2], _gpu[int(_gpu.size() * 0.95)], _gpu[-1], _draws[_draws.size() / 2], _draws[-1],
			_tris[_tris.size() / 2] / 1000.0, _tris[-1] / 1000.0])
		_gpu.clear()
		_draws.clear()
		_tris.clear()
	_times.clear()
	_worst = 0.0
