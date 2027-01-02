extends Node3D
## Client: the wild wheat of the Barren Fields. How thick it stands tells the planet's generator (Layout.notes
## "bf_wheat", barren_fields_plan.gd); single stones and the worn ways are cut out of it here. It is laid as the grass
## of the other planets is (src/client/scatter.gd): square patches of stalks sheared to the slope under them, in three
## layers, of which the nearer ones end sooner; every stalk decides in the shader (barren_fields_wheat.gdshader)
## whether it stands, so no patch has an edge. Nothing of the game knows of it: it hides nobody from anybody's aim.

const Plan := preload("barren_fields_plan.gd")
const WheatShader := preload("barren_fields_wheat.gdshader")
## Side of a patch, metres; a whole number of them fits every layer's tile.
const PATCH := 2.5
const VARIANTS := 3
## From the far one to the near one: stalks a square metre, width of a stalk and of its ear where its layer is the
## nearest one left, how it is made, between which distances its stalks end, before which it is not drawn at all, and the
## side of the squares it is laid and drawn by. Up close every stalk is as slender as those of the last layer.
const LAYERS := [
	{"stalks": 7.0, "width": 0.05, "ear": 0.14, "make": "spear", "from": 54.0, "to": 140.0, "born": 30.0, "tile": 40.0},
	{"stalks": 17.0, "width": 0.022, "ear": 0.062, "make": "stalk", "from": 22.0, "to": 58.0, "born": 0.0, "tile": 20.0},
	{"stalks": 40.0, "width": 0.011, "ear": 0.026, "make": "whole", "from": 9.0, "to": 23.0, "born": 0.0, "tile": 10.0},
]
## The furthest a vertex lies from the middle line of its stalk, metres (the shader's too).
const WIDEST := 0.2
## Tiles are laid this much before they can be seen, metres, and at most so many a frame.
const AHEAD := 8.0
const TILES_PER_FRAME := 2
## A worn way is bare this far either side of its line, metres.
const WAY_HALF := 1.5
## A box whose foot is higher over the land than this has wheat under it.
const OVER := 1.3

var _layout: LevelGenerator.Layout
var _half := 0.0
var _thick: Image
var _texture: ImageTexture
var _meshes: Array = []
var _materials: Array[ShaderMaterial] = []
## [layer, tile] -> MultiMeshInstance3D, or null where nothing grows.
var _tiles := {}
var _share := 1.0
var _reach := 1.0


static func register(api: ModApi, planet: String) -> void:
	api.on("level.dressed", func(ctx: Dictionary) -> void:
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		var level: Level = ctx.level
		if level.layout == null or not level.layout.notes.has("bf_wheat"):
			return
		var wheat: Node3D = load("res://mods/core/barren_fields_wheat.gd").new()
		wheat.name = "Wheat"
		wheat._layout = level.layout
		level.add_child(wheat))


func _ready() -> void:
	_half = _layout.outer_half()
	_thick = density(_layout)
	_texture = ImageTexture.create_from_image(_thick)
	_dress()
	# The landing, before anybody looks at it.
	_follow(Vector3.ZERO, 1000)


## How thick the wheat stands, a pixel a metre.
static func density(layout: LevelGenerator.Layout) -> Image:
	var n := layout.samples()
	var told: PackedByteArray = layout.notes.bf_wheat
	var m := roundi(sqrt(float(told.size())))
	var wide := Image.create_from_data(m, m, false, Image.FORMAT_R8, told)
	wide.resize(m * Plan.GRAIN, m * Plan.GRAIN, Image.INTERPOLATE_BILINEAR)
	# A pixel told for the metre k * GRAIN lies in the middle of GRAIN pixels now.
	var out := Image.create_empty(n, n, false, Image.FORMAT_R8)
	out.blit_rect(wide, Rect2i(Vector2i.ONE * (Plan.GRAIN / 2), Vector2i(n, n)), Vector2i.ZERO)
	var half := layout.outer_half()
	for b: Array in layout.boxes:
		if b[1] - b[4] * 0.5 > layout.terrain_at(b[0], b[2]) + OVER:
			continue
		var lo := Vector2i((Vector2(b[0] - b[3] * 0.5, b[2] - b[5] * 0.5) + Vector2.ONE * (half - 0.2)).round())
		var hi := Vector2i((Vector2(b[0] + b[3] * 0.5, b[2] + b[5] * 0.5) + Vector2.ONE * (half + 0.2)).round())
		out.fill_rect(Rect2i(lo, hi - lo + Vector2i.ONE), Color.BLACK)
	for way: Array in layout.notes.get("bf_ways", []):
		for k in way.size() - 1:
			var a: Vector2 = way[k]
			var b: Vector2 = way[k + 1]
			for i in int(a.distance_to(b)) + 1:
				var p := a.move_toward(b, i) + Vector2.ONE * (half - WAY_HALF)
				out.fill_rect(Rect2i(Vector2i(p.round()), Vector2i.ONE * int(WAY_HALF * 2.0)), Color.BLACK)
	return out


