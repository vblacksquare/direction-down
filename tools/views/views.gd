extends Node
## Pictures of the world from fixed points (tools/views/shoot.sh): each planet is built from a fixed seed and seen by
## the game's own camera over a standing hero, in clear weather, rain and storm; three wider views per planet besides.
## The pictures of one planet and weather are also laid out on one sheet. Nothing here is part of the game.
##
## --map shoots the map from straight above, to choose points by. --perf prints what the graphics card takes per view.
## --fight stands enemies and pickups before the hero, to see that they still read against the world; with
## --foes=id:metres ahead:metres to the right;id:... these ones instead of the planet's.
## --at=x,z,tx,tz,pitch[;...] shoots views of one's own instead of the set.

## Planet id -> [seed, the stage it is built as]. --mood=ID shows one of its moods (PlanetMoodDef).
const PLANETS := {"planet1": [7, 1], "ashen_coast": [11, 2], "native_city": [5, 3],
	"hollow": [20, 2], "salt_waste": [21, 2], "frozen_reach": [22, 2], "storm_roost": [23, 2], "great_roots": [24, 2], "warm_mire": [25, 2], "barren_fields": [26, 2],
	"threshold": [27, 4]}
## Points a player could stand on: [name, x, z, looked at x, looked at z, pitch (degrees)].
const VIEWS := {"planet1": [
	["spawn_north", 0, 0, -5, -55, -6], ["spawn_east", 0, 0, 80, 10, -6], ["spawn_south", 0, 0, -10, 80, -6],
	["spawn_west", 0, 0, -75, 10, -6], ["pond", -12, 78, -15, 105, -10], ["lake", -22, 122, -55, 165, -7],
	["spire", 70, 92, 130, 150, -2], ["arch", 8, -118, 30, -190, -1], ["hills", 48, 58, 95, 20, -5],
	["field", -95, 62, -120, 130, -8], ["cliff", -28, 12, -80, 8, -4], ["rocks", 112, -42, 180, -50, -6],
], "ashen_coast": [
	["spawn_north", 0, 0, -5, -60, -7], ["spawn_east", 0, 0, 80, 5, -7], ["spawn_south", 0, 0, -5, 80, -7],
	["spawn_west", 0, 0, -75, 5, -7], ["hall", -72, 42, -112, 30, -5], ["seawall", 8, 58, 40, 98, -4],
	["crane", -55, -28, -88, -48, -5], ["watch", 78, -88, 108, -118, -4], ["wreck", 168, 38, 210, 52, -6],
	["causeway", -12, -18, 0, -55, -8], ["light", -68, 148, -92, 192, -2], ["gate", 122, -148, 148, -178, -5],
], "native_city": [
	["spawn_north", 0, 0, 0, -40, -5], ["spawn_east", 0, 0, 40, 0, -4], ["street", 0, 60, 0, 0, -8],
], "hollow": [
	["spawn_north", -8, 155, -8, 95, -4], ["spawn_east", -8, 155, 52, 155, -4], ["spawn_south", -8, 155, -8, 215, -2],
	["spawn_west", -8, 155, -68, 155, -4], ["mouth_up", -8, 172, -8, 140, 28], ["gallery", 17, 130, 56, 92, -6],
	["lake", 78, 42, 104, 2, -8], ["quarry", -72, 8, -110, -24, -8], ["forest", 52, -40, 56, -80, -5],
	["well", 61, -53, 76, -70, -14], ["nest", -46, -78, -76, -96, -6], ["deep", 26, -128, 30, -175, 2],
], "salt_waste": [
	["spawn_north", 0, 0, 0, -60, -6], ["spawn_east", 0, 0, 60, 0, -6], ["spawn_south", 0, 0, 0, 60, -6],
	["spawn_west", 0, 0, -60, 0, -6], ["ribs", 16, 52, 55, 28, -2], ["skull", 84, 112, 46, 86, -2],
	["court", -12, -114, -45, -122, -4], ["plate", 44, -114, 20, -100, -8], ["ring", 96, -14, 130, 20, 3],
	["boss", 108, -28, 150, -42, -3], ["south", -20, 120, -40, 180, -3], ["west", -112, 40, -165, 25, -2],
], "frozen_reach": [
	["spawn_north", 0, 0, 0, -60, -6], ["spawn_east", 0, 0, 60, 0, -6], ["spawn_south", 0, 0, 0, 60, -6],
	["spawn_west", 0, 0, -60, 0, -6], ["chest_way", -44, -52, -99, -100, -5], ["chest_lake", -84, -89, -97, -104, -9],
	["north_lake", 14, -112, -6, -160, -12], ["east_lake", 50, 18, 110, 34, -7], ["south_lake", -24, 76, -52, 110, -12],
	["site", 72, 82, 115, 125, -6], ["gate", 118, -62, 178, -88, -3], ["ridges", -55, 108, -130, 125, -5],
], "storm_roost": [
	["spawn_north", 0, 0, 0, -60, -6], ["spawn_east", 0, 0, 60, 0, -6], ["spawn_south", 0, 0, 0, 60, -6],
	["spawn_west", 0, 0, -60, 0, -6], ["mother", 14, -12, 53, -35, 2], ["shelf", -62, -30, -130, -46, -6],
	["gully", -108, -14, -60, 8, 2], ["ramp", 28, 62, 60, 110, -3], ["ribs", -62, -6, -90, -18, -7],
	["rim", 90, -92, 150, -140, -8], ["south", -16.0, 36.0, 6.0, 62.0, -3.0], ["perch", 26.0, -30.0, 0.0, -54.0, -8.0],
], "great_roots": [
	["spawn_north", 0, 0, 0, -60, -6], ["spawn_east", 0, 0, 60, 0, -6], ["spawn_south", 0, 0, 0, 60, -6],
	["spawn_west", 0, 0, -60, 0, -6], ["way", -44, 6, -121, 19, -3], ["mother", -80, 14, -121, 19, 2],
	["knot", -18, -62, -25, -79, -6], ["boss", 105, -62, 140, -80, -5], ["south", 20, 80, 60, 140, -5],
	["west", -150, -30, -100, -90, -5], ["north", 23, -106, -30, -170, -4], ["east", 103, -15, 175, 40, -5],
], "warm_mire": [
	["spawn_north", 0, 0, 0, -60, -6], ["spawn_east", 0, 0, 60, 0, -6], ["spawn_south", 0, 0, 0, 60, -6],
	["spawn_west", 0, 0, -60, 0, -6], ["way", -45, -38, -110, -92, -7], ["islets", 40, 45, 95, 100, -7],
	["causeway", 3, -55, 5, -125, -6], ["east", 90, -10, 160, -25, -5], ["west", -100, 10, -170, 30, -5],
	["grove", -58, 92, -92, 150, -6], ["court", 82, -88, 130, -150, -5], ["south", 5, 122, -5, 192, -5],
], "barren_fields": [
	["spawn_north", 0, 0, 0, -60, -6], ["spawn_east", 0, 0, 60, 0, -6], ["spawn_south", 0, 0, 0, 60, -6],
	["spawn_west", 0, 0, -60, 0, -6], ["tree", -6, -52, -6, -130, -2], ["elevator", 56, 8, 136, -8, -2],
	["ancients", -12, 76, 14, 132, -3], ["harvester", -159, 28, -130, 10, 2], ["gully", -92, -82, -150, -54, -14],
	["terraces", -104, 109, -146, 160, -2], ["road", 66, 45, 150, 45, -6], ["farms", -36, 14, -90, -12, -4],
], "threshold": [
	["dock_north", 0, 150, 0, 90, -4], ["dock_south", 0, 150, 0, 210, -4], ["anchor", 0, -92, 0, -150, -2],
	["hole_dock", 0, 150, 0, 90, 8], ["hole_anchor", 0, -105, 0, -165, 10], ["hole_east", 77, 14, 160, 6, 2],
	["hole_west", -112, -5, -190, -16, 2], ["hole_down", -25, 156, -90, 140, -46], ["hole_up", 0, -60, 0, -120, 30],
	# The station (seed 27 sets the ring on the +x side of the way).
	["dock_east", 4, 150, 80, 140, -2], ["dock_west", -4, 150, -80, 140, -2], ["fork", 2, 104, 0, 40, -4],
	["ring", 68, 58, 73, 10, -5], ["hall", -40, 68, -62, 40, -3], ["colonnade", -52, 32, -52, -10, -2],
	["yard", 4, -56, 0, -100, 1], ["crossing", 14, 30, -50, 26, -6], ["anchor_back", 0, -146, 0, -60, 1],
]}
## Views from the air: [name, x, metres above the ground there, z, looked at x, metres above the ground there, z].
const WIDE := {"planet1": [
	["wide_spawn", 55, 34, 70, -15, 0, -30], ["wide_water", -110, 30, 90, -30, 0, 160], ["wide_north", 80, 42, -40, 0, 4, -150],
], "ashen_coast": [
	["wide_spawn", 55, 34, 60, -30, 0, -20], ["wide_harbour", -40, 30, -10, -120, 0, 40], ["wide_sea", 120, 40, -20, 200, 0, 70],
], "native_city": [
	["wide_city", 70, 45, 90, -20, 0, -20],
], "hollow": [
	# Under the vault: from high in a hall, looking down across it.
	# [name, x, metres over the ground, z, looked at x, metres over the ground there, z].
	["wide_quarry", -80, 10, 0, -100, 1, -20], ["wide_deep", 45, 14, -136, 18, 1, -165],
	["wide_forest", 58, 13, -38, 38, 1, -80],
], "salt_waste": [
	["wide_spawn", 55, 34, 70, -15, 0, -30], ["wide_west", -40, 38, 60, -120, 0, -30],
	["wide_north", 90, 46, -40, -20, 0, -140],
], "frozen_reach": [
	["wide_spawn", 55, 34, 70, -15, 0, -30], ["wide_chest", -36, 34, -36, -104, 0, -108], ["wide_south", 110, 38, 70, 30, 0, 165],
], "storm_roost": [
	["wide_spawn", 55, 34, 70, -15, 0, -30], ["wide_west", -20, 46, 40, -120, 0, -10],
	["wide_north", 90, 48, -30, -10, 0, -150],
], "great_roots": [
	["wide_spawn", 55, 34, 70, -15, 0, -30], ["wide_mother", -35, 42, 85, -121, 6, 19], ["wide_south", 90, 40, 40, 0, 0, 150],
], "warm_mire": [
	["wide_spawn", 55, 34, 70, -15, 0, -30], ["wide_north", 80, 42, -40, 0, 4, -150],
	["wide_west", -40, 36, 30, -150, 0, 100],
], "barren_fields": [
	["wide_spawn", 55, 34, 70, -15, 0, -30], ["wide_north", -120, 48, -30, -20, 0, -160],
	["wide_east", 50, 52, 120, 160, 0, -20],
], "threshold": [
	["wide_station", 150, 200, 210, -10, 132, 0], ["wide_hole", 0, 30, -62, 0, 148, -200],
	["wide_under", 170, 112, 40, 20, 134, 20],
]}
## The times of the run at which each weather is shot: far enough apart that the ground changes at once, early
## enough that the sea is still out.
const TIMES := {"clear": 4.0, "rain": 16.0, "storm": 28.0, "ash": 16.0}
const SETTLE_FRAMES := 45
## Who stands before the hero with --fight: [enemy, metres ahead, metres to the right].
const FOES := {"planet1": [["spider", 7.0, -3.0], ["army_stinger", 12.0, 4.0], ["golem", 17.0, -6.0],
	["army_bulwark", 24.0, 7.0], ["spider", 34.0, 2.0], ["wisp", 10.0, -7.0]],
	"ashen_coast": [["coast_hopper", 7.0, -3.0], ["coast_spitter", 12.0, 4.0], ["coast_grabber", 17.0, -6.0],
	["coast_hopper", 24.0, 7.0], ["coast_hopper", 34.0, 2.0]],
	"native_city": [["spider", 7.0, -3.0], ["army_stinger", 12.0, 4.0], ["golem", 17.0, -6.0],
	["army_bulwark", 24.0, 7.0], ["spider", 34.0, 2.0], ["wisp", 10.0, -7.0]],
	"hollow": [["spider", 7.0, -3.0], ["golem", 17.0, -6.0], ["wisp", 10.0, -7.0]],
	"salt_waste": [["spider", 7.0, -3.0], ["golem", 17.0, -6.0], ["wisp", 10.0, -7.0]],
	"frozen_reach": [["spider", 7.0, -3.0], ["golem", 17.0, -6.0], ["wisp", 10.0, -7.0]],
	"storm_roost": [["spider", 7.0, -3.0], ["golem", 17.0, -6.0], ["wisp", 10.0, -7.0]],
	"great_roots": [["spider", 7.0, -3.0], ["golem", 17.0, -6.0], ["wisp", 10.0, -7.0]],
	"warm_mire": [["spider", 7.0, -3.0], ["golem", 17.0, -6.0], ["wisp", 10.0, -7.0]],
	"barren_fields": [["spider", 7.0, -3.0], ["golem", 17.0, -6.0], ["wisp", 10.0, -7.0]]}

