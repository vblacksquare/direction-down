class_name Scenes
extends Node
## Cutscenes and dialogues of mods (World.play_scene): camera moves, a letterbox, lines with a speaker and choices,
## drawn by ScenePlayer. The server sends a scene's steps once to those who watch it and hears back their choices,
## their votes to skip and that they are through; whoever joins later has no part in it. A scene a client plays by
## itself stays on that client.
##
## A step is a Dictionary of STEP_KEYS: "camera" (a Transform3D, or {"at": Vector3, "look": Vector3}), "fov", "move"
## (seconds of the glide there), "ease", "time" (how long the step lasts; 0: a line or a choice waits for the player, a
## bare camera move ends when it arrives), "text" and "speaker" (translation keys, "values" fill {0}...) and "choices"
## ([{"id", "text"}]). Options: OPTIONS.
##
## It sits at /root/Main/World/Scenes on the server and on clients and carries their RPCs.

const STEP_KEYS: PackedStringArray = ["camera", "fov", "move", "ease", "time", "text", "speaker", "values", "choices"]
const EASES: PackedStringArray = ["in_out", "linear", "in", "out"]
const OPTIONS := {"id": "", "skippable": true, "safe": true, "letterbox": true, "hide_hud": true, "hide_hero": false}
const MAX_STEPS := 64
## Seconds the server waits for a line or a choice before it takes it that nobody will answer, and on top of the whole.
const ANSWER_WAIT := 120.0
const SPARE := 30.0

var world: World
## Client: the scene on screen, null when none plays.
var player: ScenePlayer
## Server: id -> {"name", "steps", "options", "watching": {peer: true}, "all": [peers], "skips": {}, "answered": {},
## "until": msec}
var _playing: Dictionary = {}
var _next := 0


func _init() -> void:
	name = "Scenes"


func _ready() -> void:
	world = get_parent() as World
	set_physics_process(false)


## Plays `steps` to `who`: null or "all" (everybody in the match), a peer id, an array of peer ids or a body
## reference of a player. On a client: on this client alone. Returns the scene's id, 0 if nobody sees it.
func play(steps: Array, who: Variant = null, options: Dictionary = {}) -> int:
	var clean_steps := clean(steps)
	var settings := clean_options(options)
	if clean_steps.is_empty():
		return 0
	_next += 1
	if not world.is_server:
		_show(-_next, clean_steps, settings)
		return -_next
	var peers := _peers(who)
	if peers.is_empty():
		return 0
	# One scene a player at a time: the new one takes over.
	for id: int in _playing.keys():
		for peer: int in peers:
			_playing[id].watching.erase(peer)
		_check(id)
	var watching := {}
	var seconds := SPARE
	for peer: int in peers:
		watching[peer] = true
	for step: Dictionary in clean_steps:
		var time := float(step.get("time", 0.0))
		if time <= 0.0:
			time = ANSWER_WAIT if step.has("text") or step.has("choices") else float(step.get("move", ScenePlayer.MOVE))
		seconds += time
	var id := _next
	_playing[id] = {"name": str(settings.id), "steps": clean_steps, "options": settings, "watching": watching,
		"all": peers, "skips": {}, "answered": {}, "until": Time.get_ticks_msec() + int(seconds * 1000.0)}
	set_physics_process(true)
	for peer: int in peers:
		if world._reachable(peer):
			_s_play.rpc_id(peer, id, clean_steps, settings)
	return id


## Ends the scene `id`, or every one with 0. On a client: the one on its screen.
func stop(id: int = 0) -> void:
	if not world.is_server:
		if player and (id == 0 or player.scene_id == id):
			_close(true)
		return
	for other: int in _playing.keys():
		if id == 0 or other == id:
			_end(other, true)


## Server: whether `peer` watches a scene that keeps its watchers safe (World.ref_invulnerable).
func shields(peer: int) -> bool:
	for scene: Dictionary in _playing.values():
		if scene.options.safe and scene.watching.has(peer):
			return true
	return false


## Server: whether the scene `id` still plays.
func playing(id: int) -> bool:
	return _playing.has(id)


