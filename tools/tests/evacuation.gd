extends Node
## The way off the planet after the boss: the ship aims and holds, the landing zone waits, the countdown one player starts,
## the void fog closing in on the zone and poisoning in the last minute, the countdown cut short once everybody is in the
## zone, who is saved, the shot that burns the rest; and on the client the sight that
## unfolds with the boss's health and the fog where the server has it. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/evacuation.gd

const DT := NetConst.PHYS_DT * NetConst.ENEMY_TICK_EVERY
const NOBODY := {"kind": "none"}

var _world: World
var _evac: Evacuation
var _a: Player
var _b: Player
var _at: Vector3
var _frames := 0
var _failed := 0
var _ended: Array = []
var _ends: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	InputSetup.apply()
	Mods.load_all("server")
	Hooks.on("director.spawn", func(ctx: Dictionary) -> void: ctx.cancel = true)
	Hooks.on("run.ended", func(ctx: Dictionary) -> void: _ended.append(ctx.won))
	Hooks.on("evacuation.end", func(ctx: Dictionary) -> void: _ends.append([ctx.saved, ctx.lost]))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_evac = _world.evacuation
	_at = _world.boss_fight.point()
	_a = _player(1)
	_b = _player(2)
	_check_zone()
	_check_fog()
	_check_poison()
	_check_ready()
	_check_end()
	_check_nobody()
	_check_back()
	_check_view()
	print("[test] evacuation: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_zone() -> void:
	_kill_boss()
	_check("the boss is dead, the run goes on", [_world.run_over, _evac.stage], [false, "charge"])
	_place(_a, Vector3.ZERO)
	_check("nobody leaves before the zone is open", _evac.try_leave(_a), false)
	_skip(2.9)
	_check("the ship still aims", _evac.stage, "charge")
	_skip(0.2)
	_check("three seconds later the zone is open", _evac.stage, "open")
	_skip(3600.0)
	_check("it waits for as long as they like", [_evac.stage, _world.run_over], ["open", false])
	_place(_a, Vector3(_evac.rules.radius + 1.0, 0.0, 0.0))
	_world.player_interact(_a)
	_check("asking from outside does nothing", _evac.stage, "open")
	_place(_a, Vector3(3.0, 0.0, 0.0))
	_skip(1.0)
	_check("nor does only standing in it", _evac.stage, "open")
	_world.player_interact(_a)
	_check("asking in the zone starts the countdown", _evac.stage, "leaving")
	_check("... of three minutes", Evacuation.time_left(_evac.state(), _world.run_time), 180.0, 0.01)
	var ends := _evac.ends_at
	_world.player_interact(_a)
	_check("... only once", _evac.ends_at, ends)


func _check_fog() -> void:
	var s := _evac.state()
	var t := _world.run_time
	var half := _world.level.map_half
	var corner := 0.0
	for x: float in [-half, half]:
		for z: float in [-half, half]:
			corner = maxf(corner, Vector2(x - _at.x, z - _at.z).length())
	_check("the fog starts at the furthest corner of the map", Evacuation.fog_radius(s, t), corner, 0.1)
	var last := INF
	var closing := true
	for i in 180:
		var front := Evacuation.fog_radius(s, t + i)
		closing = closing and front < last
		last = front
	_check("it only ever closes in", closing, true)
	_check("a second before the end it is about at the zone", last, s.radius, 0.5)
	_check("at the end all but the zone is in it", Evacuation.fog_radius(s, s.ends_at), s.radius, 0.001)
	_check("... the zone is not", Evacuation.in_fog(s, _at + Vector3(s.radius - 0.1, 0.0, 0.0), s.ends_at), false)
	_check("fast at first: half the way in a good third of the time", Evacuation.fog_radius(s, t + 65.0) < corner * 0.5, true)


func _check_poison() -> void:
	_place(_a, Vector3.ZERO)
	_place(_b, Vector3(_evac.fog_from - 1.0, 0.0, 0.0))
	_b.position = _at + Vector3(_evac.fog_from - 1.0, 0.0, 0.0)
	_skip(119.0)
	_check("for two minutes the fog does no harm", [_stacks(_b), _b.hp], [0, _b.stats.max_health])
	_skip(1.1)
	_check("in the last one it poisons", _stacks(_b), 1)
	_check("... not in the zone", _stacks(_a), 0)
	_b._sync_motor_effects()
	_check("... and slows nobody down", float(_b.motor["slow_mult"]), 1.0)
	_skip(9.0)
	_check("nine seconds on: still one stack", _stacks(_b), 1)
	_skip(1.1)
	_check("ten: the second", _stacks(_b), 2)
	_check("two stacks take a fifth of the healing", _b.regen_from_effects(), 0.8, 0.001)

	# The damage: every stack 5% of the full health in 10 seconds.
	_b.effects.clear()
	_b.hp = _b.stats.max_health
	_b.stats["health_regen"] = 0.0
	var me := {"kind": "player", "id": 2}
	Effects.apply(_world, NOBODY, me, "void_poison", 100.0)
	_effects(10.0)
	_check("one stack: 5% of the health in 10 s", _b.hp / _b.stats.max_health, 0.95, 0.004)
	Effects.apply(_world, NOBODY, me, "void_poison", 100.0)
	_effects(10.0)
	_check("two: 10% more", _b.hp / _b.stats.max_health, 0.85, 0.006)
	Effects.apply(_world, NOBODY, me, "void_poison", 100.0, 1.0, 20)
	_check("ten stacks at most", _stacks(_b), 10)
	_check("... and no healing at all", _b.regen_from_effects(), 0.0)
	_b.hp = 50.0
	_b.stats["health_regen"] = 60.0
	_b._dot_timer = 100.0
	_b.server_tick(0.1)
	_check("... not even with a lot of it", _b.hp, 50.0, 0.001)
	_b.effects.clear()
	_b.server_tick(0.1)
	_check("... it is back without the poison", _b.hp, 56.0, 0.001)
	_b.recompute_stats()

	# Who stays out for the whole minute dies of it.
	_world._reset_run()
	_leave()
	_b.position = _at + Vector3(_evac.fog_from - 1.0, 0.0, 0.0)
	_b.stats["health_regen"] = 0.0
	_skip(120.0)
	var lived := 0.0
	while _b.alive and lived < 60.0:
		_skip(DT)
		_b._step_effects(DT)
		lived += DT
	_check("a minute in the fog kills a healthy player", [_b.alive, lived > 45.0], [false, true])
	_world._reset_run()


## Everybody in the zone: there is nobody to wait for.
func _check_ready() -> void:
	var far := Vector3(40.0, 0.0, 0.0)
	_place(_b, far)
	_leave()
	_skip(60.0)
	_check("one of them outside: the countdown goes on", [snappedf(_left(), 0.1), _evac.hurried], [120.0, false])
	var s := _evac.state()
	var front := Evacuation.fog_radius(s, _world.run_time)
	_place(_b, Vector3(-3.0, 0.0, 0.0))
	_skip(DT)
	_check("both in the zone: three seconds are left", [snappedf(_left(), 0.1), _evac.hurried], [3.0, true])
	_check("... the fog comes from where it stood", Evacuation.fog_radius(_evac.state(), _world.run_time), front, 0.5)
	_check("... and reaches the zone at the end", Evacuation.fog_radius(_evac.state(), _evac.ends_at), s.radius, 0.001)
	_check("... it does no harm on the way", Evacuation.fog_kills(_evac.state(), _evac.ends_at), false)
	_skip(1.0)
	_place(_b, far)
	_skip(Evacuation.SETTLE * 0.6)
	_place(_b, Vector3(-3.0, 0.0, 0.0))
	_skip(DT)
	_check("a step over the rim and back changes nothing", [_evac.hurried, _left() < 2.0], [true, true])
	_place(_b, far)
	_skip(Evacuation.SETTLE + DT)
	# 60 s went before the cut, and about 2 s since.
	_check("one steps out for good: the whole countdown is back, less the time gone",
		[_evac.hurried, snappedf(_left(), 1.0)], [false, 118.0])
	var plain := _evac.state()
	plain.fog_start = _evac.fog_from
	_check("... and the fog where it would have been", Evacuation.fog_radius(_evac.state(), _world.run_time),
		Evacuation.fog_radius(plain.merged({"ends_at": _evac.leaves_at + 180.0, "time": 180.0}, true), _world.run_time),
		0.001)
	_check("... as harmless as it was", [Evacuation.fog_kills(_evac.state(), _world.run_time),
		float(_evac.rules.poison_time)], [false, 60.0])
	_place(_b, Vector3(-3.0, 0.0, 0.0))
	_skip(Evacuation.SETTLE - 2.0 * DT)
	_check("back in: not at once", _evac.hurried, false)
	_skip(3.0 * DT)
	_check("... but in a moment it is cut again", [_evac.hurried, snappedf(_left(), 0.1)], [true, 3.0])
	_skip(2.0)
	var fog_at := Evacuation.fog_radius(_evac.state(), _world.run_time)
	_check("a vote is given in the short countdown", _evac.try_leave(_a), true)
	_check("... and the others have the seconds again to answer", snappedf(_left(), 0.1), 3.0)
	_check("... without a jump of the fog", Evacuation.fog_radius(_evac.state(), _world.run_time), fog_at, 0.5)
	_ends.clear()
	_skip(3.1)
	_check("then all of them leave", [_evac.stage, _ends], ["burning", [[[1, 2], []]]])
	_check("the fire runs over the whole sector all the same", _evac.fire_radius(_evac.state(),
		_evac.ends_at + Evacuation.LIFT + float(_evac.rules.burn) * Evacuation.SPREAD * 0.5), _evac.fog_from * 0.5, 0.01)
	_world._reset_run()

	_place(_b, far)
	_leave()
	_skip(150.0)
	_check("in the last minute the fog kills", Evacuation.fog_kills(_evac.state(), _world.run_time), true)
	_b.alive = false
	_skip(DT)
	_check("the fallen are not waited for", _left(), 3.0, 0.01)
	_check("... and a fog that kills goes on killing", Evacuation.fog_kills(_evac.state(), _world.run_time), true)
	_world._reset_run()

	_place(_b, far)
	_leave()
	_place(_b, Vector3.ZERO)
	_skip(DT)
	_skip(2.8)
	_place(_b, far)
	_ends.clear()
	_skip(0.4)
	_check("who steps out as the short countdown ends is not left to burn", [_evac.stage, _evac.hurried, _ends],
		["leaving", false, []])
	_world._reset_run()

	_place(_b, far)
	_leave()
	_b.alive = false
	_world.respawns.pending[_b.player_name] = {"left": 100.0, "position": null, "health": 1.0}
	_skip(DT)
	_check("who is on the way back to life is waited for", _evac.hurried, false)
	_world.respawns.pending.clear()
	_skip(DT)
	_check("... the fallen for good are not", _evac.hurried, true)
	_b.alive = true
	_place(_b, far)
	_skip(Evacuation.SETTLE + DT)
	_check("one brought back outside the zone gets the whole countdown", [_evac.hurried, _left() > 170.0],
		[false, true])
	_world._reset_run()

	_place(_b, far)
	_leave()
	_world.players.erase(2)
	_skip(DT)
	_check("one who is gone is not waited for", _left(), 3.0, 0.01)
	_world.players[2] = _b
	_skip(Evacuation.SETTLE + DT)
	_check("... and is, once back and outside", _evac.hurried, false)
	_world._reset_run()

	_place(_b, far)
	_leave()
	_skip(178.0)
	_place(_b, Vector3.ZERO)
	_skip(DT)
	_check("it never makes the countdown longer", _left() < 2.0, true)
	_world._reset_run()

	_world.set_rule("evacuation_ready_time", 180.0)
	_place(_b, Vector3.ZERO)
	_leave()
	_place(_b, Vector3.ZERO)
	_skip(60.0)
	_check("a rule can keep it whole", _left(), 120.0, 0.01)
	_world.reset_rule("evacuation_ready_time")
	_world._reset_run()


func _check_end() -> void:
	_leave()
	_ended.clear()
	_ends.clear()
	# In the story the ship flies on unless told otherwise (tools/tests/journey.gd): this crew goes home.
	_evac.leaves_at -= Evacuation.SAME_WISH
	_world.player_interact(_a)
	_place(_a, Vector3(2.0, 0.0, 0.0))
	_place(_b, Vector3(40.0, 0.0, 0.0))
	_world.run_time = _evac.ends_at - 0.1
	_evac.step(DT)
	_check("not over before the last moment", _world.run_over, false)
	var beetle := _world.enemies.spawn(_world.enemies.defs[0].id, _at + Vector3(50.0, 0.0, 0.0), {}, 1.0)
	_skip(0.2)
	_check("those in the zone leave, the others stay behind", [_evac.stage, _ends], ["burning", [[[1], [2]]]])
	_check("the ship has not fired yet", [_world.run_over, _b.alive, _evac.fire_radius(_evac.state(), _world.run_time)],
		[false, true, 0.0])
	_check("nothing hurts who has left", [_world.ref_invulnerable({"kind": "player", "id": 1}),
		_world.ref_invulnerable({"kind": "player", "id": 2})], [true, false])
	_skip(Evacuation.LIFT)
	_check("the fire has not reached the other yet", [_b.alive, _world.enemies.alive[beetle]], [true, 1])
	_skip(float(_evac.rules.burn) * Evacuation.SPREAD)
	_check("... now it has, and the enemies too", [_b.alive, _world.enemies.alive_count], [false, 0])
	_check("... not who has left", [_a.alive, _world.run_over], [true, false])
	_skip(float(_evac.rules.burn))
	_check("the run is won when the sector has burned", [_world.run_over, _ended], [true, [true]])
	_world._reset_run()
	_check("they can be hurt again", _world.ref_invulnerable({"kind": "player", "id": 1}), false)
	_check("a new run knows nothing of it", _evac.stage, "none")


func _check_nobody() -> void:
	_leave()
	_ended.clear()
	for p: Player in [_a, _b]:
		_place(p, Vector3(40.0, 0.0, 0.0))
	_world.run_time = _evac.ends_at - 0.01
	_skip(0.1)
	_check("nobody in the zone: the ship fires all the same", _evac.stage, "burning")
	_skip(Evacuation.LIFT + float(_evac.rules.burn))
	_check("... and it is lost", _ended, [false])
	_world._reset_run()


## A connection that drops while the ship leaves: whoever is back under a new peer id is who they were.
func _check_back() -> void:
	_leave()
	_evac.leaves_at -= Evacuation.SAME_WISH
	_world.player_interact(_a)
	_place(_a, Vector3.ZERO)
	_place(_b, Vector3(40.0, 0.0, 0.0))
	_world.run_time = _evac.ends_at - 0.01
	_skip(0.1)
	_a = _rejoin(1, 3)
	_b = _rejoin(2, 4)
	_check("who has left is still safe", [_world.ref_invulnerable({"kind": "player", "id": 3}), _evac.saved], [true, [3]])
	_skip(Evacuation.LIFT + float(_evac.rules.burn))
	_check("... and who stayed behind still burns", [_a.alive, _b.alive], [true, false])
	_check("... and the ending does not call the first one lost", _world.stats._ending_facts().lost, ["T2"])
	_world._reset_run()
	_a = _rejoin(3, 1)
	_b = _rejoin(4, 2)


func _rejoin(was: int, now: int) -> Player:
	var pname := "T%d" % was
	_world._on_peer_left(was, pname)
	return _world._join_player(now, pname, "")


## The client's side, driven by hand.
func _check_view() -> void:
	var client := World.new()
	add_child(client)
	client.set_physics_process(false)
	client.set_process(false)
	client.level.build(1, false)
	client.boss_view = BossView.new()
	client.add_child(client.boss_view)
	client.boss_view.world = client
	client.evacuation_view = EvacuationView.new()
	client.add_child(client.evacuation_view)
	client.evacuation_view.setup(client)
	var view := client.evacuation_view
	view.set_process(false)
	view._process(0.1)
	_check("only the mark before the fight", [view.deploy, view.sight._mark.visible, _shown(view.sight._rings)], [0.0, true, 0])
	var boss: Dictionary = client.boss_view.state
	boss.merge({"stage": "fight", "hp": 100.0, "max_hp": 100.0}, true)
	_watch(view, 6.0)
	var full := view.deploy
	boss.hp = 50.0
	_watch(view, 0.1)
	_check("a hit unfolds it as a movement", view.deploy > full and view.deploy < 0.5, true)
	_watch(view, 6.0)
	var half := view.deploy
	_check("half the health: about half of it", half, 0.55, 0.01)
	boss.hp = 90.0
	_watch(view, 6.0)
	_check("... it does not fold back when the boss heals", view.deploy, half)
	_check("parts of it can be seen", view.sight.find_children("*", "MeshInstance3D", true, false).filter(
		func(m: MeshInstance3D) -> bool: return m.visible).size() > 3, true)

	_leave()
	var s := _evac.state()
	client.run_time = s.opens_at + 10.0
	view.apply(s.merged({"stage": "charge"}, true))
	view.apply(s.merged({"stage": "open"}, true))
	_watch(view, 4.0)
	_check("the gun is held on the zone, there is no shot", [view.sight._mark.visible, view.sight._shot[0].visible,
		view.sight._wall.visible, view.fire.visible], [true, false, true, false])
	_check("no fog yet", view.fog.visible, false)
	client.players = {1: _a, 2: _b}
	_place(_b, Vector3(40.0, 0.0, 0.0))
	_check("the prompt says how long it will take: the whole time", view.prompt(_a).ends_with("3:00"), true)
	_place(_b, Vector3.ZERO)
	_check("... with everybody here only the last seconds", view.prompt(_a).ends_with("0:03"), true)
	client.players = {}
	client.run_time = s.ends_at - 90.0
	view.apply(s)
	_watch(view, 0.05)
	_check("the fog is where the server has it", view.fog_radius(), Evacuation.fog_radius(s, client.run_time), 1.0)
	_check("... and drawn", view.fog.visible, true)
	_check("the map shows it all round a small zone", Minimap.fog_shapes(Vector2(20, 5), 25.0, 90.0).size(), 2)
	_check("... not when all is clear", Minimap.fog_shapes(Vector2.ZERO, 200.0, 90.0).size(), 0)
	_check("... and everywhere when the zone is far", _area(Minimap.fog_shapes(Vector2(500, 0), 20.0, 90.0)),
		PI * 90.0 * 90.0, 200.0)
	_check("minutes and seconds", [EvacuationView.time_text(180.0), EvacuationView.time_text(59.2)], ["3:00", "1:00"])
	client.run_time = s.ends_at - 60.0
	_watch(view, 0.05)
	var stood := Evacuation.fog_radius(s, client.run_time)
	view.apply(s.merged({"hurried": true, "time": 3.0, "poison_time": 0.0, "fog_start": stood,
		"ends_at": client.run_time + 3.0}, true))
	_watch(view, 0.05)
	_check("cut short: the fog is still there and has not jumped", [view.fog.visible, absf(view.fog_radius() - stood) < 1.0],
		[true, true])
	var cut := view.fog_radius()
	view.apply(s)
	_check("the whole countdown is back: the fog does not jump out", view.fog_radius(), cut, 0.5)
	_watch(view, 2.0)
	_check("... it draws back to where the server has it", view.fog_radius(), Evacuation.fog_radius(s, client.run_time), 1.0)
	client.run_time = s.ends_at + 1.0
	view.apply(s.merged({"stage": "burning", "saved": [1]}, true))
	_watch(view, 0.1)
	_check("who was in the zone is gone, the others are not", [view.took(_a), view.took(_b)], [true, false])
	_check("no shot before that", [view.sight._shot[0].visible, view.fire.visible], [false, false])
	client.run_time = s.ends_at + Evacuation.LIFT + 1.0
	_watch(view, 0.1)
	_check("then it falls and the sector burns", [view.sight._shot[0].visible, view.fire.visible, view.fog.visible],
		[true, true, false])
	_check("the sight and the zone are gone", [view.sight._mark.visible, view.sight._wall.visible], [false, false])
	var own := Transform3D(Basis.IDENTITY, _at + Vector3.UP)
	client.run_time = s.ends_at + Evacuation.LIFT * 2.0
	_watch(view, 0.1)
	_check("the camera of who left has risen", view.camera_from(own, _a).origin.y - _at.y, EvacuationView.VIEW_UP, 0.1)
	_check("... of who stayed has not", view.camera_from(own, _b), own)
	view.apply(s.merged({"stage": "none"}, true))
	boss.stage = "idle"
	_watch(view, 3.0)
	_check("a new run: all gone", [view.deploy, view.fog.visible, view.fire.visible, view.sight._wall.visible],
		[0.0, false, false, false])
	client.free()


# --- Helpers -------------------------------------------------------------------

func _player(peer: int) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, Vector3(0.0, 0.1, 0.0))
	_world.set_character(p, "")
	p.hp = p.stats.max_health
	return p