var _out := ""
var _size := Vector2i(1600, 900)
var _port: SubViewport
var _camera: Camera3D
var _arm: CameraArm
var _level: Level
var _hero: Node3D
var _animator: PlayerAnimator
var _label: Label
var _foes: EnemyView


func _ready() -> void:
	_out = Net.arg("out")
	if Net.has_arg("size"):
		var wanted := Net.arg("size").split("x")
		_size = Vector2i(int(wanted[0]), int(wanted[1]))
	if Net.has_arg("preset"):
		var preset := Graphics.preset_values(Net.arg("preset"))
		for key: String in preset:
			Settings.values[key] = preset[key]
	Mods.load_all("client")
	_stage_set()
	_run()


func _stage_set() -> void:
	_port = SubViewport.new()
	_port.size = _size
	_port.own_world_3d = true
	_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_port.msaa_3d = Graphics.MSAA[int(Settings.values.antialiasing)]
	_port.scaling_3d_scale = float(Settings.values.render_scale)
	_port.anisotropic_filtering_level = Viewport.ANISOTROPY_8X
	add_child(_port)
	Graphics.apply_global()
	# A smaller 3D picture is brought up by the game's own upscaler, as in a match.
	Graphics.apply_scale(_port)
	_camera = Camera3D.new()
	_camera.fov = 80.0
	_camera.far = Level.CAMERA_FAR
	_arm = CameraArm.new(_camera, Player.CAMERA_DISTANCE, [])
	_port.add_child(_arm)
	_camera.make_current()
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_port.add_child(_label)


