class_name JournalStage
extends Control
## The journal's small lit stage: the creature itself in its idle, the structure of a place, the landscape of a planet
## (PlanetDef.picture in a torn frame, drifting; a globe in the colours of its haze for one without), each dark while
## it has not been met. A model turns slowly by itself and by hand (the mouse, the right stick).
## Models and their baked animations (tens of megabytes) are read off the main thread, so the page is there at once;
## what was made goes with the stage.

const FOV := 28.0
## Radians a second by itself, and per pixel dragged.
const SPIN := 0.35
const TURN_SPEED := 0.01
## Turned a little away from the camera, which stands at +Z: a model faces -Z.
const REST_YAW := PI - 0.5
## Radians a second of the right stick held over.
const STICK_SPEED := 3.0
## Made models kept while the page is open, so that walking up and down the list does not read them again.
const KEEP := 4
## The landscape: the least width of its frame against its height, how much of it is past the frame, and how fast it
## drifts, radians a second.
const ART_SHAPE := 1.45
const ART_ROOM := 1.12
const DRIFT := 0.11
## Frames the page is drawn without a model first: making the first one may hold a frame up (a shader compiled).
const SETTLE := 2
const SHADE_SHADER := """
shader_type canvas_item;
uniform bool dark = false;
uniform vec4 shade : source_color;
uniform vec4 rim : source_color;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (dark) {
		vec2 step_by = TEXTURE_PIXEL_SIZE * 2.0;
		float inside = min(min(texture(TEXTURE, UV + vec2(step_by.x, 0.0)).a, texture(TEXTURE, UV - vec2(step_by.x, 0.0)).a),
			min(texture(TEXTURE, UV + vec2(0.0, step_by.y)).a, texture(TEXTURE, UV - vec2(0.0, step_by.y)).a));
		c = vec4(mix(shade.rgb, rim.rgb, (1.0 - inside) * 0.8), c.a);
	}
	COLOR = c;
}
"""
## Key of what should stand on the stage, "" for nothing.
var shown := ""

