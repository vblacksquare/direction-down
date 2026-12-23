extends Node
## The ground of a level made on a thread (LevelPrep): the same bit for bit however it is made, made ahead for the next
## planet and thrown away when another comes, and a server with players that goes to the next level without standing
## still. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/level_prep.gd

const DT := NetConst.PHYS_DT * NetConst.ENEMY_TICK_EVERY
const SEEDS := [1, 90210]

var _world: World
var _failed := 0
var _changed: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("level.changed", func(ctx: Dictionary) -> void: _changed.append(ctx.stage))
	_run()


func _run() -> void:
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	await get_tree().process_frame
	_check_same_ground()
	await _check_ahead()
	await _check_change()
	LevelPrep.drop_all()
	print("[test] level_prep: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## Shared out over the worker threads, on one thread of its own or at once: the same level.
func _check_same_ground() -> void:
	var planets: Array = [""]
	planets.append_array(Content.planets.keys())
	for id: String in planets:
		for s: int in SEEDS:
			var info := {"planet": id, "seed": s, "stage": 1}
			var rules := Level.rules_of(s, info)
			var planet: PlanetDef = PlanetDef.current
			var pieces := PlanetDef.pieces_of(planet)
			var shape := planet.shape if planet else Callable()
			var one := LevelPrep.new(s, id, rules)
			one.make(pieces, shape, false)
			var many := LevelPrep.new(s, id, rules)
			many.make(pieces, shape, true)
			var aside := LevelPrep.new(s, id, rules)
			aside.start(pieces, shape, true)
			aside.finish()
			_check("planet '%s', seed %d: one thread, many and a thread of its own agree" % [id, s],
				[_print_of(many), _print_of(aside)], [_print_of(one), _print_of(one)])


func _print_of(prep: LevelPrep) -> int:
	var l := prep.layout
	return hash(var_to_bytes([l.terrain, l.water, l.boxes, l.drawn_boxes, l.craters, l.rivers, l.placements, prep.heights,
		prep.chunks]))


func _check_ahead() -> void:
	var next := Stages.after(_world.stages.info)
	next.stage = 1
	LevelPrep.expect(next)
	var expected := LevelPrep._expected
	_check("the next planet is begun", expected != null, true)
	LevelPrep.expect(next)
	_check("... once", LevelPrep._expected, expected)
	var taken := LevelPrep.of_level(next)
	_check("... and it is what the server then builds with", [taken == expected, LevelPrep._expected == null], [true, true])
	while not taken.done():
		await get_tree().process_frame
	taken.finish()
	_check("... with the whole ground", taken.layout != null and not taken.chunks.is_empty(), true)

	LevelPrep.expect(next)
	var unwanted := LevelPrep._expected
	var other := LevelPrep.of_level({"planet": next.planet, "seed": int(next.seed) + 1, "stage": 1})
	_check("another level is begun anew", [other == unwanted, other.run_seed], [false, int(next.seed) + 1])
	other.finish()
	LevelPrep.expect(next)
	_check("rules changed by a mod do not fit what was made ahead",
		LevelPrep.taken(int(next.seed), str(next.planet), {"map_blocks": 1}), null)


## With a player to wait for: the match stands still, the server does not; the level changes when its ground is there.
func _check_change() -> void:
	var p := _world._join_player(2, "P", "")
	p.set_process(false)
	p.set_physics_process(false)
	var old := _world.level
	var info := _world.stages.choose("next", {"seed": 4242})
	_world.stages.info = info
	_world.stages.loading = {2: true}
	_world.stages._left = 60.0
	_world.stages._prep = LevelPrep.of_level(info)
	_check("the match waits", [_world.stages.busy(), _world.stages.preparing()], [true, true])
	# The player has its level before the server has its own.
	_world.stages.built(2, int(info.n))
	_check("... its word is kept for later", _world.stages.loading.size(), 1)
	var clock := _world.run_time
	var longest := 0
	var frames := 0
	var last := Time.get_ticks_msec()
	while _world.stages.busy() and frames < 4000:
		_world._server_tick(DT)
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		longest = maxi(longest, now - last)
		last = now
		frames += 1
	print("[test] level_prep: %d frames, the longest %d ms" % [frames, longest])
	_check("the level is there", [_world.level != old, _world.stages.busy(), _world.level.is_inside_tree()], [true, false, true])
	_check("... over several frames, none of them long", [frames > 5, longest < 250], [true, true])
	_check("... the match stood still meanwhile", _world.run_time, clock)
	_check("... and the hook came once", _changed, [1])
	_check("... the player stands on it", p.position.y > _world.level.height_at(p.position.x, p.position.z) - 0.5, true)

	# Asked for another one while this side is still putting the level together.
	var second := _world.stages.choose("next", {"seed": 4243})
	_world.stages.info = second
	_world.stages.loading = {2: true}
	_world.stages._prep = LevelPrep.of_level(second)
	while _world.stages._prep != null:
		_world._server_tick(DT)
		await get_tree().process_frame
	_check("half put together", _world.stages.preparing(), true)
	var third := _world.stages.choose("next", {"seed": 4244})
	_world.stages.begin(third)
	_check("... another waits its turn", _world.stages.info.seed, 4243)
	while _world.stages.preparing():
		await get_tree().process_frame
	_check("... and comes after", [_world.stages.info.seed, _world.level.weather != null], [4244, true])


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		printerr("[test] level_prep FAILED: %s: got %s, want %s" % [what, got, want])