func peer_left(peer: int) -> void:
	for id: int in _playing.keys():
		var scene: Dictionary = _playing[id]
		scene.skips.erase(peer)
		if scene.watching.erase(peer):
			_check(id)


## A level or a run ends: so does every scene.
func clear() -> void:
	if world.is_server:
		stop()
	elif player:
		_close(true)


func _physics_process(_delta: float) -> void:
	for id: int in _playing.keys():
		if Time.get_ticks_msec() > _playing[id].until:
			_end(id, true)
	if _playing.is_empty():
		set_physics_process(false)


## The steps as they are sent and played: what is no step or no key of one is left out, with a word in the log.
static func clean(steps: Array) -> Array:
	var out: Array = []
	for step: Variant in steps.slice(0, MAX_STEPS):
		if not step is Dictionary:
			push_warning("[mods] play_scene: a step is a Dictionary, not %s" % type_string(typeof(step)))
			continue
		var own := {}
		for key: Variant in step:
			if str(key) in STEP_KEYS:
				own[str(key)] = step[key]
			else:
				push_warning("[mods] play_scene: unknown \"%s\" in a step%s" % [key,
					ModCheck.hint(str(key), Array(STEP_KEYS))])
		var camera: Variant = own.get("camera")
		if camera is Dictionary and camera.get("at") is Vector3 and camera.get("look") is Vector3:
			own.camera = looking(camera.at, camera.look)
		elif own.has("camera") and not camera is Transform3D:
			push_warning("[mods] play_scene: \"camera\" is a Transform3D or {\"at\", \"look\"}")
			own.erase("camera")
		if own.has("choices"):
			var choices: Array = []
			for choice: Variant in (own.choices if own.choices is Array else []):
				if choice is Dictionary and str(choice.get("id", "")) != "":
					choices.append({"id": str(choice.id), "text": str(choice.get("text", choice.id))})
			if choices.is_empty():
				own.erase("choices")
			else:
				own.choices = choices
		if not own.is_empty():
			out.append(own)
	return out


static func clean_options(options: Dictionary) -> Dictionary:
	for key: Variant in options:
		if not OPTIONS.has(str(key)):
			push_warning("[mods] play_scene: unknown option \"%s\"%s" % [key, ModCheck.hint(str(key), OPTIONS.keys())])
	var out := {}
	for key: String in OPTIONS:
		var value: Variant = options.get(key, OPTIONS[key])
		out[key] = str(value) if key == "id" else bool(value)
	return out


## A camera at `at` that looks at `look`, from straight above too.
static func looking(at: Vector3, look: Vector3) -> Transform3D:
	var dir := look - at
	if dir.is_zero_approx():
		return Transform3D(Basis.IDENTITY, at)
	var up := Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.FORWARD
	return Transform3D(Basis.looking_at(dir, up), at)


## Client: what the camera of this frame shows, {} while no scene moves it.
func camera_pose(camera: Camera3D) -> Dictionary:
	return player.pose(camera) if player else {}


func _peers(who: Variant) -> Array:
	var out: Array = []
	var wanted: Array = []
	if who == null or (who is String and who == "all"):
		wanted = world.ready_peers.keys()
	elif who is int:
		wanted = [who]
	elif who is Array:
		wanted = who
	elif who is Dictionary and who.get("kind") == "player":
		wanted = [who.id]
	else:
		push_warning("[mods] play_scene: who is null, a peer id, an array of them or a player's reference")
	for peer: Variant in wanted:
		if peer is int and world.ready_peers.has(peer) and peer not in out:
			out.append(peer)
	return out


func _check(id: int) -> void:
	var scene: Dictionary = _playing[id]
	if scene.watching.is_empty():
		_end(id, false)
	elif scene.options.skippable and scene.skips.size() >= scene.watching.size():
		_end(id, true)


func _end(id: int, skipped: bool) -> void:
	var scene: Dictionary = _playing[id]
	_playing.erase(id)
	for peer: int in scene.watching:
		if world._reachable(peer):
			_s_stop.rpc_id(peer, id)
	Hooks.emit("scene.ended", {"world": world, "scene": id, "name": scene.name, "skipped": skipped,
		"players": scene.all})


