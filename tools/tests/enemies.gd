extends Node
## Enemy behaviour on a real server-side World with the base game loaded: a spider climbs a wall up to a
## player standing on it and bites when its animation does; a golem throws its boulder from its hand when
## its animation does. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/enemies.gd

const DT := 1.0 / 30.0
## A flat test ground, and a wall of WALL_TOP metres across all of it from WALL_Z0 to WALL_Z1.
const AREA_X := 12.0
const AREA_Z0 := 4.0
const AREA_Z1 := 40.0
const WALL_Z0 := 24.0
const WALL_Z1 := 30.0
const WALL_TOP := 4.0

var _world: World
var _frames := 0
var _failed := 0


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Nothing moves on its own: no director, no AI but the steps run here, no snapshots.
	_world.set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_flatten(false)
	_check_spider_climbs()
	_flatten(false)
	_check_golem_throws()
	print("[test] enemies: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


func _check_spider_climbs() -> void:
	_flatten(true)
	var p := _player(Vector3(0.0, WALL_TOP, 27.0))
	var enemies := _world.enemies
	var i := enemies.spawn("spider", Vector3(0.0, 0.0, 14.0), {}, 1.0)
	enemies.attack_cd[i] = 0.0
	var on_face := false
	var faced_wall := true
	var highest := 0.0
	var top_tick := -1
	for tick in 200:
		enemies.step(DT)
		var at := enemies.pos[i]
		highest = maxf(highest, at.y)
		if at.z < WALL_Z0 and at.y > 1.0 and at.y < WALL_TOP - 1.0:
			on_face = true
			# Facing the wall (+z): yaw of a look along +z.
			faced_wall = faced_wall and absf(angle_difference(enemies.yaw[i], PI)) < 0.05
		if at.z >= WALL_Z0 and is_equal_approx(at.y, WALL_TOP):
			top_tick = tick
			break
	_check("the spider goes up the face of the wall", on_face, true)
	_check("... looking at the wall", faced_wall, true)
	_check("... and gets onto its top", top_tick >= 0, true)
	_check("... never higher than the top", highest, WALL_TOP, 0.001)

	# Bite: the attack starts, and the player is hurt only when the animation bites.
	var full := p.hp
	var count := enemies.attack_count[i]
	var started := -1
	var hurt := -1
	for tick in 120:
		enemies.step(DT)
		if started < 0 and enemies.attack_count[i] != count:
			started = tick
		if p.hp < full:
			hurt = tick
			break
	var bite := _socket_time("spider")
	_check("the spider attacks the player on the wall top", started >= 0, true)
	_check("... and bites at the socket's time", (hurt - started) * DT, bite, DT * 1.5)
	enemies.kill(i)
	p.queue_free()
	_world.players.erase(p.peer_id)


func _check_golem_throws() -> void:
	var p := _player(Vector3(0.0, 0.0, 26.0))
	var enemies := _world.enemies
	var i := enemies.spawn("golem", Vector3(0.0, 0.0, 12.0), {}, 1.0)
	enemies.attack_cd[i] = 0.0
	var count := enemies.attack_count[i]
	var shots := _world.projectiles.count
	var started := -1
	var thrown := -1
	for tick in 120:
		enemies.step(DT)
		if started < 0 and enemies.attack_count[i] != count:
			started = tick
		if _world.projectiles.count > shots:
			thrown = tick
			break
	_check("the golem starts a throw", started >= 0, true)
	_check("... and lets the boulder go at the socket's time", (thrown - started) * DT, _socket_time("golem"), DT * 1.5)
	if thrown < 0:
		return
	var from := _world.projectiles.pos[_world.projectiles.count - 1]
	var feet := enemies.pos[i]
	var def: EnemyDef = Content.enemies["golem"]
	var anim := EnemyAnim.of(def.model)
	var socket := anim.attack_socket()
	var want_height: float = socket.position.y * def.height / anim.height
	_check("... from the raised hand, not the centre", from.y - feet.y, want_height, 0.01)
	_check("... in front of the golem, towards the player", from.z > feet.z, true)
	enemies.kill(i)
	p.queue_free()
	_world.players.erase(p.peer_id)


# --- Helpers -------------------------------------------------------------------

## Clears the test ground of the generated level; with `wall`, puts the wall across it.
func _flatten(wall: bool) -> void:
	var level := _world.level
	var z := AREA_Z0
	while z < AREA_Z1:
		var x := -AREA_X
		while x < AREA_X:
			var cx := floori((x + level.outer_half) / Level.HCELL)
			var cz := floori((z + level.outer_half) / Level.HCELL)
			var h := WALL_TOP if wall and z >= WALL_Z0 and z < WALL_Z1 else 0.0
			level.heights[cz * level._hsize + cx] = h
			x += Level.HCELL
		z += Level.HCELL


func _player(at: Vector3) -> Player:
	var p := _world._create_player(1, "T1", false, at)
	p.position = at
	p.hp = p.stats.max_health
	return p


func _socket_time(enemy: String) -> float:
	var def: EnemyDef = Content.enemies[enemy]
	return float(EnemyAnim.of(def.model).attack_socket().time)


func _check(what: String, got: Variant, want: Variant, tolerance: float = 0.0) -> void:
	var ok: bool
	if tolerance > 0.0:
		ok = absf(float(got) - float(want)) <= tolerance
	else:
		ok = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