## The meshes and materials for the graphics settings there are now.
func _dress() -> void:
	for key: Array in _tiles:
		if _tiles[key]:
			(_tiles[key] as Node).queue_free()
	_tiles.clear()
	_share = float(Settings.values.grass_density)
	_reach = float(Settings.values.detail_distance)
	_meshes.clear()
	_materials.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4207
	for layer: Dictionary in LAYERS:
		var made: Array[Mesh] = []
		for k in VARIANTS:
			made.append(_patch(rng, layer))
		_meshes.append(made)
		_materials.append(_material(layer))


func _material(layer: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WheatShader
	m.set_shader_parameter("density_tex", _texture)
	m.set_shader_parameter("map_origin", _half + 0.5)
	m.set_shader_parameter("map_size", float(_layout.samples()))
	m.set_shader_parameter("press_tex", GroundMarks.texture())
	m.set_shader_parameter("press_span", GroundMarks.SPAN)
	m.set_shader_parameter("press_life", GroundMarks.LIFE)
	m.set_shader_parameter("burn_tex", GroundMarks.burnt_texture())
	m.set_shader_parameter("burn_span", GroundMarks.BURN_SPAN)
	m.set_shader_parameter("burn_life", GroundMarks.BURN_LIFE)
	m.set_shader_parameter("fade_start", float(layer.from) * _reach)
	m.set_shader_parameter("fade_end", float(layer.to) * _reach)
	m.set_shader_parameter("born", float(layer.born) * _reach)
	m.set_shader_parameter("slender", float(LAYERS[-1].ear) / float(layer.ear))
	GroundColors.apply(m)
	PlantBend.watch(m)
	return m


func _process(_delta: float) -> void:
	if _share != float(Settings.values.grass_density) or _reach != float(Settings.values.detail_distance):
		_dress()
	for m in _materials:
		m.set_shader_parameter("press_now", GroundMarks.now())
	var camera := get_viewport().get_camera_3d()
	if camera:
		_follow(camera.global_position, TILES_PER_FRAME)


## Lays the tiles that come into sight of `p`, `most` at a time, and drops those far behind.
func _follow(p: Vector3, most: int) -> void:
	if _share <= 0.0:
		return
	var left := most
	# The near layer first: it is what one stands in.
	for l in range(LAYERS.size() - 1, -1, -1):
		var tile: float = LAYERS[l].tile
		var far := float(LAYERS[l].to) * _reach + AHEAD
		var first := Vector2i(floori((p.x - far) / tile), floori((p.z - far) / tile))
		var last := Vector2i(floori((p.x + far) / tile), floori((p.z + far) / tile))
		for j in range(first.y, last.y + 1):
			for i in range(first.x, last.x + 1):
				if left <= 0:
					return
				var key := [l, Vector2i(i, j)]
				if _tiles.has(key) or _off(key, p) > far:
					continue
				_tiles[key] = _lay(l, Vector2i(i, j))
				left -= int(_tiles[key] != null)
	for key: Array in _tiles.keys():
		if _off(key, p) > float(LAYERS[key[0]].to) * _reach + AHEAD + float(LAYERS[key[0]].tile):
			if _tiles[key]:
				(_tiles[key] as Node).queue_free()
			_tiles.erase(key)


## How far `p` is from a tile, over the ground.
func _off(key: Array, p: Vector3) -> float:
	var tile: float = LAYERS[key[0]].tile
	var lo := Vector2(key[1]) * tile
	return Vector2(maxf(maxf(lo.x - p.x, p.x - lo.x - tile), 0.0), maxf(maxf(lo.y - p.z, p.z - lo.y - tile), 0.0)).length()


func _grows(x: float, z: float) -> bool:
	var n := _thick.get_width()
	for dz: float in [-1.0, 0.0, 1.0]:
		for dx: float in [-1.0, 0.0, 1.0]:
			var at := Vector2i(roundi(x + dx + _half), roundi(z + dz + _half))
			if at.x >= 0 and at.y >= 0 and at.x < n and at.y < n and _thick.get_pixelv(at).r > 0.05:
				return true
	return false


func _lay(l: int, tile: Vector2i) -> MultiMeshInstance3D:
	var side: float = LAYERS[l].tile
	var cells := roundi(side / PATCH)
	var middle := (Vector2(tile) + Vector2.ONE * 0.5) * side
	var base := _layout.terrain_at(middle.x, middle.y)
	var laid: Array[Transform3D] = []
	var q := PATCH * 0.5
	for j in cells:
		for i in cells:
			var x := tile.x * side + (i + 0.5) * PATCH
			var z := tile.y * side + (j + 0.5) * PATCH
			if not _grows(x, z):
				continue
			var w := _layout.terrain_at(x - q, z)
			var e := _layout.terrain_at(x + q, z)
			var n := _layout.terrain_at(x, z - q)
			var s := _layout.terrain_at(x, z + q)
			var y := (w + e + n + s) * 0.125 + _layout.terrain_at(x, z) * 0.5 - 0.02
			var turn := Basis(Vector3.UP, PI * 0.5 * int(LevelNoise.hash2(floori(x / PATCH), floori(z / PATCH), 5) * 4.0))
			var slope := Basis(Vector3(1.0, (e - w) / PATCH, 0.0), Vector3.UP, Vector3(0.0, (s - n) / PATCH, 1.0))
			laid.append(Transform3D(slope * turn, Vector3(x - middle.x, y - base, z - middle.y)))
	if laid.is_empty():
		return null
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _meshes[l][posmod(tile.x * 7 + tile.y * 3, VARIANTS)]
	multi.instance_count = laid.size()
	for k in laid.size():
		multi.set_instance_transform(k, laid[k])
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = multi
	drawn.material_override = _materials[l]
	drawn.position = Vector3(middle.x, base, middle.y)
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drawn)
	return drawn


