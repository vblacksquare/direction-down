extends RefCounted
## What is seen of the Hollow (planet_hollow.gd) beyond the game's own drawing: the rock of floor, walls and vault
## (hollow_cave.gdshader), the slow beat of the root's light, which quickens and reddens as the run grows harder, and
## the few real lights: the ancients' lamps and the tallest of the pale mushrooms. Client only.

const CAVE := "res://mods/core/hollow_cave.gdshader"
const TEXTURES := "level/hollow/cave/"
## Beats a second of the root's light, at its calmest and at its worst.
const PACE := Vector2(0.11, 0.42)
## The run's difficulty at which the root is at its worst.
const WORST := 7.0
## Materials of the pieces (tools/blender/hollow_blocks.py) that beat with the root.
const BEATING: Array[String] = ["vein", "gill"]
## What a mood does to the stone: [its colour, how bright the veins, how wet].
const MOODS := {
	"": [Color(0.28, 0.275, 0.285), 1.1, 0.0],
	"hollow_breath": [Color(0.33, 0.27, 0.23), 1.0, 0.0],
	"hollow_damp": [Color(0.22, 0.25, 0.29), 0.3, 1.0],
}
const WELL_GOLD := Color(1.0, 0.72, 0.26)
## The faint light in the middle of each hall.
const HALL_LIGHT := Color(0.45, 0.6, 0.85)
const HALL_ENERGY := 1.3
## Pieces that shed light on what is round them: [height, colour, reach, strength].
const LIT := {
	"hw_lamp": [2.4, Color(1.0, 0.6, 0.26), 17.0, 2.4],
	"hw_caps_tall": [4.2, Color(0.36, 0.68, 0.8), 14.0, 1.1],
	"hw_caps_a": [1.6, Color(0.36, 0.68, 0.8), 8.0, 0.7],
}


## The bare stone of the cave, for what stands in it: the pieces' and the stalactites' own stone is one with the walls.
static var _bare: ShaderMaterial
## The same stone washed pale: the teeth that can be brought down stand out from the vault they hang from.
static var _pale: ShaderMaterial
const PALE := Color(0.56, 0.55, 0.56)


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
		_pale = stone(mod_dir)
		_pale.set_shader_parameter("veined", 0.0)
		_pale.set_shader_parameter("rock", PALE)
		_pale.set_shader_parameter("rock_warm", PALE)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var material := mi.get_active_material(i)
			if material and material.resource_name.begins_with("cave"):
				mi.set_surface_override_material(i, _pale if pale else _bare)


static func register(api: ModApi, planet: String) -> void:
	var look := _Look.new()
	look.planet = planet
	look.dir = api.mod.dir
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
		ctx.materials.terrain = stone
		_light(level)
		Look.clad(level, dir)
		Look._bare.set_shader_parameter("rock", wear[0])
		Look._bare.set_shader_parameter("wet", wear[2])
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

	func _light(level: Level) -> void:
		# The root overhead, gathered into one faint cold light a hall: it gives the space its shape.
		for hall: Array in level.layout.notes.get("halls", []):
			var glow := OmniLight3D.new()
			glow.position = Vector3(hall[0].x, float(hall[2]) + float(hall[3]) * 0.55, hall[0].y)
			glow.light_color = Look.HALL_LIGHT
			glow.omni_range = float(hall[1]) * 1.6
			glow.light_energy = Look.HALL_ENERGY
			glow.omni_attenuation = 0.9
			glow.shadow_enabled = false
			level.add_child(glow)
		if level.layout.notes.has("well"):
			_light_well(level)
		for pl: Dictionary in level.layout.placements:
			var lit: Variant = Look.LIT.get(pl.id)
			if lit == null:
				continue
			var lamp := OmniLight3D.new()
			lamp.position = pl.center + Vector3(0.0, float(pl.lift) + float(lit[0]), 0.0)
			lamp.light_color = lit[1]
			lamp.omni_range = lit[2]
			lamp.light_energy = lit[3]
			lamp.omni_attenuation = 1.3
			lamp.shadow_enabled = false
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
		if _rock:
			_rock.set_shader_parameter("beat", _beat)
			_rock.set_shader_parameter("threat", threat)
		var swell := 0.4 + 0.6 * pow(0.5 + 0.5 * cos(TAU * _beat), 3.0)
		for material: BaseMaterial3D in _lit:
			material.emission_energy_multiplier = float(_lit[material]) * (0.55 + 0.75 * swell)
