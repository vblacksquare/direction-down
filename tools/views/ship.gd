extends Node
## Pictures of the ship's hall between two planets and of the way home in it, from fixed points (shoot.sh <out> --ship):
## the same party, boards and route every time, so that two versions can be compared. Nothing here is part of the game.
##
## --only=name,name  these views only. --size=1920x1080, --preset=low|medium|high as in views.gd. --perf prints what the
## graphics card takes per view.

const SEED := 7
## [name, x, z of who is followed, looked at x, y, z]; y over the lowest floor. The camera is the game's own.
const FOLLOWED: Array = [["arrival", 0.0, 8.5, 0.0, 3.6, -10.0], ["left", 3.0, 7.0, -11.0, 5.0, -4.0],
	["planet", -5.0, 6.8, 7.0, 6.2, -9.0], ["hatch", 0.0, 3.9, 0.0, 0.2, -1.5], ["table", 5.2, 6.4, 9.0, 1.9, 0.6],
	["back", 0.0, -8.0, 0.0, 3.4, 10.0], ["board", -7.6, -3.2, -11.0, 3.9, -6.2]]
## [name, x, y, z of the eye, looked at x, y, z].
const FREE: Array = [["gyro", 2.6, 4.6, 4.6, 0.0, 7.2, 0.0], ["up", 0.5, 2.8, 8.0, 0.5, 9.5, -0.5],
	["above", 5.4, 7.6, 6.0, -1.0, 0.0, -1.0], ["machines", -5.5, 2.9, 3.6, -11.5, 2.6, 7.0],
	["relief", 7.2, 3.6, 3.0, 9.3, 2.3, 0.9]]
## Who stands about: [character, x, z, looks at x, z].
const PARTY: Array = [["", 0.0, 8.5, 0.0, -1.0], ["mage", -2.6, 3.4, 0.0, 0.0], ["walker", 2.4, -3.6, 0.0, 3.0]]
const FOV := 80.0
const SETTLE_FRAMES := 40

var _out := ""
var _size := Vector2i(1600, 900)
var _port: SubViewport
var _camera: Camera3D
var _arm: CameraArm
var _level: Level
var _bay: ShipBayView
var _heroes: Array[Node3D] = []
var _moves: Array[PlayerAnimator] = []
var _clock := 0.0


func _ready() -> void:
	_out = Net.arg("out")
	if Net.has_arg("size"):
		var wanted := Net.arg("size").split("x")
		_size = Vector2i(int(wanted[0]), int(wanted[1]))
	if Net.has_arg("preset"):
		Settings.values.merge(Graphics.preset_values(Net.arg("preset")), true)
	Mods.load_all("client")
	_port = SubViewport.new()
	_port.size = _size
	_port.own_world_3d = true
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_port.msaa_3d = Graphics.MSAA[int(Settings.values.antialiasing)]
	_port.scaling_3d_scale = float(Settings.values.render_scale)
	add_child(_port)
	Graphics.apply_global()
	Graphics.apply_scale(_port)
	_run()


func _run() -> void:
	PlanetDef.current = Content.planets.get("planet1")
	_level = Level.new()
	_port.add_child(_level)
	_level.build(SEED, true, {"planet": "planet1", "stage": 1, "seed": SEED, "time": 0.0, "mood": ""})
	_level.visible = false
	var only := Net.arg("only", "").split(",", false)
	await _shoot_flight(only)
	await _shoot_home(only)
	get_tree().quit(0)


func _shoot_flight(only: PackedStringArray) -> void:
	var room := ShipBay.body(ShipBay.BOARDS.size())
	_port.add_child(room)
	_bay = ShipBayView.new()
	_port.add_child(_bay)
	_bay.setup(_level, {"from": "", "boards": _boards(), "route": {"done": ["native_city", ""],
		"ahead": ["ashen_coast", "native_city", ""]}}, "NAVIJ",
		{"planet": "ashen_coast", "seed": SEED, "mood": "coast_storm"})
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.environment = _bay.environment
	_arm = CameraArm.new(_camera, Player.CAMERA_DISTANCE, [])
	_port.add_child(_arm)
	_camera.make_current()
	for who: Array in PARTY:
		_heroes.append(_stand(who))
	# The land on the table needs its heights, made on a thread, and then its time to rise.
	var chart := _bay.find_child("ChartTable", true, false) as ChartTable
	var waited := 0
	while chart and chart._rise < 1.0 and waited < 3000:
		chart._process(0.1)
		await get_tree().process_frame
		waited += 1
	for view: Array in FOLLOWED:
		if only.is_empty() or view[0] in only:
			var turn := atan2(float(view[1]) - float(view[3]), float(view[2]) - float(view[5]))
			_place(_heroes[0], Vector3(view[1], 0.0, view[2]), turn)
			_arm.global_position = PlayerMotor.aim_origin(_heroes[0].global_position, turn)
			var to := ShipBay.ORIGIN + Vector3(view[3], view[4], view[5]) - _arm.global_position
			_arm.basis = Basis.from_euler(Vector3(atan2(to.y, Vector2(to.x, to.z).length()), turn, 0.0))
			await _settle(-1.0)
			_arm.length = Player.CAMERA_DISTANCE
			_arm.update(null, 10.0)
			await _take(view[0])
	_heroes[0].visible = false
	for view: Array in FREE:
		if only.is_empty() or view[0] in only:
			_look(Vector3(view[1], view[2], view[3]), Vector3(view[4], view[5], view[6]))
			await _settle(-1.0)
			await _take(view[0])
	if only.is_empty() or "opening" in only:
		_look(Vector3(3.0, 5.0, 5.4), Vector3(0.0, 0.0, -0.4))
		await _settle(1.0)
		await _take("countdown")
		_bay.open_hatch()
		for i in 14:
			_bay.advance(60.0, 0.0, 1.0 / 60.0)
			await get_tree().process_frame
		await _take("opening")
		await _settle(0.0)
		await _take("open")
	for node: Node in [_bay, room, _arm]:
		node.queue_free()
	for hero in _heroes:
		hero.queue_free()
	await get_tree().process_frame


