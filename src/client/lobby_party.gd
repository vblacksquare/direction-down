class_name LobbyParty
extends Node3D
## The whole party on the lobby's stage, like a group photograph: this player's own hero (MenuStage) in front, the
## others behind their shoulders in rows that go up and back on steps of the same stone, each with its name at its
## feet. Told the lobby's rows (sync). A body is read on Godot's loader threads and built one a frame, so that nobody's
## joining holds the screen. Where the screen is narrow fewer figures stand: the rest are in the list only.

const SHOWN := 8
## With less of the screen free than this share, this many stand at most.
const NARROW := 0.3
const NARROW_SHOWN := 4
## Where the others stand: [share of half the free width to the side, row behind the own hero], taken in this order.
## Nobody of the near rows stands straight behind another: the second row looks between the own hero and the first,
## the middle of the third over their heads.
const PLACES := [[0.68, 1], [-0.68, 1], [-0.14, 3], [0.36, 2], [-0.36, 2], [0.76, 3], [-0.76, 3]]
## Four on the stage have places of their own, where all of them show whoever they are: the two at the sides a row up
## and farther out, the third above them. The camera stands this far off.
const FOUR_PLACES := [[0.8, 2], [-0.8, 2], [0.32, 3]]
const FOUR_AWAY := 8.4
## A walker is wide and low: it takes the first of these that is free, at an edge.
const WALKER_PLACES := [0, 1, 5, 6]
## Metres from one row to the next, away from the camera.
const ROW_DEEP := 1.3
## The camera's distance with two on the stage and with eight: the own hero stays most of the size it has alone.
const ALONE := 6.4
const PAIR := 7.0
const FULL := 8.2
## The top of the party stays below this share of the screen.
const TOP := 0.18
## A row stands this share of the screen above the one in front, at least and at most.
const LEAST_RISE := 0.065
const MOST_RISE := 0.13
## A hero's height, metres.
const TALL := 1.9
## How much the camera comes in over the last three seconds.
const PUSH := 0.08
## The pedestal's share of its width once others stand behind it.
const DRAWN_IN := 0.72
## The stage's camera looks down a little more on a party (MenuStage.frame_party's `high`).
const HIGH := 0.34
## The names of the rows behind are fainter.
const FAINT := [1.0, 1.0, 0.82, 0.66]
const STONE := Color(0.19, 0.22, 0.31)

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
## The places were last dealt for four or fewer.
var _few := true
var _figures: Dictionary = {}  # peer -> LobbyFigure
var _labels: Dictionary = {}  # peer -> Label
var _wanted: Dictionary = {}  # path -> true: asked of the loader
var _steps: Array[Callable] = []
var _prepared: Dictionary = {}  # path -> true: its first-build work is queued
var _held: Dictionary = {}  # path -> the scene, so that it and what was made of it stay
var _filled := false  # the first state is in: who comes now is shown coming
var _room := SHOWN
var _ticked := 0
var _light: OmniLight3D
var _wave: MeshInstance3D
var _wave_glow: StandardMaterial3D
var _wave_age := 10.0
var _steps_of_stone: Array[MeshInstance3D] = []  # one a row
var _tops := [0.0, 0.0, 0.0]  # where each step's top stands, metres
var _spots: Array = []  # where each of PLACES is now, in the stage's space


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
	_wave_glow.disable_fog = true
	_wave = MeshInstance3D.new()
	_wave.mesh = mesh
	_wave.material_override = _wave_glow
	_wave.position.y = 0.02
	_wave.visible = false
	add_child(_wave)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.04
	disc.height = 1.0
	disc.radial_segments = 96
	for row in 3:
		var stone := MeshInstance3D.new()
		stone.name = "Step%d" % (row + 1)
		stone.mesh = disc
		stone.material_override = Palette.level(STONE)
		stone.visible = false
		add_child(stone)
		_steps_of_stone.append(stone)


## The lobby's rows ([peer, name, character, ready, ...]), this player's peer and who wears what ({peer: skin}).
func sync(rows: Array, own: int, skins: Dictionary) -> void:
	_own = own
	var here := {}
	for row: Array in rows:
		var peer: int = row[0]
		here[peer] = true
		var member: Dictionary = _members.get(peer, {"place": -1})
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
	_seat()
	stage.stance(_members.has(own) and _members[own].ready and not aside)
	_match_figures()
	_filled = true


## The figure of `peer`, null while it is not built (or has none: the own hero is the stage's).
func figure(peer: int) -> LobbyFigure:
	return _figures.get(peer)


## Whether every figure that has a place stands there (tests and pictures wait for it).
func is_complete() -> bool:
	return _members.keys().all(func(peer: int) -> bool: return not _has_figure(peer) or _figures.has(peer))


