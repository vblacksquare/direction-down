class_name ShipBayView
extends Node3D
## Client, looks only: the ship's compartment between two planets (ShipBay): dark stone and metal of the ancients' make,
## cold light in the seams, a big window with the burning planet in it (ship_window.gdshader), the hatch and the boards
## of the players on the walls (FlightBoard). The model is tools/blender/ship_bay.py; it, the colours and the
## window are LOOK, which a mod changes with the hook "flight.look". FlightView says when.

const LOOK := {
	## Mesh nodes "bay", "door_l" and "door_r" (the halves of the hatch, which slide apart), "frame" (behind a board) and
	## "table" (the chart table, at ShipBay.TABLE).
	## Surfaces named "ship_stone" and "ship_metal" are painted by the game, "ship_glow" and "hatch_glow" are light.
	"model": "res://mods/core/models/ship_bay.glb",
	"window": "res://src/client/ship_window.gdshader",
	## The seams and the lamps, the frame of the hatch while it counts down, what comes in from the fire.
	"light_color": Color(0.36, 0.62, 1.0),
	"hatch_color": Color(1.0, 0.5, 0.1),
	"fire_color": Color(1.0, 0.4, 0.14),
	"ambient_color": Color(0.42, 0.54, 0.74),
	## The chart table's land of the next planet (ChartTable): low and high ground, water, the landing place, and how many
	## times higher than usual it stands. "chart" false leaves the table bare.
	"chart": true, "chart_land": Color(0.1, 0.125, 0.16), "chart_high": Color(0.46, 0.52, 0.6),
	"chart_water": Color(0.03, 0.16, 0.3), "chart_landing": Color(1.0, 0.72, 0.36), "chart_rise": 1.0,
	## The planet in the window, from the air of the one that was left (LevelAtmosphere) unless a mod says otherwise.
	"planet_land": Color.BLACK, "planet_sea": Color.BLACK, "planet_air": Color.BLACK, "planet_cloud": Color.BLACK,
}
## The pane of the window: its middle and size.
const PANE := Vector3(0.0, 3.1, -8.35)
const PANE_SIZE := Vector2(12.4, 5.2)
## How much of the planet burns as the flight begins, how much it comes to, and seconds for about two thirds of the way:
## the front goes on being seen for minutes.
const BURNS_FROM := 0.12
const BURNS_TO := 0.6
const BURN_TIME := 100.0
## Where boards hang [x, z, turn], the first ones by the window: nobody has to turn round for their own.
const BOARD_HEIGHT := 2.75
const PLACES: Array[Vector3] = [
	Vector3(-7.82, -5.3, PI * 0.5), Vector3(7.82, -5.3, -PI * 0.5),
	Vector3(-7.82, -1.8, PI * 0.5), Vector3(7.82, -1.8, -PI * 0.5),
	Vector3(-7.82, 1.8, PI * 0.5), Vector3(7.82, 1.8, -PI * 0.5),
	Vector3(-7.82, 5.3, PI * 0.5), Vector3(7.82, 5.3, -PI * 0.5),
	Vector3(-5.1, 7.32, PI), Vector3(5.1, 7.32, PI),
]
## With more players than places the boards turn over this often, seconds.
const PAGE_TIME := 8.0
const DOOR_TIME := 0.4
const LAMP_ENERGY := 5.0
const FIRE_ENERGY := 13.0

var environment: Environment
var boards: Array[FlightBoard] = []
var _look: Dictionary
var _pane: ShaderMaterial
var _hatch_glow: StandardMaterial3D
var _seams: StandardMaterial3D
var _doors: Array[Node3D] = []
## What a board hangs in; each has its own copy.
var _frame: MeshInstance3D
var _opening := false
var _open := 0.0
var _fire: SpotLight3D
var _entries: Array = []
var _own := ""
var _page := 0
var _time := 0.0


## `level`: the one that burns; `state`: ShipFlight.state(); `own`: the name of this computer's player; `next`:
## ChartTable.next_level(), without which (the way home) there is no chart table.
func setup(level: Level, state: Dictionary, own: String, next: Dictionary = {}) -> void:
	name = "ShipBayView"
	position = ShipBay.ORIGIN
	_look = LOOK.duplicate()
	_look.merge(_planet_colors(level.air), true)
	if Hooks.has_handlers("flight.look"):
		_look = Hooks.emit("flight.look", {"look": _look}).look
	environment = _surroundings(level.surroundings())
	_put_up(str(_look.model))
	_put_window(hash(str(state.from)))
	_put_lights()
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


