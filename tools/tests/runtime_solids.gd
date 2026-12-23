extends Node
## Solids put into a level during a run (Solids), roofs, obstacle and moving map objects, placed pickups and the mods'
## interact candidates, on a server-side World. Exits with code 1 if a check fails.
##
## Usage: godot --headless --path . --script res://tools/tests/run.gd -- res://tools/tests/runtime_solids.gd

const DT := 1.0 / 30.0
## The ground the enemy tests run on, flattened.
const AREA := Rect2(-40.0, -30.0, 80.0, 80.0)

var _world: World
var _api: ModApi
var _frames := 0
var _failed := 0
var _used: Array = []
var _updates: Array = []


func _ready() -> void:
	TranslationServer.set_locale("ru")
	Mods.load_all("server")
	var info := ModInfo.new()
	info.id = "test"
	_api = ModApi.new(info)
	Content.register_enemy(EnemyDef.new({"id": "test_walker", "speed": 4.0, "radius": 0.4, "height": 0.8}, "test"))
	_api.map_object({"id": "test_block", "body_size": Vector3(20.0, 3.0, 1.0), "obstacle": true})
	_api.map_object({"id": "test_soft", "body_size": Vector3(20.0, 3.0, 1.0)})
	_api.map_object({"id": "test_watched", "body_size": Vector3.ZERO, "update": func(_node: Node3D, o: Dictionary) -> void:
		_updates.append([o.id, o.state.get("on", false), o.used])})
	_api.planet({"id": "test_hut", "generator": _lay_out})
	# The checks act on what they spawn at once: nothing here waits for it to come into the world (enemy_appear.gd).
	Hooks.on("enemy.spawned", func(ctx: Dictionary) -> void: ctx.world.enemies.settle(ctx.enemy))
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
	_run()


func _run() -> void:
	_check_heights()
	_check_wall_and_nav()
	_check_shots()
	_check_roof()
	await _check_player()
	_check_pushed_out()
	_check_objects()
	_check_pickups()
	await _check_interact()
	_check_layout()
	print("[test] runtime_solids: %s" % ("ok" if _failed == 0 else "%d failed" % _failed))
	get_tree().quit(1 if _failed > 0 else 0)


# --- The height map -------------------------------------------------------------

func _check_heights() -> void:
	var level := _world.level
	var before := level.heights.duplicate()
	var a := _world.solids.add({"center": Vector3(0.0, 1.0, -20.0), "size": Vector3(8.0, 2.0, 1.0)})
	var b := _world.solids.add({"center": Vector3(0.0, 2.0, -20.0), "size": Vector3(2.0, 4.0, 2.0), "yaw": 0.7})
	var c := _world.solids.add({"center": Vector3(1.0, 1.0, -20.0), "size": Vector3(3.0, 2.0, 0.2), "yaw": PI / 4.0})
	_check("a solid is on the height map", level.height_at(3.5, -20.0) > 1.9, true)
	_check("... and the taller one over it", level.height_at(0.0, -20.0) > 3.9, true)
	_world.solids.remove(a)
	_check("removing one leaves the others", level.height_at(0.0, -20.0) > 3.9, true)
	_world.solids.remove(b)
	_world.solids.remove(c)
	_check("all gone: the ground is as it was, to the bit", level.heights == before, true)
	var slant := _world.solids.add({"center": Vector3(0.0, 2.0, -20.0), "size": Vector3(12.0, 4.0, 0.2), "yaw": PI / 4.0})
	var holes := 0
	for k in range(-50, 51):
		var p := Vector3(k * 0.08, 0.0, 0.0).rotated(Vector3.UP, PI / 4.0) + Vector3(0.0, 0.0, -20.0)
		holes += 1 if level.height_at(p.x, p.z) < 3.9 else 0
	_check("a thin slanted wall has no gaps in the grid", holes, 0)
	_world.solids.remove(slant)
	_check("... and goes without a trace", level.heights == before, true)
	var bad := _world.solids.add({"center": Vector3.ZERO, "size": Vector3(1.0, -1.0, 1.0)})
	_check("a box with no size is refused", bad, -1)


