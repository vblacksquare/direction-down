class_name ShipBayView
extends Node3D
## Client, looks only: the hall of the ship between two planets (ShipBay), its navigation core: a round room of dark
## gunmetal under a dome of glass, half of it behind armour shutters; in the glass space and the burning planet
## (ship_window.gdshader), whose light falls in between the ribs; in the dome a gyroscope with the way of the run in it
## (RouteChart); in the floor the hatch, an iris; on the walls the boards of the players (FlightBoard). The model is
## tools/blender/ship_bay.py; it, the colours and the window are LOOK, which a mod changes with the hook "flight.look".
## FlightView says when.

const LOOK := {
	## Mesh nodes "bay", "glass" (the panes), "blade_0", "blade_1".. (the blades of the hatch, which slide apart) and
	## "core" (the light in the middle of it), "gyro_a", "gyro_b", "gyro_c" (the rings of the gyroscope, from the outermost
	## in), "frame" (round a board) and "table" (the chart table, at ShipBay.TABLE).
	## Surfaces named "ship_stone" and "ship_metal" are painted by the game, "ship_glow" and "hatch_glow" are light, and
	## through "ship_window" one sees space.
	"model": "res://mods/core/models/ship_bay.glb",
	"window": "res://src/client/ship_window.gdshader",
	## What else the window's shader is given: uniform name -> value.
	"window_params": {},
	## What of the window changes as the ship comes to where it flies: uniform name -> [as the flight begins, once there],
	## numbers, vectors or colours. About two thirds of the way are gone after "approach_time" seconds: a flight lasts as
	## long as its players like.
	"window_approach": {}, "approach_time": 35.0,
	## A second light through the glass, from what lies ahead, which comes up late in the flight and spreads over the
	## floor: none with no energy. "ahead_dir" is the way it comes from (ahead is -z).
	"ahead_color": Color.WHITE, "ahead_energy": 0.0, "ahead_dir": Vector3(0.0, 0.45, -1.0),
	## The way home (EndingShip): the light from the glass on the backs of those going, as it starts and once what was
	## left is far behind.
	"ending_light": Color(0.46, 0.64, 1.0), "ending_light_from": 2.2, "ending_light_to": 4.2,
	## The small lights and the lamps, the hatch while it counts down, what comes in from the fire.
	"light_color": Color(0.6, 0.84, 0.96),
	"hatch_color": Color(1.0, 0.5, 0.1),
	"fire_color": Color(1.0, 0.63, 0.34),
	"ambient_color": Color(0.56, 0.62, 0.7),
	## The way of the run in the gyroscope (RouteChart): the planet flown to and those after it, the one that burns, those
	## burned before. "route" false leaves the gyroscope empty.
	"route": true, "route_color": Color(0.5, 0.86, 1.0), "route_burning": Color(1.0, 0.4, 0.1),
	"route_burned": Color(0.62, 0.2, 0.08),
	## The chart table's land of the next planet (ChartTable), a thing of light: low and high ground, water, the landing
	## place, and how many times higher than usual it stands. "chart" false leaves the table bare.
	"chart": true, "chart_land": Color(0.05, 0.16, 0.22), "chart_high": Color(0.5, 0.86, 0.98),
	"chart_water": Color(0.015, 0.06, 0.12), "chart_landing": Color(1.0, 0.72, 0.36), "chart_rise": 1.0,
	## The planet in the window, from the air of the one that was left (LevelAtmosphere) unless a mod says otherwise.
	"planet_land": Color.BLACK, "planet_sea": Color.BLACK, "planet_air": Color.BLACK, "planet_cloud": Color.BLACK,
}
## Where the planet hangs in the glass, seen from the back of the hall: to the right of the gyroscope, low over the walls;
## its radius, radians; and the side its fire's light comes from, a little higher, so that it reaches the floor.
const PLANET_DIR := Vector3(0.56, 0.31, -0.8)
const PLANET_RADIUS := 0.25
const FIRE_DIR := Vector3(0.56, 0.47, -0.74)
const FIRE_AWAY := 34.0
## How much of the planet burns as the flight begins, how much it comes to, and seconds for about two thirds of the way:
## the front goes on being seen for minutes.
const BURNS_FROM := 0.12
const BURNS_TO := 0.6
const BURN_TIME := 100.0
## With more players than places the boards turn over this often, seconds.
const PAGE_TIME := 8.0
const DOOR_TIME := 0.55
## How far a blade slides: the whole hatch is free then.
const DOOR_SLIDE := ShipBay.HATCH_HALF + 0.25
## How the gyroscope's three rings stand, radians: open towards the back of the hall, so that what is in them is seen; how
## far and how fast (radians a second) they sway about it, and how many turns a second they make as the hatch opens.
const GYRO_REST := Vector3(0.3, 1.02, 0.86)
const GYRO_SWAY := Vector3(0.3, 0.26, 0.4)
const GYRO_PACE := Vector3(0.11, 0.17, 0.23)
const GYRO_SPIN := Vector3(0.3, 0.45, 0.7)
const LAMP_ENERGY := 4.2
const FIRE_ENERGY := 5.6

