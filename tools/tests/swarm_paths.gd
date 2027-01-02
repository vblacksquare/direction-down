extends Node
## Shared pathfinding (SwarmNav) on a real server-side World, on flat test ground with walls put into its
## height map: a walker goes round a wall and up stairs to a platform, a golem and the boss keep to gaps wide
## enough for them, a spider climbs a low wall and walks round a tall one, a wisp flies over, a moving target
## is followed, and the search stays within its budget per step. Also load control (LoadControl).
## Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/swarm_paths.gd

const DT := 1.0 / 30.0
## The test ground.
const AREA := Rect2(-40.0, -30.0, 80.0, 80.0)

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	preload("res://tools/tests/lib/walking_boss.gd").install()
	# A small melee walker: the base game's melee enemies all climb.
	Content.register_enemy(EnemyDef.new({"id": "test_walker", "speed": 4.0, "radius": 0.4, "height": 0.8}, "test"))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	_world.set_physics_process(false)
	_world.invulnerable = true
	# These are about the paths: no moods bending them (tools/tests/enemy_tactics.gd).
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_check_walker_round_wall()
	_check_wide_bodies_and_gaps()
	_check_climber()
	_check_flyer()
	_check_stairs()
	_check_moving_target()
	_check_budget()
	_check_load_control()
	print("[test] swarm_paths: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_walker_round_wall() -> void:
	_flat()
	_box(Rect2(-10.0, 10.0, 20.0, 1.0), 4.0)
	var run := _chase("test_walker", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, 18.0), 20.0)
	_check("a walker gets round a wall to a player behind it", run.reached, true)
	_check("... round its end", run.widest > 9.5, true)
	_check("... never on the wall", run.highest, 0.0, 0.001)
	_box(Rect2(-30.0, 10.0, 60.0, 1.0), 4.0)
	run = _chase("test_walker", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, 11.3), 3.0)
	_check("... and does not attack through a wall a metre thick", run.reached, false)


## A wall across the ground with a narrow gap in the middle and open ends far off.
func _check_wide_bodies_and_gaps() -> void:
	_flat()
	_box(Rect2(-13.0, 10.0, 12.0, 2.0), 4.0)
	_box(Rect2(1.0, 10.0, 12.0, 2.0), 4.0)
	var run := _chase("test_walker", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, 20.0), 20.0)
	_check("a small walker takes a narrow gap", run.reached and run.widest < 2.0, true)
	run = _chase("golem", Vector3(0.0, 0.0, -4.0), Vector3(0.0, 0.0, 34.0), 40.0)
	_check("a golem gets to a player past it", run.reached, true)
	_check("... round the end, not through the gap", run.widest > 12.0, true)
	run = _chase("walker", Vector3(0.0, 0.0, -4.0), Vector3(0.0, 0.0, 26.0), 40.0)
	_check("the boss walks round a wall to a player", run.reached, true)
	_check("... round its end", run.widest > 12.0, true)


func _check_climber() -> void:
	_flat()
	_box(Rect2(-8.0, 10.0, 16.0, 1.0), 3.0)
	var run := _chase("spider", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, 18.0), 15.0)
	_check("a spider climbs straight over a low wall", run.reached and run.highest > 2.9 and run.widest < 1.0, true)
	_box(Rect2(-8.0, 10.0, 16.0, 1.0), 30.0)
	run = _chase("spider", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, 18.0), 20.0)
	_check("... and walks round a tall one", run.reached and run.widest > 7.0 and run.highest < 1.0, true)


func _check_flyer() -> void:
	_flat()
	_box(Rect2(-15.0, 10.0, 30.0, 1.0), 6.0)
	var run := _chase("wisp", Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, 14.0), 20.0)
	_check("a wisp with no line of shot flies over the wall", run.reached and run.highest > 6.0, true)
	_check("... straight, with no field built for it", _world.enemies.nav.field_count(), 0)