var _art: Texture2D
var _picture: Control
var _viewport: SubViewport
var _shade: ShaderMaterial
var _camera: Camera3D
var _pivot: Node3D
var _pedestal: Node3D
var _made: Dictionary = {}  # key -> {"node": Node3D, "bounds": AABB, "anim": EnemyAnim, "mm": MultiMesh}
var _jobs: Dictionary = {}  # key -> {"paths": Array, "task": int, "image": Array, "build": Callable}
var _known := true
var _yaw := REST_YAW
var _zoom := 1.0
var _held := false
var _time := 0.0
var _age := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	clip_contents = true
	var view := SubViewportContainer.new()
	view.name = "View"
	view.stretch = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SHADE_SHADER
	_shade.shader = shader
	_shade.set_shader_parameter("shade", UiStyle.ink)
	_shade.set_shader_parameter("rim", UiStyle.spirit.darkened(0.2))
	view.material = _shade
	add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.gui_disable_input = true
	view.add_child(_viewport)
	_build_world()
	_picture = Control.new()
	_picture.name = "Picture"
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.visible = false
	_picture.draw.connect(_draw_art)
	add_child(_picture)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_frame)


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.52, 0.68)
	env.ambient_light_energy = 0.9
	var world := WorldEnvironment.new()
	world.environment = env
	_viewport.add_child(world)
	# A key light from the front and a cold one from behind, as on the menu's stage.
	for light: Array in [[Vector3(-35, 30, 0), Color(1.0, 0.94, 0.88), 1.3], [Vector3(-20, -150, 0), UiStyle.spirit, 1.1]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_color = light[1]
		sun.light_energy = light[2]
		_viewport.add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.far = 500.0
	_viewport.add_child(_camera)
	_pivot = Node3D.new()
	_viewport.add_child(_pivot)
	_pedestal = Node3D.new()
	_viewport.add_child(_pedestal)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.08
	disc.height = 0.1
	_pedestal.add_child(_mesh(disc, Palette.solid(Color(0.09, 0.1, 0.13)), Vector3(0.0, -0.05, 0.0)))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.9
	ring.outer_radius = 0.93
	_pedestal.add_child(_mesh(ring, Palette.glow(UiStyle.spirit, 1.4), Vector3(0.0, 0.01, 0.0)))
	_pedestal.visible = false


static func _mesh(mesh: Mesh, material: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	return mi


func _draw() -> void:
	Ink.paint_slab(get_canvas_item(), Rect2(Vector2.ZERO, size), Color(UiStyle.raised, 0.55), Vector2(12, 12), 4.0, 11)
	if _known or shown == "" or _art != null:
		return
	# Something for a dark shape to stand against.
	var reach := minf(size.x, size.y) * 0.46
	for i in 9:
		draw_circle(size * 0.5, reach * (1.0 - i * 0.09), Color(UiStyle.spirit, 0.022), true, -1.0, true)


# --- What stands on it ----------------------------------------------------------

func clear() -> void:
	shown = ""
	_art = null
	_picture.visible = false
	for key: String in _made:
		(_made[key].node as Node3D).visible = false
	_pedestal.visible = false
	_known = true
	queue_redraw()


## A creature, in its idle; its own view (EnemyDef.view) is asked with no world.
func show_creature(def: EnemyDef, known: bool) -> void:
	var anim := EnemyAnim.of(def.model) if def.model != "" and not def.view.is_valid() else null
	var paths: Array = [def.model] if def.model != "" and not def.view.is_valid() else []
	_want("enemy:" + def.id, known, paths, anim, _creature.bind(def, anim))


## The structure of a place, as it stands on the map.
func show_object(def: MapObjectDef, known: bool) -> void:
	var paths: Array = [def.model] if def.model != "" and not def.look.is_valid() else []
	_want("object:" + def.id, known, paths, null, _object.bind(def))


## The landscape of a planet, or its globe without one.
func show_planet(planet: PlanetDef, id: String, known: bool) -> void:
	var path := _picture_of(planet)
	var art := ModFiles.texture(path) if path != "" else null
	if art != null:
		clear()
		shown = "planet:" + id
		_known = known
		_art = art
		_time = 0.0
		_zoom = 1.0
		_picture.visible = true
		_picture.queue_redraw()
		queue_redraw()
		return
	var haze: Color = planet.atmosphere.get("fog_color", LevelAtmosphere.DEFAULTS.fog_color) if planet \
		else LevelAtmosphere.DEFAULTS.fog_color
	_want("planet:" + id, known, [], null, _globe.bind(haze, hash(id)))


## The first planet (null) has none of its own: the story mode, which begins there, brings it.
static func _picture_of(planet: PlanetDef) -> String:
	if planet != null:
		return planet.picture
	var story: GameModeDef = Content.modes.get(GameModeDef.STORY)
	return story.picture_path() if story and story.planet == "" else ""


## The picture in a torn frame, a little larger than the frame and moving slowly behind it.
func _draw_art() -> void:
	if _art == null:
		return
	var room := size - Vector2(36, 36)
	if room.x < 8.0 or room.y < 8.0:
		return
	var own := float(_art.get_width()) / maxf(_art.get_height(), 1.0)
	var width := minf(room.x, room.y * own)
	var area := Vector2(width, minf(room.y, width / minf(ART_SHAPE, own)))
	var at := ((size - area) * 0.5).round()
	var item := _picture.get_canvas_item()
	Ink.paint_slab(item, Rect2(at, area).grow(7.0), UiStyle.ink, Vector2.ZERO, 5.0, 23)
	# The part of the texture the frame shows: all its height or width, whichever covers, less the room to drift in.
	var share := Vector2(minf(area.x / area.y / own, 1.0), minf(own * area.y / area.x, 1.0)) / (ART_ROOM * (2.0 - _zoom))
	share = share.clamp(Vector2(0.2, 0.2), Vector2.ONE)
	var drift := Vector2(sin(_time * DRIFT), sin(_time * DRIFT * 0.71 + 1.9) * 0.6)
	var from := (Vector2.ONE - share) * 0.5 * (Vector2.ONE + drift)
	var shape := Ink.slab(area, Vector2.ZERO, 3.0, 29)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for point in shape:
		points.append(at + point)
		uvs.append(from + (point / area).clamp(Vector2.ZERO, Vector2.ONE) * share)
	var tone := Color.WHITE if _known else Color(0.2, 0.25, 0.37)
	_picture.draw_polygon(points, PackedColorArray([tone]), uvs, _art)


func _want(key: String, known: bool, paths: Array, anim: EnemyAnim, build: Callable) -> void:
	clear()
	shown = key
	_known = known
	queue_redraw()
	_shade.set_shader_parameter("dark", not known)
	_yaw = REST_YAW
	_zoom = 1.0
	_time = 0.0
	if _made.has(key):
		_stand(key)
		return
	if _jobs.has(key):
		return
	var job := {"paths": [], "task": -1, "image": [], "build": build}
	for path: String in paths:
		# What the game has imported is read on Godot's loader threads; a mod's pack is read as it is, when built.
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			job.paths.append(path)
	if anim:
		var out: Array = job.image
		job.task = WorkerThreadPool.add_task(func() -> void: out.append(Models.vat_image(anim)), false, "journal animation")
	_jobs[key] = job


func _ready_to_build(job: Dictionary) -> bool:
	if job.task >= 0 and not WorkerThreadPool.is_task_completed(job.task):
		return false
	return job.paths.all(func(path: String) -> bool:
		return ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS)


## Takes what the threads read, so that nothing is left waiting for.
func _collect(job: Dictionary) -> Array:
	if job.task >= 0:
		WorkerThreadPool.wait_for_task_completion(job.task)
	# Held until the model is made of them.
	return job.paths.map(func(path: String) -> Resource: return ResourceLoader.load_threaded_get(path))


func _finish_jobs() -> void:
	for key: String in _jobs.keys():
		var job: Dictionary = _jobs[key]
		if not _ready_to_build(job):
			continue
		_jobs.erase(key)
		var held := _collect(job)
		if key != shown:
			continue
		var made: Dictionary = (job.build as Callable).call(job.image[0] if not job.image.is_empty() else null)
		held.clear()
		if made.is_empty():
			continue
		_pivot.add_child(made.node)
		_made[key] = made
		while _made.size() > KEEP:
			var oldest: String = _made.keys()[0]
			(_made[oldest].node as Node).queue_free()
			_made.erase(oldest)
		_stand(key)
		return  # one model a frame


func _stand(key: String) -> void:
	var made: Dictionary = _made[key]
	(made.node as Node3D).visible = true
	_frame()


## Whether what is wanted stands there (tests and pictures wait for it).
func is_standing() -> bool:
	if _art != null:
		return true
	return _made.has(shown) and (_made[shown].node as Node3D).visible


# --- Building --------------------------------------------------------------------

func _creature(image: Variant, def: EnemyDef, anim: EnemyAnim) -> Dictionary:
	if def.view.is_valid():
		var holder := ViewNodes.make(def.view, null, {"kind": "enemy", "def_id": def.id, "slot": 0, "elite": "",
			"height": def.height, "radius": def.radius, "color": def.color})
		if holder != null:
			ViewNodes.tell(holder, &"on_state", ["idle", 0.0])
			return {"node": holder, "bounds": _bounds(holder), "anim": null, "mm": null}
	var model := Models.mesh(def.model, true) if def.model != "" else null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var mmi := MultiMeshInstance3D.new()
	var scale_by := 1.0
	var color := def.color
	var bounds := AABB(Vector3(-def.radius, 0.0, -def.radius), Vector3(def.radius * 2.0, def.height, def.radius * 2.0))
	var moving := anim != null and image != null and model != null
	if moving:
		var texture := ImageTexture.create_from_image(image as Image)
		var outline := Palette.animated_outline()
		Models.set_vat(outline, anim, texture)
		mmi.material_overlay = outline
		var body := EnemyView.body_material(0.06, 0.03)
		var neon := EnemyView.body_material(0.3, 1.0)
		body.set_shader_parameter("use_vat", true)
		neon.set_shader_parameter("use_vat", true)
		mm.mesh = Models.animated(model, anim, texture, body, neon)
	elif model:
		mm.mesh = Models.with_materials(Models.with_outline_normals(model), EnemyView.body_material(0.06, 0.03),
			EnemyView.body_material(0.3, 1.0))
		mmi.material_overlay = Palette.outline(true).duplicate()
	else:
		var prism := PrismMesh.new()
		prism.size = Vector3(def.radius * 1.8, def.height, def.radius * 2.6)
		mm.mesh = prism
		mmi.material_override = EnemyView.body_material(0.25, 0.35)
	if model:
		scale_by = def.height / maxf(model.get_aabb().end.y, 0.01)
		var box := model.get_aabb()
		bounds = AABB(box.position * scale_by, box.size * scale_by)
		if Models.has_own_colors(model):
			color = Color.WHITE
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * scale_by),
		Vector3(0.0, 0.0 if model else def.height * 0.5, 0.0)))
	mm.set_instance_color(0, color)
	mm.set_instance_custom_data(0, Color(0, 0, 0, 0))
	mmi.multimesh = mm
	if not Settings.values.outlines:
		mmi.material_overlay = null
	return {"node": mmi, "bounds": bounds, "anim": anim if moving else null, "mm": mm}


