extends Node
## The harmless life round the player: the base game's kinds and their models (small, muted), what there is as the
## run goes on, and AmbientLife on a built level: creatures on the ground, out of the water, fleeing from whoever
## comes near, nothing new in a fight, fewer on a spent planet, plants making way for bodies, nothing at all in
## the low preset; a mod's kinds and hook. Prints what it costs a frame. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/ambient_life.gd

const STEP := 1.0 / 30.0
const LIVING: Array[String] = ["shellback", "hopper", "duskmoth", "farwing", "spores", "midges"]


## What AmbientLife reads of a World.
class FakeWorld extends Node:
	var paused := false
	var loading_level := false
	var difficulty := 1.0
	var run_time := 0.0
	var level: Level
	var player := Node3D.new()
	var players := {}
	var enemy_view := FakeEnemies.new()
	var boss_view = null
	var soundscape = null

	func in_flight() -> bool:
		return false

	func _init() -> void:
		add_child(player)
		players[1] = player

	func view_player() -> Node3D:
		return player


class FakeEnemies extends RefCounted:
	var cur: Dictionary = {}

	func radius_of(_slot: int) -> float:
		return 0.5

	func crowded() -> bool:
		return false


## The kills of the run are counted by the soundscape.
class FakeScape extends RefCounted:
	var kills := 500


