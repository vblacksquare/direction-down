class_name LobbyParty
extends Node3D
## The whole party on the lobby's stage: the others stand beside and behind this player's own hero (MenuStage), each
## with its name and readiness, and the camera draws back far enough for all of them. Told the lobby's rows (sync).
## A body is read on Godot's loader threads and built one a frame, so that nobody's joining holds the screen. Where
## the screen has no room for the whole party, fewer and larger figures stand: the rest are in the list only.

const SHOWN := 8
## Where the others stand, metres from the own hero (towards the camera is +z), in the order the places are taken: two
## beside, then the gaps of the row behind (which cost no width), and one farther out.
const PLACES := [Vector3(-1.15, 0.0, -0.35), Vector3(1.15, 0.0, -0.35), Vector3(-0.56, 0.0, -2.4),
	Vector3(0.56, 0.0, -2.4), Vector3(-1.68, 0.0, -2.5), Vector3(1.68, 0.0, -2.5), Vector3(-2.2, 0.0, -0.8)]
## A party with a walker in it stands this much wider, and its outer legs need more room at the sides.
const WALKERS_WIDER := 1.2
const HALF_WALKER := 0.65
## With less of the screen free than this share, only the two beside stand: larger figures, not a crowd.
const NARROW := 0.3
## The camera: the least distance, and the farthest before figures are left to the list instead.
const NEAR := 6.4
const FAR := 21.0
## Metres a figure and its name take from the floor, and half a figure's width.
const TALL := 2.35
const HALF := 0.45
## How much the camera comes in over the last three seconds.
const PUSH := 0.08
## The pedestal's share of its width once others stand beside it.
const DRAWN_IN := 0.62

var stage: MenuStage
## The 2D layer the names are written on, under the lobby's panels.
var names: Control
## The part of the screen that is free of panels and buttons, in shares of it.
var free := Rect2(0.3, 0.08, 0.4, 0.62)
## Seconds to the start, 0 while nobody counts.
var countdown := 0.0
## Aside: the character selection is open over the lobby, only its own hero stands.
var aside := false

var _own := 0
var _members: Dictionary = {}  # peer -> {"name", "character", "skin", "ready", "place": int or -1 (own)}
var _figures: Dictionary = {}  # peer -> LobbyFigure
var _labels: Dictionary = {}  # peer -> Label
var _wanted: Dictionary = {}  # path -> true: asked of the loader
var _steps: Array[Callable] = []
var _prepared: Dictionary = {}  # path -> true: its first-build work is queued
var _held: Dictionary = {}  # path -> the scene, so that it and what was made of it stay
var _filled := false  # the first state is in: who comes now is shown coming
var _room := 1
var _ticked := 0
var _light: OmniLight3D
var _wave: MeshInstance3D
var _wave_glow: StandardMaterial3D
var _wave_age := 10.0


func _ready() -> void:
	name = "Party"
	# The hero's scene is held from the start: what is made of its mesh is kept with it, so only its first build pays.
	_want(Models.PLAYER)
	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, 3.0, 1.5)
	_light.light_color = UiStyle.spirit
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	add_child(_light)
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.97
	mesh.outer_radius = 1.0
	mesh.rings = 64
	_wave_glow = StandardMaterial3D.new()
	_wave_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wave_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wave_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_wave = MeshInstance3D.new()
	_wave.mesh = mesh
	_wave.material_override = _wave_glow
	_wave.position.y = 0.02
	_wave.visible = false
	add_child(_wave)


## The lobby's rows ([peer, name, character, ready, ...]), this player's peer and who wears what ({peer: skin}).
func sync(rows: Array, own: int, skins: Dictionary) -> void:
	_own = own
	var here := {}
	for row: Array in rows:
		var peer: int = row[0]
		here[peer] = true
		var member: Dictionary = _members.get(peer, {"place": -1 if peer == own else _free_place()})
		member.name = str(row[1])
		member.character = str(row[2])
		member.skin = str(skins.get(peer, ""))
		member.ready = bool(row[3])
		_members[peer] = member
	for peer: int in _members.keys():
		if not here.has(peer):
			_members.erase(peer)
			_drop(peer)
			if _labels.has(peer):
				(_labels[peer] as Label).queue_free()
				_labels.erase(peer)
	# Who had to wait in the list takes a place that fell free.
	for peer: int in _members:
		if peer != own and int(_members[peer].place) < 0:
			_members[peer].place = _free_place()
	stage.stance(_members.has(own) and _members[own].ready and not aside)
	_match_figures()
	_filled = true


## The figure of `peer`, null while it is not built (or has none: the own hero is the stage's).
func figure(peer: int) -> LobbyFigure:
	return _figures.get(peer)


