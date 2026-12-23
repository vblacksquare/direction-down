class_name LevelDress
## Client: the hook "level.dressed", which hands mods what a built level is dressed in, and puts what they replaced in
## its place. The game goes on feeding the weather's values to the uniforms of the same names.


static func apply(level: Level) -> void:
	if not Hooks.has_handlers("level.dressed"):
		return
	var view: TerrainView = level._view
	var was := {"sky": level._sky_mat, "terrain": view.terrain_material(), "water": view.water_material(),
		"border_fog": level._border_mat}
	var ctx := Hooks.emit("level.dressed", {"level": level, "environment": level._env, "sun": level._sun,
		"materials": was.duplicate()})
	var now: Dictionary = ctx.materials
	_sky(level, was.sky, now.get("sky", was.sky))
	var terrain: Variant = now.get("terrain", was.terrain)
	if terrain != was.terrain and terrain is Material:
		view._terrain_material = terrain
		view._give_shore(terrain)
		_swap(view, was.terrain, terrain)
	var water: Variant = now.get("water", was.water)
	if water != was.water:
		if water is Material:
			(water as Material).render_priority = Level.WATER_PRIORITY
			view._water_material = water
			view._give_shore(water)
			view._paint_water()
		_swap(view, was.water, water as Material)
	var fog: Variant = now.get("border_fog", was.border_fog)
	if fog != was.border_fog:
		var sheet := level.get_node_or_null("BorderFog") as MeshInstance3D
		level._border_mat = fog as ShaderMaterial
		if sheet:
			sheet.visible = fog is Material
			sheet.material_override = fog as Material
			if fog is Material:
				(fog as Material).render_priority = Level.BORDER_PRIORITY


## A sky of a mod: the game still says where the sun and the planet are.
static func _sky(level: Level, was: ShaderMaterial, now: Variant) -> void:
	if now == was or not now is Material:
		return
	var shader := now as ShaderMaterial
	if shader:
		for name: String in ["sun_dir", "planet_dir"]:
			if shader.get_shader_parameter(name) == null:
				shader.set_shader_parameter(name, was.get_shader_parameter(name))
	level._env.sky.sky_material = now
	level._sky_mat = shader


## Every mesh of the ground or the water takes the new material; with none it is not drawn.
static func _swap(view: Node, was: Material, now: Material) -> void:
	for mi: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override == was:
			mi.material_override = now
			mi.visible = now != null
