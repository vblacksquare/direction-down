extends RefCounted
## What is seen of the Hollow (planet_hollow.gd) beyond the game's own drawing: the rock of floor, walls and vault
## (hollow_cave.gdshader), the black water of its lake, the slow beat of the root's light, which quickens and reddens
## as the run grows harder, and the pools of light with dark between them: the ancients' lamps, the pale mushrooms, the
## lake, and the daylight under the holes (hollow_shapes.gd). Client only.

const CAVE := "res://mods/core/hollow_cave.gdshader"
const WATER := "res://mods/core/hollow_water.gdshader"
const Shapes := preload("hollow_shapes.gd")
const PlanetLook := preload("planet_look.gd")
const TEXTURES := "level/hollow/cave/"
## The floor's picture and the ancients' courses (tools/textures/hollow.py).
const DRAWN := "level/hollow/textures/"
const STONES := {"native_stone": {"tint": Color(0.9, 0.9, 0.92), "detail": 0.75, "normal_strength": 0.45,
	"colourful": 1.0}}
## Beats a second of the root's light, at its calmest and at its worst.
const PACE := Vector2(0.07, 0.3)
## The run's difficulty at which the root is at its worst.
const WORST := 7.0
## Materials of the pieces (tools/blender/hollow_blocks.py) that beat with the root.
const BEATING: Array[String] = ["vein", "gill", "yolk"]
## The shader of the level's textured materials (RelicMaterials), which grows moss that no cave has.
const RELIC := preload("res://src/client/relic.gdshader")
## What a mood does to the stone: [its colour, how bright the veins, how wet].
const MOODS := {
	"": [Color(0.285, 0.29, 0.305), 0.75, 0.0],
	"hollow_breath": [Color(0.32, 0.3, 0.285), 0.8, 0.0],
	"hollow_damp": [Color(0.27, 0.29, 0.31), 0.35, 1.0],
}
const WELL_GOLD := Color(1.0, 0.72, 0.26)
## The faint light in the middle of each hall, of a hue of its own for each kind: [colour, strength].
const HALL_LIGHTS := {
	"mouth": [Color(0.55, 0.66, 0.85), 0.5],
	"fork": [Color(0.8, 0.62, 0.5), 0.6],
	"lake": [Color(0.3, 0.8, 0.76), 1.1],
	"quarry": [Color(0.9, 0.66, 0.42), 1.0],
	"forest": [Color(0.42, 0.6, 0.95), 1.0],
	"nest": [Color(0.66, 0.72, 0.36), 1.2],
	"deep": [Color(0.55, 0.62, 0.8), 0.6],
	"nook": [Color(0.45, 0.6, 0.85), 0.5],
}
## How far from a great root the lesser ones still show in the stone, metres.
const TRAIL := 11.0
const TRAIL_CELL := 2.0
const LAKE_LIGHT := Color(0.34, 0.72, 0.7)
const WARM := Color(1.0, 0.64, 0.32)
const TEAL := Color(0.45, 0.74, 0.78)
## The cold bile of the brood.
const BILE := Color(0.76, 0.76, 0.4)
## Pieces that shed light on what is round them, each from something that is seen to burn or glow on it:
## [height, colour, reach, strength, where on the piece (x, z) as it is built].
const LIT := {
	"hw_lamp": [2.4, WARM, 17.0, 5.5, Vector2.ZERO],
	"hw_caps_tall": [3.4, TEAL, 15.0, 3.4, Vector2.ZERO],
	"hw_caps_a": [1.2, TEAL, 9.0, 2.0, Vector2.ZERO],
	"hw_caps_b": [0.7, TEAL, 6.0, 0.9, Vector2.ZERO],
	"hw_sc_camp": [2.3, WARM, 14.0, 3.4, Vector2(0.4, -1.8)],
	"hw_sc_cairn": [1.9, WARM, 8.0, 1.5, Vector2.ZERO],
	"hw_sc_stair": [1.6, WARM, 12.0, 2.6, Vector2(0.0, 3.2)],
	"hw_sc_shrine": [1.4, WARM, 9.0, 1.8, Vector2(0.0, 0.4)],
	"hw_sc_brood": [1.0, BILE, 8.0, 1.6, Vector2.ZERO],
	"hw_sacs_b": [2.6, BILE, 9.0, 1.4, Vector2.ZERO],
	"hw_clutch": [4.0, BILE, 15.0, 2.6, Vector2(0.0, 2.0)],
	"hw_g_skull": [4.6, BILE, 16.0, 2.4, Vector2(0.0, 3.6)],
	"hw_g_face": [6.2, WARM, 19.0, 3.4, Vector2(3.2, 1.6)],
	"hw_g_colossus": [1.7, WARM, 14.0, 3.2, Vector2(0.0, 2.9)],
	"hw_g_descent": [7.4, WARM, 18.0, 3.0, Vector2(-2.8, 0.7)],
	"hw_g_heart": [5.0, Color(0.6, 0.76, 0.92), 26.0, 3.0, Vector2(0.0, 3.4)],
	"hw_g_crown": [-10.5, TEAL, 22.0, 2.4, Vector2.ZERO],
}
## The lamps of the far things: model -> [[where on it, colour, reach, strength], ...].
const FAR_LIT := {
	"balcony": [[Vector3(0.0, 1.9, 1.3), WARM, 11.0, 2.4]],
	"gate": [[Vector3(-5.2, 1.8, 2.4), WARM, 12.0, 2.6], [Vector3(5.2, 1.8, 2.4), WARM, 12.0, 2.6]],
	"niche": [[Vector3(0.0, 1.5, 1.9), WARM, 9.0, 2.0]],
	"stair": [[Vector3(-1.7, 6.6, 1.7), WARM, 11.0, 2.2]],
}