var environment: Environment
var boards: Array[FlightBoard] = []
var _look: Dictionary
var _pane: ShaderMaterial
## What has the surface that shows space.
var _glass: Array[MeshInstance3D] = []
var _hatch_glow: StandardMaterial3D
var _seams: StandardMaterial3D
var _doors: Array[Node3D] = []
var _core: Node3D
var _rings: Array[Node3D] = []
var _spun := Vector3.ZERO
var _haste := 0.0
var _route: RouteChart
## What a board hangs in; each has its own copy.
var _frame: MeshInstance3D
var _opening := false
var _open := 0.0
var _fire: SpotLight3D
var _core_light: OmniLight3D
var _ahead: SpotLight3D
var _entries: Array = []
var _own := ""
var _page := 0
var _time := 0.0


## `level`: the one that burns; `state`: ShipFlight.state(); `own`: the name of this computer's player; `next`:
## ChartTable.next_level(), without which (the way home) there is no chart table.
func setup(level: Level, state: Dictionary, own: String, next: Dictionary = {}) -> void:
	name = "ShipBayView"
	position = ShipBay.ORIGIN
	_look = LOOK.duplicate(true)
	_look.merge(_planet_colors(level.air), true)
	_ask_mods(str(state.get("from", "")), str(state.get("to", "")))
	environment = _surroundings(level.surroundings())
	_put_window(hash(str(state.from)))
	_put_up(str(_look.model))
	_put_lights()
	_put_route(state.get("route", {}))
	_entries = state.boards
	_own = own
	_hang_boards(true)
	var table := find_child("table", true, false) as Node3D
	if table:
		table.visible = not next.is_empty()
	if not next.is_empty() and bool(_look.get("chart", false)):
		var chart := ChartTable.new()
		add_child(chart)
		chart.setup(_look, next)
	advance(0.0, -1.0, 0.0)


## The looks it was made with: LOOK as "flight.look" left it.
func looks() -> Dictionary:
	return _look


## For EffectWarmup, in place of setup(): the room with its window and lamps and one empty board, so that the flight
## does not begin by building them.
func sample() -> void:
	_look = LOOK.duplicate(true)
	_ask_mods("", "")
	_put_window(0)
	_put_up(str(_look.model))
	_sample_windows()
	_put_lights()
	_put_route({"done": ["", ""], "ahead": ["", ""]})
	_entries = [{}]
	_hang_boards(false)
	if _frame:
		_frame.show()  # hidden in the room, where only its copies hang


## Every other window the glass may be given, for a flight to a planet or home from one, drawn once over the usual one:
## no shader of a mod's is compiled as a flight begins.
func _sample_windows() -> void:
	var usual := _look
	var usual_pane := _pane
	var seen := {str(usual.window): true}
	for id: String in Content.planets:
		for way: Array in [["", id], [id, ""]]:
			_look = LOOK.duplicate(true)
			_ask_mods(way[0], way[1])
			if seen.has(str(_look.window)):
				continue
			seen[str(_look.window)] = true
			_put_window(0)
			for glass in _glass:
				var copy := MeshInstance3D.new()
				copy.mesh = glass.mesh
				copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for i in glass.mesh.get_surface_count():
					if glass.get_surface_override_material(i) == usual_pane:
						copy.set_surface_override_material(i, _pane)
				glass.add_sibling(copy)
				copy.transform = glass.transform
	_look = usual
	_pane = usual_pane


## The chart table of the sample, after sample(): much new to draw, so the warm-up gives it a frame of its own.
func sample_chart() -> void:
	if bool(_look.get("chart", false)):
		var chart := ChartTable.new()
		add_child(chart)
		chart.sample(_look)


## The looks, as mods would have them for the flight from the planet `from` to the planet `to` ("" for the way home).
func _ask_mods(from: String, to: String) -> void:
	if Hooks.has_handlers("flight.look"):
		_look = Hooks.emit("flight.look", {"look": _look, "from": from, "to": to}).look


## The hatch slides open.
func open_hatch() -> void:
	_opening = true


