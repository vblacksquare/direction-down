class_name ChartTable
extends Node3D
## Client, looks only: the picture of light over the chart table of the ship's hall (ShipBayView; the projector itself is
## the "table" of its model). The land of the planet flown to rises in it from the heights of the level being made ready
## (LevelPrep), with its water, the great structures as small stones and the landing place; over it stand the planet's
## name, its mood and a line. Until the heights are there it lies flat. A planet whose generator cannot run on a thread is
## never made ahead, so its picture stays flat. The colours are the keys "chart*" of ShipBayView.LOOK, so
## the hook "flight.look" may change them.

const SHADER := preload("res://src/client/chart.gdshader")
## Cells of the relief's grid to a side, and metres of it on the table.
const CELLS := 96
const SIDE := 3.0
## It is cut round, to this radius: the projector's bed.
const REACH := 1.6
## Height of the relief's ground over the floor: the picture hangs just over the projector's rim.
const TOP := 1.12
## The light that stands round it: how high, and how much of it there is at its foot.
const VEIL := 0.6
const VEIL_SHARE := 0.06
## How much of the border's ring is shown round the map, how much steeper than it is the land stands and how high at
## the most, metres.
const MARGIN := 1.14
const STEEPEN := 3.0
## ... and at the least, so that a flat world still shows its river and craters.
const LOWEST := 0.12
const HIGHEST := 0.42
## Seconds of the flight before the land begins to rise and seconds it takes, and frames its points are read over, so
## that no frame pays for all of them.
const WAIT_TIME := 1.5
const RISE_TIME := 9.0
const PARTS := 12
## So many stones of structures at the most.
const STONES := 48
const PIXEL := 0.0024

static var _grid: ArrayMesh

var _look: Dictionary
var _info: Dictionary
var _ground: ShaderMaterial
var _layout: LevelGenerator.Layout
var _values := PackedFloat32Array()
var _part := 0
var _age := 0.0
var _rise := 0.0
var _stones: MultiMeshInstance3D
## [where it stands when risen, its size] of each stone.
var _set: Array = []


## The level a flight from `level_info` to the planet `to` will most likely build (Stages.after): {"planet", "seed",
## "mood"}. A mod that picks another seed or mood at the jump is not foreseen.
static func next_level(level_info: Dictionary, to: String) -> Dictionary:
	var run_seed: int = Stages.after(level_info).seed
	# The test switch the server takes its moods from (Stages.choose).
	var mood := Net.arg("mood", "")
	if PlanetMoodDef.named(to, mood) == null:
		mood = PlanetMoodDef.pick(to, run_seed)
	return {"planet": to, "seed": run_seed, "mood": mood}


## The words over the table: [the planet's name, its mood's name, a line about it]; "" where there is none. A mood
## without a line of its own leaves the planet's.
static func words(info: Dictionary) -> Array[String]:
	var planet: PlanetDef = Content.planets.get(info.planet)
	var name_key := planet.name_key if planet else PlanetDef.FIRST_NAME_KEY
	var desc_key := planet.desc_key if planet else PlanetDef.FIRST_NAME_KEY + "_DESC"
	var out: Array[String] = [Describe.label(name_key, str(info.planet).capitalize()), "", ""]
	var mood := PlanetMoodDef.named(str(info.planet), str(info.mood))
	if mood:
		out[1] = Describe.label(mood.name_key, "")
		out[2] = Describe.label(mood.line_key, "")
	if out[2] == "":
		out[2] = Describe.label(desc_key, "")
	return out


## Reads the rows `from` to `to` (excluded) of the grid out of `layout` into `into`: two numbers a point, the ground's
## height in metres and 1 where water stands.
static func read_rows(layout: LevelGenerator.Layout, into: PackedFloat32Array, from: int, to: int) -> void:
	var half := layout.map_half() * MARGIN
	var outer := layout.outer_half()
	var n := layout.samples()
	var sea := layout.sea
	var coast := layout.map_half()
	var terrain := layout.terrain
	var water := layout.water
	for j in range(from, to):
		var z := lerpf(-half, half, float(j) / CELLS)
		var row := clampi(roundi(z + outer), 0, n - 1) * n
		for i in CELLS + 1:
			var x := lerpf(-half, half, float(i) / CELLS)
			var k := row + clampi(roundi(x + outer), 0, n - 1)
			# A void is shown as a low floor at its line, so that what stands over it still has its relief.
			var y := maxf(terrain[k], layout.abyss)
			var wet := water[k] > LevelGenerator.WATER_NONE and y < water[k]
			if sea != Vector2.ZERO and x * sea.x + z * sea.y > coast * 0.99:
				wet = true
			var at := (j * (CELLS + 1) + i) * 2
			into[at] = y
			into[at + 1] = 1.0 if wet else 0.0


## Turns the metres of read_rows into shares of the span between the lowest and the highest ground; returns that span.
static func level_values(values: PackedFloat32Array) -> float:
	var low := INF
	var high := -INF
	for at in range(0, values.size(), 2):
		low = minf(low, values[at])
		high = maxf(high, values[at])
	var span := maxf(high - low, 0.001)
	for at in range(0, values.size(), 2):
		values[at] = (values[at] - low) / span
	return span