## The bare stone of the cave, for what stands in it: the pieces' and the stalactites' own stone is one with the walls.
static var _bare: ShaderMaterial
## The same stone washed pale: the teeth that can be brought down stand out from the vault they hang from.
static var _pale: ShaderMaterial
const PALE := Color(0.56, 0.55, 0.56)
## The same grain in the root's own colour: bark.
static var _bark: ShaderMaterial
const BARK := Color(0.25, 0.185, 0.155)
## And old bone, pale: what died down here shows against the rock.
static var _bone: ShaderMaterial
const BONE := Color(0.5, 0.475, 0.42)


## How light the floor is beside the colour of its rock.
const FLOOR_TONE := 1.05


static func stone(mod_dir: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(CAVE)
	for name: Array in [["stone_tex", "stone.png"], ["stone_normal", "stone_normal.png"], ["vein_tex", "veins.png"]]:
		material.set_shader_parameter(name[0], ModFiles.texture(mod_dir.path_join(TEXTURES + name[1])))
	return material


## Lays the cave's stone over every surface under `root` that the builder of the pieces made of it.
static func clad(root: Node, mod_dir: String, pale: bool = false) -> void:
	if _bare == null:
		_bare = stone(mod_dir)
		_bare.set_shader_parameter("veined", 0.0)
		_bare.set_shader_parameter("painted", 1.0)
		_pale = stone(mod_dir)
		_pale.set_shader_parameter("veined", 0.0)
		_pale.set_shader_parameter("painted", 1.0)
		_pale.set_shader_parameter("rock", PALE)
		_pale.set_shader_parameter("rock_warm", PALE)
		_bark = stone(mod_dir)
		_bark.set_shader_parameter("veined", 0.0)
		_bark.set_shader_parameter("painted", 1.0)
		_bark.set_shader_parameter("rock", BARK)
		_bark.set_shader_parameter("rock_warm", BARK)
		_bark.set_shader_parameter("dust", BARK * 1.25)
		_bone = stone(mod_dir)
		_bone.set_shader_parameter("veined", 0.0)
		_bone.set_shader_parameter("painted", 1.0)
		_bone.set_shader_parameter("rock", BONE)
		_bone.set_shader_parameter("rock_warm", BONE)
		_bone.set_shader_parameter("dust", BONE)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var material := mi.mesh.surface_get_material(i)
			if material == null:
				continue
			# Found by the shader, not by the name: a merged piece's surface is the textured material itself.
			var drawn := mi.get_active_material(i) as ShaderMaterial
			if drawn != null and drawn.shader == RELIC:
				_dry_out(mi, i, drawn)
			elif material.resource_name.begins_with("cave"):
				mi.set_surface_override_material(i, _pale if pale else _bare)
			elif material.resource_name == "root":
				mi.set_surface_override_material(i, _bark)
			elif material.resource_name == "bone":
				mi.set_surface_override_material(i, _bone)


## No moss grows down here: the ancients' stone, their metal and old bone are drawn dry.
static func _dry_out(mi: MeshInstance3D, surface: int, drawn: ShaderMaterial) -> void:
	if drawn.has_meta("is_dry"):
		return
	# A new level makes the textured materials anew: the copy is kept with the one it was made from.
	if not drawn.has_meta("dry"):
		var dry := drawn.duplicate() as ShaderMaterial
		dry.set_shader_parameter("moss", 0.0)
		dry.set_shader_parameter("indoors", 1.0)
		if int(dry.get_shader_parameter("layer")) == LevelTextures.LAYERS.find("bone"):
			dry.set_shader_parameter("tint", Color(1.2, 1.17, 1.1))
		else:
			# Cut stone stands a step lighter than the cave's own, or in the dark it is a black block.
			dry.set_shader_parameter("tint", (dry.get_shader_parameter("tint") as Color) * 1.6)
		GroundBlend.register(dry)
		dry.set_meta("is_dry", true)
		drawn.set_meta("dry", dry)
	mi.set_surface_override_material(surface, drawn.get_meta("dry"))


## What stands in the cave goes into its floor: `floor` is the colour of the rock and the drawing of what lies on it.
static func stand(floor: Array) -> void:
	for material: ShaderMaterial in [_bare, _pale, _bark, _bone]:
		if material == null:
			continue
		material.set_shader_parameter("stands", 1.0)
		material.set_shader_parameter("floor_rock", floor[0])
		material.set_shader_parameter("floor_tex", floor[1])
		GroundBlend.register(material)
	# The rest is met by the floor in one colour: the ground's sets are not drawn down here.
	GroundBlend.look({"ground_plain": Color((floor[0] as Color) * FLOOR_TONE, 1.0)})


static func register(api: ModApi, planet: String) -> void:
	var look := _Look.new()
	look.planet = planet
	look.dir = api.mod.dir
	api.level_textures(DRAWN, planet)
	# Before the look's own handler, which makes dry copies of these materials.
	PlanetLook.register(api, planet, {}, STONES)
	# Lambdas, not the methods themselves: a method's callable would not keep the object alive.
	api.on("level.atmosphere", func(ctx: Dictionary) -> void: look.mood = str(ctx.mood))
	api.on("level.dressed", func(ctx: Dictionary) -> void: look.take(ctx))
	api.on("client.tick", func(ctx: Dictionary) -> void: look.tick(ctx))


class _Look:
	extends RefCounted
	const Look := preload("hollow_look.gd")
	var planet := ""
	var dir := ""
	## The mood of the level being built (PlanetMoodDef id).
	var mood := ""
	var _rock: ShaderMaterial
	## The light of the great roots (Shapes).
	var _roots: ShaderMaterial
	var _level: Level
	var _beat := 0.0
	## Beating material -> its own strength.
	var _lit: Dictionary = {}

	func take(ctx: Dictionary) -> void:
		var level: Level = ctx.level
		if PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		_level = level
		var stone := _stone()
		var wear: Array = Look.MOODS.get(mood, Look.MOODS[""])
		stone.set_shader_parameter("rock", wear[0])
		stone.set_shader_parameter("vein_energy", wear[1])
		stone.set_shader_parameter("wet", wear[2])
		stone.set_shader_parameter("floor_tex", ModFiles.texture(dir.path_join(Look.DRAWN + "floor_albedo.png")))
		stone.set_shader_parameter("floor_normal", ModFiles.texture(dir.path_join(Look.DRAWN + "floor_normal.png")))
		stone.set_shader_parameter("strewn", 1.0)
		ctx.materials.terrain = stone
		_trail(level, stone)
		var water := ShaderMaterial.new()
		water.shader = load(Look.WATER)
		ctx.materials.water = water
		_light(level)
		# The far things are models of the layout, which the game leaves as they were exported.
		for child: Node in level.get_children():
			if child.scene_file_path.contains("/level/hollow/vista/"):
				RelicMaterials.dress(child)
		Look.clad(level, dir)
		Look.stand([wear[0], stone.get_shader_parameter("floor_tex")])
		Look._bare.set_shader_parameter("rock", wear[0])
		Look._bare.set_shader_parameter("wet", wear[2])
		_roots = Shapes.build(level, Look._bare, dir)
		_roots.set_shader_parameter("vein_energy", wear[1] * 1.2)
		_lit.clear()
		for node: Node in level.find_children("*", "MeshInstance3D", true, false):
			var mesh := (node as MeshInstance3D).mesh
			if mesh == null:
				continue
			for i in mesh.get_surface_count():
				var material := mesh.surface_get_material(i) as BaseMaterial3D
				if material and material.resource_name in Look.BEATING and not _lit.has(material):
					if not material.has_meta("strength"):
						material.set_meta("strength", material.emission_energy_multiplier)
					_lit[material] = float(material.get_meta("strength"))

	func _stone() -> ShaderMaterial:
		if _rock == null:
			_rock = Look.stone(dir)
		return _rock

	## Where the great roots run, for the stone: it shows its lesser veins only near them.
	func _trail(level: Level, stone: ShaderMaterial) -> void:
		var half := level.layout.outer_half()
		var side := ceili(half * 2.0 / Look.TRAIL_CELL)
		var image := Image.create(side, side, false, Image.FORMAT_L8)
		var reach := ceili(Look.TRAIL / Look.TRAIL_CELL)
		for line: PackedVector2Array in level.layout.notes.get("routes", []):
			for i in line.size() - 1:
				var a := line[i]
				var b := line[i + 1]
				var from := Vector2i(((a.min(b) + Vector2(half, half)) / Look.TRAIL_CELL).floor()) - Vector2i(reach, reach)
				var to := Vector2i(((a.max(b) + Vector2(half, half)) / Look.TRAIL_CELL).ceil()) + Vector2i(reach, reach)
				for y in range(maxi(from.y, 0), mini(to.y, side)):
					for x in range(maxi(from.x, 0), mini(to.x, side)):
						var at := Vector2(x + 0.5, y + 0.5) * Look.TRAIL_CELL - Vector2(half, half)
						var far := at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b))
						var near := 1.0 - smoothstep(Look.TRAIL * 0.3, Look.TRAIL, far)
						if near > image.get_pixel(x, y).r:
							image.set_pixel(x, y, Color(near, near, near))
		stone.set_shader_parameter("trail", ImageTexture.create_from_image(image))
		stone.set_shader_parameter("trail_half", side * Look.TRAIL_CELL * 0.5)

	func _light(level: Level) -> void:
		# The root overhead, gathered into one faint cold light a hall: it gives the space its shape.
		for hall: Array in level.layout.notes.get("halls", []):
			var own: Array = Look.HALL_LIGHTS[str(hall[4])]
			var glow := OmniLight3D.new()
			glow.position = Vector3(hall[0].x, float(hall[2]) + float(hall[3]) * 0.45, hall[0].y)
			glow.light_color = own[0]
			glow.omni_range = float(hall[1]) * 1.4
			glow.light_energy = own[1]
			glow.omni_attenuation = 0.9
			glow.shadow_enabled = false
			level.add_child(glow)
		if level.layout.notes.has("well"):
			_light_well(level)
		# The lake gives back a little light of its own.
		for pl: Array in level.layout.notes.get("lake", []):
			var glow := OmniLight3D.new()
			glow.position = Vector3(pl[0].x, float(pl[2]) + 2.2, pl[0].y)
			glow.light_color = Look.LAKE_LIGHT
			glow.omni_range = float(pl[1]) + 8.0
			glow.light_energy = 3.0
			glow.omni_attenuation = 1.0
			glow.shadow_enabled = false
			level.add_child(glow)
		for pl: Dictionary in level.layout.placements:
			var lit: Variant = Look.LIT.get(pl.id)
			if lit == null:
				continue
			var off := Vector3(lit[4].x, float(pl.lift) + float(lit[0]), lit[4].y)
			_lamp(level, pl.center + off.rotated(Vector3.UP, int(pl.rot) * LevelPieceDef.QUARTER), lit[1], lit[2], lit[3])
		for model: Dictionary in level.layout.models:
			for lit: Array in Look.FAR_LIT.get(str(model.path).get_file().get_basename(), []):
				var place: Transform3D = model.transform
				_lamp(level, place * (lit[0] as Vector3), lit[1], lit[2], lit[3])

	func _lamp(level: Level, at: Vector3, color: Color, reach: float, energy: float) -> void:
		var lamp := OmniLight3D.new()
		lamp.position = at
		lamp.light_color = color
		lamp.omni_range = reach
		lamp.light_energy = energy
		lamp.omni_attenuation = 1.3
		lamp.shadow_enabled = false
		# Far off it is a glow on a wall nobody sees: not worth its cost.
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 90.0
		lamp.distance_fade_length = 20.0
		level.add_child(lamp)

	## The faint gold at the bottom of the Well: a point of it to be seen from the rim, and its wash up the walls.
	func _light_well(level: Level) -> void:
		var middle: Vector2 = level.layout.notes.well
		var at := Vector3(middle.x, float(level.layout.notes.well_bottom) + 2.6, middle.y)
		var glow := OmniLight3D.new()
		glow.position = at
		glow.light_color = Look.WELL_GOLD
		glow.omni_range = 18.0
		glow.light_energy = 5.0
		glow.omni_attenuation = 0.7
		glow.shadow_enabled = false
		level.add_child(glow)
		var spark := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.16
		ball.height = 0.32
		ball.radial_segments = 8
		ball.rings = 4
		spark.mesh = ball
		var light := StandardMaterial3D.new()
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		light.albedo_color = Look.WELL_GOLD * 2.4
		light.disable_fog = true
		spark.material_override = light
		spark.position = at
		level.add_child(spark)

	func tick(ctx: Dictionary) -> void:
		if _level == null or not is_instance_valid(_level) or PlanetDef.current == null or PlanetDef.current.id != planet:
			return
		var world: World = ctx.world
		var threat := clampf((world.difficulty - 1.0) / (Look.WORST - 1.0), 0.0, 1.0)
		_beat = fposmod(_beat + float(ctx.delta) * lerpf(Look.PACE.x, Look.PACE.y, threat), 1.0)
		for material: ShaderMaterial in [_rock, _roots]:
			if material:
				material.set_shader_parameter("beat", _beat)
				material.set_shader_parameter("threat", threat)
		var swell := 0.4 + 0.6 * pow(0.5 + 0.5 * cos(TAU * _beat), 3.0)
		for material: BaseMaterial3D in _lit:
			material.emission_energy_multiplier = float(_lit[material]) * (0.55 + 0.75 * swell)
