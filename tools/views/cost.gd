extends "res://tools/views/views.gd"
## What a frame of the client costs the graphics card, and what each part of it costs (tools/views/cost.sh). The same
## worlds and views as the pictures of views.gd, drawn by the real renderer with no window, at a size of one's own.
##
##   --mode=scan     the frame of every view: GPU and CPU ms, draw calls, triangles
##   --mode=parts    what each part costs: the frame with it and without it by turns, --reps times
##   --mode=presets  the frame with each graphics preset, by turns
##   --mode=steps    whether a step of the dynamic resolution is a hitch: the frames after each change of the scale
## --views=name,name  --planet=ID  --size=WxH  --preset=ID  --weather=clear|rain|storm  --frames=N  --reps=N
## --fight stands 300 enemies and three more heroes before the hero of every view.  --parts=name,name
##
## A frame's time on the graphics card moves with its clock and with what else the machine draws, so a part is
## always told by the difference of two measurements a fraction of a second apart, the middle one of --reps.

const FIGHT_ENEMIES := 300
## Frames left alone after a change (new pipelines, the buffers made anew, the timer's own delay).
const SETTLE := 14

var _frames := 40
var _reps := 3
## Every part that can be taken out of the frame: name -> Callable(present: bool).
var _parts: Dictionary = {}
var _saved: Dictionary = {}
var _fighting := false
## The game's classes, asked at run time only: the same tool measures an older copy of the game, which may not have
## what is asked for (cost_ab.sh).
var _graphics: Variant = Graphics


func _run() -> void:
	_frames = int(Net.arg("frames", "40"))
	_reps = int(Net.arg("reps", "3"))
	var planets: Array = PLANETS.keys()
	if Net.has_arg("planet"):
		planets = [Net.arg("planet")]
	var mode := Net.arg("mode", "scan")
	var weather := Net.arg("weather", "clear")
	WeatherClock.fixed = weather
	RenderingServer.viewport_set_measure_render_time(_port.get_viewport_rid(), true)
	_label.visible = false
	# A preset asked for by --preset is brought up by the game's own upscaler, as in a match.
	_upscale()
	print("[cost] %s, %dx%d, %s, preset %s%s, %s" % [mode, _size.x, _size.y, weather, Net.arg("preset", "high"),
		", fight" if Net.has_arg("fight") else "", RenderingServer.get_video_adapter_name()])
	for planet: String in planets:
		await _build(planet)
		var views := _list(planet)
		if Net.has_arg("views"):
			var only := Net.arg("views").split(",")
			views = views.filter(func(v: Array) -> bool: return str(v[0]) in only)
		for entry: Array in views:
			await _look(planet, entry, weather)
			match mode:
				"scan":
					_report_scan(planet, entry[0], await _measure())
				"parts":
					await _measure_parts(planet, entry)
				"presets":
					await _measure_presets(planet, entry, weather)
				"steps":
					await _measure_steps(planet, entry)
		_level.queue_free()
		_hero = null
		_foes = null
		_fighting = false
		await get_tree().process_frame
	get_tree().quit(0)


## Stands the hero at this view and lets the scene settle.
func _look(planet: String, entry: Array, weather: String) -> void:
	var at := _place_view(entry)
	if Net.has_arg("fight") and not entry[2]:
		if not _fighting:
			_crowd(planet, at, -_hero.global_basis.z.normalized())
			_fighting = true
	await _settle(at, TIMES[weather], 60)
	if not entry[2]:
		_stand(entry[1])
		await get_tree().process_frame


## 300 enemies of the planet and three more heroes before the one who stands at `feet`, looking along `ahead`.
func _crowd(planet: String, feet: Vector3, ahead: Vector3) -> void:
	# The pickups and the view of the enemies, and a few enemies that _fight stands.
	_fight(planet, feet, ahead)
	var types := EnemyWorld.type_table()
	var wanted: Array[int] = []
	for foe: Array in FOES[planet]:
		for t in types.size():
			if types[t].id == foe[0]:
				wanted.append(t)
	var right := ahead.cross(Vector3.UP)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var now := Time.get_ticks_msec() / 1000.0
	var yaw := atan2(ahead.x, ahead.z)
	for slot in range(FOES[planet].size(), FIGHT_ENEMIES):
		var far := 6.0 + 44.0 * sqrt(rng.randf())
		var side := rng.randf_range(-0.7, 0.7) * far
		var at := feet + ahead * far + right * side
		at.y = _level.height_at(at.x, at.z)
		_foes.cur[slot] = [1, wanted[slot % wanted.size()], at, yaw, 1.0, at, yaw, now, 1.0 / 30.0, 1, 0, 0.0, 0,
			1.0, 1.0]
	var ids: Array = Content.characters.keys()
	ids.sort()
	for i in 3:
		var def: CharacterDef = Content.character(ids[(i + 1) % ids.size()])
		var other := Models.player(Palette.solid(Palette.PLAYER_BODY), Skins.neon(null), Models.path_of(def.id))
		_level.add_child(other)
		var at := feet + ahead * (3.0 + i) + right * (-3.0 + 2.6 * i)
		at.y = _level.height_at(at.x, at.z)
		other.global_transform = Transform3D(Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * def.size), at)