var _frames := 0
var _failed := 0
var _world: FakeWorld
var _life: AmbientLife


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("client")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	set_physics_process(false)
	_check("the base game has no problems", Mods.problems, [])
	Settings.values = Settings.defaults()
	_check_definitions()
	await _check_level()
	_check_mods()
	print("[test] ambient_life: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_definitions() -> void:
	var kinds := {}
	var wrong: Array = []
	for def: LifeDef in Content.ambient_life.values():
		kinds[def.kind] = true
		var mesh := AmbientLife._mesh(def.model)
		if mesh == null:
			wrong.append(def.id + ": no mesh")
			continue
		var long := mesh.get_aabb().get_longest_axis_size() * def.size.y
		if def.kind != LifeDef.FLOCK and long > 0.45:
			wrong.append("%s: %.2f m is too big to be harmless" % [def.id, long])
		var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if colors.is_empty():
			wrong.append(def.id + ": no vertex colours")
		for c in colors:
			var shown := Color(c.r * def.color.r, c.g * def.color.g, c.b * def.color.b).linear_to_srgb()
			if shown.s > 0.62 and shown.v > 0.55:
				wrong.append("%s: too bright a colour %s" % [def.id, shown])
				break
		if def.glow > 0.4:
			wrong.append(def.id + ": glows like a pickup")
		for place in def.places:
			if place not in AmbienceDef.PLACES:
				wrong.append(def.id + ": " + place)
	_check("every kind has its small muted model", wrong, [])
	_check("every kind of life is in the game", LifeDef.KINDS.filter(func(k: String) -> bool: return not kinds.has(k)), [])
	var rarer := LIVING.filter(func(id: String) -> bool:
		var def: LifeDef = Content.ambient_life[id]
		return def.share(1.0) < def.share(0.5) and def.share(0.5) < def.share(0.0) and def.share(1.0) <= 0.4)
	_check("the living are fewer as the planet is spent", rarer, LIVING)
	var ash: LifeDef = Content.ambient_life["ash"]
	_check("... and more ash is in the air", ash.share(1.0) > ash.share(0.0) * 3.0, true)
	var moth: LifeDef = Content.ambient_life["duskmoth"]
	_check("no moths in the rain", [moth.belongs("", [], "clear", 1.0), moth.belongs("", [], "rain", 1.0)], [true, false])
	_check("a planet names its own", [moth.belongs("x", ["ash"], "clear", 1.0), ash.belongs("x", ["ash"], "clear", 1.0)],
		[false, true])


func _check_level() -> void:
	Graphics.force_renderer = true
	var level := Level.new()
	add_child(level)
	await level.build(12345, true)
	_check("on by default", AmbientLife.enabled(), true)
	_world = FakeWorld.new()
	_world.level = level
	add_child(_world)
	var at := _spot(level)
	_world.player.position = at
	level.fill_scatter(at)
	_life = AmbientLife.new(_world, 5)
	add_child(_life)
	_life.set_process(false)
	# Whatever this run's sky does: fair weather.
	var fair := func(ctx: Dictionary) -> void:
		ctx.weather = "clear"
	Hooks.on("ambient_life.update", fair)
	_run(20.0)
	print("  at the start: %s" % _counts())
	var short: Array = ["shellback", "hopper", "duskmoth", "farwing", "spores", "leaves", "ash"].filter(
		func(id: String) -> bool: return _life.count_of(id) == 0)
	_check("they come out round the player", short, [])
	_check("ground creatures stand on the ground, out of the water", _misplaced("shellback", level), 0)

	# Someone comes upon a beetle.
	var herd: AmbientLife.Herd = _life.herds["shellback"]
	var beetle: AmbientLife.Being = herd.beings[0]
	var was := beetle.at
	_world.enemy_view.cur[0] = [0, 0, beetle.at + Vector3(1.0, 0.0, 0.0)]
	_run(0.4)
	_check("it flees from whoever comes near", beetle.state, AmbientLife.State.FLEE)
	_run(0.6)
	_check("... away from them", beetle.at.distance_to(_world.enemy_view.cur[0][2]) > was.distance_to(_world.enemy_view.cur[0][2]), true)
	_run(3.0)
	_check("... and is gone into the ground", herd.beings.has(beetle), false)
	var near := herd.beings.filter(func(b: AmbientLife.Being) -> bool:
		return b.state == AmbientLife.State.REST and b.at.distance_to(_world.enemy_view.cur[0][2]) < herd.def.flee - 1.0)
	_check("nothing rests near an enemy", near.size(), 0)

	# A fight: nothing new comes out.
	for i in 5:
		_world.enemy_view.cur[i] = [0, 0, at + Vector3(i - 2.0, 0.0, 3.0)]
	_life.clear()
	_run(10.0)
	_check("in a fight nothing new comes out", [_life.fighting, _life.count_of("shellback"), _life.count_of("duskmoth")],
		[true, 0, 0])
	_check("plants make way for the player and the enemies", PlantBend.count(), 6)
	var grass: ShaderMaterial = level._scatter._materials["grass0"]
	_check("... the grass is told of them", [grass.get_shader_parameter("bend_count"),
		(grass.get_shader_parameter("bend_bodies") as PackedVector4Array).size()], [6, PlantBend.MAX])
	for i in 300:
		_world.enemy_view.cur[i] = [0, 0, at + Vector3(sin(i) * (2.0 + i * 0.05), 0.0, cos(i) * (2.0 + i * 0.05))]
	_run(1.0)
	_check("... no more than the shaders take", PlantBend.count(), PlantBend.MAX)
	var started := Time.get_ticks_usec()
	_run(10.0)
	print("  a frame with 300 enemies: %.3f ms" % ((Time.get_ticks_usec() - started) / 300.0 / 1000.0))
	_world.enemy_view.cur.clear()

	_life.clear()
	_run(30.0)
	var fresh := _living()
	_world.difficulty = 5.0
	_world.soundscape = FakeScape.new()
	_life.clear()
	_run(30.0)
	print("  on a spent planet: %s" % _counts())
	_check("far fewer on a spent planet", _living() < fresh * 0.45, true)
	_world.difficulty = 1.0
	_world.soundscape = null
	_run(30.0)
	print("  fresh again: %s" % _counts())
	started = Time.get_ticks_usec()
	_run(20.0)
	print("  a frame in the open with all of it out: %.3f ms" % ((Time.get_ticks_usec() - started) / 600.0 / 1000.0))

	var moved := at + Vector3(20.0, 0.0, 20.0)
	moved.y = level.layout.terrain_at(moved.x, moved.z)
	_world.player.position = moved
	level.fill_scatter(moved)
	_run(20.0)
	var far := 0
	for id: String in ["shellback", "hopper", "duskmoth"]:
		for b: AmbientLife.Being in _life.herds[id].beings:
			far += 1 if b.at.distance_to(moved) > AmbientLife.FORGET + 3.0 else 0
	_check("they stay round the player as he goes", far, 0)

	Settings.set_preset("low")
	_run(1.0)
	_check("nothing in the low preset", [_life.herds.size(), PlantBend.count(), _life.get_child_count() > 0 and not
		_life.get_child(0).is_queued_for_deletion()], [0, 0, false])
	Settings.set_preset("high")
	_run(5.0)
	_check("... and back", _living() > 0, true)
	Hooks.off("ambient_life.update", fair)
	_life.free()
	_check("plants stand up again when the match is over", PlantBend.count(), 0)
	level.free()
	_world.free()
	Graphics.force_renderer = false


## Open ground with tall growth round about, far from the water.
func _spot(level: Level) -> Vector3:
	var places := AmbiencePlaces.new(level)
	var half := int(level.map_half) - 50
	var best := Vector3.ZERO
	var score := -1.0
	for x in range(-half, half, 9):
		for z in range(-half, half, 9):
			var p := Vector3(x, level.layout.terrain_at(x, z), z)
			if level.layout.is_water(x, z):
				continue
			var near: Dictionary = places.around(p, p + Vector3.UP * 1.6)
			var got := float(near.growth) + 0.3 * float(near.open) - float(near.water)
			if got > score:
				score = got
				best = p
	return best


func _run(seconds: float) -> void:
	for i in int(seconds / STEP):
		_world.run_time += STEP
		_life.step(STEP)


func _living() -> int:
	var total := 0
	for id in LIVING:
		total += _life.count_of(id)
	return total


func _counts() -> Dictionary:
	var out := {}
	for id: String in _life.herds:
		out[id] = _life.count_of(id)
	return out


func _misplaced(id: String, level: Level) -> int:
	var wrong := 0
	for b: AmbientLife.Being in _life.herds[id].beings:
		if level.layout.is_water(b.at.x, b.at.z) or absf(b.at.y - level.layout.terrain_at(b.at.x, b.at.z)) > 0.05:
			wrong += 1
	return wrong


func _check_mods() -> void:
	var info := ModInfo.new()
	info.id = "test_mod"
	info.dir = "res://mods/test_mod"
	var api := ModApi.new(info)
	api.ambient_life({"id": "test_snail", "model": "res://mods/core/models/life/shellback.glb", "count": 3})
	_check("a mod adds a kind", Content.ambient_life.has("test_snail"), true)
	api.planet({"id": "test_ash", "ambient_life": ["test_snail"]})
	_check("a planet names its own", (Content.planets["test_ash"] as PlanetDef).ambient_life, ["test_snail"])
	api.ambient_life({"id": "test_bad", "kind": "swimmer", "model": "res://mods/core/models/life/mote.glb"})
	_check("an unknown kind is reported", Mods.problems.any(func(p: String) -> bool:
		return p.begins_with('test_mod: ambient life test_bad: unknown kind "swimmer"')), true)
	api.ambient_life({"id": "test_snail", "model": ""})
	_check("an empty model takes a kind away", Content.ambient_life.has("test_snail"), false)
	Content.ambient_life.erase("test_bad")
	Content.planets.erase("test_ash")

	Graphics.force_renderer = true
	var level := Level.new()
	add_child(level)
	level.build(7, true)
	var world := FakeWorld.new()
	world.level = level
	add_child(world)
	world.player.position = Vector3(0.0, level.layout.terrain_at(0.0, 0.0), 0.0)
	var life := AmbientLife.new(world, 3)
	add_child(life)
	life.set_process(false)
	var none := func(ctx: Dictionary) -> void:
		for id: String in Content.ambient_life:
			ctx.share[id] = 0.0
	Hooks.on("ambient_life.update", none)
	for i in 60:
		life.step(STEP)
	_check("a mod's hook empties the place", life.herds.size(), 0)
	Hooks.off("ambient_life.update", none)
	life.free()
	world.free()
	level.free()
	Graphics.force_renderer = false


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