func _run() -> void:
	var planets: Array = PLANETS.keys()
	if Net.has_arg("planet"):
		planets = [Net.arg("planet")]
	var weathers := Net.arg("weather", "clear").split(",")
	for planet: String in planets:
		await _build(planet)
		if Net.has_arg("map"):
			await _map(planet)
		elif Net.has_arg("perf"):
			await _perf(planet)
		else:
			for weather: String in weathers:
				await _shoot(planet, weather)
		_level.queue_free()
		_hero = null
		_foes = null
		await get_tree().process_frame
	get_tree().quit(0)


func _build(planet: String) -> void:
	var seed_of: int = PLANETS[planet][0]
	PlanetDef.current = Content.planets.get(planet)
	_level = Level.new()
	_port.add_child(_level)
	_level.build(seed_of, true, {"planet": planet, "stage": PLANETS[planet][1], "seed": seed_of, "time": 0.0,
		"mood": Net.arg("mood", "")})
	var def := Content.character("")
	_hero = Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(null), Models.path_of(def.id))
	_level.add_child(_hero)
	Models.set_ghost_presence(_hero, 1.0)
	_hero.scale *= def.size
	var player := Models.animation_player(_hero)
	_animator = PlayerAnimator.new(player, def.id) if player else null
	for i in 4:
		await get_tree().physics_frame