## The middle one of --frames measured frames, after the change that came before has settled.
func _measure() -> Dictionary:
	for i in SETTLE:
		await get_tree().process_frame
	var rid := _port.get_viewport_rid()
	var gpu := PackedFloat32Array()
	var cpu := PackedFloat32Array()
	for i in _frames:
		await get_tree().process_frame
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid)
			+ RenderingServer.get_frame_setup_time_cpu())
	gpu.sort()
	cpu.sort()
	var info := func(type: int, what: int) -> int:
		return RenderingServer.viewport_get_render_info(rid, type, what)
	# The lower quartile: whatever else the machine draws only ever adds time.
	return {"gpu": gpu[gpu.size() / 4], "cpu": cpu[cpu.size() / 2],
		"draws": info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"tris": info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_draws": info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_tris": info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)}


## Steps down the whole ladder of the dynamic resolution and back up, --reps times, and tells the longest of the frames
## after a step against the frames of the same scale once it has settled, by the clock.
func _measure_steps(planet: String, entry: Array) -> void:
	var ladder: Array = [1.0]
	var resolution: Variant = load("res://src/client/dynamic_resolution.gd")
	ladder.append_array(resolution.STEPS)
	var way := ladder.slice(1)
	var back := ladder.slice(0, -1)
	back.reverse()
	way.append_array(back)
	var after := PackedFloat32Array()
	var settled := PackedFloat32Array()
	var worst := 0.0
	# The upscaler at the smaller scales: at the whole size there is none.
	var upscaler := 0
	await _measure()
	for rep in _reps:
		for scale: float in way:
			_graphics.held_scale = scale
			_graphics.apply_scale(_port)
			if scale < 0.99:
				upscaler = _port.scaling_3d_mode
			var longest := 0.0
			var last := Time.get_ticks_usec()
			for i in 8:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				longest = maxf(longest, (now - last) / 1000.0)
				last = now
			after.append(longest)
			worst = maxf(worst, longest)
			var still := PackedFloat32Array()
			for i in _frames:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				still.append((now - last) / 1000.0)
				last = now
			still.sort()
			settled.append(still[still.size() - 1])
	after.sort()
	settled.sort()
	print("[cost] steps %s %s upscaler %d: longest frame after a step %.2f ms (middle of %d steps %.2f), " % [planet,
		entry[0], upscaler, worst, after.size(), after[after.size() / 2]]
		+ "longest frame while still %.2f ms (middle %.2f)" % [settled[settled.size() - 1], settled[settled.size() / 2]])


func _report_scan(planet: String, view: String, m: Dictionary) -> void:
	print("[cost] view %s %s gpu %.2f cpu %.2f draws %d+%d tris %.2f+%.2f M nodes %d" % [planet, view, m.gpu, m.cpu,
		m.draws, m.shadow_draws, m.tris / 1e6, m.shadow_tris / 1e6, get_tree().get_node_count()])


static func _middle(values: Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


func _measure_presets(planet: String, entry: Array, weather: String) -> void:
	var order: Array = Net.arg("presets", "low,medium,high").split(",")
	var seen: Dictionary = {}
	for rep in _reps:
		for id: String in order:
			await _wear(id)
			await _look(planet, entry, weather)
			var m := await _measure()
			if not seen.has(id):
				seen[id] = []
			seen[id].append(m)
	for id: String in order:
		var runs: Array = seen[id]
		var gpu := runs.map(func(r: Dictionary) -> float: return r.gpu)
		print("[cost] preset %s %s %s gpu %.2f (%.2f..%.2f) cpu %.2f draws %d+%d tris %.2f+%.2f M" % [planet,
			entry[0], id, _middle(gpu), gpu.min(), gpu.max(),
			_middle(runs.map(func(r: Dictionary) -> float: return r.cpu)), runs[0].draws, runs[0].shadow_draws,
			runs[0].tris / 1e6, runs[0].shadow_tris / 1e6])


## Puts a graphics preset on, as the settings menu does, on the viewport this tool draws in.
func _wear(id: String) -> void:
	Settings.set_preset(id)
	_port.msaa_3d = Graphics.MSAA[int(Settings.values.antialiasing)]
	_upscale()
	_level.apply_graphics()
	await get_tree().process_frame


## Brings the 3D picture up to size as the game being measured does it.
func _upscale() -> void:
	var script: Script = _graphics
	if script.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "apply_scale"):
		_graphics.apply_scale(_port)
	else:
		_port.scaling_3d_scale = float(Settings.values.render_scale)