## `look`: ShipBayView's; `info`: next_level().
func setup(look: Dictionary, info: Dictionary) -> void:
	name = "ChartTable"
	position = ShipBay.TABLE
	_look = look
	_info = info
	_put_relief()
	_put_light()
	_put_words()
	Relang.watch(self, _put_words)
	_values.resize((CELLS + 1) * (CELLS + 1) * 2)
	# Usually asked for long ago, when the ship was boarded; a player who joins in flight asks now.
	LevelPrep.expect({"planet": info.planet, "seed": info.seed})


## For EffectWarmup: everything that is drawn, with no land to show.
func sample(look: Dictionary) -> void:
	position = ShipBay.TABLE
	_look = look
	_info = {"planet": "", "seed": 0, "mood": ""}
	_put_relief()
	_put_light()
	_put_words()
	_put_stones([[Vector3.ZERO, Vector3.ONE * 0.05]])
	set_process(false)


func _process(delta: float) -> void:
	_age += delta
	if _layout == null:
		_layout = LevelPrep.expected_layout(int(_info.seed), str(_info.planet))
	elif _part < PARTS:
		var rows := CELLS + 1
		read_rows(_layout, _values, rows * _part / PARTS, rows * (_part + 1) / PARTS)
		_part += 1
	elif _part == PARTS:
		_part += 1
		_show_land()
	elif _age >= WAIT_TIME:
		_rise = minf(_rise + delta / RISE_TIME, 1.0)
		var eased := smoothstep(0.0, 1.0, _rise)
		_ground.set_shader_parameter("rise", eased)
		_raise_stones(eased)
		if _rise >= 1.0:
			set_process(false)


func _show_land() -> void:
	var half := _layout.map_half() * MARGIN
	var scale_to := SIDE / (half * 2.0)
	var span := level_values(_values)
	var high := clampf(span * scale_to * STEEPEN, LOWEST, HIGHEST) * float(_look.chart_rise)
	var image := Image.create_from_data(CELLS + 1, CELLS + 1, false, Image.FORMAT_RGF, _values.to_byte_array())
	_ground.set_shader_parameter("map", ImageTexture.create_from_image(image))
	_ground.set_shader_parameter("height", high)
	var spawn := _layout.spawn_rect.get_center()
	_ground.set_shader_parameter("landing", (spawn + Vector2(half, half)) / (half * 2.0))
	var planet: PlanetDef = Content.planets.get(_info.planet)
	_put_stones(stones_of(_layout, PlanetDef.pieces_of(planet), _values, high).filter(
		func(stone: Array) -> bool: return Vector2(stone[0].x, stone[0].z).length() < REACH * 0.9))


## The great structures of `layout` as stones on the table: [where each stands, its size]. `values`: of level_values,
## `high`: metres of the highest ground on the table.
static func stones_of(layout: LevelGenerator.Layout, pieces: Array[LevelPieceDef], values: PackedFloat32Array,
		high: float) -> Array:
	var half := layout.map_half() * MARGIN
	var scale_to := SIDE / (half * 2.0)
	var great := {}
	for piece: LevelPieceDef in pieces:
		if piece.is_structure():
			great[piece.id] = true
	var out: Array = []
	for placement: Dictionary in layout.placements:
		var at: Vector3 = placement.center
		if not great.has(placement.id) or out.size() >= STONES or absf(at.x) > half or absf(at.z) > half:
			continue
		var wide := Vector2(placement.size) * LevelPieceDef.BLOCK * scale_to * 0.6
		var tall := clampf(maxf(wide.x, wide.y) * 1.3, 0.05, 0.15)
		var i := clampi(roundi((at.x + half) / (half * 2.0) * CELLS), 0, CELLS)
		var j := clampi(roundi((at.z + half) / (half * 2.0) * CELLS), 0, CELLS)
		out.append([Vector3(at.x * scale_to, values[(j * (CELLS + 1) + i) * 2] * high, at.z * scale_to),
			Vector3(clampf(wide.x, 0.03, 0.11), tall, clampf(wide.y, 0.03, 0.11))])
	return out


func _put_relief() -> void:
	_ground = ShaderMaterial.new()
	_ground.shader = SHADER
	_ground.set_shader_parameter("side", SIDE)
	_ground.set_shader_parameter("reach", REACH)
	for key: String in ["land", "high", "water", "landing"]:
		_ground.set_shader_parameter(key + "_color", _look["chart_" + key])
	_ground.set_shader_parameter("light_color", _look.light_color)
	var land := MeshInstance3D.new()
	land.name = "Land"
	land.mesh = grid()
	land.material_override = _ground
	land.position.y = TOP
	land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(land)


