extends Node
## The trailer's stage: every shot is a real match (a server and its clients) played by a script (shots/*.gd) and
## filmed by a camera of its own, without a window. play.py runs one on a copy of the game (prepare.sh), where this is an
## autoload. One match plays any number of shots, one after the other (_next).
##
## All processes wait for each other after each physics tick, so a shot stays smooth however long a frame takes to
## draw. show_time() is the shot's time in all of them, seconds of the game: slow motion (TrailerShot.speed) stretches it.

## Physics ticks of the shot that runs; -1: none does.
var tick := -1
var shot: TrailerShot
## Which shot of the queue runs (a number the server hands round with every tick).
var reel := 0
var cam: Camera3D
var role := ""
var _time := 0.0
var _port := 0
var _count := 1
var _listener: TCPServer
var _peers: Array[StreamPeerTCP] = []
var _link: StreamPeerTCP
var _waited := 0
var _filming := false
## The reel the camera was set up for, its name, and its frames so far (stills).
var _seen := 0
var _shown := ""
var _still := 0
## What each layer of the interface showed before it was taken off the picture.
var _hidden := {}
## Player -> the items they came with: a shot may give them others.
var _kits := {}


func _ready() -> void:
	if not Net.has_arg("trailer"):
		set_physics_process(false)
		set_process(false)
		return
	process_physics_priority = 1000
	process_priority = 1000
	_port = int(Net.arg("trailer"))
	_count = int(Net.arg("cast", "1"))
	role = "server" if Net.has_arg("server") else Net.arg("name")
	if not filming():
		Engine.max_fps = 60  # until everybody is there
	if role == "server":
		_listener = TCPServer.new()
		_listener.listen(_port, "127.0.0.1")


func filming() -> bool:
	return Net.has_arg("film")


func show_time() -> float:
	return _time - shot.preroll if shot else 0.0


## Where the plants grow and the rain falls: round the camera (World._process in the copy).
func eye(feet: Vector3) -> Vector3:
	return cam.global_position if cam and cam.is_inside_tree() and shot and not shot.played else feet


## The queue: $TRAILER_QUEUE, a file of lines "<number> <shot>", read again whenever it changes. The numbers grow; a
## shot is loaded from the disk anew each time, so one match serves while it is being worked on. "quit" ends it.
func _next() -> int:
	for line in FileAccess.get_file_as_string(OS.get_environment("TRAILER_QUEUE")).split("\n", false):
		var n := int(line.get_slice(" ", 0))
		if n > reel:
			return n
	return reel


func _begin(n: int) -> void:
	reel = n
	tick = -1
	_time = 0.0
	_filming = false
	var name := ""
	for line in FileAccess.get_file_as_string(OS.get_environment("TRAILER_QUEUE")).split("\n", false):
		if int(line.get_slice(" ", 0)) == n:
			name = line.get_slice(" ", 1).strip_edges()
	if name == "quit":
		get_tree().quit()
		return
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(OS.get_environment("TRAILER_SHOTS").path_join(name + ".gd"))
	if script.reload() != OK:
		printerr("[trailer] %s does not compile" % name)
		shot = null
		return
	shot = script.new()
	shot.stage = self
	shot.rng.seed = hash(role)
	seed(hash(role + name))
	# What the game shows as it is played goes by the rules of a real run.
	Abilities.no_cooldowns = not shot.played
	Abilities.infinite_mana = not shot.played
	_shown = name
	var w := world()
	w.level.weather.fixed = shot.weather
	print("[trailer] %s: %s" % [role, name])


func _end() -> void:
	if _filming:
		print("[film] %s ends at movie frame %d" % [_shown, Engine.get_process_frames()])
	shot = null
	tick = -1
	Engine.time_scale = 1.0


func world() -> World:
	var main := get_tree().root.get_node_or_null("Main")
	return main.get("world") if main else null


func _physics_process(_delta: float) -> void:
	if role == "server":
		_serve()
	else:
		_follow()


func _step() -> void:
	if shot == null:
		return
	tick += 1
	var pace := clampf(shot.speed(show_time()), 0.02, 1.0)
	Engine.time_scale = pace
	_time += pace / 60.0


func _serve() -> void:
	if _peers.size() < _count:
		while _listener.is_connection_available():
			var c := _listener.take_connection()
			c.set_no_delay(true)
			_peers.append(c)
		if _peers.size() < _count:
			return
		Engine.max_fps = 0
	for c in _peers:
		if not _wait(c, 1):
			get_tree().quit()
			return
		c.get_u8()
	if shot == null:
		# Nothing to play: looked for now and then, and without burning the processor.
		OS.delay_msec(4)
		var n := _next()
		if n != reel:
			_begin(n)
	_step()
	var w := world()
	if shot:
		if tick == 0:
			_clear(w)
			w.run_time = shot.run_time
			shot.begin(w)
		shot.direct(w, show_time())
	for c in _peers:
		c.put_32(reel)
	if shot and show_time() >= shot.length:
		_end()


