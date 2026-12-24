extends Node
## Graphics settings: the presets and "custom", saving, the migration from a version 1 file, the renderer
## choice, the level and the enemies re-dressed without a restart, the automatic thinning of effects with its
## hysteresis, and the settings page at several sizes. Also prints what each preset costs where that can be
## counted without a window. Works on its own files in user://, deleted at the end.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/graphics.gd

const SIZES: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1536, 648), Vector2i(1152, 864), Vector2i(1920, 1080)]

var _path := "user://test_graphics_%d.cfg" % OS.get_process_id()
var _override := "user://test_override_%d.cfg" % OS.get_process_id()
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	UiTheme.install()
	Mods.load_all("client")
	Graphics.override_path = _override
	_run.call_deferred()


func _run() -> void:
	_remove_files()
	_check_presets()
	_check_file()
	_check_renderer()
	_check_effect_load()
	await _check_page()
	_check_level()
	_remove_files()
	Graphics.override_path = Graphics.DEFAULT_OVERRIDE
	Graphics.force_renderer = false
	print("[test] graphics: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_presets() -> void:
	Settings.load_file(_path)
	_check("the defaults are the high preset", Graphics.preset_of(Settings.values), "high")
	_check("... which is today's look", [Settings.values.grass_density, Settings.values.detail_distance,
		Settings.values.shadows, Settings.values.ssao, Settings.values.render_scale, Settings.values.bloom],
		[1.0, 1.0, 2, true, 1.0, true])
	for id: String in ["low", "medium", "high"]:
		Settings.set_preset(id)
		_check("choosing %s shows %s" % [id, id], Graphics.preset_of(Settings.values), id)
	var revision := Settings.graphics_revision
	Settings.set_value("bloom", false)
	_check("one setting changed alone: custom", Graphics.preset_of(Settings.values), "custom")
	_check("... and whoever draws is told", Settings.graphics_revision > revision, true)
	Settings.set_value("bloom", true)
	_check("changed back: the preset again", Graphics.preset_of(Settings.values), "high")
	revision = Settings.graphics_revision
	Settings.set_value("master_volume", 0.5)
	_check("sound does not redraw the level", Settings.graphics_revision, revision)
	Settings.set_value("render_scale", 0.6)
	_check("the render scale applies at once", is_equal_approx(get_tree().root.scaling_3d_scale, 0.6), true)
	Settings.set_value("render_scale", 1.0)
	_check("the high preset smooths edges", get_tree().root.msaa_3d, Viewport.MSAA_4X)
	Settings.set_value("antialiasing", 0)
	_check("... and the setting switches it off at once", get_tree().root.msaa_3d, Viewport.MSAA_DISABLED)
	Settings.set_value("antialiasing", 2)
	_check("particles scale with their setting", Graphics.particles(12), 12)
	Settings.set_value("particle_amount", 0.25)
	_check("... down", [Graphics.particles(12), Graphics.particles(1)], [3, 1])
	Settings.set_preset("high")


func _check_file() -> void:
	Settings.load_file(_path)
	Settings.set_preset("low")
	Settings.set_value("grass_density", 0.5)
	Settings.set_value("auto_effects", false)
	Settings.save()
	Settings.values = Settings.defaults()
	Settings.load_file(_path)
	_check("graphics settings come back", [Settings.values.grass_density, Settings.values.render_scale,
		Settings.values.shadows, Settings.values.auto_effects], [0.5, 0.7, 0, false])
	_check("... as custom", Graphics.preset_of(Settings.values), "custom")

	# A version 1 file: the three level switches were on the screen page.
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", 1)
	cfg.set_value("screen", "ssao", false)
	cfg.set_value("screen", "volumetric_fog", true)
	cfg.set_value("screen", "far_scenery", false)
	cfg.set_value("screen", "fov", 95.0)
	cfg.set_value("effects", "effects_intensity", 0.4)
	cfg.set_value("keys", "jump", "key:J")
	cfg.save(_path)
	Settings.load_file(_path)
	_check("version 1: the old switches are kept", [Settings.values.ssao, Settings.values.volumetric_fog,
		Settings.values.far_scenery], [false, true, false])
	_check("... and the rest", [Settings.values.fov, Settings.values.effects_intensity, Settings.bindings.get("jump")],
		[95.0, 0.4, "key:J"])
	var high := Graphics.preset_values("high")
	for name: String in ["grass_density", "scatter_density", "detail_distance", "shadows", "bloom", "render_scale",
			"antialiasing", "outlines", "particle_amount"]:
		_check("... new setting %s keeps today's look" % name, Settings.values[name], high[name])
	Settings.save()
	cfg = ConfigFile.new()
	cfg.load(_path)
	_check("saved as today's version", [cfg.get_value("meta", "version"), cfg.get_value("graphics", "ssao"),
		cfg.has_section_key("screen", "ssao")], [Settings.VERSION, false, false])
	Settings.load_file(_path)
	_check("... and read back the same", [Settings.values.ssao, Settings.values.far_scenery], [false, false])

	# A version 1 file with everything at its default: nothing changes.
	cfg = ConfigFile.new()
	cfg.set_value("meta", "version", 1)
	cfg.set_value("screen", "ssao", true)
	cfg.set_value("screen", "volumetric_fog", true)
	cfg.set_value("screen", "far_scenery", true)
	cfg.save(_path)
	Settings.load_file(_path)
	_check("an untouched version 1 file is the high preset", Graphics.preset_of(Settings.values), "high")


func _check_renderer() -> void:
	_check("the project reads the override file", ProjectSettings.get_setting("application/config/project_settings_override"),
		Graphics.DEFAULT_OVERRIDE)
	Settings.load_file(_path)
	Settings.set_value("renderer", 1)
	var cfg := ConfigFile.new()
	_check("choosing Mobile writes the override", cfg.load(_override), OK)
	_check("... with the rendering method", cfg.get_value("rendering", Graphics.RENDERER_SETTING, ""), "mobile")
	_check("the renderer is no part of a preset", Graphics.preset_of(Settings.values), "high")
	cfg.set_value("audio", "other", 1)
	cfg.save(_override)
	Settings.set_value("renderer", 0)
	cfg = ConfigFile.new()
	cfg.load(_override)
	_check("back to Forward+: the line goes, others stay", [cfg.has_section("rendering"), cfg.get_value("audio", "other", 0)],
		[false, 1])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_override))
	Settings.set_value("renderer", 1)
	Settings.set_value("renderer", 0)
	_check("an override with nothing left is removed", FileAccess.file_exists(_override), false)
	Settings.apply()
	_check("... and Forward+ makes none", FileAccess.file_exists(_override), false)


