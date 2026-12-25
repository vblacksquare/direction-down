extends ModBase
## Example mod: a trial seen from above. The camera hangs over the hero, who aims at the ground under the cursor (or
## where a gamepad's right stick points); the run opens with a short scene and a question; the camera's height is an
## option on the lobby's card.

const MODE := "example_topdown"
## Degrees the camera looks down from the horizon.
const TILT := 65.0


func _mod_init() -> void:
	api.setting({"id": "height", "type": "number", "min": 10, "max": 24, "step": 1, "default": 16, "server": true})
	api.mode({"id": MODE, "options": ["height"], "hooks": {
		"camera.update": _from_above, "run.started": _open, "scene.choice": _answer,
	}})


## Client, every frame.
func _from_above(ctx: Dictionary) -> void:
	var height := float(api.setting_value("height"))
	var back := height / tan(deg_to_rad(TILT))
	var at: Vector3 = ctx.at
	ctx.transform = Transform3D(Basis.IDENTITY, at + Vector3(0.0, height, back)).looking_at(at, Vector3.UP)
	ctx.fov = 50.0
	ctx.aim_cursor = true
	# The mouse points instead of turning. The game gives it back by itself at the end of the run.
	(ctx.world as World).capture_input(MODE, {"look": true, "cursor": true})


## Server: the first tick of a run.
func _open(ctx: Dictionary) -> void:
	var world: World = ctx.world
	if ctx.resumed or world.alive_player_targets().is_empty():
		return
	# Each is [peer id, where it stands].
	var here: Vector3 = world.alive_player_targets()[0][1]
	world.play_scene([
		{"camera": {"at": here + Vector3(14.0, 22.0, 18.0), "look": here}, "fov": 55.0},
		{"camera": {"at": here + Vector3(0.0, 9.0, 7.0), "look": here}, "move": 2.5, "time": 2.5},
		{"speaker": "EXAMPLE_TOPDOWN_GUIDE", "text": "EXAMPLE_TOPDOWN_LINE"},
		{"speaker": "EXAMPLE_TOPDOWN_GUIDE", "text": "EXAMPLE_TOPDOWN_ASK", "choices": [
			{"id": "near", "text": "EXAMPLE_TOPDOWN_NEAR"}, {"id": "far", "text": "EXAMPLE_TOPDOWN_FAR"}]},
	], null, {"id": MODE})


## Server: the answer of one of those watching; the last one decides for everybody.
func _answer(ctx: Dictionary) -> void:
	if ctx.name == MODE:
		api.set_setting("height", 12 if ctx.choice == "near" else 20)