## Whether every figure that has a place stands there (tests and pictures wait for it).
func is_complete() -> bool:
	return _members.keys().all(func(peer: int) -> bool: return not _has_figure(peer) or _figures.has(peer))


func _free_place() -> int:
	var taken := _members.values().map(func(m: Dictionary) -> int: return int(m.place))
	for i in PLACES.size():
		if not i in taken:
			return i
	return -1


func _has_figure(peer: int) -> bool:
	var place := int(_members[peer].place)
	return peer != _own and place >= 0 and place < _room - 1


func _drop(peer: int) -> void:
	var there: LobbyFigure = _figures.get(peer)
	if there:
		_figures.erase(peer)
		there.leave(not Settings.values.menu_motion or not there.visible)


## Lets go of figures whose hero is no longer wanted, and writes down what a new one needs read.
func _match_figures() -> void:
	for peer: int in _figures.keys():
		var member: Dictionary = _members.get(peer, {})
		var there: LobbyFigure = _figures[peer]
		if member.is_empty() or not _has_figure(peer) or there.character != member.character \
				or there.skin_id != member.skin:
			_drop(peer)
		else:
			there.set_ready_now(member.ready)
	for peer: int in _members:
		if _has_figure(peer) and not _figures.has(peer):
			for path: String in _paths(_members[peer].character):
				_want(path)


## Asks the loader threads for a scene, unless it is asked for or held already.
func _want(path: String) -> void:
	if not _wanted.has(path) and not _held.has(path) and ResourceLoader.exists(path) \
			and ResourceLoader.load_threaded_request(path) == OK:
		_wanted[path] = true


func _exit_tree() -> void:
	for path: String in _wanted:  # what was asked for has to be taken
		ResourceLoader.load_threaded_get(path)
	_wanted.clear()


static func _paths(character: String) -> Array:
	var def := Content.character(character)
	if def == null:
		return [Models.PLAYER]
	var out: Array = [Models.path_of(def.id)]
	for turret: Variant in (def.rig.get("turrets", {}) as Dictionary).values():
		out.append(str(turret))
	return out


## One thing a frame: a step of a model's first preparation, or one figure.
func _build_next() -> void:
	for path: String in _wanted.keys():
		_loaded(path)
	if not _steps.is_empty():
		var more: Variant = _steps[0].call()
		if not (more is bool and not more):  # false: it has more to do and is called again
			_steps.pop_front()
		return
	for peer: int in _members:
		if not _has_figure(peer) or _figures.has(peer):
			continue
		var member: Dictionary = _members[peer]
		var paths := _paths(member.character)
		if not paths.all(_loaded):
			continue
		var model: String = paths[0]
		if not _prepared.has(model):
			_prepared[model] = true
			_steps = Models.player_steps(model)
			if not _steps.is_empty():
				return
		var there := LobbyFigure.new(member.character, member.skin)
		there.name = "Figure%d" % peer
		add_child(there)
		there.position = _spot(int(member.place))
		there.rotation.y = MenuStage.REST_YAW + 0.45 * (0.4 if there.position.x > 0.0 else 1.6)
		there.build(_filled and Settings.values.menu_motion)
		there.set_ready_now(member.ready)
		_figures[peer] = there
		return


## Read, or not something the loader was asked for (a mod's own file is read as it is when built).
func _loaded(path: String) -> bool:
	if not _wanted.has(path):
		return true
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_held[path] = ResourceLoader.load_threaded_get(path)
		_wanted.erase(path)
		return true
	return status != ResourceLoader.THREAD_LOAD_IN_PROGRESS


func _spot(place: int) -> Vector3:
	var at: Vector3 = PLACES[place]
	at.x *= _spread()
	return at


func _spread() -> float:
	var walkers := _members.values().any(func(m: Dictionary) -> bool:
		var def := Content.character(m.character)
		return def != null and not def.rig.is_empty())
	return WALKERS_WIDER if walkers else 1.0


## Metres across that `count` figures take.
func _across(count: int) -> float:
	var reach := 0.0
	for i in mini(count - 1, PLACES.size()):
		reach = maxf(reach, absf((PLACES[i] as Vector3).x))
	return (reach * _spread() + (HALF_WALKER if _spread() > 1.0 else HALF)) * 2.0


## How far the camera has to be for `count` figures to fit the free part of a screen this wide.
func _distance_for(count: int, aspect: float) -> float:
	var seen := 2.0 * tan(deg_to_rad(MenuStage.FOV * 0.5))
	return maxf(NEAR, maxf(_across(count) / (free.size.x * seen * aspect), TALL / (free.size.y * seen)))