## Stands the hero and the camera behind them at this view.
func _stand(view: Array) -> Vector3:
	var x: float = view[1]
	var z: float = view[2]
	var yaw := atan2(float(x - view[3]), float(z - view[4]))
	var feet := Vector3(x, _level.height_at(x, z), z)
	_hero.visible = true
	_hero.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(_hero.scale), feet)
	_arm.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(view[5]), yaw, 0.0)),
		PlayerMotor.aim_origin(feet, yaw))
	_camera.fov = 80.0
	_camera.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, Player.CAMERA_DISTANCE))
	_arm.update(_level.layout, 10.0)
	return feet


## Enemies of the planet and one item of every rarity, before the hero who stands at `feet` looking along `ahead`.
func _fight(planet: String, feet: Vector3, ahead: Vector3) -> void:
	if _foes == null:
		_foes = EnemyView.new()
		_level.add_child(_foes)
		_foes.setup(true, _level)
		var seen: Array = []
		for item: ItemDef in Content.items.values():
			if not item.rarity in seen:
				seen.append(item.rarity)
				var pickup := PickupView.new()
				pickup.set_meta("spot", seen.size() - 1)
				_level.add_child(pickup)
				pickup.setup(null, item)
				# Its own process looks for the local player of a match, and there is none.
				pickup.set_process(false)
	var right := ahead.cross(Vector3.UP)
	for pickup: Node in _level.get_children():
		if pickup is PickupView:
			var spot: int = pickup.get_meta("spot")
			var at := feet + ahead * (5.0 + 2.5 * (spot % 2)) + right * (1.8 * spot - 2.0)
			pickup.global_position = Vector3(at.x, _level.height_at(at.x, at.z), at.z)
	var types := EnemyWorld.type_table()
	var now := Time.get_ticks_msec() / 1000.0
	_foes.cur.clear()
	var slot := 0
	for foe: Array in _asked_foes(planet):
		for t in types.size():
			if types[t].id != foe[0]:
				continue
			var at := feet + ahead * float(foe[1]) + right * float(foe[2])
			at.y = _level.height_at(at.x, at.z)
			var yaw := atan2(ahead.x, ahead.z)
			_foes.cur[slot] = [1, t, at, yaw, 1.0, at, yaw, now, 1.0 / 30.0, 1, 0, 0.0, 0, 1.0, 1.0]
			slot += 1


