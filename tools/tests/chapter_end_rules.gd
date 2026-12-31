extends Node
## The rules of the way off a boss may change (Evacuation): the zone where the party came down, a countdown that starts by
## itself, no gun and no fire, and the boss point's place, which somebody may take and hold while the others leave. On the
## server alone, with players who have no connection; chapter_end_net.gd has it with clients. Exits with code 1 if a
## check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/chapter_end_rules.gd

const DT := NetConst.PHYS_DT * NetConst.ENEMY_TICK_EVERY
## The way off of the story's end, shorter.
const RULES := {"at": "landing", "leaves": true, "time": 30.0, "charge": 1.0, "end": "swallowed", "hold_radius": 6.0}

var _world: World
var _evac: Evacuation
var _a: Player
var _b: Player
var _c: Player
## The boss point, some 100 m from where the party comes down.
var _point: Vector3
var _land: Vector3
var _frames := 0
var _failed := 0
var _held: Array = []
var _ended: Array = []
var _leaves: Array = []
var _refuse := false
## A mod of the test's own: it shoves whoever moves, and revives whoever dies.
var _shove := false
var _revive := false


func _ready() -> void:
	InputSetup.apply()
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("run.ended", func(ctx: Dictionary) -> void: _ended.append(ctx.won))
	Hooks.on("evacuation.hold", func(ctx: Dictionary) -> void: _held.append([ctx.player.id, ctx.holding]))
	Hooks.on("evacuation.leave", func(ctx: Dictionary) -> void:
		_leaves.append(ctx.player.kind)
		if _refuse:
			ctx.cancel = true)
	Hooks.on("move.velocity", func(ctx: Dictionary) -> void:
		if _shove:
			ctx.velocity += Vector3(8.0, 0.0, 0.0))
	Hooks.on("player.died", func(ctx: Dictionary) -> void:
		if _revive:
			_world.revive_player(ctx.player))
	# Where the journey is over, so that the run ends here rather than flying on.
	Net.args["start-planet"] = "threshold"
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_evac = _world.evacuation
	var mid := _world.level.spawn_rect.get_center()
	_land = Vector3(mid.x, _world.level.layout.terrain_at(mid.x, mid.y), mid.y)
	# A boss point on solid ground: the station has nothing under much of the way.
	_point = _world.level.firm_near(_land + Vector3(0.0, 0.0, -100.0))
	_a = _player(1)
	_b = _player(2)
	_c = _player(3)
	_check_opening()
	_check_taking()
	_check_holder()
	_check_departure()
	_check_only_holding()
	_check_alone()
	_check_death_lets_go()
	_check_moved_and_swallowed()
	_check_seconds_to_think()
	_check_left_holding()
	_check_reset_and_refusal()
	print("[test] chapter_end_rules: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


## A new run, the boss dead, the zone about to open.
func _begin(rules: Dictionary = RULES) -> void:
	_world.run_over = false
	_world.run_time = 100.0
	_world.stats.facts.clear()
	_world.stats.journal.clear()
	_evac.reset()
	_held.clear()
	_ended.clear()
	_leaves.clear()
	for p: Player in _world.players.values():
		p.alive = true
		p.waiting = false
		p.hp = p.stats.max_health
		p.effects.clear()
		_press(p, false)
		_at(p, _point + Vector3(30.0, 0.0, 30.0))
	_evac.start(_point, rules.duplicate())


func _check_opening() -> void:
	_begin()
	var s := _evac.state()
	_check("the zone is where the party came down, not at the boss point", s.center, _land)
	_check("... the boss point is told apart", [s.hold_at, s.hold_radius, s.end], [_point, 6.0, "swallowed"])
	var back := Vector2(_point.x - _land.x, _point.z - _land.z).length()
	_check("... the fog starts a little beyond it, not at the far corner", s.fog_from, back + Evacuation.FOG_BEHIND, 0.01)
	_skip(0.9)
	_check("nothing moves while the ship comes", [_evac.stage, _leaves], ["charge", []])
	_skip(0.2)
	_check("the countdown starts by itself as the zone opens", [_evac.stage, _leaves], ["leaving", ["none"]])
	_check("... for the whole time", Evacuation.time_left(_evac.state(), _world.run_time), 30.0, 0.2)
	_check("... the boss point is inside the fog's edge still", Evacuation.in_fog(_evac.state(), _point,
		_world.run_time), false)
	_check("... and nobody is aboard or holding yet", [_evac.saved, _evac.holding.size(), _evac.hurried], [[], 0, false])


func _check_taking() -> void:
	_begin()
	_skip(1.1)
	_at(_c, _point + Vector3(8.0, 0.0, 0.0))
	_press(_c, true)
	_skip(3.0)
	_check("out of reach of the point the key does nothing", _evac.holding.size(), 0)
	_press(_c, false)
	_skip(0.1)
	_at(_c, _point + Vector3(3.0, 0.0, 0.0))
	_press(_c, true)
	_skip(0.5)
	_press(_c, false)
	_skip(3.0)
	_check("a touch of the key takes nobody's place", _evac.holding.size(), 0)
	_press(_c, true)
	_skip(Evacuation.HOLD_TIME - 0.2)
	_check("not yet", _evac.holding.size(), 0)
	_skip(0.25)
	_check("held long enough, the place is taken", [_evac.holding, _c.motor.holding, _held],
		[{3: "p3"}, true, [[3, true]]])
	_skip(5.0)
	_check("the same long press does not let go of it", _evac.holding.size(), 1)
	_press(_c, false)
	_skip(0.1)
	_press(_c, true)
	_skip(Evacuation.HOLD_TIME + 0.05)
	_check("held again, it is let go", [_evac.holding.size(), _c.motor.holding, _held],
		[0, false, [[3, true], [3, false]]])
	_press(_c, false)
	# A fallen teammate comes first: the same key brings them back.
	_at(_b, _c.position + Vector3(1.0, 0.0, 0.0))
	_b.alive = false
	_press(_c, true)
	_skip(3.0)
	_check("beside a fallen teammate the key is for them", _evac.holding.size(), 0)
	_b.alive = true
	_press(_c, false)


func _check_holder() -> void:
	_begin()
	_skip(1.1)
	_hold_place(_c)
	var me := {"kind": "player", "id": 3}
	_check("nothing hurts who holds the point", _world.ref_invulnerable(me), true)
	_check("... and others are as they were", _world.ref_invulnerable({"kind": "player", "id": 1}), false)
	# The keys move nobody who holds it: forward, jump and crouch for a second.
	var from := _c.position
	var frame := [1, 0.0, -1.0, 0.0, 0.0, NetConst.BTN_JUMP | NetConst.BTN_JUMP_HELD | NetConst.BTN_SPRINT, [], 0]
	_c.motor.grounded = true
	for i in 60:
		PlayerMotor.step(_c, frame, _c.stats, _c.motor, NetConst.PHYS_DT)
	_check("... nor do their own keys move them", Vector2(_c.position.x - from.x, _c.position.z - from.z).length(), 0.0,
		0.05)
	_check("... and the hands are busy as if stunned", [_c.motor.crouching, _c.position.y - from.y < 0.5], [false, true])
	# Late in the countdown the fog is over the boss point, and poisons everybody in it but the holder.
	_at(_a, _point + Vector3(2.0, 0.0, 2.0))
	_evac.rules.poison_time = 30.0
	_evac.rules.poison_every = 0.5
	_world.run_time = _evac.ends_at - 4.0
	_skip(1.5)
	_check("the fog has come over the point", Evacuation.in_fog(_evac.state(), _c.position, _world.run_time), true)
	_check("... it poisons who stands there, not who holds it", [_a.effects.is_empty(), _c.effects.is_empty()],
		[false, true])


func _check_departure() -> void:
	_begin()
	_skip(1.1)
	_hold_place(_c)
	_at(_b, _land + Vector3(2.0, 0.0, 0.0))
	_skip(0.6)
	_check("one aboard and one holding: still somebody to wait for", _evac.hurried, false)
	_at(_a, _land + Vector3(-2.0, 0.0, 0.0))
	_skip(0.1)
	_check("everybody aboard or holding: the last seconds run", _evac.hurried, true)
	_check("... ten of them with a place held", Evacuation.time_left(_evac.state(), _world.run_time), 10.0, 0.2)
	_at(_a, _point + Vector3(20.0, 0.0, 0.0))
	_skip(Evacuation.SETTLE + 0.1)
	_check("... one steps out: the whole countdown is back", [_evac.hurried,
		Evacuation.time_left(_evac.state(), _world.run_time) > 20.0], [false, true])
	_world.enemies.spawn(_world.enemies.defs[0].id, _point + Vector3(30.0, 2.0, 0.0), {}, 1.0)
	_world.run_time = _evac.ends_at - 0.05
	_skip(0.1)
	_check("the ship takes who is in the zone; who holds is neither saved nor left", [_evac.stage, _evac.saved,
		_evac.holding.keys()], ["burning", [2], [3]])
	_check("... there is no fire", Evacuation.fire_radius(_evac.state(), _world.run_time + 3.0), 0.0)
	_skip(Evacuation.LIFT + 0.2)
	_check("... what stayed behind is swallowed", [_a.alive, _b.alive, _c.alive], [false, true, true])
	_check("... and nothing burns: the enemies are where they were", _world.enemies.alive_count, 1)
	_skip(float(_evac.rules.burn))
	_check("the run is won, with one aboard and one left to hold", [_world.run_over, _ended], [true, [true]])
	var told: Dictionary = _world.run_summary.ending
	_check("the end tells who stayed to hold and who was lost", [told.held, told.lost, told.players, told.planet],
		[["p3"], ["p1"], 3, "threshold"])
	_check("... it is told as the relief", _ending_of(told).id, "relief")
	_check("... the title says the chapter is finished", RunSummaryScreen.finished_chapter(_world.run_summary),
		Describe.t("RUN_CHAPTER_WON") % Describe.t("MODE_STORY"))
	_check("... the achievement is counted for everybody", [_counted("core:relief"), _counted("core:last_order")],
		[["p1", "p2", "p3"], []])
	_check("... and the journal is told how it ended", _deeds(1), ["chapter:threshold", "held:threshold"])
	_world.enemies.clear()


## Nobody aboard at all: the one who holds still wins it for everybody.
func _check_only_holding() -> void:
	_begin()
	_skip(1.1)
	_hold_place(_c)
	_at(_a, _point + Vector3(20.0, 0.0, 0.0))
	_at(_b, _point + Vector3(-20.0, 0.0, 0.0))
	_world.run_time = _evac.ends_at - 0.05
	_skip(Evacuation.LIFT + float(_evac.rules.burn) + 0.3)
	_check("nobody made it to the dock, but the place is held: won", [_ended, _evac.saved, _a.alive, _c.alive],
		[[true], [], false, true])
	_begin()
	_skip(1.1)
	for p: Player in [_a, _b, _c]:
		_at(p, _point + Vector3(20.0, 0.0, 0.0))
	_world.run_time = _evac.ends_at - 0.05
	_skip(Evacuation.LIFT + float(_evac.rules.burn) + 0.3)
	_check("nobody aboard and nobody holding: lost", _ended, [false])
	var told: Dictionary = _world.run_summary.ending
	_check("... told in the Threshold's own words", _ending_of(told, false).said({"won": false, "planet": told.planet,
		"players": 3})[0][0], "END_LOST_THRESHOLD")
	_check("... no chapter finished, nothing counted", [RunSummaryScreen.finished_chapter(_world.run_summary),
		_counted("core:relief"), _counted("core:last_order"), _deeds(1)], ["", [], [], []])


func _check_alone() -> void:
	for p: Player in [_a, _b]:
		_world.players.erase(p.peer_id)
	_begin()
	_skip(1.1)
	_hold_place(_c)
	_skip(0.1)
	_check("alone and holding: nobody to wait for", _evac.hurried, true)
	_check("... and ten seconds to think again in", Evacuation.time_left(_evac.state(), _world.run_time), 10.0, 0.4)
	_hold_place(_c)
	_skip(Evacuation.SETTLE + 0.1)
	_check("... which let the choice be taken back", [_evac.holding.size(), _evac.hurried,
		Evacuation.time_left(_evac.state(), _world.run_time) > 20.0], [0, false, true])
	_hold_place(_c)
	_skip(Evacuation.SETTLE + 10.0 + Evacuation.LIFT + float(_evac.rules.burn) + 0.3)
	_check("... and the run is won", _ended, [true])
	_begin()
	_skip(1.1)
	_at(_c, _land)
	_skip(0.2)
	_check("all aboard: the last seconds are the three they were", Evacuation.time_left(_evac.state(), _world.run_time),
		2.9, 0.2)
	_skip(3.0 + Evacuation.LIFT + float(_evac.rules.burn) + 0.3)
	_check("alone and aboard: won, nobody holds", [_ended, _evac.saved, _evac.holding.size()], [[true], [3], 0])
	var told: Dictionary = _world.run_summary.ending
	_check("... that is the last order", [_ending_of(told).id, told.held, _counted("core:last_order"), _deeds(3)],
		["last_order", [], ["p3"], ["chapter:threshold", "left:threshold"]])
	for p: Player in [_a, _b]:
		_world.players[p.peer_id] = p


func _check_reset_and_refusal() -> void:
	_begin()
	_skip(1.1)
	_hold_place(_c)
	_evac.came_back(3, 9)
	_check("back under another number, the place is still held", _evac.holding.keys(), [9])
	_evac.reset()
	_check("another level lets go of everything", [_evac.holding.size(), _c.motor.holding, _evac.stage],
		[0, false, "none"])
	_refuse = true
	_begin()
	_skip(1.1)
	_check("a mod may refuse the countdown that would start by itself", [_evac.stage, _leaves], ["open", ["none"]])
	_refuse = false
	_at(_a, _land)
	_check("... and it can still be asked for", [_evac.try_leave(_a), _evac.stage], [true, "leaving"])
	_begin({})
	_check("a boss that asks for nothing has the way off it always had", [_evac.center, _evac.rules.end,
		_evac.rules.leaves, _evac.state().hold_radius], [_point, "fire", false, 0.0])
	_skip(3.1)
	_press(_c, true)
	_at(_c, _point)
	_skip(3.0)
	_check("... nobody starts it and nobody can stay behind", [_evac.stage, _evac.holding.size()], ["open", 0])


## Death lets go of the place, also one that a mod undoes at once.
func _check_death_lets_go() -> void:
	_begin()
	_skip(1.1)
	_hold_place(_c)
	_revive = true
	_world.on_killed({"kind": "none", "id": 0}, {"kind": "player", "id": 3}, {})
	_revive = false
	_skip(0.1)
	_check("killed and revived at once: the place is let go, and nothing shields them",
		[_c.alive, _evac.holding.size(), _c.motor.holding, _world.ref_invulnerable({"kind": "player", "id": 3})],
		[true, 0, false, false])
	_hold_place(_c)
	_c.motor.holding = false
	_skip(0.1)
	_check("who no longer stands as holding holds no more", _evac.holding.size(), 0)


## Nothing of a mod's moves who holds, on either way of walking, and the void takes nothing from them.
func _check_moved_and_swallowed() -> void:
	_begin()
	_skip(1.1)
	_hold_place(_c)
	_at(_a, _point + Vector3(20.0, 0.0, 0.0))
	var walker: Dictionary = _c.stats.duplicate()
	walker["surface_walk"] = 1.0
	_shove = true
	for legs: Dictionary in [_c.stats, walker]:
		var how := "a wall walker" if float(legs.get("surface_walk", 0.0)) > 0.0 else "a hero"
		for p: Player in [_a, _c]:
			_at(p, p.position)
			p.velocity = Vector3.ZERO
			p.motor.grounded = true
		var mine := _c.position
		var theirs := _a.position
		for i in 30:
			for p: Player in [_a, _c]:
				PlayerMotor.step(p, [i, 0.0, 0.0, 0.0, 0.0, 0, [], 0], legs, p.motor, NetConst.PHYS_DT)
		_check("a mod's shove moves %s, not one who holds" % how, [_a.position.x - theirs.x > 1.0,
			absf(_c.position.x - mine.x) < 0.05], [true, true])
	_shove = false
	# Taken in the air over nothing, they drop under the void's line.
	_c.teleport(_point + Vector3(3.0, -40.0, 0.0))
	var hp := _c.hp
	_world.swallow(_c)
	_check("the void takes nothing from who holds, and sets them at the point", [_c.hp, _evac.holding.size(),
		Vector2(_c.position.x - _point.x, _c.position.z - _point.z).length() < 4.0], [hp, 1, true])


## The seconds left once there is nobody to wait for, when the place is taken in them.
func _check_seconds_to_think() -> void:
	_begin({"hold_radius": 6.0, "time": 60.0, "charge": 1.0})
	_skip(1.1)
	for p: Player in [_a, _b, _c]:
		_at(p, _point + Vector3(2.0, 0.0, 0.0))
	_evac.try_leave(_a)
	_skip(0.2)
	_check("all in the zone: three seconds", [_evac.hurried, Evacuation.time_left(_evac.state(), _world.run_time) <= 3.0],
		[true, true])
	_press(_c, true)
	_skip(Evacuation.HOLD_TIME + 0.05)
	_press(_c, false)
	_check("... a place is taken in them", _evac.holding.size(), 1)
	_check("... and makes them ten", Evacuation.time_left(_evac.state(), _world.run_time), 9.9, 0.3)


## Who holds the place loses the connection: the run goes on without them, also when nobody else lives to see it.
func _check_left_holding() -> void:
	for asked: bool in [false, true]:
		var rules := RULES.duplicate()
		rules.leaves = not asked
		_begin(rules)
		_skip(1.1)
		_hold_place(_c)
		_world._on_peer_left(3, "p3")
		for id: int in [1, 2]:
			_world.on_killed({"kind": "none", "id": 0}, {"kind": "player", "id": id}, {})
		var what := "with no countdown asked for" if asked else "in the countdown"
		_check("the holder gone and the rest dead %s: the run is not over" % what, _world.run_over, false)
		_skip(0.2)
		_check("... there is nobody to wait for: the last seconds", [_evac.stage, _evac.hurried,
			Evacuation.time_left(_evac.state(), _world.run_time) <= 10.0], ["leaving", true, true])
		_skip(10.0 + Evacuation.LIFT + float(_evac.rules.burn) + 0.3)
		_check("... and it is won", [_world.run_over, _ended], [true, [true]])
		var told: Dictionary = _world.run_summary.ending
		_check("... as the relief, with the holder's name", [_ending_of(told).id, told.held, told.lost.size()],
			["relief", ["p3"], 2])
		_world.pause_holds.release_all()
		_world.paused = false
		_c = _player(3)
	# A mod refuses the countdown: won at once, and told as the same relief.
	var rules := RULES.duplicate()
	rules.leaves = false
	_begin(rules)
	_skip(1.1)
	_hold_place(_c)
	_refuse = true
	_world._on_peer_left(3, "p3")
	for id: int in [1, 2]:
		_world.on_killed({"kind": "none", "id": 0}, {"kind": "player", "id": id}, {})
	_skip(0.2)
	_refuse = false
	var told: Dictionary = _world.run_summary.ending
	_check("the holder gone, the rest dead and the countdown refused: won, as the relief too",
		[_ended, _ending_of(told).id, told.held, told.lost.size()], [[true], "relief", ["p3"], 2])
	_world.pause_holds.release_all()
	_world.paused = false
	_c = _player(3)


## The ending a client would show for a run that ended so.
func _ending_of(told: Dictionary, won: bool = true) -> EndingDef:
	var summary := {"won": won, "mode": "story", "planets": 4, "time": 1500.0, "ending": told}
	return EndingDef.choose(Content.endings.values(), RunEnding.facts_of(_world, summary))


## Who has this fact counted, by name.
func _counted(fact: String) -> Array:
	var names: Array = _world.stats.facts.state().keys().filter(func(who: String) -> bool:
		return _world.stats.facts.state()[who].has(fact))
	names.sort()
	return names


## What the journal was told of the chapter's end.
func _deeds(peer: int) -> Array:
	return (_world.stats.journal._pending.get(peer, []) as Array).filter(func(d: String) -> bool:
		return d.get_slice(":", 0) in ["chapter", "held", "left"])


func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "p%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.hp = p.stats.max_health
	return p


func _at(p: Player, at: Vector3) -> void:
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z), at.z))


## The key down or up, as the last frame of a client has it.
func _press(p: Player, down: bool) -> void:
	p.last_frame = [0, 0.0, 0.0, 0.0, 0.0, NetConst.BTN_INTERACT_HELD if down else 0, [], 0]


func _hold_place(p: Player) -> void:
	_at(p, _point + Vector3(2.0, 0.0, 0.0))
	_press(p, true)
	_skip(Evacuation.HOLD_TIME + 0.05)
	_press(p, false)
	_skip(0.1)


func _skip(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_world.run_time += DT
		_evac.step(DT)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance > 0.0 or want is float else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