## What the picture throws on the hall, and the thin light that stands up from the projector's rim round it.
func _put_light() -> void:
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, TOP + 0.9, 0.0)
	lamp.light_color = _look.light_color
	lamp.light_energy = 1.4
	lamp.omni_range = 4.5
	add_child(lamp)
	var veil := MeshInstance3D.new()
	veil.name = "Veil"
	veil.mesh = _veil()
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light.cull_mode = BaseMaterial3D.CULL_DISABLED
	light.vertex_color_use_as_albedo = true
	light.albedo_color = _look.light_color
	light.disable_receive_shadows = true
	veil.material_override = light
	veil.position.y = TOP - 0.06
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(veil)


## A round wall without thickness whose colour runs out upwards.
static func _veil() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 48
	for i in sides:
		var a := Vector3(sin(TAU * i / sides), 0.0, cos(TAU * i / sides)) * (REACH + 0.04)
		var b := Vector3(sin(TAU * (i + 1) / sides), 0.0, cos(TAU * (i + 1) / sides)) * (REACH + 0.04)
		var up := Vector3.UP * VEIL
		for corner: Vector3 in [a, b, b + up, a, b + up, a + up]:
			var share := VEIL_SHARE if corner.y <= 0.0 else 0.0
			st.set_color(Color(share, share, share))
			st.add_vertex(corner)
	return st.commit()


## The flat grid the land is made of: the same for every planet, built once.
static func grid() -> ArrayMesh:
	if _grid:
		return _grid
	var corners := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in CELLS + 1:
		for i in CELLS + 1:
			var uv := Vector2(i, j) / CELLS
			corners.append(Vector3((uv.x - 0.5) * SIDE, 0.0, (uv.y - 0.5) * SIDE))
			uvs.append(uv)
			normals.append(Vector3.UP)
			if i > 0 and j > 0:
				var a := j * (CELLS + 1) + i
				var b := a - CELLS - 1
				indices.append_array([b - 1, b, a - 1, a - 1, b, a])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	_grid = ArrayMesh.new()
	_grid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_grid.custom_aabb = AABB(Vector3(-SIDE, -0.1, -SIDE) * 0.5, Vector3(SIDE, HIGHEST + 0.2, SIDE))
	return _grid


## A small stone of the ancients' make: a block that narrows upwards, its top broken aslant. A unit to a side, on the
## ground at its origin.
static func stone_mesh() -> ArrayMesh:
	var low: Array[Vector3] = [Vector3(-0.5, 0.0, -0.5), Vector3(0.5, 0.0, -0.5), Vector3(0.5, 0.0, 0.5),
		Vector3(-0.5, 0.0, 0.5)]
	var high: Array[Vector3] = [Vector3(-0.34, 1.0, -0.34), Vector3(0.34, 0.82, -0.34), Vector3(0.34, 0.55, 0.34),
		Vector3(-0.34, 0.74, 0.34)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var faces: Array = [[high[0], high[1], high[2], high[3]]]
	for k in 4:
		var n := (k + 1) % 4
		faces.append([low[k], low[n], high[n], high[k]])
	for face: Array in faces:
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(face[i])
	st.generate_normals()
	return st.commit()


func _put_stones(stones: Array) -> void:
	var block := stone_mesh()
	var stone := ShaderMaterial.new()
	stone.shader = RouteChart.SHADER
	stone.set_shader_parameter("color", _look.chart_high)
	stone.set_shader_parameter("energy", 0.9)
	block.surface_set_material(0, stone)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = block
	many.instance_count = stones.size()
	_stones = MultiMeshInstance3D.new()
	_stones.name = "Stones"
	_stones.multimesh = many
	_stones.position.y = TOP
	_stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stones)
	_set = stones
	_raise_stones(_rise)


## A stone grows out of the ground it stands on; before that it lies under the table's top.
func _raise_stones(rise: float) -> void:
	for i in _set.size():
		var at: Vector3 = _set[i][0]
		var size: Vector3 = _set[i][1]
		size.y *= maxf(rise, 0.001)
		# Each turned its own way, a quarter and a little, or they read as one brick over and over.
		var turn := Basis(Vector3.UP, i * 2.3999)
		_stones.multimesh.set_instance_transform(i, Transform3D(turn * Basis.from_scale(size),
			Vector3(at.x, at.y * rise - 0.02 * (1.0 - rise) - 0.004, at.z)))


func _put_words() -> void:
	var found := words(_info)
	var rows := [["Next", Describe.t("FLIGHT_CHART_NEXT"), 42, UiStyle.dim, 2.55],
		["Planet", found[0], 120, UiStyle.bone, 2.31],
		["Mood", found[1], 72, UiStyle.spirit, 2.04],
		["Line", found[2], 50, UiStyle.dim, 1.82]]
	for row: Array in rows:
		var label := get_node_or_null(NodePath(str(row[0]))) as Label3D
		if label == null:
			label = Label3D.new()
			label.name = row[0]
			label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			label.pixel_size = PIXEL
			label.outline_size = 14
			label.outline_modulate = Color(0.0, 0.01, 0.03, 0.85)
			label.font = HudStyle.display()
			label.width = 1200.0
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			add_child(label)
		label.font_size = row[2]
		label.modulate = row[3]
		label.text = row[1]
		# Without a mood its line stands where the mood would.
		label.position.y = float(rows[2][4]) if row[0] == "Line" and found[1] == "" else float(row[4])
