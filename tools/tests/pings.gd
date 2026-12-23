extends Node
## Marks on the world (Pings): what is under the ray and the kind it gets, a second press by the owner and by
## a teammate, the limits, marks that go with their thing or their time, a mod's own kind, the view's edge
## of the screen and, between a real server process and this client, the round trip. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/pings.gd

var _world: World
var _pings: Pings
var _me: Player
var _mate: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Settings.load_file("user://pings_test_%d.cfg" % OS.get_process_id())
	Settings.read_only = true
	UiTheme.install()
	InputSetup.apply()
	Mods.load_all("client")
	InputSetup.apply_mods()
	_check_keys()
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames == 4:
		set_physics_process(false)
		_run()


func _check_keys() -> void:
	_check("the middle mouse button marks", Binds.text(Binds.event_of("ping")), tr("MOUSE_MIDDLE"))
	_check("... and the d-pad's right", Binds.encode(Binds.pad_of("ping")), "joy:%d" % JOY_BUTTON_DPAD_RIGHT)


func _run() -> void:
	Net.accepted_peers = {1: "Me", 2: "Mate"}
	var start := _world.level.player_spawn_point(_world.rng)
	_me = _world._create_player(1, "Me", false, start)
	_mate = _world._create_player(2, "Mate", false, start + Vector3(1.5, 0.0, 0.0))
	for p: Player in [_me, _mate]:
		_world.set_character(p, "spearman")
		p.hp = p.stats["max_health"]
	_world.objects._clear()
	_world.pickups.clear()
	_pings = _world.pings
	_unlimited()
	await _frames_of_physics(2)

	await _check_place()
	await _check_chest()
	await _check_item()
	await _check_enemy()
	await _check_others()
	await _check_limits()
	_check_mod()
	_check_view()
	await _check_network()

	print("[test] pings: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _unlimited() -> void:
	_pings._limit = RateLimit.new(10000.0, 10000.0)


## A press of `p` at `target`, from above it, so nothing of the level is in the way.
func _press(p: Player, target: Vector3) -> int:
	var origin := target + Vector3(0.6, 6.0, 0.6)
	return _pings.press(p.peer_id, origin, origin.direction_to(target))


func _ground(offset: Vector3) -> Vector3:
	var at := _me.position + offset
	at.y = _world.level.height_at(at.x, at.z)
	return at


func _check_place() -> void:
	var spot := _ground(Vector3(3.0, 0.0, -3.0))
	var id := _press(_me, spot)
	_check("the ground gets a mark", id > 0 and _pings.list.has(id), true)
	var mark: Dictionary = _pings.list[id]
	_check("... of a place, by me", [mark.kind, mark.name, mark.position.distance_to(spot) < 1.5], ["place", "Me", true])
	_check("... worded as a point", _pings.label_of(mark), tr("PING_PLACE"))
	_press(_mate, mark.position)
	_check("a teammate's press on it says mine", _pings.list[id].claims, ["Mate"])
	_press(_mate, mark.position)
	_check("... and again takes that back", _pings.list[id].claims, [])
	_press(_me, mark.position)
	_check("the owner's press takes the mark away", _pings.list.has(id), false)
	_check("the sky gets none", _pings.press(1, _me.position + Vector3.UP * 2.0, Vector3.UP), 0)
	_check("a camera far from the player is not believed",
		_pings.press(1, spot + Vector3(80.0, 30.0, 0.0), Vector3.DOWN), 0)
	_check("nonsense is not either", _pings.press(1, Vector3(NAN, 0.0, 0.0), Vector3.DOWN), 0)


func _check_chest() -> void:
	var at := _ground(Vector3(-4.0, 0.0, 2.0))
	var chest_id := ""
	for def: MapObjectDef in Content.map_objects.values():
		if def.group == "chest" and def.cost > 0.0:
			chest_id = def.id
			break
	var object: int = _world.objects.add(chest_id, at)
	await _frames_of_physics(2)
	var id := _press(_mate, at + Vector3(0.0, 0.4, 0.0))
	var mark: Dictionary = _pings.list.get(id, {})
	_check("a chest is marked as one", mark.get("kind"), "chest")
	var cost := _world.objects.cost_of(_world.objects.list[object])
	_check("... with its price", _pings.label_of(mark).contains(str(cost)), true)
	_press(_me, at + Vector3(0.0, 0.4, 0.0))
	_check("the same chest again is the same mark", [_pings.list.size(), _pings.list[id].claims], [1, ["Me"]])
	_world.objects.list[object].used = true
	await _frames_of_physics(20)
	_check("an opened chest loses its mark", _pings.list.has(id), false)


func _check_item() -> void:
	var at := _ground(Vector3(2.0, 0.0, 4.0))
	_world.pickups.add(7, "armor_plate", at, false)
	var id := _press(_me, at + Vector3(0.0, 0.3, 0.0))
	var mark: Dictionary = _pings.list.get(id, {})
	var item: ItemDef = Content.items["armor_plate"]
	_check("an item on the ground is marked by its name", [mark.get("kind"), _pings.label_of(mark)],
		["item", tr(item.name_key)])
	_world.pickups.remove(7)
	await _frames_of_physics(20)
	_check("a taken item loses its mark", _pings.list.has(id), false)


func _check_enemy() -> void:
	var at := _ground(Vector3(5.0, 0.0, 1.0))
	var def_id: String = Content.enemies.keys()[0]
	var slot := _world.enemies.spawn(def_id, at, {}, 1.0)
	var target := _world.enemies.center_of(slot)
	var id := _press(_me, target)
	var mark: Dictionary = _pings.list.get(id, {})
	_check("an enemy under the crosshair is marked", [mark.get("kind"), mark.get("data", {}).get("slot")], ["enemy", slot])
	_check("... over its head", mark.position.y > target.y, true)
	_world.enemies.pos[slot] += Vector3(3.0, 0.0, 0.0)
	_check("... and follows it", _pings.position_of(mark).x > mark.position.x + 2.0, true)
	_world.enemies.kill(slot)
	await _frames_of_physics(20)
	_check("a dead enemy loses its mark", _pings.list.has(id), false)


func _check_others() -> void:
	_mate.alive = false
	var id := _press(_me, _mate.position + Vector3(0.0, 0.6, 0.0))
	_check("a fallen teammate is marked", [_pings.list.get(id, {}).get("kind"),
		_pings.label_of(_pings.list.get(id, {"kind": ""}))], ["fallen", tr("PING_FALLEN") % "Mate"])
	_mate.alive = true
	await _frames_of_physics(20)
	_check("... until they stand again", _pings.list.has(id), false)

	# The boss point: the camera may be far from the player of this test.
	var at := _world.level.target_center()
	at.y = _world.level.height_at(at.x, at.z)
	var was := _me.position
	_me.position = at + Vector3(6.0, 0.5, 0.0)
	id = _press(_me, at + Vector3(0.0, 1.2, 0.0))
	_check("the boss point is marked", _pings.list.get(id, {}).get("kind"), "boss_point")
	_world.boss_fight.stage = "fight"
	await _frames_of_physics(20)
	_check("... until the boss is woken", _pings.list.has(id), false)
	_world.boss_fight.stage = "idle"
	_me.position = was


func _check_limits() -> void:
	_pings.clear()
	var ids: Array = []
	for i in 5:
		ids.append(_press(_me, _ground(Vector3(3.0 + i * 1.6, 0.0, -5.0))))
	_check("a player keeps three marks, the newest", _pings.list.keys(), ids.slice(2))
	_pings.clear()
	_pings._limit = RateLimit.new(3.0, 0.5, 0.0)
	var made := 0
	for i in 10:
		if _press(_me, _ground(Vector3(3.0 + i * 1.6, 0.0, -5.0))) > 0:
			made += 1
	_check("presses in a row are limited", made, 3)
	_unlimited()
	var limit := RateLimit.new(2.0, 1.0, 0.25)
	_check("a burst, a gap, a refill", [limit.allow("a", 1000), limit.allow("a", 1100), limit.allow("a", 1400),
		limit.allow("a", 1800), limit.allow("a", 2900), limit.allow("b", 2900)], [true, false, true, false, true, true])

	_pings.clear()
	var id := _press(_me, _ground(Vector3(3.0, 0.0, -3.0)))
	_world.run_time += 100.0
	await _frames_of_physics(20)
	_check("a mark goes when its time is over", _pings.list.has(id), false)
	id = _press(_me, _ground(Vector3(3.0, 0.0, -3.0)))
	_world.run_over = true
	await _frames_of_physics(2)
	_check("... and all of them when the run ends", _pings.list.size(), 0)
	_check("... after which nothing is marked", _press(_me, _ground(Vector3(3.0, 0.0, -3.0))), 0)
	_world.run_over = false


func _check_mod() -> void:
	var api := ModApi.new(ModInfo.new())
	var shrine := {"at": _ground(Vector3(-3.0, 0.0, -4.0)), "there": true}
	api.ping_kind({"id": "test_shrine", "order": 2, "name_key": "PING_OBJECT",
		"find": func(_w: World, _p: Player, origin: Vector3, dir: Vector3, _reach: float) -> Dictionary:
			var t := Pings.along(origin, dir, shrine.at, 1.0)
			return {} if t < 0.0 else {"ref": "s", "position": shrine.at, "distance": t, "radius": 1.0},
		"where": func(_w: World, _m: Dictionary) -> Variant: return shrine.at if shrine.there else null})
	var id := _press(_me, shrine.at)
	_check("a mod's thing is marked as its own kind", _pings.list.get(id, {}).get("kind"), "test_shrine")
	_pings.remove(id)
	var seen: Array = []
	var veto := func(ctx: Dictionary) -> void:
		seen.append(ctx.kind)
		ctx.cancel = true
	Hooks.on("ping.place", veto)
	_check("a hook can stop a mark", [_press(_me, shrine.at), seen], [0, ["test_shrine"]])
	Hooks.off("ping.place", veto)
	id = _world.pings.mark("test_shrine", shrine.at, "s", {}, "", 3.0)
	_check("a mod can put a mark itself", [_pings.list.has(id), Pings.color_of(_pings.list[id])], [true, UiStyle.bone])
	_pings.clear()

	var at := _ground(Vector3(-4.0, 0.0, 5.0))
	var def := api.map_object({"id": "test_stone", "cost": 0.0, "ping": "-", "placement": "ground"})
	_world.objects.add(def.id, at)
	id = _press(_me, at + Vector3(0.0, 0.3, 0.0))
	_check("an object may ask not to be pointed at", _pings.list.get(id, {}).get("kind"), "place")
	_pings.clear()


func _check_view() -> void:
	var inner := Rect2(46.0, 46.0, 1060.0, 556.0)
	_check("a mark to the right waits at the right edge", PingView.at_edge(Vector2(1.0, 0.0), inner),
		Vector2(inner.end.x, inner.get_center().y))
	_check("... one dead ahead but behind, at the bottom", PingView.at_edge(Vector2.ZERO, inner),
		Vector2(inner.get_center().x, inner.end.y))
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	var screen := Vector2(get_viewport().get_visible_rect().size)
	var ahead := PingView.place(camera, Vector3(0.0, 0.0, -10.0), screen)
	var behind := PingView.place(camera, Vector3(-4.0, 0.0, 10.0), screen)
	_check("one ahead is on the screen", ahead.off, false)
	_check("one behind and to the left points left", [behind.off, behind.way.x < -0.3], [true, true])
	camera.queue_free()


# --- Over the network -----------------------------------------------------------

func _check_network() -> void:
	_world.queue_free()
	await get_tree().process_frame
	var main := Node.new()
	main.name = "Main"
	get_tree().root.add_child(main)
	var lobby := Lobby.new()
	main.add_child(lobby)
	var welcomed: Array = []
	var starts: Array = []
	lobby.start_requested.connect(func() -> void: starts.append(true))
	Net.welcomed.connect(func(info: Dictionary) -> void: welcomed.append(info))
	Net.player_name = "Tester"
	Net.args["no-lobby"] = "true"
	var port := int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else Net.find_free_port()
	_check("the server starts", Net.launch_local_server(port), true)
	for attempt in 40:
		if welcomed.is_empty() and Net.connect_to("127.0.0.1", port) == OK:
			await _until(func() -> bool: return not welcomed.is_empty(), 20)
			if welcomed.is_empty():
				Net.disconnect_from_server()
	_check("the client joins", welcomed.is_empty(), false)
	if welcomed.is_empty():
		Net.stop_local_server()
		return
	lobby.send_join("", "")
	await _until(func() -> bool: return not starts.is_empty(), 100)
	var world := World.new()
	world.name = "World"
	main.add_child(world)
	world.setup_client(welcomed[0], true)
	await _until(func() -> bool: return world.local_player != null, 150)
	await get_tree().create_timer(0.5).timeout
	world.local_player.pitch = -0.7
	world.pings.request()
	await _until(func() -> bool: return not world.pings.list.is_empty(), 50)
	var marks: Array = world.pings.list.values()
	_check("a press reaches the server and comes back", marks.size(), 1)
	if not marks.is_empty():
		_check("... as my own mark", [marks[0].name, marks[0].owner], ["Tester", multiplayer.get_unique_id()])
		await get_tree().create_timer(0.4).timeout
		world.pings.request()
		await _until(func() -> bool: return world.pings.list.is_empty(), 50)
		_check("... and a second one takes it back", world.pings.list.size(), 0)
	Net.disconnect_from_server()
	Net.stop_local_server()
	main.free()


func _until(done: Callable, tries: int) -> void:
	for i in tries:
		if done.call():
			return
		await get_tree().create_timer(0.1).timeout


func _frames_of_physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(what: String, got: Variant, want: Variant) -> void:
	if typeof(got) != typeof(want) or got != want:
		_failed += 1
		print("FAILED %s: got %s, want %s" % [what, got, want])
	else:
		print("  ok   %s" % what)