func _shoot_home(only: PackedStringArray) -> void:
	if not only.is_empty() and not "home" in only:
		return
	for count: int in [1, 4]:
		var party: Array = []
		for i in count:
			party.append({"peer": i + 1, "character": ["", "mage", "walker", ""][i], "skin": null, "items": {}})
		var home := EndingShip.new(_level, party, "")
		_port.add_child(home)
		home.open()
		for at: float in [1.0, 9.0, 18.0]:
			while home.time < at:
				home.advance(0.1, home.time)
			for i in 12:
				home.advance(1.0 / 60.0, home.time)
				await get_tree().process_frame
			await _take("home%d_%d" % [count, int(at)])
		home.queue_free()
		await get_tree().process_frame


func _look(eye: Vector3, at: Vector3) -> void:
	_arm.global_position = ShipBay.ORIGIN + eye
	_arm.basis = Basis.looking_at(at - eye)
	_camera.transform = Transform3D.IDENTITY


func _settle(left: float) -> void:
	for i in SETTLE_FRAMES:
		_clock += 1.0 / 60.0
		_bay.advance(40.0 + _clock, left, 1.0 / 60.0)
		for k in _moves.size():
			_moves[k].update(1.0 / 60.0, _heroes[k].global_position, -_heroes[k].global_basis.z.normalized(), true)
		await get_tree().process_frame


func _take(id: String) -> void:
	if Net.has_arg("perf"):
		RenderingServer.viewport_set_measure_render_time(_port.get_viewport_rid(), true)
		var spent: Array[float] = []
		for i in 60:
			await get_tree().process_frame
			spent.append(RenderingServer.viewport_get_measured_render_time_gpu(_port.get_viewport_rid()))
		spent.sort()
		print("[views] ship %s: %.2f ms, %d draws, %d triangles" % [id, spent[30],
			RenderingServer.viewport_get_render_info(_port.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(_port.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
		return
	await RenderingServer.frame_post_draw
	_port.get_texture().get_image().save_png(_out.path_join("ship_%s.png" % id))
	print("[views] ship_%s.png" % id)


func _stand(who: Array) -> Node3D:
	var def := Content.character(str(who[0]))
	var hero := Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(null), Models.path_of(def.id))
	_port.add_child(hero)
	Models.set_ghost_presence(hero, 1.0)
	hero.scale *= def.size
	var player := Models.animation_player(hero)
	if player:
		_moves.append(PlayerAnimator.new(player, def.id))
	_place(hero, Vector3(who[1], 0.0, who[2]), atan2(float(who[1]) - float(who[3]), float(who[2]) - float(who[4])))
	return hero


func _place(hero: Node3D, at: Vector3, turn: float) -> void:
	hero.global_transform = Transform3D(Basis(Vector3.UP, turn).scaled(hero.scale), ShipBay.ORIGIN + at)
	hero.global_position.y += ShipBay.floor_at(hero.global_position)


func _boards() -> Array:
	var out: Array = []
	for i in 6:
		out.append({"name": ["NAVIJ", "RUDA", "HEX", "VELA", "ORSO", "MIRT"][i], "peer_id": i + 1,
			"character": ["", "mage", "walker"][i % 3], "damage": 48210 - 6900 * i, "share": 0.31 - 0.05 * i,
			"kills": 212 - 27 * i, "taken": 640 + 210 * i, "deaths": i / 2, "picked": 19 - 2 * i, "best": [], "killer": [],
			"items": Content.items.keys().slice(i * 3, i * 3 + 9 - i).map(func(id: String) -> Array: return [id, 1 + i % 3]),
			"more_items": 0, "lines": [], "currencies": {}})
	return out