func _asked_foes(planet: String) -> Array:
	if not Net.has_arg("foes"):
		return FOES[planet]
	var out: Array = []
	for foe: String in Net.arg("foes").split(";", false):
		var parts := foe.split(":")
		out.append([parts[0], float(parts[1]) if parts.size() > 1 else 8.0, float(parts[2]) if parts.size() > 2 else 0.0])
	return out


func _fly(view: Array) -> Vector3:
	var from := Vector3(view[1], _level.height_at(view[1], view[3]) + float(view[2]), view[3])
	var at := Vector3(view[4], view[5], view[6])
	at.y += _level.height_at(at.x, at.z)
	_hero.visible = false
	_arm.global_transform = Transform3D(Basis.looking_at(at - from), from)
	_camera.fov = 70.0
	_camera.transform = Transform3D.IDENTITY
	return Vector3(from.x, _level.height_at(from.x, from.z), from.z)


## Lets the scene settle: the grass laid out, the rain falling, the fog's history filled.
func _settle(at: Vector3, time: float, frames: int) -> void:
	_level.update_local(at, 10.0, time)
	_level.fill_scatter(at)
	for i in frames:
		var delta := 1.0 / 60.0
		if _animator and _hero.visible:
			_animator.update(delta, _hero.global_position, -_hero.global_basis.z.normalized(), true)
		_level.update_local(at, delta, time + i * delta)
		await get_tree().process_frame


func _list(planet: String) -> Array:
	var out: Array = []
	for view: Array in VIEWS[planet]:
		out.append([view[0], view, false])
	for view: Array in WIDE[planet]:
		out.append([view[0], view, true])
	if Net.has_arg("only"):
		var only := Net.arg("only").split(",")
		out = out.filter(func(v: Array) -> bool: return str(v[0]) in only)
	if Net.has_arg("at"):
		# A view of one's own instead of the set: x,z,looked-at x,looked-at z,pitch; several with ";".
		out = []
		for spec: String in Net.arg("at").split(";"):
			var v := spec.split_floats(",")
			out.append(["at_%d" % out.size(), ["at_%d" % out.size(), v[0], v[1], v[2], v[3], v[4]], false])
	return out