## Puts a player on the ground this far from the middle of the zone.
func _place(p: Player, off: Vector3) -> void:
	var at := _at + off
	p.teleport(Vector3(at.x, _world.level.height_at(at.x, at.z), at.z))


func _kill_boss() -> void:
	var fight := _world.boss_fight
	fight.activate(NOBODY)
	fight.step(60.0)
	Combat.deal(_world, {"kind": "player", "id": 1}, {"kind": "enemy", "id": fight.slot}, 1.0e7, "pure", 0.0)
	_world.enemies.clear()
	# What it leaves behind lies in the zone too, and the interact key would take that first.
	_world.pickups.clear()


## Straight to the countdown.
func _leave() -> void:
	_kill_boss()
	_skip(3.1)
	_place(_a, Vector3.ZERO)
	_evac.try_leave(_a)
	_check("the countdown runs", _evac.stage, "leaving")


func _left() -> float:
	return Evacuation.time_left(_evac.state(), _world.run_time)


## Lets the evacuation run, and nothing else.
func _skip(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_world.run_time += DT
		_evac.step(DT)


func _effects(seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		_b._step_effects(0.05)


func _watch(view: EvacuationView, seconds: float) -> void:
	for i in roundi(seconds / 0.05):
		view._process(0.05)
		view.clock = view.world.run_time


func _stacks(p: Player) -> int:
	return Effects.stacks(_world, {"kind": "player", "id": p.peer_id}, "void_poison")


func _shown(parts: Array[MeshInstance3D]) -> int:
	return parts.filter(func(m: MeshInstance3D) -> bool: return m.visible).size()


func _area(shapes: Array[PackedVector2Array]) -> float:
	var sum := 0.0
	for shape in shapes:
		for i in shape.size():
			sum += shape[i].cross(shape[(i + 1) % shape.size()]) * 0.5
	return absf(sum)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool = absf(float(got) - float(want)) <= tolerance if tolerance > 0.0 else got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
