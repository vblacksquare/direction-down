extends Node
## How Toll dies (mods/core/toll_bloom.gd): he goes to dust in the shader of his own surfaces, the skull lies on the ground,
## the flower opens in it, and raised he is as he was. And the last look at it (Farewell) that the cameras wait for. Exits
## with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/toll_bloom.gd

const Bloom := preload("res://mods/core/toll_bloom.gd")
const STEP := 1.0 / 60.0

var _failed := 0
var _player: Player
var _model: Node3D
var _bloom: Node3D
var _painted: Dictionary = {}  # [mesh, surface] -> the material he wears alive


func _ready() -> void:
	Mods.load_all("client")
	_check_dust()
	_check_farewell()
	_model = Models.player(Palette.solid(Palette.PLAYER_BODY), Palette.glow(Palette.PLAYER_NEON, 2.5), Models.path_of("toll"))
	add_child(_model)
	_player = Player.new()  # only what the look reads of him
	_player.visual = _model
	_bloom = Bloom.new()
	_bloom.player = _player
	_model.add_child(_bloom)
	_bloom.set_process(false)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("painted"):
			for i in mi.mesh.get_surface_count():
				_painted[[mi, i]] = mi.get_surface_override_material(i)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_death()
	_check_raised()
	_check_raised_early()
	_check_skipped()
	_player.free()
	print("[test] toll_bloom: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## The shader is made out of the game's by putting lines into it: each has to have found its place.
func _check_dust() -> void:
	var code := Bloom.dust().code
	for part: String in [Bloom.GOING, Bloom.GOING_VERTEX, Bloom.GOING_FRAGMENT, "ashen);", "* lip *", "cull_disabled"]:
		_check("the dust has its part in the shader: " + part.strip_edges().left(24), code.count(part), 1)


func _check_farewell() -> void:
	var look := Farewell.new(6.0)
	look.at = Vector3(0, 0, -5)
	look.eye = Vector3(0, 1, -3)
	var from := Transform3D(Basis.IDENTITY, Vector3(0, 3, 4))
	_check("the camera stays at first", look.view(from).is_equal_approx(from), true)
	_check("... is there at once without motion", look.view(from, true).origin.is_equal_approx(look.eye), true)
	look.time = 5.0
	var seen := look.view(from)
	_check("... and gets there", seen.origin.is_equal_approx(look.eye), true)
	_check("... looking at it", (-seen.basis.z).angle_to(look.at - look.eye) < 0.01, true)
	_check("it is not over yet", look.over(), false)
	look.time = 6.0
	_check("and then it is", look.over(), true)
	# The rise over a lost run waits for it.
	look.time = 5.0
	var stands := Camera3D.new()
	add_child(stands)
	var rise := EndingWorld.new(null, stands, Vector3.ZERO)
	add_child(rise)
	rise.farewell = look
	rise.advance(1.0, 0.0)
	_check("the rise waits", rise.time, 0.0)
	_check("... at what there is to see", rise.camera.global_position.is_equal_approx(look.eye), true)
	look.time = 7.0
	rise.advance(0.0, 0.0)
	_check("... and begins from there", rise.camera.global_position.distance_to(look.eye) < 0.01, true)
	rise.advance(1.0, 0.0)
	_check("... upwards", rise.camera.global_position.y > look.eye.y + 0.5, true)
	rise.queue_free()
	stands.queue_free()


func _advance(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		_bloom._process(STEP)


func _worn_as_ever() -> bool:
	return _painted.keys().all(func(at: Array) -> bool: return at[0].get_surface_override_material(at[1]) == _painted[at])


func _check_death() -> void:
	_check("his own surfaces are found", _painted.size(), 3)
	_player.alive = false
	_advance(0.5)
	_check("he falls first, whole", _worn_as_ever(), true)
	_check("there is something to see", _player.farewell != null, true)
	_advance(1.5)
	_check("then he goes to dust", _painted.keys().all(func(at: Array) -> bool:
		return (at[0].get_surface_override_material(at[1]) as ShaderMaterial).shader == Bloom.dust()), true)
	_advance(2.5)
	var skull := _bloom._skull as MeshInstance3D
	_check("the skull is left", skull != null and skull.visible, true)
	var lowest := INF
	for p: Vector3 in skull.mesh.get_faces():
		lowest = minf(lowest, (skull.global_transform * p).y)
	_check("... on the ground, a little in it", lowest < 0.0 and lowest > -0.05, true, lowest)
	_advance(4.5)
	_check("the flower is open", _bloom._petals.get_shader_parameter("open"), 1.0)
	_check("... over the skull", _bloom._flower.global_position.y > skull.global_position.y + 0.3, true)
	_check("he is all dust", (_painted.keys()[0][0].get_surface_override_material(_painted.keys()[0][1]) as ShaderMaterial).get_shader_parameter("gone"), 1.0)
	_advance(2.0)
	_check("one has seen it", _player.farewell.over(), true)


func _check_raised() -> void:
	_player.alive = true
	_advance(0.1)
	_check("raised: the last look is over", _player.farewell == null, true)
	_check("... he is still gathering", _worn_as_ever(), false)
	_advance(1.5)
	_check("... and whole again", _worn_as_ever(), true)
	_check("... no skull left", _bloom._skull == null, true)


## Raised before he was dust, and dying again while he gathers.
func _check_raised_early() -> void:
	_player.alive = false
	_advance(0.4)
	_player.alive = true
	_advance(0.05)
	_check("raised at once he never was dust", _worn_as_ever(), true)
	_player.alive = false
	_advance(4.0)
	_player.alive = true
	_advance(0.3)
	_player.alive = false
	_advance(6.0)
	_check("he can die while he gathers", _bloom._skull != null and _bloom._skull.visible, true)
	_player.alive = true
	_advance(2.0)
	_check("... and be whole after it", _worn_as_ever(), true)


## A press ends the last look for good, also while the skull still falls.
func _check_skipped() -> void:
	_player.alive = false
	_advance(1.0)
	_player.farewell.time = _player.farewell.length  # as Spectator.cycle does
	_advance(6.0)
	_check("skipped, it stays over", _player.farewell.over(), true)
	_check("... and he dies all the same", _bloom._skull != null and _bloom._skull.visible, true)
	_player.alive = true
	_advance(2.0)


func _check(what: String, got: Variant, wanted: Variant, seen: Variant = null) -> void:
	if got != wanted:
		_failed += 1
		printerr("[test] FAILED %s: %s, not %s%s" % [what, got, wanted, "" if seen == null else " (%s)" % seen])