## What the last shot left.
func _clear(w: World) -> void:
	w.enemies.clear()
	w.projectiles.clear()
	for id: int in w.pickups.list.keys():
		w._s_pickup_removed.rpc(id)
		w.pickups.remove(id)
	w.thrown.clear()
	w.boss_fight.reset()
	w.evacuation.reset()
	w.invulnerable = not shot.played
	for p: Player in w.players.values():
		if not _kits.has(p):
			_kits[p] = p.items.duplicate()
		elif p.items != _kits[p]:
			outfit(w, p, _kits[p])
		p.effects.clear()
		p.clear_barriers()
		p.motor = PlayerMotor.new_state()
		p.hp = p.stats["max_health"]
		p.mana = p.stats["max_mana"]


## Server: these items and no others.
func outfit(w: World, p: Player, items: Dictionary) -> void:
	p.items = items.duplicate()
	p.recompute_stats()
	for peer in w.ready_peers:
		w._s_player_items.rpc_id(peer, p.peer_id, p.items)


func _follow() -> void:
	if _link == null:
		var w := world()
		if w == null or w.local_player == null or w.players.size() < _count or not w.local_player.alive:
			if _waited == 0:
				_waited = int(Time.get_unix_time_from_system())
			if Time.get_unix_time_from_system() - _waited > 600.0:
				printerr("[trailer] %s never got into the match" % role)
				get_tree().quit(1)
			return
		_link = StreamPeerTCP.new()
		_link.connect_to_host("127.0.0.1", _port)
		while _link.get_status() == StreamPeerTCP.STATUS_CONNECTING:
			OS.delay_usec(200)
			_link.poll()
		_link.set_no_delay(true)
		if not filming():
			Engine.max_fps = 0
	_link.put_u8(1)
	if not _wait(_link, 4):
		get_tree().quit()
		return
	var n := _link.get_32()
	if n != reel:
		_begin(n)
	_step()
	if shot and show_time() >= shot.length:
		_end()


func _wait(c: StreamPeerTCP, bytes: int) -> bool:
	while c.get_available_bytes() < bytes:
		c.poll()
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return false
		OS.delay_usec(40)
	return true


## Input frame of this process's player (Player._bot_input in the copy).
func input(p: Player, delta: float) -> Array:
	if shot == null or tick < 0:
		return [p.seq, 0.0, 0.0, p.yaw, p.pitch, 0, [], 0]
	return shot.input(p, show_time(), delta)


# --- The camera ------------------------------------------------------------------

## Nothing written on the picture: chat, titles, prices.
func _undress(w: World) -> void:
	for layer: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if not _hidden.has(layer):
			_hidden[layer] = layer.visible
		layer.visible = false
	for label: Label3D in w.find_children("*", "Label3D", true, false):
		label.layers = 0


## The interface as the player has it.
func _dress(w: World) -> void:
	for layer: Variant in _hidden:
		if is_instance_valid(layer):
			layer.visible = _hidden[layer]
	_hidden.clear()
	for label: Label3D in w.find_children("*", "Label3D", true, false):
		label.layers = 1


func _paint_rocks(w: World) -> void:
	# A thrown rock looks like a rock: in the game it still glows white.
	for i in w.projectile_view._defs.size():
		var def: ProjectileDef = w.projectile_view._defs[i]
		if def.id == "boulder":
			w.projectile_view._layers[i].material_override = Palette.toon(def.color)


func _process(delta: float) -> void:
	if not filming() or tick < 0 or shot == null:
		return
	var w := world()
	if w == null or w.local_player == null:
		return
	if cam == null:
		cam = Camera3D.new()
		cam.near = 0.03
		cam.far = Level.CAMERA_FAR
		w.add_child(cam)
		# The score is laid under it later.
		var music := AudioServer.get_bus_index("Music")
		if music >= 0:
			AudioServer.set_bus_mute(music, true)
		get_window().content_scale_size = Vector2i(1152, 648)
	if _seen != reel:
		_seen = reel
		if shot.played:
			_dress(w)
			w.local_player.camera.make_current()
		else:
			cam.make_current()
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		Settings.values.damage_numbers = shot.numbers
		Settings.values.hints = false
		shot.film_begin(w)
		shot.film(w, show_time(), 0.0)
		w.level.fill_scatter(w.local_player.position if shot.played else cam.global_position)
	if tick % 20 == 0:
		_paint_rocks(w)
	if not shot.played:
		_undress(w)
	shot.film(w, show_time(), delta)
	if show_time() < 0.0:
		return
	if not _filming:
		_filming = true
		_still = 0
		print("[film] %s starts at movie frame %d" % [_shown, Engine.get_process_frames()])
	var every := int(OS.get_environment("TRAILER_STILLS"))
	if every > 0:
		if _still % every == 0:
			var picture := get_viewport().get_texture().get_image()
			picture.resize(960, 540)
			picture.save_jpg(OS.get_environment("TRAILER_OUT").path_join("%03d_%04d.jpg" % [reel, _still]), 0.85)
		_still += 1