func _process(delta: float) -> void:
	if stage == null:
		return
	var view := get_viewport().get_visible_rect().size
	var aspect := view.x / maxf(view.y, 1.0)
	var room := 1
	var most := mini(3 if free.size.x < NARROW else SHOWN, _members.size())
	while room < most and _distance_for(room + 1, aspect) <= FAR:
		room += 1
	if room != _room:
		_room = room
		_match_figures()
	visible = not aside
	if names:
		names.visible = not aside
	if aside:
		return
	_build_next()
	var own_ready: bool = _members.has(_own) and _members[_own].ready
	if stage.stands_ready() != own_ready:  # the character selection had it at ease
		stage.stance(own_ready)
	var shown := 1
	for peer: int in _figures:
		shown = maxi(shown, int(_members[peer].place) + 2 if _members.has(peer) else 1)
	_frame(shown, aspect)
	_count(delta)
	_write_names(view)


## Stands the camera back for the figures there are and puts the party in the middle of the free part.
func _frame(count: int, aspect: float) -> void:
	var seen := 2.0 * tan(deg_to_rad(MenuStage.FOV * 0.5))
	var distance := _distance_for(count, aspect)
	if countdown > 0.0 and Settings.values.menu_motion:
		distance *= 1.0 - PUSH * smoothstep(0.0, 1.0, 1.0 - countdown / Lobby.COUNTDOWN)
	var middle := free.position.x + free.size.x * 0.5
	var floor_at := free.end.y - 0.03
	var offset := Vector2(-(middle - 0.5) * seen * distance * aspect, (floor_at - 0.5) * seen * distance - 1.1)
	stage.frame_party(distance, offset, clampf((count - 1) / 4.0, 0.0, 1.0))
	var drawn := DRAWN_IN if count > 1 else 1.0
	var step := 1.0 - exp(-get_process_delta_time() * 6.0) if Settings.values.menu_motion else 1.0
	stage.pedestal_width(lerpf(stage.pedestal_share(), drawn, step))


## The last seconds: the light comes up, the rings flare on every second and a ring of light runs out over the floor.
func _count(delta: float) -> void:
	var counting := countdown > 0.0
	var second := ceili(countdown) if counting else 0
	if second != _ticked:
		_ticked = second
		if second > 0 and Settings.values.menu_motion and Settings.values.flashes:
			_wave_age = 0.0
	var beat := 0.0
	if counting and Settings.values.menu_motion and Settings.values.flashes:
		var into := second - countdown  # 0 as a second begins, towards 1 as it ends
		beat = 1.4 * pow(1.0 - clampf(into, 0.0, 1.0), 3.0)
	_light.light_energy = lerpf(_light.light_energy, (1.0 + beat * 1.5) if counting else 0.0, 1.0 - exp(-delta * 5.0))
	for there: LobbyFigure in _figures.values():
		there.flare = beat
	var own_ready: bool = _members.has(_own) and _members[_own].ready
	stage.light_ring((1.0 + beat) if own_ready else LobbyFigure.DIM)
	_wave_age += delta
	_wave.visible = _wave_age < 0.9
	if _wave.visible:
		var grown := 0.6 + _wave_age * 5.0
		_wave.scale = Vector3(grown, 1.0, grown)
		_wave_glow.albedo_color = Color(UiStyle.spirit, 0.7 * (1.0 - _wave_age / 0.9))


func _write_names(view: Vector2) -> void:
	if names == null or stage.camera == null:
		return
	# As wide as a figure has room for, and inside the free part.
	var step := stage.camera.unproject_position(Vector3(1.15 * _spread(), 0.0, 0.0)).x \
		- stage.camera.unproject_position(Vector3.ZERO).x
	var wide := clampf(step * 0.98, 56.0, 150.0)
	var least := free.position.x * view.x + wide * 0.5
	var most := maxf(least, free.end.x * view.x - wide * 0.5)
	for peer: int in _members:
		var there: LobbyFigure = _figures.get(peer)
		var label: Label = _labels.get(peer)
		if label == null:
			label = HudStyle.label(14, 800, UiStyle.bone)
			label.name = "Name%d" % peer
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.clip_text = true
			names.add_child(label)
			_labels[peer] = label
		var own := peer == _own
		label.visible = own or (there != null and not there.going())
		if not label.visible:
			continue
		var head := stage.hero_top() if own else there.global_position + Vector3.UP * there.height
		var at := stage.camera.unproject_position(head)
		at.x = clampf(at.x, least, most)
		label.text = str(_members[peer].name).to_upper()
		label.size = Vector2(wide, label.get_combined_minimum_size().y)
		label.position = Vector2(at.x - wide * 0.5, at.y - label.size.y - 4.0)
		var def := Content.character(_members[peer].character)
		var color: Color = def.color.lightened(0.35) if def and _members[peer].ready else UiStyle.bone
		label.add_theme_color_override("font_color", color)