## For EffectWarmup, in place of setup(): the room with its window and lamps and one empty board, so that the flight
## does not begin by building them.
func sample() -> void:
	_look = LOOK.duplicate()
	if Hooks.has_handlers("flight.look"):
		_look = Hooks.emit("flight.look", {"look": _look}).look
	_put_up(str(_look.model))
	_put_window(0)
	_put_lights()
	_entries = [{}]
	_hang_boards(false)
	if _frame:
		_frame.show()  # hidden in the room, where only its copies hang


## The chart table of the sample, after sample(): much new to draw, so the warm-up gives it a frame of its own.
func sample_chart() -> void:
	if bool(_look.get("chart", false)):
		var chart := ChartTable.new()
		add_child(chart)
		chart.sample(_look)


## The hatch slides open.
func open_hatch() -> void:
	_opening = true


## Every frame. `age`: seconds of the flight; `left`: seconds until the hatch opens, below 0 without a countdown.
func advance(age: float, left: float, delta: float) -> void:
	_time += delta
	_pane.set_shader_parameter("burnt", BURNS_FROM + (BURNS_TO - BURNS_FROM) * (1.0 - exp(-maxf(age, 0.0) / BURN_TIME)))
	_pane.set_shader_parameter("clock", _time)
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
	if _opening:
		_open = move_toward(_open, 1.0, delta / DOOR_TIME)
		for i in _doors.size():
			_doors[i].position.x = (-1.0 if i == 0 else 1.0) * smoothstep(0.0, 1.0, _open) * (ShipBay.HATCH_HALF + 0.15)
	if _entries.size() > PLACES.size() and int(_time / PAGE_TIME) != _page:
		_page = int(_time / PAGE_TIME)
		_fill_boards()


## On the way home (EndingShip): the burned planet goes out and falls behind, and its light in the room with it.
## `gone`: 0 burning, 1 dark; `away`: 0 as near as in a flight, 1 far behind. Call after advance().
func die_out(gone: float, away: float) -> void:
	_pane.set_shader_parameter("burnt", lerpf(0.55, 1.0, smoothstep(0.0, 0.7, gone)))
	_pane.set_shader_parameter("dying", gone)
	_pane.set_shader_parameter("planet_dir", Vector3(0.15, 0.085, -1.0))
	_pane.set_shader_parameter("planet_radius", lerpf(0.165, 0.092, away))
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
	env.ambient_light_energy = 1.7
	env.ambient_light_sky_contribution = 0.0
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.tonemap_exposure = 1.0
	return env


func _put_up(path: String) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		push_warning("[client] no model of the ship's compartment: %s" % path)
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
	for id: String in ["door_l", "door_r"]:
		var door := model.find_child(id, true, false) as Node3D
		if door:
			_doors.append(door)
	_frame = model.find_child("frame", true, false) as MeshInstance3D
	if _frame:
		_frame.visible = false


func _put_window(planet_seed: int) -> void:
	_pane = ShaderMaterial.new()
	_pane.shader = load(str(_look.window))
	_pane.set_shader_parameter("land_color", _look.planet_land)
	_pane.set_shader_parameter("sea_color", _look.planet_sea)
	_pane.set_shader_parameter("air_color", _look.planet_air)
	_pane.set_shader_parameter("cloud_color", _look.planet_cloud)
	_pane.set_shader_parameter("shape", float(posmod(planet_seed, 97)))
	var pane := MeshInstance3D.new()
	pane.name = "Window"
	var quad := QuadMesh.new()
	quad.size = PANE_SIZE
	pane.mesh = quad
	pane.material_override = _pane
	pane.position = PANE
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pane)


func _put_lights() -> void:
	# Two cold lamps under the ceiling and the fire through the window.
	for side: float in [-1.0, 1.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(3.6 * side, ShipBay.HEIGHT - 1.1, 1.6)
		lamp.light_color = _look.light_color
		lamp.light_energy = LAMP_ENERGY
		lamp.omni_range = 13.0
		lamp.omni_attenuation = 0.8
		add_child(lamp)
	_fire = SpotLight3D.new()
	_fire.position = PANE + Vector3(1.5, 0.8, -6.0)
	_fire.light_color = _look.fire_color
	_fire.spot_range = 26.0
	_fire.spot_angle = 52.0
	_fire.spot_attenuation = 0.5
	_fire.shadow_enabled = Graphics.full_renderer()
	add_child(_fire)
	_fire.basis = Basis.looking_at(Vector3(-0.18, -0.32, 1.0))


func _hang_boards(filled: bool) -> void:
	for i in mini(_entries.size(), PLACES.size()):
		var board := FlightBoard.new()
		board.position = Vector3(PLACES[i].x, BOARD_HEIGHT, PLACES[i].y)
		board.rotation.y = PLACES[i].z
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
	var pages := ceili(_entries.size() / float(PLACES.size()))
	var first := (_page % maxi(pages, 1)) * PLACES.size()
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