## A platform 3 m high with stairs on its far side.
func _check_stairs() -> void:
	_flat()
	_box(Rect2(-4.0, 14.0, 8.0, 6.0), 3.0)
	for k in 5:
		_box(Rect2(-4.0 + k * 1.5, 20.0, 1.5, 2.0), 3.0 - k * 0.5 - 0.5)
	var run := _chase("test_walker", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 3.0, 16.0), 30.0)
	_check("a walker finds the stairs up to a player on a platform", run.reached and run.highest > 2.9, true)

	_flat()
	_box(Rect2(-4.0, 14.0, 8.0, 6.0), 3.0)
	_box(Rect2(-10.0, 8.0, 14.0, 1.0), 4.0)
	run = _chase("test_walker", Vector3(-4.0, 0.0, 0.0), Vector3(0.0, 3.0, 16.0), 20.0)
	_check("with no way up, it comes round to the foot of the platform",
		run.end.z > 10.0 and Vector2(run.end.x, run.end.z - 16.0).length() < 7.0, true)


func _check_moving_target() -> void:
	_flat()
	_box(Rect2(-10.0, 10.0, 20.0, 1.0), 4.0)
	_box(Rect2(-1.0, 11.0, 1.0, 20.0), 4.0)
	var enemies := _world.enemies
	var p := _player(1, Vector3(6.0, 0.0, 18.0))
	var i := enemies.spawn("test_walker", Vector3(0.0, 0.0, 2.0), {}, 1.0)
	var reached := false
	var moved := false
	for tick in 900:
		enemies.step(DT)
		# Once the walker is round the first end, the player is suddenly on the other side of the divider.
		if not moved and enemies.pos[i].z > 12.0:
			moved = true
			p.position = Vector3(-7.0, 0.0, 18.0)
		if moved and enemies.pos[i].distance_to(p.position) < 1.6:
			reached = true
			break
	_check("the player moves while chased", moved, true)
	_check("... and is still reached", reached, true)
	enemies.kill(i)
	_remove(p)


## The search is spread over steps, and a field being rebuilt goes on serving the last one.
func _check_budget() -> void:
	_flat()
	var nav := SwarmNav.new(_world.level, _world.enemies.defs)
	var walker: int = _world.enemies.type_of["test_walker"]
	var golem: int = _world.enemies.type_of["golem"]
	var at := Vector3(0.0, 0.0, 0.0)
	var from := Vector3(10.0, 0.0, 0.0)
	var targets := [[1, at]]
	var steps := 0
	var way := Vector3.ZERO
	var longest := 0
	while way == Vector3.ZERO and steps < 100:
		var t := Time.get_ticks_usec()
		nav.step(targets)
		longest = maxi(longest, Time.get_ticks_usec() - t)
		way = nav.direction(walker, from, 1)
		steps += 1
	# Heights and search of one field: at most SIZE * SIZE * 1.5 units.
	var most := ceili(SwarmNav.SIZE * SwarmNav.SIZE * 1.5 / SwarmNav.BUDGET) + 2
	_check("a field takes several steps to build", steps > 5 and steps <= most, true)
	_check("... and points at the player", way.x < -0.7, true)
	print("       longest step %.2f ms, built in %d steps" % [longest / 1000.0, steps])

	targets = [[1, Vector3(20.0, 0.0, 0.0)]]
	nav.step(targets)
	_check("a player who moved starts a rebuild", nav.building_count(), 1)
	_check("... and the old field serves meanwhile", nav.direction(walker, from, 1).x < -0.7, true)
	for k in most:
		nav.step(targets)
		nav.direction(walker, from, 1)
	_check("... until the new one does", nav.direction(walker, from, 1).x > 0.7, true)

	nav.direction(golem, from, 1)
	for k in most:
		nav.step(targets)
	_check("each kind of body has its field", nav.field_count(), 2)
	for k in SwarmNav.KEEP_STEPS + 1:
		nav.step(targets)
	_check("fields nobody asks are dropped", nav.field_count(), 0)

	targets = [[1, at], [2, Vector3(3.0, 0.0, 0.0)]]
	nav.step(targets)
	nav.direction(walker, from, 1)
	nav.direction(walker, from, 2)
	_check("players close together share a field", nav.field_count(), 1)
	targets = [[1, at], [2, Vector3(30.0, 0.0, 0.0)]]
	nav.step(targets)
	nav.direction(walker, from, 1)
	nav.direction(walker, from, 2)
	_check("players far apart have one each", nav.field_count(), 2)