## Gives everybody a place. In a full party places are kept, and who is new, or had to wait in the list, takes one that
## is free. In a party of four or fewer the three first places are dealt again as people come and go: the walkers have
## the sides, since behind them nobody else is seen.
func _seat() -> void:
	if _members.has(_own):
		_members[_own].place = -1
	var others := _members.keys().filter(func(peer: int) -> bool: return peer != _own)
	# Walkers before the others, and of each those who stand at a side before those who do not.
	others.sort_custom(func(a: int, b: int) -> bool: return _seat_order(a) < _seat_order(b))
	if others.size() > FOUR_PLACES.size():
		for peer: int in others:
			# The places of four are not those of a full party: all are dealt anew as it outgrows them.
			if _few:
				_members[peer].place = -1
		_few = false
		for peer: int in others:
			if int(_members[peer].place) < 0:
				_members[peer].place = _free_place(_is_walker(_members[peer].character))
		return
	_few = true
	var held: Array = others.map(func(peer: int) -> int: return int(_members[peer].place))
	var left: Array = [0, 1, 2]
	var waiting: Array = []
	# Who can stay at a side stays, and a walker takes a side from whoever has it; the rest fill what is left.
	for peer: int in others:
		var now := int(_members[peer].place)
		if now in [0, 1] and now in left:
			left.erase(now)
		elif _is_walker(_members[peer].character):
			var empty := left.filter(func(at: int) -> bool: return at < 2 and not at in held)
			_members[peer].place = left[0] if empty.is_empty() else empty[0]
			left.erase(_members[peer].place)
		else:
			waiting.append(peer)
	for peer: int in waiting:
		_members[peer].place = left.pop_front()


func _seat_order(peer: int) -> int:
	return (0 if _is_walker(_members[peer].character) else 2) + (0 if int(_members[peer].place) in [0, 1] else 1)


## The places of a party of this many.
func _places() -> Array:
	return FOUR_PLACES if _members.size() == FOUR_PLACES.size() + 1 else PLACES


## How a figure at `place` is turned: a little towards the middle.
func _turn(place: int) -> float:
	return MenuStage.REST_YAW + 0.45 * (0.5 if float(_places()[place][0]) > 0.0 else 1.5)


func _free_place(walker: bool) -> int:
	var taken := _members.values().map(func(m: Dictionary) -> int: return int(m.place))
	var wanted: Array = WALKER_PLACES + range(PLACES.size()) if walker else range(PLACES.size())
	for i: int in wanted:
		if not i in taken:
			return i
	return -1


static func _is_walker(character: String) -> bool:
	var def := Content.character(character)
	return def != null and not def.rig.is_empty()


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
		there.position = _spots[int(member.place)] if not _spots.is_empty() else Vector3.ZERO
		there.rotation.y = _turn(int(member.place))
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


func _process(delta: float) -> void:
	if stage == null:
		return
	var view := get_viewport().get_visible_rect().size
	var aspect := view.x / maxf(view.y, 1.0)
	var room := NARROW_SHOWN if free.size.x < NARROW else SHOWN
	if room != _room:
		_room = room
		_match_figures()
	visible = not aside
	if names:
		names.visible = not aside
	if aside:
		return
	_frame(delta, aspect)
	_build_next()
	var own_ready: bool = _members.has(_own) and _members[_own].ready
	if stage.stands_ready() != own_ready:  # the character selection had it at ease
		stage.stance(own_ready)
	_count(delta)
	_write_names(view)


## Stands the camera for as many as there are, puts the own hero in the middle of the free part, and the rows behind
## up to the top of it.
func _frame(delta: float, aspect: float) -> void:
	var count := 1
	var rows := 0
	for peer: int in _members:
		if _has_figure(peer):
			count += 1
			rows = maxi(rows, int(_places()[int(_members[peer].place)][1]))
	var distance := ALONE if count < 2 else lerpf(PAIR, FULL, (count - 2) / float(SHOWN - 2))
	if _members.size() == FOUR_PLACES.size() + 1:
		distance = FOUR_AWAY
	var high := 0.0 if count < 2 else HIGH
	var tan_half := tan(deg_to_rad(MenuStage.FOV * 0.5))
	var middle := free.position.x + free.size.x * 0.5
	var floor_at := free.end.y - 0.08  # the own name is written under its feet
	var basis := MenuStage.view_basis(high)
	var eye := MenuStage.view_eye(distance, high)
	var feet := Vector3(0.0, MenuStage.PEDESTAL_HEIGHT, 0.0)
	# Moved sideways and up in its own plane until the own feet are where they should be.
	var seen := basis.inverse() * (feet - eye)
	var wanted := Vector2((middle * 2.0 - 1.0) * tan_half * aspect, (1.0 - floor_at * 2.0) * tan_half) * -seen.z
	var offset := Vector2(seen.x - wanted.x, seen.y - wanted.y)
	eye += basis.x * offset.x + basis.y * offset.y
	_place_rows(delta, rows, distance, eye, basis, Vector2(tan_half * aspect, tan_half), floor_at)
	var close := distance
	if countdown > 0.0 and Settings.values.menu_motion:
		close *= 1.0 - PUSH * smoothstep(0.0, 1.0, 1.0 - countdown / Lobby.COUNTDOWN)
	stage.frame_party(close, offset, high)
	var step := 1.0 - exp(-delta * 6.0) if Settings.values.menu_motion else 1.0
	stage.pedestal_width(lerpf(stage.pedestal_share(), DRAWN_IN if count > 1 else 1.0, step))