func _check_effect_load() -> void:
	Settings.values = Settings.defaults()
	var budget := 1.0 / 60.0
	EffectLoad.reset()
	_run_load(5.0, 10, budget, budget)
	_check("a calm fight: nothing is reduced", EffectLoad.level, 1.0)
	_check("... at full brightness", EffectLoad.shine(), 1.0)

	_run_load(0.5, 200, budget, budget)
	var half := EffectLoad.level
	_check("many effects: it sinks", half < 1.0, true)
	_check("... smoothly", half > EffectLoad.FLOOR + 0.2, true)
	_run_load(10.0, 200, budget, budget)
	_check("... down to the floor", EffectLoad.level, EffectLoad.FLOOR)
	_check("... and dims", EffectLoad.shine(), 0.5)

	# Between the thresholds (by the demand: live effects over the level) it holds.
	_run_load(10.0, int(EffectLoad.FLOOR * 47.0), budget, budget)
	_check("between the thresholds it holds (hysteresis)", EffectLoad.level, EffectLoad.FLOOR)
	_run_load(EffectLoad.HOLD * 0.8, 0, budget, budget)
	_check("calm, but not for long enough: still held", EffectLoad.level, EffectLoad.FLOOR)
	_run_load(1.0, 0, budget, budget)
	_check("then it rises", EffectLoad.level > EffectLoad.FLOOR and EffectLoad.level < 0.5, true)
	_run_load(10.0, 0, budget, budget)
	_check("... back to all", EffectLoad.level, 1.0)

	EffectLoad.reset()
	_run_load(3.0, 0, budget * 1.6, budget)
	_check("slow frames: it sinks too", EffectLoad.level < 0.5, true)
	var low := EffectLoad.level
	_run_load(10.0, 0, budget * 1.12, budget)
	_check("frames a little over the budget: it holds", absf(EffectLoad.level - low) < 0.15, true)
	EffectLoad.reset()
	_run_load(3.0, 0, budget * 1.6, budget * 2.0)
	_check("a frame limit of 30 is not a slow machine", EffectLoad.level, 1.0)
	EffectLoad.reset()
	EffectLoad.update(2.0, 0, budget)
	_check("one hitch changes nothing much", EffectLoad.level, 1.0)

	Settings.values.max_fps = 30
	_check("the budget follows the frame limit", is_equal_approx(EffectLoad.frame_budget(), 1.0 / 30.0), true)
	Settings.values.max_fps = 0

	EffectLoad.reset()
	EffectLoad.level = EffectLoad.FLOOR
	EffectLoad.focus = Vector3(10.0, 1.0, 10.0)
	var near := [Vector3(11.0, 1.0, 10.0)]
	var far := [Vector3(40.0, 1.0, 10.0)]
	var shown := [0, 0, 0]
	seed(5)
	for i in 1000:
		shown[0] += int(EffectLoad.roll(near))
		shown[1] += int(EffectLoad.roll(far))
		shown[2] += int(EffectLoad.roll(far, 0.5))
	_check("hits on the local player are never thinned", shown[0], 1000)
	_check("... nor dimmed", EffectLoad.shine(near), 1.0)
	_check("... far ones are", shown[1] > 180 and shown[1] < 320, true)
	_check("... and the intensity slider still counts", shown[2] > 80 and shown[2] < 180, true)
	_check("one target of many near the player protects a chain", EffectLoad.protected(far + near), true)
	var zero := 0
	for i in 200:
		zero += int(EffectLoad.roll(near, 0.0))
	_check("the slider at nothing shows nothing, as before", zero, 0)

	Settings.values.auto_effects = false
	EffectLoad.update(1.0, 500, budget)
	_check("switched off: all, at once", EffectLoad.level, 1.0)
	Settings.values.auto_effects = true
	EffectLoad.reset()


