extends RefCounted
## Client: how the Threshold looks: its floor, the edge where a deck ends, what hangs under it and stands far off, and
## the weathering of its stone. The black hole, the sky and the air are threshold_hole.gd's and threshold_air.gd's.

const Site := preload("threshold_site.gd")
const Rim := preload("threshold_land_rim.gd")
const Decor := preload("threshold_land_decor.gd")

## The models' materials that are drawn with the stone's shader, and whether each is metal.
const WEATHERED := {"th_stone": 0.0, "th_pale": 0.0, "th_dark": 0.0, "th_metal": 1.0, "th_rust": 1.0, "th_line": 0.6}
## The material of the chains that run to the hole.
const FAR := "th_far"
## The line of light on the decks' edges: what the hole sends up past them.
const RIM_LIGHT := Color(1.0, 0.6, 0.32)


static func register(api: ModApi) -> void:
	var look := _Look.new()
	look.dir = api.mod.dir
	# A lambda, not the method itself: a method's callable would not keep the object alive.
	api.on("level.dressed", func(ctx: Dictionary) -> void: look.take(ctx))


class _Look:
	extends RefCounted
	var dir := ""
	## Name of a model's material -> the one it is drawn with.
	var _made := {}
	var _deck: ShaderMaterial
	var _rim: ShaderMaterial
	var _light: StandardMaterial3D

	func take(ctx: Dictionary) -> void:
		var level: Level = ctx.level
		if PlanetDef.current == null or PlanetDef.current.id != Site.ID or not level.layout.has_abyss():
			return
		if _deck == null:
			_make()
		ctx.materials.terrain = _deck
		ctx.materials.water = null
		ctx.materials.border_fog = null
		Decor.build(level)
		Rim.build(level, _rim, _light)
		_weather(level)

	func _make() -> void:
		_deck = ShaderMaterial.new()
		_deck.shader = load(dir.path_join("threshold_deck.gdshader"))
		_rim = _stone(Color(0.43, 0.45, 0.5), 0.0)
		_light = StandardMaterial3D.new()
		_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_light.albedo_color = RIM_LIGHT * 0.85

	func _far(albedo: Color) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = load(dir.path_join("threshold_tether.gdshader"))
		m.set_shader_parameter("albedo", albedo)
		return m

	func _stone(albedo: Color, metal: float) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = load(dir.path_join("threshold_stone.gdshader"))
		m.set_shader_parameter("albedo", albedo)
		m.set_shader_parameter("metal", metal)
		return m

	## Every mesh of the station's pieces takes the weathered materials, by the names the models give theirs.
	func _weather(level: Level) -> void:
		for node: Node in level.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null or mi.material_override != null:
				continue
			for i in mi.mesh.get_surface_count():
				var was := mi.get_active_material(i) as BaseMaterial3D
				if was == null or not (WEATHERED.has(was.resource_name) or was.resource_name == FAR):
					continue
				if not _made.has(was.resource_name):
					_made[was.resource_name] = _far(was.albedo_color) if was.resource_name == FAR else \
						_stone(was.albedo_color, WEATHERED[was.resource_name])
				mi.set_surface_override_material(i, _made[was.resource_name])