## Every frame. `age`: seconds of the flight; `left`: seconds until the hatch opens, below 0 without a countdown.
func advance(age: float, left: float, delta: float) -> void:
	_time += delta
	_pane.set_shader_parameter("burnt", BURNS_FROM + (BURNS_TO - BURNS_FROM) * (1.0 - exp(-maxf(age, 0.0) / BURN_TIME)))
	_pane.set_shader_parameter("clock", _time)
	_approach(1.0 - exp(-maxf(age, 0.0) / maxf(float(_look.approach_time), 1.0)))
	# The fire outside is a slow, uneven light.
	_fire.light_energy = FIRE_ENERGY * (0.86 + 0.09 * sin(_time * 0.9) + 0.05 * sin(_time * 2.7 + 1.3))
	var glow: Color = _look.light_color
	var energy := 1.6
	if left >= 0.0 or _opening:
		glow = _look.hatch_color
		energy = 2.6 + 1.0 * sin(_time * TAU * (1.0 if left > 3.0 else 2.0))
	if _hatch_glow:
		_hatch_glow.emission = glow
		_hatch_glow.emission_energy_multiplier = energy
	if _core_light:
		_core_light.light_color = glow
	if _opening:
		_open = move_toward(_open, 1.0, delta / DOOR_TIME)
		_slide_doors(smoothstep(0.0, 1.0, _open))
	_turn_gyro(left, delta)
	if _route:
		_route.advance(age, _time)
	if _entries.size() > ShipBay.BOARDS.size() and int(_time / PAGE_TIME) != _page:
		_page = int(_time / PAGE_TIME)
		_fill_boards()


## `come`: how much of the way to where it flies is behind, 0 to 1.
func _approach(come: float) -> void:
	var changing: Dictionary = _look.window_approach
	for key: String in changing:
		_pane.set_shader_parameter(key, lerp(changing[key][0], changing[key][1], come))
	if _ahead:
		var late := smoothstep(0.3, 0.92, come)
		_ahead.light_energy = float(_look.ahead_energy) * late
		_ahead.spot_angle = lerpf(9.0, 25.0, late)


## On the way home (EndingShip): the burned planet goes out and falls behind, and its light in the room with it.
## `gone`: 0 burning, 1 dark; `away`: 0 as near as in a flight, 1 far behind. Call after advance().
func die_out(gone: float, away: float) -> void:
	_pane.set_shader_parameter("burnt", lerpf(0.55, 1.0, smoothstep(0.0, 0.7, gone)))
	_pane.set_shader_parameter("dying", gone)
	_pane.set_shader_parameter("planet_dir", Vector3(0.43, 0.25, -1.0))
	_pane.set_shader_parameter("planet_radius", lerpf(0.17, 0.095, away))
	_fire.light_energy *= lerpf(1.0, 0.05, gone)
	# The lamps in the seams burn low: nobody has asked for more light.
	for glow: StandardMaterial3D in [_seams, _hatch_glow]:
		if glow:
			glow.emission_energy_multiplier = lerpf(0.35, 0.07, gone)


## The colours of the planet from space, out of the air it had from the ground.
static func _planet_colors(air: Dictionary) -> Dictionary:
	var land: Color = air.meadow_moss
	return {"planet_land": land.lerp(air.rock_color, 0.45), "planet_sea": (air.water_color as Color).darkened(0.35),
		"planet_air": (air.sky_horizon as Color).lerp(air.sky_zenith, 0.4), "planet_cloud": air.sky_cloud}


## The level's picture settings without its sky, sun and haze.
func _surroundings(of_level: Environment) -> Environment:
	var env: Environment = of_level.duplicate() if of_level else Environment.new()
	env.sky = null
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.012)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = _look.ambient_color
	env.ambient_light_energy = 1.35
	env.ambient_light_sky_contribution = 0.0
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.tonemap_exposure = 1.0
	return env


func _put_up(path: String) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		push_warning("[client] no model of the ship's hall: %s" % path)
		return
	var model := scene.instantiate()
	add_child(model)
	RelicMaterials.dress(model)
	_seams = _glow(_look.light_color, 1.6)
	_hatch_glow = _glow(_look.light_color, 1.6)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			match src.resource_name if src else "":
				"ship_glow":
					mi.set_surface_override_material(i, _seams)
				"hatch_glow":
					mi.set_surface_override_material(i, _hatch_glow)
				"ship_window":
					mi.set_surface_override_material(i, _pane)
					if not _glass.has(mi):
						_glass.append(mi)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	while true:
		var blade := model.find_child("blade_%d" % _doors.size(), true, false) as Node3D
		if blade == null:
			break
		_doors.append(blade)
	_core = model.find_child("core", true, false) as Node3D
	for id: String in ["gyro_a", "gyro_b", "gyro_c"]:
		var ring := model.find_child(id, true, false) as Node3D
		if ring:
			_rings.append(ring)
	_frame = model.find_child("frame", true, false) as MeshInstance3D
	if _frame:
		_frame.visible = false