func _object(_image: Variant, def: MapObjectDef) -> Dictionary:
	var node := MapObjectView.make(def)
	# Its price and the soil under it belong to the map.
	for child in node.get_children():
		if child is Label3D or child is Decal or child.name == "Soil":
			node.remove_child(child)
			child.free()
	return {"node": node, "bounds": _bounds(node), "anim": null, "mm": null}


## Land and sea are painted on the ball's vertices and lit by the game's own cel shader, which the menu has compiled
## already: a shader of the globe's own held the page for seconds on the first start.
func _globe(_image: Variant, haze: Color, seed_of: int) -> Dictionary:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 96
	sphere.rings = 48
	var arrays := sphere.get_mesh_arrays()
	var land := haze.lightened(0.15).srgb_to_linear()
	var sea := haze.darkened(0.55).srgb_to_linear()
	var colors := PackedColorArray()
	for at: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var n := _noise(at * 2.1) + _noise(at * 5.3) * 0.5
		colors.append(sea.lerp(land, smoothstep(-0.08, 0.1, n)))
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var globe := Node3D.new()
	var ball := _mesh(mesh, Palette.toon(Color.WHITE, true), Vector3(0.0, 1.0, 0.0))
	ball.rotation = Vector3(0.3, float(seed_of % 628) * 0.01, 0.2)
	globe.add_child(ball)
	return {"node": globe, "bounds": AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2)), "anim": null, "mm": null}