## `seconds` of frames of `frame` seconds with `alive` effects.
func _run_load(seconds: float, alive: int, frame: float, budget: float) -> void:
	for i in roundi(seconds / frame):
		EffectLoad.update(frame, alive, budget)


func _check_page() -> void:
	Settings.load_file(_path)
	Settings.values = Settings.defaults()
	var page := SettingsMenu.new()
	add_child(page)
	var lists := page.find_children("*", "OptionButton", true, false)
	_check("a list for the preset, the language and every setting with choices", lists.size(), Settings.CHOICES.size() + 2)
	var preset: OptionButton = page._preset
	_check("the page shows the preset", preset.selected, Graphics.PRESET_ORDER.find("high"))
	_check("... custom can't be picked", preset.is_item_disabled(Graphics.PRESET_ORDER.size()), true)
	preset.item_selected.emit(0)
	await _frames(3)
	_check("picking low sets it", [Graphics.preset_of(Settings.values), page._preset.selected], ["low", 0])
	var switches := page.find_children("*", "CheckButton", true, false)
	_check("... and the rows show it", switches.any(func(c: CheckButton) -> bool: return not c.button_pressed), true)
	page._change("grass_density", 0.55)
	_check("changing one shows custom", page._preset.selected, Graphics.PRESET_ORDER.size())
	_check("the renderer is marked as needing a restart", page.find_children("*", "Label", true, false).any(
		func(l: Label) -> bool: return l.text.begins_with(tr("SETTING_RENDERER") + " (")), true)
	var running := maxi(0, Graphics.RENDERERS.find(RenderingServer.get_current_rendering_method()))
	page._change("renderer", 1 - running)
	_check("a pending restart is said", page._restart_note.visible, true)
	page._change("renderer", running)
	_check("... and no longer once undone", page._restart_note.visible, false)
	page._change("renderer", 0)

	for size in SIZES:
		get_window().size = size
		get_window().content_scale_size = Vector2i.ZERO
		await _frames(3)
		var screen := page.get_viewport_rect()
		var scroll := page.body.get_parent() as ScrollContainer
		var area := scroll.get_global_rect()
		_check("%s: the list and the buttons are on screen" % size,
			screen.grow(0.5).encloses(area) and screen.grow(0.5).encloses(page.buttons.get_global_rect()), true)
		_check("%s: the list has room" % size, area.size.y >= 300.0, true)
		var wide: PackedStringArray = []
		for c: Control in page.body.find_children("*", "Control", true, false):
			var r := c.get_global_rect()
			if c.is_visible_in_tree() and (r.position.x < area.position.x - 0.5 or r.end.x > area.end.x + 0.5):
				wide.append("%s %s" % [c.get_class(), r])
		_check("%s: nothing sticks out sideways" % size, ", ".join(wide), "")

	page._reset()
	_check("Defaults brings back the high preset", Graphics.preset_of(Settings.values), "high")
	page.queue_free()
	await _frames(2)


