extends Node
## Enemy behaviour on a real server-side World with the base game loaded: a spider climbs a wall up to a
## player standing on it and bites when its animation does; a golem throws its boulder from its hand when
## its animation does. Bodies as ground: a spider climbs over a golem in its way and rides on its back, a
## pressing horde of spiders piles up, and a jumper (a test enemy) leaps onto a golem's back and a ledge.
## Exits with code 1 if a check fails.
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
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
	# A jumper only for these checks; registered before the world, which fixes the enemy type table.
	Content.register_enemy(EnemyDef.new({"id": "test_jumper", "speed": 5.0, "radius": 0.4, "height": 0.8,
		"jump_height": 4.5}, "test"))
	_world = World.new()
	add_child(_world)
	_world.setup_server(1)
	# Nothing moves on its own: no director, no AI but the steps run here, no snapshots.
	_world.set_physics_process(false)
	# Bodies and blows on a straight way here: no moods bending it (tools/tests/enemy_tactics.gd).
	_world.set_rule("enemy_mood_time", 0.0, "test")


func _physics_process(_delta: float) -> void:
	_frames += 1
	if _frames != 3:
		return
	_flatten(false)
	_check_spider_climbs()
	_flatten(false)
	_check_golem_throws()
	_flatten(false)
	_check_spider_over_golem()
	_check_rider()
	_check_horde_piles()
	_check_jumper()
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


## A golem that does not move stands between a spider and the player: the spider goes up its side facing
## it, crosses its back and comes down on the far side.
func _check_spider_over_golem() -> void:
	var p := _player(Vector3(0.0, 0.0, 38.0))
	var enemies := _world.enemies
	var g := _frozen_golem(Vector3(0.0, 0.0, 22.0))
	var golem_top := enemies.pos[g].y + (Content.enemies["golem"] as EnemyDef).height
	var i := enemies.spawn("spider", Vector3(0.0, 0.0, 14.0), {}, 1.0)
	var on_side := false
	var faced := true
	var on_back := false
	var past := false
	var lowest := 0.0
	for tick in 300:
		enemies.step(DT)
		p.hp = p.stats.max_health
		var at := enemies.pos[i]
		lowest = minf(lowest, at.y)
		if at.z < 22.0 and at.y > 0.5 and at.y < golem_top - 0.5:
			on_side = true
			faced = faced and absf(angle_difference(enemies.yaw[i], PI)) < 0.3
		if is_equal_approx(at.y, golem_top) and enemies.carrier[i] == g:
			on_back = true
		if on_back and at.z > 23.5 and at.y < 0.01:
			past = true
			break
	_check("a spider goes up the side of a golem in its way", on_side, true)
	_check("... facing it", faced, true)
	_check("... gets onto its back", on_back, true)
	_check("... and down past it", past, true)
	_check("... never below the ground", lowest, 0.0, 0.001)
	enemies.kill(i)
	enemies.kill(g)
	p.queue_free()
	_world.players.erase(p.peer_id)


## A spider that keeps still on a walking golem's back moves along with it.
func _check_rider() -> void:
	var p := _player(Vector3(0.0, 0.0, 39.0))
	var enemies := _world.enemies
	var g := enemies.spawn("golem", Vector3(0.0, 0.0, 8.0), {}, 1.0)
	enemies.attack_cd[g] = 1000.0
	var top := enemies.pos[g].y + (Content.enemies["golem"] as EnemyDef).height
	var i := enemies.spawn("spider", Vector3(0.3, 0.0, 8.0), {}, 1.0)
	enemies.pos[i] = Vector3(0.3, top, 8.0)
	enemies.speed[i] = 0.0
	enemies.step(DT)
	var offset := enemies.pos[i] - enemies.pos[g]
	var drift := 0.0
	for tick in 90:
		enemies.step(DT)
		var o := enemies.pos[i] - enemies.pos[g]
		drift = maxf(drift, Vector2(o.x - offset.x, o.z - offset.z).length())
	_check("the golem walks", enemies.pos[g].z > 10.0, true)
	_check("a spider on its back moves along with it", drift, 0.0, 0.1)
	_check("... staying on its back", enemies.pos[i].y, top, 0.01)
	enemies.kill(i)
	enemies.kill(g)
	p.queue_free()
	_world.players.erase(p.peer_id)


## A column of spiders runs at a player: the ones behind climb over the ones that got there first.
func _check_horde_piles() -> void:
	var p := _player(Vector3(0.0, 0.0, 34.0))
	var enemies := _world.enemies
	var spiders: Array[int] = []
	for k in 14:
		spiders.append(enemies.spawn("spider", Vector3((k % 3 - 1) * 0.4, 0.0, 10.0 + k * 0.9), {}, 1.0))
	var highest := 0.0
	var lowest := 0.0
	var riders := 0
	for tick in 300:
		enemies.step(DT)
		p.hp = p.stats.max_health
		for i in spiders:
			highest = maxf(highest, enemies.pos[i].y)
			# Against the ground under it: a flanking spider can leave the flattened patch.
			lowest = minf(lowest, enemies.pos[i].y - _world.level.height_at(enemies.pos[i].x, enemies.pos[i].z))
			if enemies.pos[i].y > 0.6 and enemies.carrier[i] >= 0:
				riders += 1

	_check("spiders of a horde climb onto each other", riders > 0, true)
	_check("... the pile no higher than they can bite the player from", highest < EnemyWorld.MELEE_REACH_Y, true)
	_check("... and none below the ground", lowest, 0.0, 0.001)
	for i in spiders:
		enemies.kill(i)
	p.queue_free()
	_world.players.erase(p.peer_id)


## A jumper leaps onto the back of a golem in its way and runs on; and up onto a wall top within its reach.
func _check_jumper() -> void:
	var p := _player(Vector3(0.0, 0.0, 38.0))
	var enemies := _world.enemies
	var g := _frozen_golem(Vector3(0.0, 0.0, 22.0))
	var golem_top := enemies.pos[g].y + (Content.enemies["golem"] as EnemyDef).height
	var i := enemies.spawn("test_jumper", Vector3(0.0, 0.0, 14.0), {}, 1.0)
	var landed := false
	var past := false
	for tick in 300:
		enemies.step(DT)
		p.hp = p.stats.max_health
		var at := enemies.pos[i]
		if is_equal_approx(at.y, golem_top) and enemies.vel[i].y == 0.0:
			landed = true
		if landed and at.z > 23.5 and at.y < 0.01:
			past = true
			break
	_check("a jumper leaps onto the back of a golem in its way", landed, true)
	_check("... and runs on past it", past, true)
	enemies.kill(i)
	enemies.kill(g)
	p.queue_free()
	_world.players.erase(p.peer_id)

	_flatten(true)
	p = _player(Vector3(0.0, WALL_TOP, 27.0))
	i = enemies.spawn("test_jumper", Vector3(0.0, 0.0, 14.0), {}, 1.0)
	var up := false
	for tick in 200:
		enemies.step(DT)
		if enemies.pos[i].z >= WALL_Z0 and is_equal_approx(enemies.pos[i].y, WALL_TOP):
			up = true
			break
	_check("a jumper leaps onto a wall top within its jump height", up, true)
	enemies.kill(i)
	p.queue_free()
	_world.players.erase(p.peer_id)
	_flatten(false)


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


## A golem that neither moves nor throws.
func _frozen_golem(at: Vector3) -> int:
	var g := _world.enemies.spawn("golem", at, {}, 1.0)
	_world.enemies.speed[g] = 0.0
	_world.enemies.attack_cd[g] = 1000.0
	return g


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