## The glass: whatever has the surface "ship_window" shows space.
func _put_window(planet_seed: int) -> void:
	_pane = ShaderMaterial.new()
	_pane.shader = load(str(_look.window))
	_pane.set_shader_parameter("land_color", _look.planet_land)
	_pane.set_shader_parameter("sea_color", _look.planet_sea)
	_pane.set_shader_parameter("air_color", _look.planet_air)
	_pane.set_shader_parameter("cloud_color", _look.planet_cloud)
	_pane.set_shader_parameter("shape", float(posmod(planet_seed, 97)))
	_pane.set_shader_parameter("planet_dir", PLANET_DIR)
	_pane.set_shader_parameter("planet_radius", PLANET_RADIUS)
	var own: Dictionary = _look.get("window_params", {})
	for key: String in own:
		_pane.set_shader_parameter(key, own[key])


func _put_lights() -> void:
	# Cold lamps under the edge of the dome, one over the pit, and the fire through the glass, cut up by the ribs.
	for degrees: float in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0]:
		_lamp(_on_wall(degrees, 9.3, 5.0), LAMP_ENERGY, 9.5)
	_core_light = _lamp(ShipBay.HATCH + Vector3(0.0, 1.3, 0.0), 1.1, 6.5)
	_fire = _through_glass(FIRE_DIR, _look.fire_color)
	if float(_look.ahead_energy) > 0.0:
		_ahead = _through_glass(_look.ahead_dir, _look.ahead_color)
		_ahead.light_energy = 0.0


## A light from far off beyond the dome, cut up by its ribs.
func _through_glass(from: Vector3, color: Color) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.light_color = color
	light.spot_range = FIRE_AWAY * 2.0
	light.spot_angle = 24.0
	light.spot_attenuation = 0.0
	light.shadow_enabled = Graphics.full_renderer()
	add_child(light)
	light.position = Vector3(0.0, 2.0, 0.0) + from.normalized() * FIRE_AWAY
	light.basis = Basis.looking_at(-from)
	return light


func _lamp(at: Vector3, energy: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = _look.light_color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 0.9
	add_child(lamp)
	return lamp


## A point `away` from the axis, `degrees` clockwise from straight ahead.
static func _on_wall(degrees: float, away: float, height: float) -> Vector3:
	return Vector3(sin(deg_to_rad(degrees)) * away, height, -cos(deg_to_rad(degrees)) * away)


func _put_route(route: Dictionary) -> void:
	if not bool(_look.get("route", false)) or _rings.is_empty():
		return
	_route = RouteChart.new()
	add_child(_route)
	_route.position = ShipBay.GYRO
	_route.setup(_look, route)
	_lamp(ShipBay.GYRO, 4.5, 5.0)


## Each blade goes out along the edge it shares with the one before it, as tools/blender/ship_bay.py cuts them.
func _slide_doors(share: float) -> void:
	for i in _doors.size():
		var a := TAU * i / _doors.size()
		_doors[i].position = Vector3(-sin(a), 0.0, -cos(a)) * share * DOOR_SLIDE
	if _core:
		_core.visible = share <= 0.0


## The rings turn in one another as the hatch is about to open; if nobody jumps they come to rest where they were.
func _turn_gyro(left: float, delta: float) -> void:
	var hurry := 1.0 if _opening else clampf(1.0 - left / 5.0, 0.0, 1.0) if left >= 0.0 else 0.0
	_haste = lerpf(_haste, hurry, 1.0 - exp(-1.5 * delta))
	_spun += GYRO_SPIN * TAU * delta * _haste
	if hurry <= 0.0:
		_spun = _spun.lerp((_spun / TAU).round() * TAU, 1.0 - exp(-1.2 * delta))
	var turn := Basis.IDENTITY
	for i in _rings.size():
		var angle := GYRO_REST[i] + GYRO_SWAY[i] * sin(_time * GYRO_PACE[i] + i) + _spun[i]
		turn = turn * Basis([Vector3.UP, Vector3.RIGHT, Vector3.BACK][i], angle)
		_rings[i].basis = turn


func _hang_boards(filled: bool) -> void:
	for i in mini(_entries.size(), ShipBay.BOARDS.size()):
		var board := FlightBoard.new()
		board.transform = ShipBay.board(i)
		add_child(board)
		boards.append(board)
		if _frame:
			var frame := MeshInstance3D.new()
			frame.mesh = _frame.mesh
			for k in _frame.get_surface_override_material_count():
				frame.set_surface_override_material(k, _frame.get_surface_override_material(k))
			board.add_child(frame)
	if filled:
		_fill_boards()


## Shows the page of players it is time for.
func _fill_boards() -> void:
	var pages := ceili(_entries.size() / float(ShipBay.BOARDS.size()))
	var first := (_page % maxi(pages, 1)) * ShipBay.BOARDS.size()
	for i in boards.size():
		var n := first + i
		boards[i].visible = n < _entries.size()
		if boards[i].visible:
			boards[i].show_player(_entries[n], _entries[n].name == _own)


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.04, 0.05)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