## Where the places are in space, found from where they should be seen; the steps under them.
func _place_rows(delta: float, rows: int, distance: float, eye: Vector3, basis: Basis, half: Vector2,
		floor_at: float) -> void:
	var own_tall := TALL / (distance * half.y * 2.0)
	var deepest := maxi(rows, 1)
	var last_tall := own_tall * distance / (distance + ROW_DEEP * deepest)
	var climb := clampf(floor_at - TOP - last_tall, LEAST_RISE * deepest, MOST_RISE * deepest)
	var ease_by := 1.0 - exp(-delta * 4.0) if Settings.values.menu_motion else 1.0
	var middle := free.position.x + free.size.x * 0.5
	_spots.clear()
	var places := _places()
	for place: Array in places:
		var row: int = place[1]
		var on_screen := Vector2(middle + float(place[0]) * free.size.x * 0.5,
			floor_at - climb * minf(float(row) / deepest, 1.0))
		var ray := basis * Vector3((on_screen.x * 2.0 - 1.0) * half.x, (1.0 - on_screen.y * 2.0) * half.y, -1.0)
		var at := eye + ray * ((-ROW_DEEP * row - eye.z) / ray.z)
		at.y = maxf(at.y, MenuStage.PEDESTAL_HEIGHT)
		_spots.append(at)
	for row in _steps_of_stone.size():
		var used := row < rows
		var top: float = MenuStage.PEDESTAL_HEIGHT * 0.5
		if used:
			for i in places.size():
				if int(places[i][1]) == row + 1:
					top = (_spots[i] as Vector3).y
					break
		_tops[row] = lerpf(_tops[row], top, ease_by)
		var stone := _steps_of_stone[row]
		stone.visible = used
		var z := -ROW_DEEP * (row + 1)
		var wide := free.size.x * half.x * (eye.z - z) * 1.15
		var tall: float = _tops[row] + 0.2
		stone.scale = Vector3(wide, tall, wide * 0.55)
		stone.position = Vector3((_spots[0].x + _spots[1].x) * 0.5 if row == 0 else 0.0, _tops[row] - tall * 0.5,
			z + 0.7 - wide * 0.55)
	for peer: int in _figures:
		var there: LobbyFigure = _figures[peer]
		if _members.has(peer):
			var place := int(_members[peer].place)
			there.position = there.position.lerp(_spots[place], ease_by)
			there.rotation.y = lerp_angle(there.rotation.y, _turn(place), ease_by)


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


## The names: at the feet in front, over the head in the rows behind, where feet are hidden. The front rows are
## written first; a name that would lie over another moves past it, away from the figure.
func _write_names(view: Vector2) -> void:
	if names == null or stage.camera == null:
		return
	var wide := clampf(free.size.x * view.x * 0.3, 60.0, 150.0)
	var least := free.position.x * view.x
	var most := free.end.x * view.x
	var order := _members.keys()
	order.sort_custom(func(a: int, b: int) -> bool: return _row(a) < _row(b))
	var written: Array[Rect2] = []
	for peer: int in order:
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
		var above := _row(peer) > 1
		# Under the front of its ring, or over its head.
		var at := stage.camera.unproject_position(Vector3(0.0, MenuStage.PEDESTAL_HEIGHT, 0.6) if own
			else there.head() if above else there.global_position + Vector3(0.0, 0.0, LobbyFigure.RING))
		label.text = str(_members[peer].name).to_upper()
		label.size = Vector2(wide, label.get_combined_minimum_size().y)
		var box := Rect2(Vector2(clampf(at.x - wide * 0.5, least, maxf(least, most - wide)),
			at.y - label.size.y if above else at.y), label.size)
		for other in written:
			if other.intersects(box):
				box.position.y = other.position.y - box.size.y if above else other.end.y
		box.position.y = maxf(box.position.y, free.position.y * view.y * 0.3)  # a low canvas keeps it on the screen
		written.append(box)
		label.position = box.position
		label.modulate.a = FAINT[_row(peer)]
		var def := Content.character(_members[peer].character)
		var color: Color = def.color.lightened(0.35) if def and _members[peer].ready else UiStyle.bone
		label.add_theme_color_override("font_color", color)


func _row(peer: int) -> int:
	var place := int(_members[peer].place)
	return 0 if place < 0 else int(_places()[place][1])