func _measure_parts(planet: String, entry: Array) -> void:
	_list_parts()
	var names: Array = _parts.keys()
	if Net.has_arg("parts"):
		var only := Net.arg("parts").split(",")
		names = names.filter(func(n: String) -> bool: return n in only)
	var with_it: Dictionary = {}
	var saved: Dictionary = {}
	var whole: Array = []
	var last: Dictionary = {}
	for rep in _reps:
		for part: String in names:
			var on := await _measure()
			(_parts[part] as Callable).call(false)
			var off := await _measure()
			(_parts[part] as Callable).call(true)
			whole.append(on.gpu)
			if not saved.has(part):
				saved[part] = []
				with_it[part] = []
			saved[part].append(on.gpu - off.gpu)
			with_it[part].append(on.gpu)
			last[part] = [on, off]
	print("[cost] parts %s %s whole gpu %.2f (%.2f..%.2f)" % [planet, entry[0], _middle(whole), whole.min(),
		whole.max()])
	for part: String in names:
		var list: Array = saved[part]
		var on: Dictionary = last[part][0]
		var off: Dictionary = last[part][1]
		print("[cost] part %s %s %-14s %6.2f (%.2f..%.2f) of %.2f, draws %d, tris %.2f M" % [planet, entry[0], part,
			_middle(list), list.min(), list.max(), _middle(with_it[part]),
			(on.draws + on.shadow_draws) - (off.draws + off.shadow_draws),
			(on.tris + on.shadow_tris - off.tris - off.shadow_tris) / 1e6])


# --- The parts -------------------------------------------------------------------------

func _list_parts() -> void:
	var env := _level.surroundings()
	var sun: DirectionalLight3D = _level._sun
	_saved = {}
	_parts = {
		"grass": _hide.bind("grass", _scatter_nodes.bind(true)),
		"scatter": _hide.bind("scatter", _scatter_nodes.bind(false)),
		"structures": _hide.bind("structures", _structures),
		"terrain": _hide.bind("terrain", _by_shader.bind("terrain.gdshader")),
		"terrain_shader": _flatten.bind("terrain_shader", "terrain.gdshader"),
		"terrain_second": _terrain_second,
		"grass_shader": _flatten.bind("grass_shader", "grass.gdshader"),
		"water": _hide.bind("water", _by_shader.bind("water.gdshader")),
		"far_scenery": _hide.bind("far_scenery", _by_class),
		"sky_shader": _swap.bind(env, "background_mode", Environment.BG_COLOR, "sky_shader"),
		"volumetric_fog": _swap.bind(env, "volumetric_fog_enabled", false, "volumetric_fog"),
		"border_fog": _hide.bind("border_fog", _border_fog_node),
		"depth_fog": _swap.bind(env, "fog_enabled", false, "depth_fog"),
		"ssao": _swap.bind(env, "ssao_enabled", false, "ssao"),
		"bloom": _swap.bind(env, "glow_enabled", false, "bloom"),
		"colour_grade": _swap.bind(env, "adjustment_enabled", false, "colour_grade"),
		"msaa": _swap.bind(_port, "msaa_3d", Viewport.MSAA_DISABLED, "msaa"),
		"msaa_4_over_2": _swap.bind(_port, "msaa_3d", Viewport.MSAA_2X, "msaa_4_over_2"),
		"aniso_4x": _swap.bind(_port, "anisotropic_filtering_level", Viewport.ANISOTROPY_4X, "aniso_4x"),
		"ssao_quality": _ssao_quality,
		"fog_froxels": _fog_froxels,
		"soft_shadow": _soft_shadow,
		"shadows": _swap.bind(sun, "shadow_enabled", false, "shadows"),
		"shadow_split": _swap.bind(sun, "directional_shadow_mode", DirectionalLight3D.SHADOW_ORTHOGONAL,
			"shadow_split"),
		"shadow_reach": _swap.bind(sun, "directional_shadow_max_distance",
			sun.directional_shadow_max_distance * 0.6, "shadow_reach"),
		"shadow_size": _shadow_size,
		"outlines": _outlines,
		"enemies": _hide.bind("enemies", _enemy_nodes),
		"heroes": _hide.bind("heroes", _heroes),
		"rain": _hide.bind("rain", _rain_nodes),
		"scale_75": _swap.bind(_port, "scaling_3d_scale", 0.75, "scale_75"),
		"everything": _hide.bind("everything", _all_nodes),
	}