func _tell_votes(id: int) -> void:
	var scene: Dictionary = _playing[id]
	for peer: int in scene.watching:
		if world._reachable(peer):
			_s_votes.rpc_id(peer, id, scene.skips.size(), scene.watching.size())


## Server: `peer` picked `choice` on step `step` of the scene `id`. Only a watcher, only once, only what was offered.
func take_choice(peer: int, id: int, step: int, choice: String) -> bool:
	var scene: Dictionary = _playing.get(id, {})
	if scene.is_empty() or not scene.watching.has(peer) or step < 0 or step >= scene.steps.size() \
			or scene.answered.has([peer, step]) \
			or not scene.steps[step].get("choices", []).any(func(c: Dictionary) -> bool: return c.id == choice):
		return false
	scene.answered[[peer, step]] = true
	Hooks.emit("scene.choice", {"world": world, "scene": id, "name": scene.name, "step": step, "choice": choice,
		"player": {"kind": "player", "id": peer}})
	return true


## Server: `peer` asks to skip the scene; it goes when everybody still watching has.
func vote_skip(peer: int, id: int) -> void:
	var scene: Dictionary = _playing.get(id, {})
	if scene.is_empty() or not scene.watching.has(peer) or not scene.options.skippable:
		return
	scene.skips[peer] = true
	_tell_votes(id)
	_check(id)


## Server: `peer` is through with the scene.
func finished(peer: int, id: int) -> void:
	var scene: Dictionary = _playing.get(id, {})
	if scene.is_empty():
		return
	scene.skips.erase(peer)
	if scene.watching.erase(peer):
		_check(id)


@rpc("any_peer", "reliable")
func _c_choose(id: int, step: int, choice: String) -> void:
	if world.is_server:
		take_choice(multiplayer.get_remote_sender_id(), id, step, choice)


@rpc("any_peer", "reliable")
func _c_skip(id: int) -> void:
	if world.is_server:
		vote_skip(multiplayer.get_remote_sender_id(), id)


@rpc("any_peer", "reliable")
func _c_done(id: int) -> void:
	if world.is_server:
		finished(multiplayer.get_remote_sender_id(), id)


@rpc("authority", "reliable")
func _s_play(id: int, steps: Array, options: Dictionary) -> void:
	_show(id, steps, options)


@rpc("authority", "reliable")
func _s_stop(id: int) -> void:
	if player and player.scene_id == id:
		_close(false)


@rpc("authority", "reliable")
func _s_votes(id: int, votes: int, watching: int) -> void:
	if player and player.scene_id == id:
		player.show_votes(votes, watching)


func _show(id: int, steps: Array, options: Dictionary) -> void:
	if player:
		_close(true)
	player = ScenePlayer.new(world, id, steps, options)
	player.chosen.connect(_on_chosen)
	player.skip_wanted.connect(_on_skip)
	player.done.connect(_on_done)
	add_child(player)


## `skipped`: for the local hook, which only a scene of this client's own has.
func _close(skipped: bool) -> void:
	var gone := player
	player = null
	gone.close()
	if gone.scene_id < 0:
		Hooks.emit("scene.ended", {"world": world, "scene": gone.scene_id, "name": str(gone.options.id),
			"skipped": skipped, "players": [multiplayer.get_unique_id()]})


func _on_chosen(step: int, choice: String) -> void:
	if player.scene_id > 0:
		_c_choose.rpc_id(1, player.scene_id, step, choice)
	else:
		Hooks.emit("scene.choice", {"world": world, "scene": player.scene_id, "name": str(player.options.id),
			"step": step, "choice": choice, "player": {"kind": "player", "id": multiplayer.get_unique_id()}})


func _on_skip() -> void:
	if player.scene_id > 0:
		_c_skip.rpc_id(1, player.scene_id)
	else:
		_close(true)


func _on_done() -> void:
	if player.scene_id > 0:
		_c_done.rpc_id(1, player.scene_id)
	_close(false)