func _check_load_control() -> void:
	var load_control := LoadControl.new(_world)
	load_control.budget_ms = 10.0
	var run := func(ms: float, windows: int) -> void:
		for k in windows * LoadControl.WINDOW:
			load_control.record(int(ms * 1000.0))
	run.call(8.0, 5)
	_check("ticks within budget change nothing", load_control.level, 0)
	# The first level only takes more under the swarm mind (tools/tests/swarm_mind.gd); the next spawns fewer.
	run.call(14.0, 2)
	_check("ticks over budget slow the director", load_control.spawn_scale < 1.0, true)
	_check("... and far enemies think less often", _world.enemies.lod_every > EnemyWorld.LOD_EVERY
		and _world.enemies.far < EnemyWorld.FAR, true)
	run.call(30.0, 10)
	_check("... by no more than the last level", load_control.level, LoadControl.LEVELS.size() - 1)
	run.call(2.0, LoadControl.CALM_WINDOWS * (LoadControl.LEVELS.size() - 1))
	_check("room again brings everything back", load_control.level, 0)
	_check("... the far enemies too", _world.enemies.lod_every == EnemyWorld.LOD_EVERY
		and _world.enemies.far == EnemyWorld.FAR, true)
	load_control.set_budget(0.0)
	run.call(100.0, 3)
	_check("a budget of 0 turns it off", load_control.level, 0)


# --- Helpers -------------------------------------------------------------------

## One enemy after a player who stands still: {"reached", "end", "highest" (its feet), "widest" (how far
## from x = 0 it went)}. Reached: in attack range (ranged: with a shot; melee: with nothing in the way).
func _chase(id: String, from: Vector3, to: Vector3, seconds: float) -> Dictionary:
	var enemies := _world.enemies
	enemies.nav = SwarmNav.new(_world.level, enemies.defs)
	var p := _player(1, to)
	var i := enemies.spawn(id, from, {}, 1.0)
	var def := enemies.defs[enemies.etype[i]]
	var out := {"reached": false, "end": Vector3.ZERO, "highest": 0.0, "widest": 0.0}
	for tick in int(seconds / DT):
		enemies.step(DT)
		var at := enemies.pos[i]
		out.highest = maxf(out.highest, at.y)
		out.widest = maxf(out.widest, absf(at.x))
		var flat := Vector2(at.x - to.x, at.z - to.z).length()
		if def.projectile != "":
			out.reached = flat <= enemies.attack_range_of(i) and enemies._line_clear(enemies.center_of(i), to + Vector3.UP)
		else:
			out.reached = flat <= enemies.attack_range_of(i) and absf(at.y - to.y) < EnemyWorld.MELEE_REACH_Y \
				and enemies.follow[i] == 0
		if out.reached:
			break
	out.end = enemies.pos[i]
	enemies.kill(i)
	_world.projectiles.clear()
	_remove(p)
	return out


func _flat() -> void:
	_box(AREA, 0.0)


## Sets the ground under `area` (x, z) to `top`.
func _box(area: Rect2, top: float) -> void:
	var level := _world.level
	var z := area.position.y + Level.HCELL * 0.5
	while z < area.end.y:
		var x := area.position.x + Level.HCELL * 0.5
		while x < area.end.x:
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			level.heights[cz * level._hsize + cx] = top
			x += Level.HCELL
		z += Level.HCELL


func _player(peer: int, at: Vector3) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, at)
	p.position = at
	p.hp = p.stats.max_health
	return p


func _remove(p: Player) -> void:
	_world.players.erase(p.peer_id)
	p.free()


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