# --- Enemies ---------------------------------------------------------------------

func _check_wall_and_nav() -> void:
	_flat()
	var flat := _world.level.heights.duplicate()
	var from := Vector3(0.0, 0.0, 2.0)
	var to := Vector3(0.0, 0.0, 18.0)
	var run := _chase("test_walker", from, to, 20.0)
	_check("with nothing in the way a walker goes straight", run.reached and run.widest < 1.0, true)
	var wall := _world.solids.add({"center": Vector3(0.0, 2.0, 10.0), "size": Vector3(20.0, 4.0, 1.0)})
	run = _chase("test_walker", from, to, 20.0)
	_check("it goes round a wall that was put up", run.reached and run.widest > 9.5 and run.highest < 0.1, true)
	_world.solids.remove(wall)
	_check("the ground is as before", _world.level.heights == flat, true)
	run = _chase("test_walker", from, to, 20.0)
	_check("... and through once it is gone", run.reached and run.widest < 1.0, true)

	# While it is chasing: the path field built without the wall (or with it) is searched anew.
	var p := _player(1, to)
	var enemies := _world.enemies
	enemies.nav = SwarmNav.new(_world.level, enemies.defs)
	var i := enemies.spawn("test_walker", from, {}, 1.0)
	_steps(20)
	wall = _world.solids.add({"center": Vector3(0.0, 2.0, 10.0), "size": Vector3(20.0, 4.0, 1.0)})
	var widest := 0.0
	var reached := false
	for k in 900:
		enemies.step(DT)
		widest = maxf(widest, absf(enemies.pos[i].x))
		if enemies.pos[i].distance_to(p.position) < 1.6:
			reached = true
			break
	_check("a wall put up mid-chase sends it round", reached and widest > 9.5, true)
	enemies.kill(i)
	i = enemies.spawn("test_walker", Vector3(0.0, 0.0, 6.0), {}, 1.0)
	_steps(45)
	_check("it has set off round the wall", absf(enemies.pos[i].x) > 1.0, true)
	_world.solids.remove(wall)
	var at_removal := absf(enemies.pos[i].x)
	widest = 0.0
	reached = false
	for k in 900:
		enemies.step(DT)
		widest = maxf(widest, absf(enemies.pos[i].x))
		if enemies.pos[i].distance_to(p.position) < 1.6:
			reached = true
			break
	_check("the wall taken down mid-chase, it turns for the player", reached and widest < at_removal + 1.0, true)
	enemies.kill(i)
	_remove(p)
	_world.projectiles.clear()


func _check_shots() -> void:
	_flat()
	var level := _world.level
	var at := Vector3(0.0, 1.0, 10.0)
	_check("nothing stops a shot here", ProjectileMotion.blocked(level, at), false)
	var id := _world.solids.add({"center": Vector3(0.0, 1.0, 10.0), "size": Vector3(4.0, 2.0, 1.0)})
	_check("a solid stops projectiles", ProjectileMotion.blocked(level, at), true)
	_check("... and enemies do not shoot through it",
		_world.enemies._line_clear(Vector3(0.0, 1.0, 5.0), Vector3(0.0, 1.0, 15.0)), false)
	_world.solids.open(id, true)
	_check("an open door does not", ProjectileMotion.blocked(level, at), false)
	_world.solids.open(id, false)
	_check("closed again it does", ProjectileMotion.blocked(level, at), true)
	_world.solids.remove(id)
	_check("removed, nothing is left", ProjectileMotion.blocked(level, at), false)


# --- Roofs ------------------------------------------------------------------------