func _swap(present: bool, object: Object, property: String, without: Variant, key: String) -> void:
	if present:
		object.set(property, _saved[key])
	else:
		_saved[key] = object.get(property)
		object.set(property, without)


func _hide(present: bool, key: String, nodes: Callable) -> void:
	if present:
		for node: Node3D in _saved[key]:
			node.visible = true
		return
	var hidden: Array = []
	for node: Node in nodes.call():
		if node is Node3D and (node as Node3D).visible:
			(node as Node3D).visible = false
			hidden.append(node)
	_saved[key] = hidden


## The meshes drawn with this shader get a flat one: what the shader and its lighting cost.
func _flatten(present: bool, key: String, shader: String) -> void:
	if present:
		for pair: Array in _saved[key]:
			(pair[0] as GeometryInstance3D).material_override = pair[1]
		return
	var flat := StandardMaterial3D.new()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flat.albedo_color = Color(0.2, 0.22, 0.18)
	flat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var changed: Array = []
	for node: GeometryInstance3D in _by_shader(shader):
		changed.append([node, node.material_override])
		node.material_override = flat
	_saved[key] = changed


func _geometry() -> Array:
	return _port.find_children("*", "GeometryInstance3D", true, false)


func _by_shader(file: String) -> Array:
	return _geometry().filter(func(node: GeometryInstance3D) -> bool:
		var material := node.material_override as ShaderMaterial
		return material != null and material.shader != null and material.shader.resource_path.ends_with(file))


func _border_fog_node() -> Array:
	return [_level.get_node("BorderFog")]


func _enemy_nodes() -> Array:
	return [_foes] if _foes else []


func _rain_nodes() -> Array:
	return _by_shader("precipitation.gdshader") + _by_shader("rain_splash.gdshader")


func _all_nodes() -> Array:
	return _level.get_children().filter(_is_drawn)


static func _is_drawn(n: Node) -> bool:
	return n is Node3D and not n is DirectionalLight3D


func _by_class() -> Array:
	return _level.get_children().filter(func(n: Node) -> bool: return n is FarGround or n is LevelVista)


func _scatter_nodes(grass: bool) -> Array:
	var out: Array = []
	for node: Node in _level.get_node("Scatter").get_children():
		var material := (node as MultiMeshInstance3D).material_override as ShaderMaterial
		var is_grass := material != null and material.shader.resource_path.ends_with("grass.gdshader")
		if is_grass == grass:
			out.append(node)
	return out


## The models of the pieces: every scene of the level that is none of its own parts.
func _structures() -> Array:
	return _level.get_children().filter(func(n: Node) -> bool: return n.scene_file_path != "" and n != _hero)


func _heroes() -> Array:
	return _level.get_children().filter(func(n: Node) -> bool:
		return n is Node3D and n.find_child("*", true, false) is Skeleton3D)


## What a cheaper quality of the engine's own effects would save: the project's settings put back after.
func _ssao_quality(present: bool) -> void:
	var was := func(name: String) -> Variant:
		return ProjectSettings.get_setting("rendering/environment/ssao/" + name)
	RenderingServer.environment_set_ssao_quality(
		was.call("quality") if present else RenderingServer.ENV_SSAO_QUALITY_LOW,
		was.call("half_size"), was.call("adaptive_target"), was.call("blur_passes") if present else 1,
		was.call("fadeout_from"), was.call("fadeout_to"))


func _fog_froxels(present: bool) -> void:
	var size: int = ProjectSettings.get_setting("rendering/environment/volumetric_fog/volume_size")
	var depth: int = ProjectSettings.get_setting("rendering/environment/volumetric_fog/volume_depth")
	RenderingServer.environment_set_volumetric_fog_volume_size(size if present else 48, depth if present else 48)


func _soft_shadow(present: bool) -> void:
	var quality: int = ProjectSettings.get_setting(
		"rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")
	RenderingServer.directional_soft_shadow_filter_set_quality(
		quality if present else RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)


## The second sample of the ground's textures, which the "detail distance" setting brings in.
func _terrain_second(present: bool) -> void:
	var view: Variant = _level.get("_view")
	if view and view.has_method("set_detail"):
		view.set_detail(float(Settings.values.detail_distance) if present else 0.0)


func _shadow_size(present: bool) -> void:
	var size: int = ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096)
	RenderingServer.directional_shadow_atlas_set_size(size if present else size / 2, true)


func _outlines(present: bool) -> void:
	if present:
		for pair: Array in _saved.outlines:
			(pair[0] as GeometryInstance3D).material_overlay = pair[1]
		return
	var changed: Array = []
	for node: GeometryInstance3D in _geometry():
		if node.material_overlay != null:
			changed.append([node, node.material_overlay])
			node.material_overlay = null
	_saved.outlines = changed