## The level is re-dressed while it is there, and what each preset draws is counted.
func _check_level() -> void:
	Settings.load_file(_path)
	Settings.values = Settings.defaults()
	Graphics.force_renderer = true
	var level := Level.new()
	add_child(level)
	level.build(7, true)
	var enemies := EnemyView.new()
	add_child(enemies)
	enemies.setup(true, level)
	level.fill_scatter(Vector3.ZERO)
	var high := _count(level, enemies)
	var rows: Array = []
	for id: String in ["high", "medium", "low"]:
		Settings.set_preset(id)
		level.update_local(Vector3.ZERO, 0.016)
		enemies.apply_graphics()
		level.fill_scatter(Vector3.ZERO)
		rows.append([id, _count(level, enemies)])
		var full := Graphics.full_renderer()
		_check("%s: ambient occlusion" % id, level._env.ssao_enabled, full and Settings.values.ssao)
		_check("%s: volumetric fog" % id, level._env.volumetric_fog_enabled, full and Settings.values.volumetric_fog)
		_check("%s: bloom" % id, level._env.glow_enabled, Settings.values.bloom)
		_check("%s: shadows" % id, level._sun.shadow_enabled, int(Settings.values.shadows) > 0)
		_check("%s: the vista" % id, level._vista != null and level._vista.visible, Settings.values.far_scenery)
		_check("%s: the planet" % id, float(level._sky_mat.get_shader_parameter("planet_radius")) > 0.0,
			Settings.values.far_scenery)
		_check("%s: the outlines" % id, enemies._layers.all(func(l: MultiMeshInstance3D) -> bool:
			return (l.material_overlay != null) == Settings.values.outlines), true)
	_check("lower presets draw less grass", rows[2][1].grass < rows[1][1].grass and rows[1][1].grass < rows[0][1].grass, true)
	_check("... and fewer other things", rows[2][1].other < rows[1][1].other and rows[1][1].other < rows[0][1].other, true)
	_check("... and fewer triangles", rows[2][1].triangles < rows[0][1].triangles * 0.25, true)
	Settings.set_preset("high")
	level.update_local(Vector3.ZERO, 0.016)
	enemies.apply_graphics()
	level.fill_scatter(Vector3.ZERO)
	_check("back to high: exactly what there was", _count(level, enemies), high)
	Settings.set_value("grass_density", 0.0)
	Settings.set_value("scatter_density", 0.0)
	level.update_local(Vector3.ZERO, 0.016)
	level.fill_scatter(Vector3.ZERO)
	_check("no grass and nothing else at zero", [_count(level, enemies).grass, _count(level, enemies).other], [0, 0])

	# The renderer without ambient occlusion and volumetric fog is not asked for them: nothing to check here but
	# that a level built with low settings can be raised to high.
	Settings.set_preset("low")
	var second := Level.new()
	add_child(second)
	second.build(7, true)
	_check("a level built on low has no fog volumes and no vista", [second._mist.size(), second._vista], [0, null])
	Settings.set_preset("high")
	second.update_local(Vector3.ZERO, 0.016)
	_check("... and gets them when raised", [second._mist.size() > 0, second._vista != null], [Graphics.full_renderer(), true])
	second.free()

	var stage := MenuStage.new()
	add_child(stage)
	Settings.set_preset("low")
	stage._process(0.016)
	_check("the menu stage follows too", [stage._env.glow_enabled, stage._sun.shadow_enabled], [false, false])
	stage.free()

	print("preset | grass instances | other scatter | scatter + vista triangles shown | chunks | fog volumes | pixels")
	for row: Array in rows:
		var p := Graphics.preset_values(row[0])
		var c: Dictionary = row[1]
		print("%s | %d | %d | %d | %d | %d | %d%%" % [row[0], c.grass, c.other, c.triangles, c.chunks, c.volumes,
			roundi(float(p.render_scale) * float(p.render_scale) * 100.0)])
	print("vista: %d meshes, %d triangles; max sparks of one blow: %s" % [_vista_meshes(level), _triangles_under(level._vista),
		", ".join(Graphics.PRESET_ORDER.map(func(id: String) -> String:
			return "%s %d" % [id, maxi(1, roundi(12 * float(Graphics.preset_values(id).particle_amount)))]))])
	Settings.values = Settings.defaults()
	enemies.free()
	level.free()


## What is drawn round the spawn: instances shown, their triangles, and what else the settings switch.
func _count(level: Level, _enemies: EnemyView) -> Dictionary:
	var out := {"grass": 0, "other": 0, "triangles": 0, "chunks": level._scatter.chunk_count(), "volumes": 0}
	for node: Node in level._scatter.get_children():
		var mmi := node as MultiMeshInstance3D
		if mmi.is_queued_for_deletion() or not mmi.visible:
			continue
		var mm := mmi.multimesh
		var material := mmi.material_override as ShaderMaterial
		var grass := material != null and material.shader.resource_path.ends_with("grass.gdshader")
		out["grass" if grass else "other"] += mm.instance_count
		out.triangles += mm.instance_count * _triangles(mm.mesh)
	if level._vista and level._vista.visible:
		out.triangles += _triangles_under(level._vista)
	for volume in level._mist:
		out.volumes += int((volume as FogVolume).visible)
	return out


func _triangles(mesh: Mesh) -> int:
	var total := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices != null and not (indices as PackedInt32Array).is_empty():
			total += (indices as PackedInt32Array).size() / 3
		else:
			total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


func _vista_meshes(level: Level) -> int:
	return level._vista.find_children("*", "MeshInstance3D", true, false).size() if level._vista else 0


func _triangles_under(node: Node) -> int:
	var total := 0
	if node:
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			total += _triangles(mi.mesh)
	return total


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _remove_files() -> void:
	for p: String in [_path, _override]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = typeof(got) == typeof(want) and got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