## A square of stalks. What the shader needs of one is in its vertices: UV its root, UV2 its rank and the height along
## it (0 to 1), COLOR its tone, its phase, whether this is the ear and how far off its middle line the vertex lies (1:
## WIDEST), NORMAL to which side.
func _patch(rng: RandomNumberGenerator, layer: Dictionary) -> ArrayMesh:
	# Fewer are drawn wider, so the field does not look bald.
	var widen := clampf(1.0 / sqrt(maxf(_share, 0.01)), 1.0, 1.8)
	var side := maxi(1, roundi(sqrt(float(layer.stalks) * minf(_share, 1.5)) * PATCH))
	var cell := PATCH / side
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in side:
		for i in side:
			var root := Vector3((i + rng.randf()) * cell - PATCH * 0.5, 0.0, (j + rng.randf()) * cell - PATCH * 0.5)
			var high := rng.randf_range(0.6, 0.92)
			var yaw := rng.randf() * TAU
			var lean := Vector3(cos(yaw), 0.0, sin(yaw)) * rng.randf_range(0.04, 0.2)
			var twist := rng.randf() * TAU
			var across := Vector3(cos(twist), 0.0, sin(twist)) * 0.5
			var thin := across * float(layer.width) * widen
			var fat := across * float(layer.ear) * widen * rng.randf_range(0.8, 1.2)
			var rank := rng.randf()
			var tone := rng.randf()
			var phase := rng.randf()
			st.set_uv(Vector2(root.x, root.z))
			var put := func(middle: Vector3, off: Vector3, t: float, ear: float) -> void:
				st.set_color(Color(tone, phase, ear, off.length() / WIDEST))
				st.set_normal(off.normalized() if off != Vector3.ZERO else Vector3.UP)
				st.set_uv2(Vector2(rank, t))
				st.add_vertex(middle + off)
			var none := Vector3.ZERO
			var neck := root + lean * 0.55 + Vector3(0.0, high * 0.74, 0.0)
			var belly := neck + lean * 0.35 + Vector3(0.0, high * 0.09, 0.0)
			var tip := neck + lean * rng.randf_range(1.0, 1.7) + Vector3(0.0, high * rng.randf_range(0.19, 0.27), 0.0)
			if layer.make == "spear":
				# So far off a stalk is one stroke, heavy at the top.
				for corner: Array in [[root, none, 0.0, 0.0], [belly, -fat, 0.84, 1.0], [belly, fat, 0.84, 1.0],
						[belly, -fat, 0.84, 1.0], [tip, none, 1.0, 1.0], [belly, fat, 0.84, 1.0]]:
					put.callv(corner)
				continue
			# The stem, a blade narrowing to the neck; the ear, a long lozenge that nods the way the stalk leans.
			for corner: Array in [[root, -thin, 0.0, 0.0], [root, thin, 0.0, 0.0], [neck, none, 0.74, 0.0],
					[neck, none, 0.74, 1.0], [belly, -fat, 0.84, 1.0], [belly, fat, 0.84, 1.0],
					[belly, -fat, 0.84, 1.0], [tip, none, 1.0, 1.0], [belly, fat, 0.84, 1.0]]:
				put.callv(corner)
			if layer.make != "whole":
				continue
			# The bristles of the ear, two fans of it.
			for way: float in [-1.0, 1.0]:
				var end := tip + lean * 0.5 + across * way * rng.randf_range(0.05, 0.11) + Vector3(0.0, high * rng.randf_range(0.05, 0.14), 0.0)
				put.call(belly, none, 0.84, 0.7)
				put.call(tip, none, 1.0, 1.0)
				put.call(end, none, 1.0, 1.0)
			if rng.randf() < 0.5:
				var from := root.lerp(neck, rng.randf_range(0.3, 0.6))
				var way := rng.randf() * TAU
				var out := Vector3(cos(way), 0.0, sin(way)) * rng.randf_range(0.1, 0.2)
				var t := from.y / high
				put.call(from - Vector3(0.0, 0.016, 0.0), none, t, 0.0)
				put.call(from + Vector3(0.0, 0.016, 0.0), none, t, 0.0)
				put.call(from + out + Vector3(0.0, rng.randf_range(-0.08, 0.05), 0.0), none, t, 0.3)
	return st.commit()
