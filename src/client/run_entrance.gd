class_name RunEntrance
extends Node3D
## Client: the way into a match, between the level being built and the hero being in it. Behind a dark screen everything
## the match will need is loaded and drawn once (EffectWarmup), and the view turns once round, so that every side of the
## level has been drawn too. When the frames run evenly the screen fades: the world lies there by itself for a moment.
## Then `finished` is emitted, the server is told, and the hero comes into being. It goes when the hero's own camera
## takes over (World).

signal finished

## The loading is over once nothing is being prepared and this many frames in a row took no longer than STEADY seconds,
## or, on a computer that never gets there, after LOAD_MOST seconds.
const STEADY_FRAMES := 12
const STEADY := 0.05
const LOAD_LEAST := 1.2
const LOAD_MOST := 15.0
const LONGEST := 0.25
## Seconds the world is seen without anybody in it, and how many of them the dark screen takes to fade.
const CALM := 2.5
const FADE := 0.8
## The view: over the place where the heroes appear, this high and this far from its middle, metres, slightly down.
const EYE := Vector3(0.0, 4.2, 9.0)
const TILT := -0.12
## It drifts round by this much a second while the world is calm, radians.
const DRIFT := 0.035
const FOV := 70.0

enum Phase { LOADING, CALM, DONE }

var phase := Phase.LOADING
var _world: World
var _warmup: EffectWarmup
var _pivot: Node3D
var _screen: ColorRect
var _layer: CanvasLayer
var _time := 0.0  # in this phase
var _steady := 0


## warmup: what is being prepared; it frees itself when it is done.
func setup(world: World, warmup: EffectWarmup) -> void:
	name = "RunEntrance"
	_world = world
	_warmup = warmup
	_pivot = Node3D.new()
	add_child(_pivot)
	var camera := Camera3D.new()
	camera.fov = FOV
	camera.far = Level.CAMERA_FAR
	camera.position = EYE
	camera.rotation.x = TILT
	_pivot.add_child(camera)
	camera.current = true
	_layer = CanvasLayer.new()
	_layer.layer = 5  # over the HUD, under the in-game menu
	add_child(_layer)
	_screen = ColorRect.new()
	_screen.color = Ink.INK
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_screen)
	var text := HudStyle.caption(26)
	text.text = tr("LOADING_WORLD")
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(text)


func _ready() -> void:
	var at := _world.level.spawn_rect.get_center() if _world.level else Vector2.ZERO
	var ground := _world.level.height_at(at.x, at.y) if _world.level else 0.0
	_pivot.position = Vector3(at.x, ground, at.y)


func _process(delta: float) -> void:
	# The frame that built the level lasts for seconds: they do not count.
	_time += minf(delta, LONGEST)
	match phase:
		Phase.LOADING:
			_steady = _steady + 1 if delta <= STEADY else 0
			_pivot.rotation.y = TAU * minf(_time / LOAD_LEAST, 1.0)
			if _loaded() or _time > LOAD_MOST:
				_go_to(Phase.CALM)
		Phase.CALM:
			_pivot.rotation.y += DRIFT * delta
			_screen.modulate.a = 1.0 - smoothstep(0.0, FADE, _time)
			_screen.visible = _time < FADE
			if _time >= CALM:
				_go_to(Phase.DONE)
				finished.emit()
		Phase.DONE:
			_pivot.rotation.y += DRIFT * delta


## Where the world is looked at from: the level's air follows it.
func place() -> Vector3:
	return _pivot.position


func _loaded() -> bool:
	return _time >= LOAD_LEAST and _steady >= STEADY_FRAMES and not is_instance_valid(_warmup)


func _go_to(next: Phase) -> void:
	phase = next
	_time = 0.0
