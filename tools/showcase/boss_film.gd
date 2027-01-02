extends Node
## A whole boss fight by a script, filmed from a player's own camera: a headless server that runs the fight and
## one client that draws it, in lockstep. boss_film.sh runs both on a copy of the game, where this is an
## autoload. Without "--boss-film=<port>" it does nothing.
##
## The server's side follows SCRIPT; the client only turns its player's head to the boss.

## [seconds, what, argument]. "near": the player is put this many metres from the boss (from the boss point
## before there is one). "cast": the boss starts that attack. "health": set to this share. "look": the player
## looks away from the boss (1) or at it (0). "clear": every other enemy goes, so that its death is seen.
## "run": the player's own legs, [right, ahead]. "camera": seen from beside the fight, from this far right of, above and
## behind the middle between the boss and the player, looking at that height; 0: from the player's own camera. "grow":
## the tree's two minutes go by that many times as fast. "young": it is as small as it arrived.
const SCRIPT := [
	[0.0, "near", 24.0],
	[1.5, "activate", 0],
	[9.0, "near", 17.0],
	# It falls, and the player steps aside.
	[10.0, "cast", "treant_fall"],
	[10.9, "run", [1.0, 0.0]],
	[12.3, "run", [0.0, 0.0]],
	# The same from beside it.
	[18.0, "near", 15.0],
	[18.0, "camera", [40.0, 13.0, 16.0, 7.0]],
	[19.0, "cast", "treant_fall"],
	[20.2, "run", [-1.0, 0.0]],
	[21.6, "run", [0.0, 0.0]],
	# Its roots after one who runs away from it and back: a line of them for it to fall on.
	[27.0, "camera", 0],
	[27.0, "near", 9.0],
	[28.0, "cast", "treant_roots"],
	[29.4, "run", [0.0, -1.0]],
	[31.9, "run", [0.0, 1.0]],
	[34.0, "run", [0.0, 0.0]],
	# What they left stands between the two: the fall the tree is lured into.
	[34.5, "behind", 20.0],
	[34.6, "camera", [30.0, 12.0, 6.0, 6.0]],
	[35.2, "cast", "treant_fall"],
	[36.2, "run", [1.0, 0.0]],
	[38.0, "run", [0.0, 0.0]],
	# Out of its reach.
	[47.0, "camera", 0],
	[47.0, "near", 55.0],
	[48.0, "cast", "treant_sink"],
	[52.2, "run", [0.0, -1.0]],
	[54.2, "run", [0.0, 0.0]],
	# Two minutes in six seconds.
	[57.0, "young", 0],
	[59.0, "near", 30.0],
	[59.0, "camera", [44.0, 10.0, 10.0, 15.0]],
	[60.0, "grow", 20.0],
	[68.0, "camera", 0],
	[68.0, "near", 30.0],
	[69.0, "cast", "treant_fall"],
	[69.6, "run", [1.0, 0.0]],
	[71.6, "run", [0.0, 0.0]],
	[77.0, "near", 30.0],
	[77.0, "camera", [44.0, 12.0, 8.0, 12.0]],
	[77.5, "clear", 0],
	[78.0, "kill", 0],
	[85.0, "end", 0],
]
## Only how it goes about under the ground.
const SCRIPT_UNDER := [
	[0.0, "near", 24.0],
	[1.0, "activate", 0],
	[8.0, "near", 55.0],
	[9.0, "cast", "treant_sink"],
	[13.2, "run", [0.0, -1.0]],
	[15.2, "run", [0.0, 0.0]],
	[18.0, "end", 0],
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
## The camera beside the fight, and where it is from there; null while the player's own is used.
var _beside: Camera3D
var _from: Variant = null
## How many times as fast the boss grows older (the step "grow").
var _ages := 1.0
## Where the boss was last.
var _last := Vector3.INF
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
	_steps = {"away": SCRIPT_AWAY, "under": SCRIPT_UNDER}.get(Net.arg("film-mode", ""), SCRIPT)
	_crowd = int(Net.arg("film-crowd", "0"))
	seed(7)
	if _role == "server":
		# Nor does its head choose for it (mods/core/warband).
		Hooks.on("boss.choose", func(ctx: Dictionary) -> void: ctx.scores.clear())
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
			elif step[1] == "run":
				_run(Vector2(step[2][0], step[2][1]))
			elif step[1] == "camera":
				_from = step[2] if step[2] is Array else null
				if _beside:
					_beside.current = false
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
	if fight.stage == "fight" and _ages > 1.0:
		var memory: Dictionary = w.enemies.memories[fight.slot]
		memory.treant_age = float(memory.get("treant_age", 0.0)) + (_ages - 1.0) * NetConst.PHYS_DT
	while _next < _steps.size() and seconds() >= float(_steps[_next][0]):
		var step: Array = _steps[_next]
		_next += 1
		match str(step[1]):
			"near":
				_near(w, player, float(step[2]))
			"behind":
				_behind_roots(w, player, float(step[2]))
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
			"grow":
				if fight.stage == "fight":
					_ages = float(step[2])
			"young":
				if fight.stage == "fight":
					w.enemies.memories[fight.slot].merge({"treant_age": 0.0, "treant_grown": 1.0}, true)
					w.enemies.set_body(fight.slot, 1.0, w.enemies.own_time[fight.slot])
			"clear":
				for i in w.enemies.size:
					if _crowd == 0 and w.enemies.alive[i] == 1 and i != fight.slot:
						w.enemies.kill(i)
			"kill":
				if fight.stage == "fight":
					w.enemies.hp[fight.slot] = 0.0
					w.on_killed({"kind": "player", "id": player.peer_id}, {"kind": "enemy", "id": fight.slot}, {})


## The player is put `metres` from the boss, beyond the most of its roots that lie one way.
func _behind_roots(w: World, player: Player, metres: float) -> void:
	var slot := w.boss_fight.slot
	var from: Vector3 = w.enemies.pos[slot]
	var tree: GDScript = load("res://mods/core/boss.gd")
	var standing: Array = tree.roots(w)
	var shape: AttackShapeDef = Content.attack_shapes["treant_fall"]
	var length: float = tree.LENGTH * w.enemies.scale_of(slot)
	var best := Vector3(0.0, 0.0, 1.0)
	var most := 0
	for one: Dictionary in standing:
		var way := Vector3(one.center.x - from.x, 0.0, one.center.z - from.z).normalized()
		var lane := {"points": [from], "yaw": atan2(-way.x, -way.z), "length": length}
		var under := standing.filter(func(s: Dictionary) -> bool:
			return shape.touches(lane, from, s.center, tree.ROOT_SIZE.x * 0.5)).size()
		if under > most:
			most = under
			best = way
	var at := from + best * metres
	at.y = w.level.height_at(at.x, at.z) + 0.05
	player.teleport(at)
	print("[film] %d roots one way of %d" % [most, standing.size()])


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

## The player's own legs: right and ahead, -1..1.
func _run(way: Vector2) -> void:
	for pair: Array in [["move_right", way.x], ["move_left", -way.x], ["move_forward", way.y], ["move_back", -way.y]]:
		if float(pair[1]) > 0.0:
			Input.action_press(pair[0], float(pair[1]))
		else:
			Input.action_release(pair[0])


## The fight seen from beside it (the step "camera").
func _look_from_beside(w: World, boss: Vector3) -> void:
	if _from == null:
		if _beside and not w.local_player.camera.current:
			w.local_player.camera.make_current()
		return
	if _beside == null:
		_beside = Camera3D.new()
		_beside.fov = 62.0
		_beside.far = 900.0
		w.add_child(_beside)
	var me := w.local_player.position
	var way := Vector3(me.x - boss.x, 0.0, me.z - boss.z).normalized()
	var middle := boss + way * minf(Vector2(me.x - boss.x, me.z - boss.z).length(), 14.0) * 0.55
	if not _beside.current:
		_beside.position = middle + way.cross(Vector3.UP) * float(_from[0]) + Vector3.UP * float(_from[1]) + way * float(_from[2])
		_beside.make_current()
	_beside.look_at(Vector3(middle.x, boss.y + float(_from[3]), middle.z))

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
	if at != null:
		_last = at
	elif _last == Vector3.INF:
		at = w.boss_view.point()
	# (Dead, it still lies where it stood.)
	var to: Vector3 = (at if at != null else _last) - me.position
	var yaw := atan2(-to.x, -to.z) + (2.2 if _away else 0.0)
	var flat := Vector2(to.x, to.z).length()
	# At the middle of the figure, a little more up the nearer it is.
	var pitch := clampf(atan2(to.y + 3.6 - 2.4, maxf(flat, 4.0)), -0.2, 0.42)
	var weight := 1.0 - exp(-delta * 3.0) if tick > PREROLL else 1.0
	me.yaw = lerp_angle(me.yaw, yaw, weight)
	me.pitch = lerpf(me.pitch, pitch, weight)
	_look_from_beside(w, me.position + to)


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