static func _noise(p: Vector3) -> float:
	return sin(p.x * 3.1 + sin(p.z * 4.3)) * sin(p.y * 3.7 + sin(p.x * 2.9)) * sin(p.z * 3.3 + sin(p.y * 4.9))


## Everything seen under `root`, in its space.
static func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var found := root.find_children("*", "VisualInstance3D", true, false)
	for node: VisualInstance3D in found:
		if node is Light3D or node is Decal or node is Label3D or not node.visible:
			continue
		var at := Transform3D.IDENTITY
		var step: Node = node
		while step != root and step is Node3D:
			at = (step as Node3D).transform * at
			step = step.get_parent()
		var box: AABB = at * node.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out if not first else AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)


## Puts the camera where the whole of it is seen however it is turned.
func _frame() -> void:
	if _art != null:
		_picture.queue_redraw()
		return
	if not is_standing() or size.x < 2.0 or size.y < 2.0:
		return
	var made: Dictionary = _made[shown]
	var box: AABB = made.bounds
	var middle := box.get_center()
	var node: Node3D = made.node
	node.position = Vector3(-middle.x, -box.position.y, -middle.z)
	var half := box.size.y * 0.5
	var reach := maxf(Vector2(box.size.x, box.size.z).length() * 0.5, 0.05)
	var lean := tan(deg_to_rad(FOV * 0.5))
	var distance := maxf(half * 1.3 / lean, reach * 1.1 / (lean * size.x / size.y)) + reach * 0.6
	distance *= _zoom
	_camera.position = Vector3(0.0, half + distance * 0.2, distance)
	_camera.look_at(Vector3(0.0, half * 0.95, 0.0))
	_pedestal.visible = _known and not shown.begins_with("planet:")
	_pedestal.scale = Vector3.ONE * maxf(reach * 0.95, half * 0.35)


# --- Turning ----------------------------------------------------------------------

func _process(delta: float) -> void:
	_age += 1
	if _age > SETTLE:
		_finish_jobs()
	if _art != null:
		if Settings.values.menu_motion:
			_time += delta
			_picture.queue_redraw()
		return
	if not is_standing():
		return
	_time += delta
	if not _held and Settings.values.menu_motion:
		_yaw += SPIN * delta
	_pivot.rotation.y = _yaw
	var made: Dictionary = _made[shown]
	var anim: EnemyAnim = made.anim
	if anim:
		var frames := anim.idle.frames_at(_time)
		(made.mm as MultiMesh).set_instance_custom_data(0, Color(frames.x, frames.y, frames.z, 0.0))


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_LEFT:
		_held = button.pressed
	elif button and button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_by(0.1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -0.1)
		accept_event()
	var motion := event as InputEventMouseMotion
	if motion and _held:
		_yaw += motion.relative.x * TURN_SPEED


## Closer (positive) or farther.
func zoom_by(amount: float) -> void:
	if amount == 0.0:
		return
	_zoom = clampf(_zoom - amount, 0.55, 1.4)
	_frame()


## The right stick, -1..1.
func turn_by_stick(amount: float, delta: float) -> void:
	_yaw += amount * STICK_SPEED * delta


func _exit_tree() -> void:
	for job: Dictionary in _jobs.values():
		_collect(job)
	_jobs.clear()