func _check_roof() -> void:
	_flat()
	var level := _world.level
	var before := level.heights.duplicate()
	var roof := _world.solids.add({"center": Vector3(0.0, 3.2, 10.0), "size": Vector3(12.0, 0.4, 8.0), "walkable": false})
	_check("a roof is not on the height map", level.heights == before, true)
	_check("... a shot under it flies", ProjectileMotion.blocked(level, Vector3(0.0, 2.0, 10.0)), false)
	_check("... into it does not", ProjectileMotion.blocked(level, Vector3(0.0, 3.2, 10.0)), true)
	_check("... and bounces down off it", ProjectileMotion.surface_normal(level, Vector3(0.0, 2.8, 10.0), Vector3(0.0, 3.1, 10.0)),
		Vector3.DOWN)
	_check("... above it flies", ProjectileMotion.blocked(level, Vector3(0.0, 4.0, 10.0)), false)
	var run := _chase("test_walker", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, 12.0), 15.0)
	_check("a walker walks under it", run.reached and run.highest < 0.1 and run.widest < 1.0, true)
	run = _chase("spider", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, 12.0), 15.0)
	_check("a spider under a roof stays on the floor", run.reached and run.highest < 1.0, true)
	run = _chase("wisp", Vector3(0.0, 1.0, 2.0), Vector3(0.0, 0.0, 12.0), 15.0)
	_check("a flyer ducks under the roof to get in", run.reached and run.under < 3.0, true)
	_check("a spawn point under it is brought down", level.under_roof(Vector3(0.0, 2.0, 10.0), 2.0).y <= 1.0, true)
	_check("... and not elsewhere", level.under_roof(Vector3(30.0, 2.0, 10.0), 2.0).y, 2.0)
	_world.solids.remove(roof)
	_check("taken away, nothing overhead", level.roofs.is_empty(), true)


# --- Players ----------------------------------------------------------------------

func _check_player() -> void:
	var player := _player(1, Vector3(0.0, 0.05, 3.0))
	_world.set_character(player, "spearman")
	var wall := _world.solids.add({"center": Vector3(0.0, 2.0, -2.0), "size": Vector3(6.0, 4.0, 1.0)})
	await _settle()
	_check("a wall stops the hero", _walk(player) > -1.5, true)
	_world.solids.open(wall, true)
	await _settle()
	_check("an open door lets him by", _walk(player) < -3.0, true)
	_world.solids.open(wall, false)
	await _settle()
	_check("closed again it stops him", _walk(player) > -1.5, true)
	_world.solids.remove(wall)
	var ghost := _world.solids.add({"center": Vector3(0.0, 2.0, -2.0), "size": Vector3(6.0, 4.0, 1.0), "players": false})
	await _settle()
	_check("a solid without a body lets players by", _walk(player) < -3.0, true)
	_world.solids.remove(ghost)
	var roof := _world.solids.add({"center": Vector3(0.0, 2.6, -2.0), "size": Vector3(6.0, 0.4, 4.0), "walkable": false})
	await _settle()
	_check("he walks under a roof", _walk(player) < -3.0 and player.position.y < 0.5, true)
	_world.solids.remove(roof)

	# What a client is sent makes the same ground and the same bodies.
	var id := _world.solids.add({"center": Vector3(0.0, 2.0, -2.0), "size": Vector3(6.0, 4.0, 1.0), "yaw": 0.2})
	var roof2 := _world.solids.add({"center": Vector3(6.0, 3.0, -2.0), "size": Vector3(4.0, 0.3, 4.0), "walkable": false})
	var heights := _world.level.heights.duplicate()
	var roofs := _world.level.roofs.duplicate()
	var packed: Array = _world.solids.list.values().map(_world.solids._pack)
	_world.solids.apply(packed)
	await _settle()
	_check("a client makes the same ground and roofs",
		_world.level.heights == heights and _world.level.roofs == roofs, true)
	_check("... and is stopped by the wall", _walk(player) > -1.8, true)
	_world.solids.remove(id)
	_world.solids.remove(roof2)
	_remove(player)