func _place_view(entry: Array) -> Vector3:
	return _fly(entry[1]) if entry[2] else _stand(entry[1])


func _shoot(planet: String, weather: String) -> void:
	WeatherClock.fixed = weather
	var shots: Array[Image] = []
	for entry: Array in _list(planet):
		var at := _place_view(entry)
		if Net.has_arg("fight") and not entry[2]:
			_fight(planet, at, -_hero.global_basis.z.normalized())
		_label.text = "%s  %s" % [entry[0], weather]
		await _settle(at, float(TIMES.get(weather, 16.0)), SETTLE_FRAMES if weather == "clear" else SETTLE_FRAMES * 2)
		# The arm measures against the bodies of the level, which are there by now.
		if not entry[2]:
			_stand(entry[1])
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := _port.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.save_png("%s/%s_%s_%s.png" % [_out, planet, weather, entry[0]])
		shots.append(image)
	_sheet(shots, "%s/sheet_%s_%s.jpg" % [_out, planet, weather])
	print("[views] %s %s: %d views" % [planet, weather, shots.size()])


func _sheet(shots: Array[Image], path: String) -> void:
	if shots.is_empty():
		return
	var cell := Vector2i(640, 360)
	var cols := 3
	var sheet := Image.create(cell.x * cols, cell.y * ceili(shots.size() / float(cols)), false, Image.FORMAT_RGB8)
	for i in shots.size():
		var small: Image = shots[i].duplicate()
		small.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small, Rect2i(Vector2i.ZERO, cell), Vector2i(i % cols, i / cols) * cell)
	sheet.save_jpg(path, 0.92)


## What the card takes to draw each view, the mean of many frames.
func _perf(planet: String) -> void:
	var weather := Net.arg("weather", "clear")
	WeatherClock.fixed = weather
	var rid := _port.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	_label.text = ""
	var total := 0.0
	var count := 0
	for entry: Array in _list(planet):
		var at := _place_view(entry)
		await _settle(at, float(TIMES.get(weather, 16.0)), 60)
		var sum := 0.0
		for i in 120:
			await get_tree().process_frame
			sum += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		print("[views] perf %s %s %.2f ms" % [planet, entry[0], sum / 120.0])
		total += sum / 120.0
		count += 1
	print("[views] perf %s MEAN %.3f ms over %d views (%s, %s)" % [planet, total / maxi(count, 1), count,
		weather, Net.arg("preset", "high")])


## The whole map from above, a line every 50 metres.
func _map(planet: String) -> void:
	_port.size = Vector2i(1600, 1600)
	_hero.visible = false
	var half := _level.map_half + 20.0
	_arm.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 400.0, 0.0))
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = half * 2.0
	_camera.transform = Transform3D.IDENTITY
	_level.surroundings().fog_enabled = false
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := _port.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var scale := 1600.0 / (half * 2.0)
	var line := -floorf(half / 50.0) * 50.0
	while line < half:
		var p := int((line + half) * scale)
		var color := Color(1, 0.3, 0.3) if is_zero_approx(line) else Color(1, 1, 1)
		image.fill_rect(Rect2i(p, 0, 1, 1600), color)
		image.fill_rect(Rect2i(0, p, 1600, 1), color)
		line += 50.0
	image.save_png("%s/map_%s.png" % [_out, planet])
	print("[views] map %s: half %.0f m, a line every 50 m, +x right, +z down" % [planet, half])
	for pl: Dictionary in _level.layout.placements:
		if pl.kind != "piece" or absf(pl.center.x) > _level.map_half or absf(pl.center.z) > _level.map_half:
			continue
		print("[views] piece %s %.0f %.0f %.1f %s" % [pl.id, pl.center.x, pl.center.z, pl.center.y,
			"" if pl.props else "no props"])
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_port.size = _size
