class_name TideView
extends Node3D
## Client: the sea of a level that has a tide: a sheet of the level's water at the height of the tide, out to the
## horizon (the ground that stands higher hides it), and the words and the horn that announce it.

## Over the world, under the HUD.
const LAYER := 0
## The sheet reaches this far from the middle, metres (FarGround ends a little short of it), in this many squares a
## side.
const REACH := 6000.0
const CELLS := 8
## Seconds the words stay once the sea has turned.
const STAY := 5.0
## The ground the sea has left stays wet for a while: the mark it wets to comes down this fast, metres a second.
const DRYING := 0.03

var _tide: LevelTide
var _sheet: MeshInstance3D
var _ground: ShaderMaterial
var _mark := -1000.0
var _shown := ""
var _layer: CanvasLayer
var _box: VBoxContainer
var _title: Label
var _line: Label
var _since := 0.0
## The planet is left: no words and no horn.
var _away := false
var _horn: AudioStreamPlayer


## ground: the terrain's material, which the sea wets.
func setup(tide: LevelTide, water: Material, ground: Material = null) -> void:
	name = "Tide"
	_tide = tide
	_ground = ground as ShaderMaterial
	# A level joined while the sea is on its way still says so.
	_shown = "" if tide.phase == TideClock.WARNING else tide.phase
	_sheet = MeshInstance3D.new()
	_sheet.name = "Sea"
	_sheet.mesh = _make_sheet()
	_sheet.material_override = water
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)
	_layer = CanvasLayer.new()
	_layer.layer = LAYER
	add_child(_layer)
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.anchor_right = 1.0
	_box.anchor_top = 0.14
	_box.anchor_bottom = 0.14
	_box.visible = false
	_layer.add_child(_box)
	_title = PlanetTitle._edged(HudStyle.caption(44), 8)
	_box.add_child(_title)
	_line = PlanetTitle._edged(HudStyle.label(20, 500, Color(UiStyle.bone, 0.92)), 6)
	_box.add_child(_line)
	advance(0.0)


## Once a frame (Level.update_local), after the tide itself has been advanced.
## away: the planet is left (World.planet_left).
func advance(delta: float, away: bool = false) -> void:
	_away = away
	_layer.visible = not away
	if away and is_instance_valid(_horn):
		_horn.volume_linear = move_toward(_horn.volume_linear, 0.0, MatchClock.real_delta(delta))
	_sheet.position.y = _tide.height
	_mark = maxf(_tide.height, _mark - delta * DRYING)
	if _ground:
		_ground.set_shader_parameter("sea_mark", _mark)
	if _tide.phase != _shown:
		_shown = _tide.phase
		_announce(_shown)
	if not _box.visible:
		return
	_since += delta
	if _shown == TideClock.WARNING:
		_line.text = tr("TIDE_WARNING_LINE") % ceili(_tide.left)
		_box.modulate.a = smoothstep(0.0, 0.6, _since)
	else:
		_box.modulate.a = 1.0 - smoothstep(STAY, STAY + 1.2, _since)
		_box.visible = _since < STAY + 1.2


## The words on screen now, "" for none.
func words() -> String:
	return _title.text if _box.visible and not _away else ""


## Keeps the words, while there are any, no higher than `top` (screen units) and says where what comes after them in
## the column at the top of the screen may begin: the HUD's bars stand above them, its messages under them.
func under(top: float) -> float:
	# (Out of the tree while the next planet is built, and the HUD still asks.)
	if not _box.visible or _away or not _box.is_inside_tree():
		return top
	var usual := _box.anchor_top * _box.get_viewport_rect().size.y
	var down := maxf(top - usual, 0.0)
	_box.offset_top = down
	_box.offset_bottom = down
	return usual + down + _box.get_combined_minimum_size().y + 6.0


func _announce(phase: String) -> void:
	_since = 0.0
	_box.modulate.a = 1.0
	match phase:
		TideClock.WARNING:
			_say("TIDE_WARNING", tr("TIDE_WARNING_LINE") % ceili(_tide.left))
			_sound_horn()
		TideClock.RISING:
			_say("TIDE_RISING", tr("TIDE_RISING_LINE") % roundi((1.0 - float(_tide.clock.rules.slow)) * 100.0))
			# A sea that was called comes without a warning: the horn is its only one.
			if not _tide.called.is_empty():
				_sound_horn()
		TideClock.FALLING:
			_say("TIDE_FALLING", tr("TIDE_FALLING_LINE"))
		_:
			if phase == TideClock.LOW:
				_box.visible = false


func _sound_horn() -> void:
	if not _away:
		_horn = Sfx.play("tide_horn")


func _say(key: String, line: String) -> void:
	_title.text = tr(key)
	_line.text = line
	_box.visible = true


## A flat grid; the vertex colour of the water shader says that nothing flows and, by its alpha, that this is the sea.
static func _make_sheet() -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var still := Color(0.5, 0.5, 0.0, 0.0)
	var step := REACH * 2.0 / CELLS
	for j in CELLS:
		for i in CELLS:
			var x := -REACH + i * step
			var z := -REACH + j * step
			verts.append_array(PackedVector3Array([Vector3(x, 0, z), Vector3(x + step, 0, z), Vector3(x + step, 0, z + step),
				Vector3(x, 0, z), Vector3(x + step, 0, z + step), Vector3(x, 0, z + step)]))
			for k in 6:
				cols.append(still)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