func _check_pushed_out() -> void:
	_flat()
	var player := _player(1, Vector3(0.3, 0.0, 10.1))
	var enemy := _world.enemies.spawn("test_walker", Vector3(-1.0, 0.0, 10.2), {}, 1.0)
	_world.pickups.place("armor_plate", Vector3(1.0, 0.0, 10.0))
	var pickup: Dictionary = _world.pickups.list.values()[-1]
	var teleports := player.teleports
	var wall := _world.solids.add({"center": Vector3(0.0, 2.0, 10.0), "size": Vector3(8.0, 4.0, 1.0)})
	_check("the hero inside a new wall is moved out of it", absf(player.position.z - 10.0) >= 0.9, true)
	_check("... as a teleport, not a correction", player.teleports, teleports + 1)
	_check("... and an enemy too", absf(_world.enemies.pos[enemy].z - 10.0) >= 0.9, true)
	_check("... and an item", absf(pickup.pos.z - 10.0) >= 0.6 or pickup.pos.y > 3.9, true)
	_world.solids.remove(wall)
	player.position = Vector3(0.0, 0.0, 10.0)
	var low := _world.solids.add({"center": Vector3(0.0, 0.3, 10.0), "size": Vector3(4.0, 0.6, 4.0)})
	_check("a low block lifts him onto it", player.position.y >= 0.6, true)
	_world.solids.remove(low)
	var door := _world.solids.add({"center": Vector3(0.0, 2.0, 10.0), "size": Vector3(4.0, 4.0, 1.0), "open": true})
	player.position = Vector3(0.0, 0.0, 10.0)
	_world.solids.open(door, false)
	_check("a door closing on him pushes him out", absf(player.position.z - 10.0) >= 0.9, true)
	_world.solids.remove(door)
	_world.enemies.kill(enemy)
	_world.pickups.remove(pickup.id)
	_remove(player)


# --- Map objects -------------------------------------------------------------------

func _check_objects() -> void:
	_flat()
	_world.objects._clear()
	var before := _world.level.heights.duplicate()
	var soft := _world.objects.add("test_soft", Vector3(0.0, 0.0, 10.0))
	_check("an ordinary object's body is not the ground", _world.level.heights == before, true)
	var run := _chase("test_walker", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, 18.0), 20.0)
	_check("... enemies pass through it", run.reached and run.widest < 1.0, true)
	_world.objects.remove(soft)
	var block := _world.objects.add("test_block", Vector3(0.0, 0.0, 10.0))
	_check("an obstacle is on the ground", _world.level.height_at(0.0, 10.0) > 2.9, true)
	run = _chase("test_walker", Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, 18.0), 20.0)
	_check("... enemies go round it", run.reached and run.widest > 9.5, true)
	_check("... shots stop on it", ProjectileMotion.blocked(_world.level, Vector3(0.0, 2.0, 10.0)), true)
	_world.objects.move(block, Vector3(0.0, 0.0, 30.0), 2.0)
	_check("on its way it is off the ground", _world.level.heights == before, true)
	for k in 60:
		_world.objects.tick(1.0 / 60.0)
	var o: Dictionary = _world.objects.list[block]
	_check("halfway after half the time", absf(o.pos.z - 20.0) < 0.3 and o.get("moving", Vector3.ZERO).z > 0.9, true)
	_check("... and the body with it", absf((o.body as Node3D).position.z - o.pos.z) < 0.01, true)
	var packed := _world.objects.pack()
	_check("one who joins is told of the move", packed.any(func(e: Array) -> bool: return e.size() > 7), true)
	for k in 80:
		_world.objects.tick(1.0 / 60.0)
	_check("it arrives", o.pos, Vector3(0.0, 0.0, 30.0))
	_check("... on the ground again there", _world.level.height_at(0.0, 30.0) > 2.9, true)
	_check("... no longer moving", o.has("moving"), false)
	_world.objects.apply(packed, false)
	_check("a client takes the move on", _world.objects._moving.size(), 1)
	for k in 200:
		_world.objects.tick(1.0 / 60.0)
	_check("... to the end", _world.objects.list[block].pos, Vector3(0.0, 0.0, 30.0))
	_world.objects.remove(block)
	_check("removed, the ground is back", _world.level.heights == before, true)
	# A mover dropped on the way leaves nothing behind.
	block = _world.objects.add("test_block", Vector3(0.0, 0.0, 10.0))
	_world.objects.move(block, Vector3(5.0, 0.0, 10.0), 5.0)
	_world.objects.remove(block)
	_check("removed on its way, nothing is left", [_world.level.heights == before, _world.objects._moving.size()], [true, 0])

	# The look follows the state (client).
	_updates.clear()
	var watched := _world.objects.add("test_watched", Vector3(5.0, 0.0, 0.0))
	_world.objects.apply(_world.objects.pack(), true)
	_check("update is called as an object appears", _updates.back(), [watched, false, false])
	_world.objects.apply_state(watched, 0, 0, {"on": true})
	_check("... and on a change of state", _updates.back(), [watched, true, false])
	_world.objects.mark_used(watched)
	_check("... and once used", _updates.back(), [watched, true, true])
	var nodes := _world.get_child_count()
	var other: Array = _world.objects._pack({"id": 90, "pos": Vector3(8.0, 0.0, 0.0), "kind": "test_watched", "used": false})
	_world.objects.apply_added(other, true)
	_check("one more object adds one node, not all anew", _world.get_child_count(), nodes + 1)
	_world.objects.apply_removed(90)
	_world.objects._clear()


