extends Node
## Game modes of mods (ModApi.mode) and going from level to level in a run (World.change_level), on a real World with
## tools/tests/mods/example_journey: what a mode switches off, that its handlers rest while another is played, what stays and what
## goes when the level changes, and that a client builds the very same one. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/game_modes.gd

const DT := NetConst.PHYS_DT
const NOBODY := {"kind": "none"}

var _world: World
var _api: ModApi
var _frames := 0
var _failed := 0


func _ready() -> void:
	Mods.load_all("server")
	Mods._activate(ModInfo.from_file("res://tools/tests/mods/example_journey/mod.json"))
	_api = Mods._instances.back().api
	# Small levels: this test builds several.
	_api.on("level.rules", func(ctx: Dictionary) -> void: ctx.rules.merge({"map_blocks": 15, "ring_blocks": 2, "target_min_distance": 40.0}, true))
	_check("the example has no problems", Mods.check(), [])
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_choice()
	_check_dying()
	_check_switches()
	_check_journey()
	_check_new_run()
	print("[test] game_modes: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_choice() -> void:
	_check("the story is the default", GameModeDef.now().id, "story")
	var settings := MatchSettings.new()
	settings.merge({"mode": "journey"})
	settings.merge({"mode": "nonsense"})
	_check("a mode that exists can be chosen", settings.mode, "journey")
	_check("its name is the mod's text", tr(GameModeDef.new({"id": "journey"}).name_key), "Путешествие")
	# The story is on: the journey's handlers rest, and the boss's death wins.
	var ctx := {"world": _world, "finale": "victory", "def_id": "", "cancel": false}
	_check("handlers of another mode rest", Hooks.emit("finale.start", ctx).cancel, false)
	GameModeDef.select("journey")
	_check("... and run in their own", Hooks.emit("finale.start", ctx).cancel, true)
	_world.stages.forget_request()
	GameModeDef.select("story")


func _check_dying() -> void:
	var p := _join(1)
	var save := func(ctx: Dictionary) -> void:
		ctx.cancel = true
		ctx.hp = 25.0
	Hooks.on("player.dying", save)
	_kill(p)
	_check("a mod keeps a player from dying", [p.alive, p.hp, _world.run_over], [true, 25.0, false])
	Hooks.off("player.dying", save)
	var go_on := func(ctx: Dictionary) -> void: ctx.cancel = not ctx.won
	Hooks.on("run.ending", go_on)
	_kill(p)
	_check("... or a defeat from ending the run", [p.alive, _world.run_over], [false, false])
	Hooks.off("run.ending", go_on)
	_world._end_run_if_nobody_alive()
	_check("without the mod it ends", _world.run_over, true)
	_world._reset_run()


func _check_switches() -> void:
	_api.mode({"id": "calm", "boss": false, "director": false, "lose_when_all_dead": false})
	GameModeDef.select("calm")
	var p: Player = _world.players[1]
	p.position = _world.boss_fight.point()
	_check("no boss point", _world.boss_fight.try_activate(p), false)
	_world.difficulty = 3.0
	for i in 300:
		_world.director.step(0.1)
	_check("no enemies of the director's", _world.enemies.alive_count, 0)
	_kill(p)
	_check("everybody dead is no defeat", [p.alive, _world.run_over], [false, false])
	GameModeDef.select("story")
	_world._reset_run()


func _check_journey() -> void:
	GameModeDef.select("journey")
	var p: Player = _world.players[1]
	var q := _join(2)
	var gold := 40.0
	p.gold = gold
	_world.give_item(p, "skill_sprint", 2)
	var items := p.items.duplicate()
	_world.run_time = 100.0
	_kill(q)
	_world.saved_players["Gone"] = q.save_state()
	_world.saved_players["Gone"].position = Vector3(500.0, 0.0, 500.0)
	_world.enemies.spawn(_world.enemies.defs[0].id, Vector3(5.0, 0.0, 5.0), {}, 1.0)
	_world.pickups.list[99] = {"id": 99, "item": "skill_sprint", "pos": Vector3.ZERO}
	var late: Array = []
	_world.after(0.1, func() -> void: late.append(true))
	var first := _world.level
	var before := first.heights.duplicate()
	Hooks.emit("finale.start", {"world": _world, "finale": "victory", "def_id": "", "cancel": false})
	_check("not in the middle of a tick", _world.level == first, true)
	_world._server_tick(DT)
	_check("the next level: another node, another ground", [_world.level != first, _world.level.heights != before], [true, true])
	_check("... the second stage", [_world.stages.info.stage, _world.run_over], [1, false])
	_check("the player keeps items, gold and the clock", [p.items, p.gold, _world.run_time >= 100.0], [items, gold, true])
	_check("... and stands at the start", Vector2(p.position.x, p.position.z).length() < 8.0, true)
	_check("the mode brings the fallen back", q.alive, true)
	_check("one who comes back later starts there too", _world.saved_players["Gone"].position.length() < 10.0, true)
	_check("enemies and pickups stay behind", [_world.enemies.alive_count, _world.pickups.list.size()], [0, 0])
	_check("the map has its objects", _world.objects.list.size() > 0, true)
	_check("enemies find their way on the new ground", _world.enemies.nav != null and _world.enemies._half == _world.level.outer_half, true)
	for i in 30:
		_world._server_tick(DT)
	_check("what was planned for the old level does not come", late, [])

	# What a client does with the message.
	# The bodies of the structures are part of the ground as well; a client puts them there with the objects.
	_world.objects._clear()
	var copy := Level.new()
	add_child(copy)
	copy.build(_world.stages.info.seed, false, _world.stages.info)
	_check("a client builds the same level", copy.heights == _world.level.heights, true)
	copy.free()

	_world.change_level({"seed": 77, "data": {"planet": "ice"}})
	_world._server_tick(DT)
	_check("a mod names the level", [_world.stages.info.stage, _world.stages.info.seed, _world.stages.info.data],
		[2, 77, {"planet": "ice"}])
	var last := {"world": _world, "finale": "victory", "def_id": "", "cancel": false}
	_check("the last boss wins the run", Hooks.emit("finale.start", last).cancel, false)


func _check_new_run() -> void:
	_world.change_level()
	_world._reset_run()
	_check("a new run begins on its first level", [_world.stages.info.stage, _world.stages.info.seed], [0, 1])
	var same := _world.level
	_world._server_tick(DT)
	_check("... and the old request is forgotten", _world.level == same, true)
	_world._reset_run()
	_check("the same level is not built again", _world.level == same, true)
	_world.new_seeds = true
	var seeds := {}
	for way: bool in [true, false, false]:
		_world._reset_run(way)
		seeds[int(_world.stages.choose("run").seed)] = true
	_check("each new run has a seed of its own, by a restart and by the lobby", [seeds.size(), seeds.has(1)], [3, false])
	_check("... and stands on it", _world.level == same, false)
	_world.new_seeds = false
	var pick := func(ctx: Dictionary) -> void:
		if ctx.reason == "run":
			ctx.seed = 5
	Hooks.on("level.choose", pick)
	_world._reset_run()
	_check("a mod gives each run a level of its own", _world.stages.info.seed, 5)
	Hooks.off("level.choose", pick)

	# The match waits for those who still build.
	_world.stages.loading = {2: true}
	_world.stages._left = 10.0
	var clock := _world.run_time
	for i in 30:
		_world._server_tick(DT)
	_check("the match stands still while somebody builds", _world.run_time, clock)
	_world.stages.built(2, -1)
	_check("... word of an older level does not count", _world.stages.loading.size(), 1)
	_world.stages.forget(2)
	_world._server_tick(DT)
	_check("... and goes on when he is gone", _world.run_time > clock, true)
	_world.stages.loading = {2: true}
	_world.stages._left = 0.01
	_world._server_tick(DT)
	_check("... or takes too long", _world.stages.loading, {})


# --- Helpers -------------------------------------------------------------------

func _join(id: int) -> Player:
	var p := _world._join_player(id, "T%d" % id, "")
	p.set_process(false)
	return p


func _kill(p: Player) -> void:
	Combat.deal(_world, NOBODY, {"kind": "player", "id": p.peer_id}, 1e6, "true", 0.0)


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
