extends Node
## Hex is built smaller than a hero (CharacterDef.size): what it collides with, is hit by, aims from, wears its
## name over and is drawn as shrinks, in a match and on the menu's pedestal; its reach does not. What makes a body grow
## (the stat, World.set_body) goes on top. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/hex_size.gd

const DT := 1.0 / 60.0
const SIZE := 0.595

var _world: World
var _player: Player
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_player = _world._join_player(1, "Anna", "")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	await _run()
	print("[test] hex_size: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _run() -> void:
	_check("Hex is built smaller", (Content.characters["hex"] as CharacterDef).size, SIZE)
	var hero := _as("")
	_check("an ordinary hero is not", [hero.size, hero.capsule], [1.0, [0.4, 1.8]])
	var walker := _as("hex")
	_check("its size", [walker.size, walker.growth], [SIZE, 1.0])
	_check("... what it collides with", walker.capsule, [0.4 * SIZE, SIZE], 0.001)
	_check("... where it aims from: its camera's height up", walker.eye, 1.6 * SIZE + 0.3, 0.001)
	_check("... how big it is to what hits it", _world.size_of_player(1), SIZE, 0.0001)
	_check("... its camera farther off than anyone's", [hero.camera, walker.camera], [3.5, 3.73], 0.01)
	_check("... and only its camera is raised", Content.characters.values().filter(
		func(c: CharacterDef) -> bool: return c.camera_height != 0.0).map(func(c: CharacterDef) -> String: return c.id), ["hex"])
	_check("... an ordinary hero aims from where it did", hero.eye, 1.6, 0.001)
	_check("... and others' cameras hang where they did", ["", "ruda", "navij", "toll"].map(_back), [3.5, 3.5, 3.5, 3.5])
	var def: CharacterDef = Content.characters["hex"]
	var own := def.camera
	def.camera = 0.0
	_check("... which without a distance of its own would be a little closer", _as("hex").camera, 3.5 * lerpf(1.0, SIZE, 0.5), 0.01)
	def.camera = own
	_check("its blows reach as far as anyone's", walker.reach, hero.reach)
	_check("... and it hits as hard, as fast and as far", walker.stats, _plain_stats("hex"))

	_player.stat_overrides = {"size_pct": 50.0}
	var grown := _as("hex")
	_check("what makes it grow goes on top", [grown.size, grown.growth], [SIZE * 1.5, 1.5], 0.01)
	_check("... and its reach with it", [walker.reach, grown.reach], [[true, false], [true, true]])
	_check("... and its camera follows that in full", grown.camera, walker.camera * 1.5, 0.05)
	_check("... its height too", grown.eye, walker.eye * 1.5, 0.02)
	_player.stat_overrides = {}

	await _check_drawn()


## What one of this character measures: the body and what it reaches.
func _as(character: String) -> Dictionary:
	_world.set_character(_player, character)
	_player.recompute_stats()
	_player.teleport(_world.level.player_spawn_point(_world.rng))
	_player.yaw = 0.0
	_player._simulate([0, 0.0, 0.0, 0.0, 0.0, 0, [], 0], DT)
	_world.enemies.clear()
	# An enemy just within a blow of 3 m, and one just past it.
	var reached: Array = []
	for away: float in [2.6, 3.9]:
		var i := _world.enemies.spawn("spider", _player.position + Vector3(0.0, 0.0, -away), {}, 1.0)
		reached.append(i in _world.melee_targets(_player, 3.0, 45.0))
		_world.enemies.clear()
	if _player.camera_rig == null:
		_player.is_local = true
		_player._build_camera()
		_player.is_local = false
	_player._update_camera(10.0)
	return {"size": _player.size_scale(), "growth": _player.growth(),
		"capsule": [snappedf(_player._capsule.radius, 0.001), snappedf(_player._capsule.height, 0.001)],
		"eye": snappedf(_player.eye().y - _player.position.y, 0.001), "reach": reached,
		"camera": _player.camera_rig.length, "stats": _player.stats.duplicate()}


func _plain_stats(character: String) -> Dictionary:
	var def: CharacterDef = Content.characters[character]
	return StatBlock.compute(def.stats, _player.items)


## The camera distance the definition of this character gives, metres.
func _back(character: String) -> float:
	_world.set_character(_player, character)
	_player.recompute_stats()
	return snappedf(_player.camera_back(), 0.01)


## The model in a match and on the pedestal.
func _check_drawn() -> void:
	_world.set_character(_player, "hex")
	_player.recompute_stats()
	_player._build_visual()
	_player.visual.global_position = _player.position
	for i in 90:
		_player._pose(DT)
		_player._lie(DT)
	var rig := _player.rig
	_check("it has a rig", rig != null, true)
	_check("in a match it is drawn that big", rig.size_scale(), SIZE, 0.0001)
	var model: Node3D = rig.get_parent()
	_check("... body and legs", [_scale_of(model, "Body"), _scale_of(model, "Leg_L1_Thigh")], [SIZE, SIZE], 0.001)
	_check("... its name just over it", _player._tag.position.y, Player.TAG_HEIGHT * SIZE, 0.01)
	var stage := MenuStage.new()
	add_child(stage)
	stage.show_character("hex")
	for i in 90:
		stage._process(DT)
	_check("on the pedestal too", _scale_of(stage.hero, "Body"), SIZE, 0.001)
	stage.dress(null)
	stage.show_character("")
	stage._process(DT)
	_check("... and the next hero there is his own size", snappedf(stage.hero.scale.y, 0.001), 1.0)
	stage.queue_free()
	await get_tree().process_frame


func _scale_of(model: Node3D, part: String) -> float:
	return snappedf((model.find_child(part, true, false) as Node3D).global_basis.get_scale().y, 0.001)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0 and got is Array:
		ok = (got as Array).size() == want.size() and range(want.size()).all(
			func(i: int) -> bool: return absf(float(got[i]) - float(want[i])) <= tolerance)
	elif tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, str(got).left(120), str(want).left(120)])
	if not ok:
		_failed += 1