func _check_pickups() -> void:
	_world.pickups.clear()
	var id := _world.pickups.place("armor_plate", Vector3(3.0, 0.0, 0.0))
	_check("an item is placed without a player", _world.pickups.list.has(id), true)
	_check("... unknown items are not", _world.pickups.place("no_such_item", Vector3.ZERO), -1)
	var player := _player(1, Vector3(3.0, 0.0, 0.0))
	var had := int(player.items.get("armor_plate", 0))
	_world.player_interact(player)
	_check("... and taken with the key", int(player.items.get("armor_plate", 0)), had + 1)
	id = _world.pickups.place("armor_plate", Vector3(3.0, 0.0, 0.0))
	_world.pickups.remove(id)
	_check("removed", _world.pickups.list.has(id), false)
	_remove(player)


# --- The interact key ----------------------------------------------------------------

func _check_interact() -> void:
	_world.objects._clear()
	_world.pickups.clear()
	var player := _player(1, Vector3(3.0, 0.0, 0.0))
	_world.set_character(player, "spearman")
	var find := func(ctx: Dictionary) -> void:
		ctx.candidates.append({"position": Vector3(4.0, 0.0, 0.0), "reach": 2.0, "hint": "Pull the lever", "key": "lever",
			"use": func(_w: World, p: Player, c: Dictionary) -> void: _used.append([p.peer_id, c.key])})
	_api.on("interact.find", find)
	_used.clear()
	_world.player_interact(player)
	_check("the key uses a mod's candidate in reach", _used, [[1, "lever"]])
	_check("... and the hint says it", InteractHint.text(_world, player).ends_with("Pull the lever"), true)
	player.position = Vector3(0.0, 0.0, 0.0)
	_used.clear()
	_world.player_interact(player)
	_check("out of reach nothing", [_used, InteractHint.text(_world, player).contains("lever")], [[], false])
	player.position = Vector3(3.0, 0.0, 0.0)
	var barrel := _world.objects.add("barrel", Vector3(3.2, 0.0, 0.0))
	_world.player_interact(player)
	_check("a nearer map object goes first", [_used, _world.objects.list[barrel].used], [[], true])
	_used.clear()
	_world.player_interact(player)
	_check("... a used one does not", _used.size(), 1)
	_world.objects._clear()
	_remove(player)


# --- A generator's boxes and a piece's ------------------------------------------------

func _lay_out(_seed: int, _pieces: Array[LevelPieceDef], rules: Dictionary) -> LevelGenerator.Layout:
	var out := LevelGenerator.blank(int(rules.map_blocks), int(rules.ring_blocks))
	out.add_box(Vector3(10.0, 1.0, 10.0), Vector3(1.0, 2.0, 6.0))
	out.add_box(Vector3(12.0, 3.2, 10.0), Vector3(5.0, 0.4, 6.0), Color.RED, false)
	return out


