class_name RunEntrance
extends Node3D
## Client: the way into a match, between the level being built and the hero being in it. Behind the loading screen
## everything the match will need is loaded and drawn once (EffectWarmup), and the view turns once round, so that every
## side of the level has been drawn too. When the frames run evenly `loaded` is emitted and the screen goes (World):
## the world lies there by itself for a moment. Then `finished` is emitted, the server is told, and the hero comes into
## being. It goes when the hero's own camera takes over (World).

signal loaded
signal finished

## The loading is over once nothing is being prepared and this many frames in a row took no longer than STEADY seconds,
## or, on a computer that never gets there, after LOAD_MOST seconds.
const STEADY_FRAMES := 12
const STEADY := 0.05
const LOAD_LEAST := 1.2
const LOAD_MOST := 15.0
const LONGEST := 0.25
## Seconds the world is seen without anybody in it, the fading of the loading screen among them.
const CALM := 2.5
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
## What the world is seen with; the hero's own camera takes over from it (CameraArm.come_from).
var camera: Camera3D
var _pivot: Node3D
var _time := 0.0  # in this phase
var _steady := 0


## Looks at the first level while it is still being built, from above where the heroes will appear, turning: behind
## the loading screen. What is built is so drawn as it comes, and the renderer makes what it needs for that a few things
## at a time, not for a whole level in the first frame of the way in. Freed once that has its camera.
class Eye:
	extends Node3D
	const AT := Vector3(0.0, 30.0, 24.0)
	const DOWN := -0.6
	## Seconds it takes to turn once round.
	const ROUND := 1.5

	func _ready() -> void:
		name = "LoadingEye"
		var camera := Camera3D.new()
		camera.fov = RunEntrance.FOV
		camera.far = Level.CAMERA_FAR
		camera.position = AT
		camera.rotation.x = DOWN
		add_child(camera)
		camera.current = true

	func _process(delta: float) -> void:
		rotation.y += TAU / ROUND * minf(delta, RunEntrance.LONGEST)


## warmup: what is being prepared; it frees itself when it is done.
func setup(world: World, warmup: EffectWarmup) -> void:
	name = "RunEntrance"
	_world = world
	_warmup = warmup
	_pivot = Node3D.new()
	add_child(_pivot)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.far = Level.CAMERA_FAR
	camera.position = EYE
	camera.rotation.x = TILT
	_pivot.add_child(camera)
	camera.current = true


func _ready() -> void:
	var at := _world.level.spawn_rect.get_center() if _world.level else Vector2.ZERO
	var ground := _world.level.height_at(at.x, at.y) if _world.level else 0.0
	_pivot.position = Vector3(at.x, ground, at.y)


func _process(delta: float) -> void:
	Perf.step("run entrance")
	# The frame that built the level lasts for seconds: they do not count.
	_time += minf(delta, LONGEST)
	match phase:
		Phase.LOADING:
			_steady = _steady + 1 if delta <= STEADY else 0
			_pivot.rotation.y = TAU * minf(_time / LOAD_LEAST, 1.0)
			if _loaded() or _time > LOAD_MOST:
				_go_to(Phase.CALM)
				loaded.emit()
		Phase.CALM:
			_pivot.rotation.y += DRIFT * delta
			if _time >= CALM:
				_go_to(Phase.DONE)
				finished.emit()
		Phase.DONE:
			_pivot.rotation.y += DRIFT * delta
	Perf.step()


## Where the world is looked at from: the level's air follows it.
func place() -> Vector3:
	return _pivot.position


func _loaded() -> bool:
	return _time >= LOAD_LEAST and _steady >= STEADY_FRAMES and not is_instance_valid(_warmup)


func _go_to(next: Phase) -> void:
	phase = next
	_time = 0.0