func _check_layout() -> void:
	var made := _lay_out(1, [], LevelGenerator.complete_rules({}))
	_check("a roof is drawn but is not among the tops", [made.drawn_boxes.size(), made.boxes.size()], [2, 1])
	var level := Level.new()
	add_child(level)
	level.build(1, false, {"planet": "test_hut", "stage": 0, "data": {}, "mode": GameModeDef.STORY})
	_check("a generator's box is ground", level.height_at(10.0, 10.0) > 1.9, true)
	_check("... one not walkable is overhead", [level.height_at(13.0, 10.0) < 0.1, level.in_roof(Vector3(13.0, 3.2, 10.0))],
		[true, true])
	level.free()

	var heights := PackedFloat32Array()
	heights.resize(11 * 11)
	var piece := LevelPieceDef.new({"id": "test_house", "size": [1, 1], "heights": heights,
		"boxes": [[1.0, 1.5, 0.0, 0.5, 3.0, 4.0], [0.0, 3.2, 0.0, 4.0, 0.4, 4.0, false]]}, "test")
	_check("a piece may have an overhead box", piece.problems(), [])
	_check("... that stays one when turned", piece.rotated_boxes(1)[1].size() == 7 and piece.rotated_boxes(1)[1][6] == false, true)


# --- Helpers -------------------------------------------------------------------------

## One enemy after a player who stands still.
func _chase(id: String, from: Vector3, to: Vector3, seconds: float) -> Dictionary:
	var enemies := _world.enemies
	enemies.nav = SwarmNav.new(_world.level, enemies.defs)
	var p := _player(1, to)
	var i := enemies.spawn(id, from, {}, 1.0)
	var def := enemies.defs[enemies.etype[i]]
	var out := {"reached": false, "highest": 0.0, "widest": 0.0, "under": 0.0}
	for tick in int(seconds / DT):
		enemies.step(DT)
		var at := enemies.pos[i]
		out.highest = maxf(out.highest, at.y)
		out.widest = maxf(out.widest, absf(at.x))
		if at.z > 6.5 and at.z < 13.5:
			out.under = maxf(out.under, at.y)
		var flat := Vector2(at.x - to.x, at.z - to.z).length()
		if def.projectile != "":
			out.reached = flat <= def.attack_range and enemies._line_clear(enemies.center_of(i), to + Vector3.UP)
		else:
			out.reached = flat <= def.attack_range and absf(at.y - to.y) < EnemyWorld.MELEE_REACH_Y and enemies.follow[i] == 0
		if out.reached:
			break
	enemies.kill(i)
	_world.projectiles.clear()
	_remove(p)
	return out


func _steps(count: int) -> void:
	for k in count:
		_world.enemies.step(DT)


## Sets the test ground to 0.
func _flat() -> void:
	var level := _world.level
	var z := AREA.position.y + Level.HCELL * 0.5
	while z < AREA.end.y:
		var x := AREA.position.x + Level.HCELL * 0.5
		while x < AREA.end.x:
			level.heights[floori((z + level.outer_half) / Level.HCELL) * level._hsize
				+ floori((x + level.outer_half) / Level.HCELL)] = 0.0
			x += Level.HCELL
		z += Level.HCELL
	level.stamps = null


## The hero walks towards -z for two seconds from z = 3; where he ends.
func _walk(player: Player) -> float:
	player.teleport(Vector3(0.0, 0.05, 3.0))
	player.motor = PlayerMotor.new_state()
	for k in 180:
		PlayerMotor.step(player, [k, 0.0, -1.0, 0.0, 0.0, 0, [], 0], player.stats, player.motor, 1.0 / 60.0, Callable(),
			_world.level.map_half, _world.level.fog_depth())
	return player.position.z


func _settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func _player(peer: int, at: Vector3) -> Player:
	var p := _world._create_player(peer, "T%d" % peer, false, at)
	p.position = at
	p.hp = p.stats.max_health
	return p


func _remove(p: Player) -> void:
	_world.players.erase(p.peer_id)
	p.free()


func _check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = got == want
	print("%s %s (got %s, want %s)" % ["  ok  " if ok else "FAILED", what, got, want])
	if not ok:
		_failed += 1
